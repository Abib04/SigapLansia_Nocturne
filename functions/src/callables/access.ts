import { getAuth } from "firebase-admin/auth";
import { FieldValue, GeoPoint, Timestamp, Transaction, getFirestore } from "firebase-admin/firestore";
import { CallableRequest, HttpsError, onCall } from "firebase-functions/v2/https";
import { ageOn, currentArea, isPilotArea, clinicRole, caregiverFields, elderFields, field, roles } from "../domain";
import { isVps, requireBackend } from "../vps/runtime";

import { demoMode, readQueue } from "../engines/missedCheckEngine";
import { readComplaints } from "../engines/complaintModel";
import { readCards } from "../engines/cards";
import { jakartaDateKey, readHistories } from "../engines/sevenDaySummary";

export type Request = CallableRequest<Record<string, unknown>>;
const db = getFirestore();
const users = db.collection("users");
const elders = db.collection("elders");
const denied = () => new HttpsError("permission-denied", "Account unavailable. Please contact your Kader.");
const duplicate = () => new HttpsError("already-exists", "Number already registered. Check existing family links.");

export function documentId(value: unknown) {
  const id = field(value, "record ID", 128);
  if (!/^[a-zA-Z0-9_-]+$/.test(id)) throw new HttpsError("invalid-argument", "Invalid record ID.");
  return id;
}

export async function member(tx: Transaction, request: Request) {
  requireBackend();
  if (!request.auth) throw new HttpsError("unauthenticated", "Please sign in.");
  const {uid, token} = request.auth;
  const ref = users.doc(uid);
  const data = (await tx.get(ref)).data();
  if (!data || !token.phone_number || data.phone !== token.phone_number ||
      data.uid !== uid || data.posyandu_id !== currentArea() || !roles.includes(data.role) ||
      (["nurse_simulated","puskesmas"].includes(data.role) && data.role !== clinicRole()) ||
      token.role !== data.role || !["pending_activation", "active"].includes(data.account_status)) {
    throw denied();
  }
  const active = data.account_status === "active" && data.consent_accepted_at instanceof Timestamp;
  if (!active && data.account_status !== "pending_activation") throw denied();
  return {ref, uid, data, active};
}

export async function cadreActor(tx: Transaction, request: Request) {
  const actor = await member(tx, request);
  if (!actor.active || actor.data.role !== "cadre") throw denied();
  return {uid: actor.uid, name: actor.data.name as string, role: "cadre"};
}

export async function cadre(tx: Transaction, request: Request) {
  return (await cadreActor(tx, request)).uid;
}

