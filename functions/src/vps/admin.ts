import {randomBytes, scrypt, timingSafeEqual} from "node:crypto";
import {readFileSync} from "node:fs";
import type {IncomingMessage, ServerResponse} from "node:http";
import {isAbsolute, join} from "node:path";
import type {Auth, UserRecord} from "firebase-admin/auth";
import {FieldValue, Timestamp, type Firestore} from "firebase-admin/firestore";
import {HttpsError} from "firebase-functions/v2/https";
import {jakartaDateKey} from "../engines/sevenDaySummary";
import {eligibleProfile} from "./smsEligibility";
import {invalidate} from "./revision";
import {allowsMembers, type SmsConfig} from "./sms";

type Data = Record<string, unknown>;
type Credential = {salt: string; digest: string};
const siteOrigin = "https://sigaplansia.my.id";
const cookie = "__Host-sigapAdmin";
const lifetime = 30 * 60_000;
const forbidden = () => new HttpsError("permission-denied", "Akses ditolak.");
const expired = () => new HttpsError("unauthenticated", "Silakan masuk kembali.");
const invalid = () => new HttpsError("invalid-argument", "Periksa data akun.");
const busy = () => new HttpsError("resource-exhausted", "Terlalu banyak percobaan. Tunggu sebentar.");
const roles = new Set(["cadre", "family", "neighbor", "puskesmas"]);
const statuses = new Set(["active", "pending_activation", "paused", "admin_paused"]);
const safeId = /^[\w-]{1,128}$/;

export function adminCredential(): Credential | undefined {
  if (!process.env.SIGAP_ADMIN) return;
  const dir = process.env.CREDENTIALS_DIRECTORY;
  if (process.env.SIGAP_ADMIN !== "1" || !dir || !isAbsolute(dir)) throw forbidden();
  const data = JSON.parse(readFileSync(join(dir, "web-admin.json"), "utf8"));
  if (!/^[a-f0-9]{32}$/.test(data.salt) || !/^[a-f0-9]{64}$/.test(data.digest)) throw forbidden();
  return {salt:data.salt, digest:data.digest};
}

async function matches(password: string, key: Credential) {
  const result = await new Promise<Buffer>((resolve, reject) => {
    scrypt(password, Buffer.from(key.salt, "hex"), 32, {N:32768, r:8, p:3, maxmem:64*1024*1024},
      (err, derived) => err ? reject(err) : resolve(derived));
  });
  return timingSafeEqual(result, Buffer.from(key.digest, "hex"));
}

function setCookie(res: ServerResponse, id: string) {
  res.setHeader("Set-Cookie", cookie + "=" + id + "; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=" +
    (id ? lifetime / 1000 : 0));
}

