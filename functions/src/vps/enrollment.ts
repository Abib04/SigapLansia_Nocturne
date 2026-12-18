import {createHash, randomBytes} from "node:crypto";
import {getAuth} from "firebase-admin/auth";
import {FieldValue, getFirestore, Timestamp} from "firebase-admin/firestore";
import {HttpsError} from "firebase-functions/v2/https";
import {currentArea, field, isPilotArea, phoneNumber} from "../domain";
import {cadre, documentId, member, Request} from "../callables/access";
import {isVps} from "./runtime";

const db = getFirestore();
const auth = getAuth();
const stamp = () => FieldValue.serverTimestamp();
const conflict = () => new HttpsError("already-exists", "This number is already registered. Sign in or check your account details.");
const unavailable = () => new HttpsError("failed-precondition", "This account or invitation is unavailable.");
function livePhone(input: unknown) {
  const phone = phoneNumber(input);
  if (/^\+628100000010[1-4]$/.test(phone)) throw unavailable();
  return phone;
}
function space() {
  if (isPilotArea()) throw unavailable();
  return db.doc("posyandus/" + currentArea());
}
function inviteKey(phone: string, code: string) {
  return db.doc("cadre_invitations/" + createHash("sha256").update(phone + ":" + code).digest("hex"));
}
function fields(req: Request, allowed: string[]) {
  if (!isVps() || Object.keys(req.data).some(key => !allowed.includes(key))) {
    throw new HttpsError("invalid-argument", "Check the fields in this form.");
  }
}

// Identity comes exclusively from the verified session. A public signup
// creates an empty workspace. Joining one requires a phone-bound invitation.
export async function registerCadre(req: Request) {
  fields(req, ["name", "posyandu_name", "locality", "invitation", "consent"]);
  if (!req.auth || !req.auth.token.phone_number || req.data.consent !== true) throw unavailable();
  const {uid, token} = req.auth;
  const phone = livePhone(token.phone_number);
  const name = field(req.data.name, "Kader name");
  const code = req.data.invitation == null ? null : field(req.data.invitation, "invitation code", 24).toUpperCase();
  const locality = code ? null : field(req.data.locality, "village and city", 120);
  const title = code ? null : field(req.data.posyandu_name, "Posyandu name");
  if (!Number.isFinite(token.auth_time) || token.auth_time * 1000 < Date.now() - 600000) {
    throw new HttpsError("failed-precondition", "Verify your phone again to register.");
  }
  const account = await auth.getUser(uid);
  if (account.disabled || account.phoneNumber !== phone || account.customClaims?.role) throw conflict();
  const profile = db.doc("users/" + uid);
  const fresh = db.collection("posyandus").doc();
  const id = await db.runTransaction(async tx => {
    const existing = await tx.get(profile);
    if (existing.exists) {
      // A failed custom-claim write can be retried for the same verified UID.
      if (existing.get("created_by_uid") === uid && existing.get("role") === "cadre" &&
          existing.get("phone") === phone && existing.get("account_status") === "active") {
        return existing.get("posyandu_id") as string;
      }
      throw conflict();
    }
    let pos = fresh.id;
    if (code) {
      const ref = inviteKey(phone, code);
      const invitation = (await tx.get(ref)).data();
      if (!invitation || invitation.used_at || invitation.expires_at.toMillis() <= Date.now()) throw unavailable();
      pos = invitation.posyandu_id;
      const inviter = await tx.get(db.doc("users/" + invitation.created_by_uid));
      if (inviter.get("role") !== "cadre" || inviter.get("account_status") !== "active" ||
          inviter.get("posyandu_id") !== pos || !(await tx.get(db.doc("posyandus/" + pos))).exists) throw unavailable();
      tx.update(ref, {used_at:stamp(), used_by_uid:uid});
    } else {
      pos = "pos_" + fresh.id;
      tx.create(db.doc("posyandus/" + pos), {name:title, locality, owner_uid:uid, created_at:stamp()});
    }
    tx.create(profile, {uid, phone, name, role:"cadre", posyandu_id:pos, verification_status:"verified",
      account_status:"active", consent_accepted_at:stamp(), assigned_elder_count:0, created_by_uid:uid, created_at:stamp()});
    return pos;
  });
  await auth.setCustomUserClaims(uid, {role:"cadre", posyandu_id:id});
  return {registered:true};
}

export async function inviteCadre(req: Request) {
  fields(req, ["phone"]);
  const phone = livePhone(req.data.phone);
  const code = randomBytes(6).toString("hex").toUpperCase();
  const expires = Timestamp.fromMillis(Date.now() + 86400000);
  await db.runTransaction(async tx => {
    const creator = await cadre(tx, req);
    const pos = await tx.get(space());
    if (!pos.exists || pos.get("owner_uid") !== creator) throw unavailable();
    tx.create(inviteKey(phone, code), {posyandu_id:pos.id, created_by_uid:creator,
      created_at:stamp(), expires_at:expires});
  });
  return {code, expires_ms:expires.toMillis()};
}

// The verified clinic contact must still confirm their profile and consent.
// One designated recipient per Posyandu keeps referral routing unambiguous.
export async function registerClinic(req: Request) {
  fields(req, ["name","phone","clinic_name"]);
  const phone = livePhone(req.data.phone);
  const name = field(req.data.name, "staff name");
  const clinic = field(req.data.clinic_name, "Puskesmas name");
  const pos = space();
  await db.runTransaction(async tx => {
    await cadre(tx, req);
    const site = await tx.get(pos);
    if (!site.exists || site.get("clinic_uid")) throw unavailable();
  });
  const user = await auth.getUserByPhoneNumber(phone).catch(async err => {
    if (err.code !== "auth/user-not-found") throw err;
    return auth.createUser({phoneNumber:phone});
  });
  if (user.disabled || user.customClaims?.role) throw conflict();
  const target = db.doc("users/" + user.uid);
  await db.runTransaction(async tx => {
    const createdBy = await cadre(tx, req);
    const [site, profile] = await tx.getAll(pos,target);
    if (!site.exists || site.get("clinic_uid") || profile.exists) throw conflict();
    tx.create(target, {uid:user.uid, name, phone, role:"puskesmas", posyandu_id:pos.id,
      verification_status:"verified", account_status:"pending_activation", consent_accepted_at:null,
      created_by_uid:createdBy, created_at:stamp()});
    tx.update(pos, {clinic_uid:user.uid, clinic_name:clinic, updated_at:stamp()});
  });
  await auth.setCustomUserClaims(user.uid, {role:"puskesmas",posyandu_id:pos.id});
  return {registered:true};
}

export async function setManagedAccess(req: Request) {
  fields(req, ["uid","enabled"]);
  const id = documentId(req.data.uid);
  const enabled = req.data.enabled;
  if (typeof enabled !== "boolean" || isPilotArea()) throw unavailable();
  await db.runTransaction(async tx => {
    const actor = await member(tx,req);
    if (!actor.active || actor.data.role !== "cadre") throw unavailable();
    const ref = db.doc("users/" + id);
    const profile = (await tx.get(ref)).data();
    if (!profile || profile.posyandu_id !== currentArea() ||
        !["family","neighbor","puskesmas"].includes(profile.role) ||
        !["active","pending_activation","paused"].includes(profile.account_status)) throw unavailable();
    const status = enabled ? (profile.consent_accepted_at instanceof Timestamp ? "active" : "pending_activation") : "paused";
    tx.update(ref, {account_status:status, access_updated_at:stamp(), access_updated_by:actor.uid});
  });
  return {enabled};
}