export const getSession = onCall((request: Request) => db.runTransaction(async tx => {
  const {data, active, uid} = await member(tx, request);
  const {name, role, phone} = data;
  const verified = data.verification_status === "verified";
  const site = isPilotArea() ? null : (await tx.get(db.doc("posyandus/" + currentArea()))).data();
  if (!isPilotArea() && !site) throw denied();
  const profile = {uid, name, role, phone, active, verified, ...(site ? {
    posyandu_name:site.name, locality:site.locality, owner:site.owner_uid === uid,
    clinic_name:site.clinic_name ?? null,
  } : {})};
  if (!active || (role === "neighbor" && !verified)) {
    return {profile, elders: [], families: []};
  }
  if (role === clinicRole()) {
    if (site && site.clinic_uid !== uid) throw denied();
    const assigned = await tx.get(db.collection("complaints").where("nurse_uid", "==", uid));
    const referrals = [];
    for (const row of assigned.docs) {
      const report = row.data();
      if (report.posyandu_id !== currentArea() || !report.referral_context || report.is_simulated_referral !== isPilotArea() ||
          !["referred_to_nurse", "puskesmas_reply"].includes(report.status)) continue;
      const senior = (await tx.get(elders.doc(documentId(report.elder_id)))).data();
      if (senior?.active !== true || senior.posyandu_id !== currentArea()) continue;
      referrals.push({
        id: row.id, status: report.status, context: report.referral_context,
        reply: report.nurse_notes, updated_ms: report.updated_at.toMillis(),
      });
    }
    return {profile, elders: [], families: [], referrals: referrals.sort((a, b) => b.updated_ms - a.updated_ms)};
  }
  let query = elders.where("posyandu_id", "==", currentArea()).where("active", "==", true);
  if (role !== "cadre") {
    query = query.where(role === "family" ? "assigned_caregiver_uid" : "assigned_volunteer_uid", "==", uid);
  }
  const today = jakartaDateKey();
  const seniors = (await tx.get(query)).docs;
  const ids = seniors.map(doc => doc.id);
  // Linked caregivers may read the elder document. Keep exact birth dates
  // in a server-only subcollection and project only the age for them.
  const birthdays = new Map<string, string>();
  const privateRefs = seniors.filter(doc => doc.get("has_birth_date"))
    .map(doc => doc.ref.collection("registration").doc("private"));
  if (privateRefs.length) {
    for (const doc of await tx.getAll(...privateRefs)) {
      if (doc.exists) birthdays.set(doc.ref.parent.parent!.id, doc.get("birth_date"));
    }
  }
  const histories = await readHistories(db, tx, ids, today);
  const cards = await readCards(db, tx, seniors.map(doc => doc.data()), today, histories);
  const complaints = await readComplaints(db, tx, ids);
  const contacts = new Map<string, string>();
  if (role === "cadre") {
    const links = new Set<string>();
    for (const doc of seniors) {
      const contact = doc.get("assigned_caregiver_uid") ?? doc.get("assigned_volunteer_uid");
      if (contact) links.add(contact);
    }
    if (links.size) {
      for (const user of await tx.getAll(...Array.from(links, id => users.doc(id)))) {
        const contact = user.data();
        if (contact?.posyandu_id === currentArea() && contact.account_status === "active" &&
            contact.consent_accepted_at instanceof Timestamp && contact.verification_status === "verified" &&
            ["family", "neighbor"].includes(contact.role)) contacts.set(user.id, contact.phone);
      }
    }
  }
  const rows = seniors.map(doc => {
    const item = doc.data();
    const birth = birthdays.get(doc.id);
    const basic = {id: doc.id, history: histories.get(doc.id) ?? [], full_name: item.full_name,
      age: birth ? ageOn(birth, today) : item.age, address: item.address, location: item.location ?? null,
      latitude: item.lat_lng?.latitude ?? null, longitude: item.lat_lng?.longitude ?? null,
      gender: item.gender, card: cards.get(doc.id), lives_alone: item.lives_alone};
    return role !== "cadre" ? basic : {...basic, assigned_to_me: item.assigned_cadre_uid === uid,
      birth_date: birth ?? null, volunteer_uid: item.assigned_volunteer_uid ?? null,
      contact_phone: contacts.get(item.assigned_caregiver_uid ?? item.assigned_volunteer_uid) ?? null,
      family_uid: item.assigned_caregiver_uid ?? null, family_linked: !!item.assigned_caregiver_uid};
  });
  const families = role !== "cadre" ? [] :
    (await tx.get(users.where("posyandu_id", "==", currentArea()).where("role", "==", "family"))).docs
      .filter(doc => ["pending_activation", "active"].includes(doc.get("account_status")))
      .map(doc => ({uid: doc.id, name: doc.get("name"), phone: doc.get("phone")}));
  const invitations = [];
  if (role === "cadre" || role === "neighbor") {
    const pending = db.collection("volunteer_invitations")
      .where("posyandu_id", "==", currentArea()).where("status", "==", "pending");
    const visible = role === "cadre" ? pending : pending.where("volunteer_uid", "==", uid);
    for (const row of (await tx.get(visible)).docs) {
      const item = row.data();
      const senior = (await tx.get(elders.doc(item.elder_id))).data();
      if (!senior?.active || senior.posyandu_id !== currentArea() || senior.assigned_volunteer_uid) continue;
      invitations.push({
        id: row.id, inviter: item.inviter, elder_name: senior.full_name, duties: item.duties,
        ...(role === "cadre" ? {volunteer_uid: item.volunteer_uid, elder_id: item.elder_id} : {}),
      });
    }
  }
  if (role === "cadre") {
    const alerts = await readQueue(db, tx, new Set(rows.map(row => row.id)));
    const neighbors = (await tx.get(users.where("posyandu_id", "==", currentArea()).where("role", "==", "neighbor"))).docs
      .filter(doc => ["pending_activation", "active"].includes(doc.get("account_status")))
      .map(doc => ({
        uid: doc.id, name: doc.get("name"), phone: doc.get("phone"),
        verified: doc.get("verification_status") === "verified", count: doc.get("assigned_elder_count") ?? 0,
      }));
    const managed = site ? (await tx.get(users.where("posyandu_id","==",currentArea()))).docs
      .filter(d => ["family","neighbor","puskesmas"].includes(d.get("role")) &&
         ["active","pending_activation","paused"].includes(d.get("account_status")))
      .map(d => ({uid:d.id, name:d.get("name"), phone:d.get("phone"), role:d.get("role"), status:d.get("account_status")})) : [];
    return {profile, elders: rows, families, today, alerts, complaints, neighbors, invitations, managed,
      allow_demo: demoMode(),
      allow_reset: demoMode() && process.env.DEMO_MODE === "true" && ["cadre1", "cadre2"].includes(uid)};
  }
  const notifications = isVps() ? "notifications" : "demo_notifications";
  const reminder = await tx.get(db.doc(notifications + "/reminder_" + uid + "_" + today));
  const due = seniors.some(row => !histories.get(row.id)?.some(check => check.date_key === today) &&
    (!reminder.get("elder_ids") || reminder.get("elder_ids").includes(row.id)));
  const visible = reminder.exists && due && reminder.get("push_status") !== "cancelled" &&
    (!reminder.get("posyandu_id") || reminder.get("posyandu_id") === currentArea());
  return {profile, elders: rows, families, today, complaints, invitations, reminder: visible};
}));