export function adminApi(db: Firestore, auth: Auth, key: Credential, sms?: SmsConfig, now = Date.now) {
  // Dedicated single-operator session. No app token or Kader privilege can open this route.
  let session = "", expires = 0, hashing = false;
  const attempts = new Map<string, number[]>();
  async function login(ip: string, password: unknown, res: ServerResponse) {
    const time = now();
    for (const [id, times] of attempts) {
      const valid = times.filter(t => t > time - 15 * 60_000);
      if (valid.length) attempts.set(id, valid);
      else attempts.delete(id);
    }
    if (hashing || (attempts.get(ip)?.length ?? 0) >= 5 || (attempts.get("*")?.length ?? 0) >= 30) throw busy();
    for (const id of [ip, "*"]) attempts.set(id, [...(attempts.get(id) ?? []), time]);
    if (typeof password !== "string" || password.length > 256) throw forbidden();
    hashing = true;
    try {
      if (!await matches(password, key)) throw forbidden();
      attempts.delete(ip);
      session = randomBytes(32).toString("hex");
      expires = now() + lifetime;
      setCookie(res, session);
      return {expires};
    } finally {
      hashing = false;
    }
  }

  async function accounts() {
    // No elder, medical, invitation or raw SMS records are read.
    const [profiles, sites, budget] = await Promise.all([
      db.collection("users").select("uid", "name", "role", "phone", "posyandu_id", "account_status",
        "verification_status", "created_at", "created_by_uid", "consent_accepted_at", "admin_sms_blocked").get(),
      db.collection("posyandus").select("name", "owner_uid", "clinic_uid").get(),
      db.doc("sms_gate/budget").get(),
    ]);
    const people = new Map(profiles.docs.map(d => [d.id, d.data()]));
    const locations = new Map(sites.docs.map(d => [d.id, d.data()]));
    const members = profiles.docs.filter(d => roles.has(d.get("role")) && d.get("uid") === d.id &&
      locations.has(d.get("posyandu_id")) && statuses.has(d.get("account_status")));
    const identities = new Map<string,UserRecord>();
    for (let i=0;i<members.length;i+=100) {
      const group = await auth.getUsers(members.slice(i,i+100).map(d => ({uid:d.id})));
      for (const record of group.users) identities.set(record.uid, record);
    }
    const rows = members.map(d => {
      const user = d.data(), site = locations.get(user.posyandu_id)!;
      const identity = identities.get(d.id);
      const allowed = !!(sms && allowsMembers(sms) && identity && eligibleProfile(user, identity, sms.recipients,
        site, people.get(user.created_by_uid), people.get(site.owner_uid)));
      return {
        id:d.id, version:d.updateTime.toDate().toISOString() + "-" + d.updateTime.nanoseconds,
        name:user.name, role:user.role, site:site.name, siteId:user.posyandu_id,
        status:user.account_status, verified:user.verification_status === "verified",
        suffix:String(user.phone).slice(-4), created:user.created_at?.toMillis() ?? null,
        signedIn:identity?.metadata.lastSignInTime ? Date.parse(identity.metadata.lastSignInTime) : null,
        linked:!!identity && !identity.disabled && identity.phoneNumber === user.phone &&
          identity.customClaims?.role === user.role && identity.customClaims?.posyandu_id === user.posyandu_id,
        allowed, blocked:user.admin_sms_blocked === true,
      };
    });
    const day = jakartaDateKey(new Date(now()));
    return {rows:rows.sort((a,b)=>(b.created ?? 0)-(a.created ?? 0)), expires,
      limit:sms?.dailyLimit ?? 0, used:budget.get("day") === day ? budget.get("used") : 0, at:now()};
  }

  async function update(data: Data) {
    const {id, action, version} = data;
    if (typeof id !== "string" || !safeId.test(id) || typeof version !== "string") throw invalid();
    const ref = db.doc("users/" + id);
    const audit = db.collection("admin_events").doc();
    await db.runTransaction(async tx => {
      const snap = await tx.get(ref);
      const user = snap.data();
      if (!user || !snap.updateTime || user.uid !== id || !roles.has(user.role) ||
          !statuses.has(user.account_status) || !/^pos_[a-zA-Z0-9]{20}$/.test(user.posyandu_id) ||
          !(await tx.get(db.doc("posyandus/" + user.posyandu_id))).exists) throw invalid();
      if (version !== snap.updateTime.toDate().toISOString() + "-" + snap.updateTime.nanoseconds) {
        throw new HttpsError("aborted", "Data sudah berubah. Segarkan daftar.");
      }
      const fields: Data = {access_updated_at:FieldValue.serverTimestamp(), access_updated_by:"web_admin"};
      switch (action) {
        case "pause":
          if (!["active","pending_activation"].includes(user.account_status)) throw invalid();
          fields.account_status = "admin_paused";
          break;
        case "resume":
          if (!["admin_paused","paused"].includes(user.account_status)) throw invalid();
          fields.account_status = user.consent_accepted_at instanceof Timestamp ? "active" : "pending_activation";
          break;
        case "blockSms":
        case "unblockSms":
          fields.admin_sms_blocked = action === "blockSms";
          break;
        case "rename":
          if (typeof data.name !== "string" || !data.name.trim() || data.name.trim().length > 80 ||
              /[\x00-\x1f\x7f]/.test(data.name)) throw invalid();
          fields.name = data.name.trim();
          break;
        default: throw invalid();
      }
      tx.update(ref, fields);
      tx.create(audit, {actor:"web_admin", action, uid:id, at:FieldValue.serverTimestamp()});
    });
    invalidate();
    return {saved:true};
  }

  return async (req: IncomingMessage, res: ServerResponse, data: Data) => {
    if (req.method !== "POST" || req.headers.origin !== siteOrigin || req.headers.host !== "sigaplansia.my.id" ||
        req.headers["x-sigap-admin"] !== "1" || req.headers.authorization) throw forbidden();
    const ip = String(req.headers["x-real-ip"] ?? req.socket.remoteAddress);
    if (data.action === "login") return login(ip, data.password, res);
    const id = req.headers.cookie?.split(/;\s*/).find(c=>c.startsWith(cookie + "="))?.slice(cookie.length+1);
    if (!id || id !== session || now() >= expires) throw expired();
    if (data.action === "logout") {
      session = "";
      expires = 0;
      setCookie(res, "");
      return {signedOut:true};
    }
    if (data.action === "list") return accounts();
    return update(data);
  };
}
export type AdminApi = ReturnType<typeof adminApi>;