export const activateMyAccount = onCall((request: Request) => db.runTransaction(async tx => {
  const account = await member(tx, request);
  if (request.data?.confirmed !== true || request.data?.consent !== true) {
    throw new HttpsError("failed-precondition", "Confirm your profile and consent first.");
  }
  if (!account.active) tx.update(account.ref, {
    account_status: "active", consent_accepted_at: FieldValue.serverTimestamp(),
  });
  return {active: true};
}));

export async function areaElder(tx: Transaction, id: string) {
  const doc = await tx.get(elders.doc(documentId(id)));
  if (!doc.exists || doc.get("active") !== true || doc.get("posyandu_id") !== currentArea()) throw denied();
  return doc;
}

async function attach(tx: Transaction, elderId: string, uid: string, relationship: string) {
  const elder = await areaElder(tx, elderId);
  if (elder.get("assigned_caregiver_uid")) {
    throw new HttpsError("already-exists", "This senior already has a linked family.");
  }
  tx.update(elder.ref, {assigned_caregiver_uid: uid, family_relationship: relationship,
    updated_at: FieldValue.serverTimestamp()});
}

export const linkFamily = onCall((request: Request) => db.runTransaction(async tx => {
  await cadre(tx, request);
  const family = await tx.get(users.doc(documentId(request.data?.uid)));
  if (!family.exists || family.get("role") !== "family" || family.get("posyandu_id") !== currentArea() ||
      !["active", "pending_activation"].includes(family.get("account_status"))) throw denied();
  await attach(tx, documentId(request.data.elder_id), family.id, field(request.data.relationship, "relationship", 40));
  return {linked: true};
}));

export const registerCaregiver = onCall(async (request: Request) => {
  await db.runTransaction(tx => cadre(tx, request));
  const {name, phone, role, elderId, relationship} = caregiverFields(request.data ?? {});
  // The shared pilot must never reserve a real user's phone in its synthetic workspace.
  if (isVps() && isPilotArea()) {
    throw new HttpsError("failed-precondition", "The pilot is restricted to provisioned test accounts.");
  }
  if (!isPilotArea() && /^\+628100000010[1-4]$/.test(phone)) throw duplicate();
  const auth = getAuth();
  const user = await auth.getUserByPhoneNumber(phone).catch(async error => {
    if (error.code !== "auth/user-not-found") throw error;
    return auth.createUser({phoneNumber: phone}).catch(failure => {
      if (failure.code === "auth/phone-number-already-exists") throw duplicate();
      throw failure;
    });
  });
  if (user.disabled || user.customClaims?.role) throw duplicate();
  const ref = users.doc(user.uid);
  await db.runTransaction(async tx => {
    const createdBy = await cadre(tx, request);
    if ((await tx.get(ref)).exists) throw duplicate();
    if (elderId && relationship) await attach(tx, elderId, user.uid, relationship);
    tx.create(ref, {
      name, phone, role, uid: user.uid, posyandu_id: currentArea(),
      verification_status: role === "neighbor" ? "pending" : "verified",
      account_status: "pending_activation", consent_accepted_at: null, assigned_elder_count: 0,
      created_by_uid: createdBy, created_at: FieldValue.serverTimestamp(),
    });
  });
  await auth.setCustomUserClaims(user.uid, isPilotArea() ? {role} : {role,posyandu_id:currentArea()});
  return {registered: true};
});

export const saveElder = onCall((request: Request) => db.runTransaction(async tx => {
  const uid = await cadre(tx, request);
  const input = request.data ?? {};
  const fields = elderFields(input, jakartaDateKey());
  const {latitude, longitude} = input;
  let point: GeoPoint | null = null;
  if (latitude !== undefined || longitude !== undefined || !fields.location) {
    if (typeof latitude !== "number" || !Number.isFinite(latitude) || Math.abs(latitude) > 90 ||
        typeof longitude !== "number" || !Number.isFinite(longitude) || Math.abs(longitude) > 180) {
      throw new HttpsError("invalid-argument", "Enter a location or valid map coordinates.");
    }
    point = new GeoPoint(latitude, longitude);
  }
  const elder = input.elder_id != null ? await areaElder(tx, documentId(input.elder_id)) : null;
  const ref = elder?.ref ?? elders.doc();
  if (input.birth_date !== undefined) {
    tx.set(ref.collection("registration").doc("private"), {birth_date: input.birth_date});
  }
  const changes = {...fields, lat_lng: point, updated_at: FieldValue.serverTimestamp(),
    ...(input.birth_date !== undefined ? {has_birth_date: true} : {})};
  if (elder) {
    // An older APK only knows the age. Do not overwrite a newer date-based record.
    if (elder.get("has_birth_date") && input.birth_date === undefined) {
      changes.age = elder.get("age");
    }
    tx.update(elder.ref, changes);
    return {id: elder.id};
  }
  tx.create(ref, {...changes, elder_id: ref.id, active: true, posyandu_id: currentArea(), assigned_cadre_uid: uid,
    assigned_caregiver_uid: null, assigned_volunteer_uid: null, family_relationship: null});
  return {id: ref.id};
}));
