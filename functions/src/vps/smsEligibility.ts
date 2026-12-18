import type {Auth, UserRecord} from "firebase-admin/auth";
import type {DocumentData, Firestore} from "firebase-admin/firestore";
import {HttpsError} from "firebase-functions/v2/https";

const denied = () => new HttpsError("failed-precondition", "SMS unavailable for this number.");
const managedRoles = new Set(["neighbor", "family", "puskesmas"]);
const liveSite = /^pos_[a-zA-Z0-9]{20}$/;

export function eligibleProfile(profile: DocumentData, account: UserRecord,
  recipients: ReadonlySet<string>, site?: DocumentData, creator?: DocumentData, owner?: DocumentData) {
  const pos = profile.posyandu_id;
  if (account.disabled || !account.phoneNumber || account.phoneNumber !== profile.phone ||
      account.uid !== profile.uid || account.customClaims?.role !== profile.role ||
      account.customClaims?.posyandu_id !== pos || !liveSite.test(pos) || !site ||
      profile.admin_sms_blocked === true || !["pending_activation","active"].includes(profile.account_status)) {
    return false;
  }
  if (profile.role === "cadre") return profile.account_status === "active" && recipients.has(profile.phone);
  if (!managedRoles.has(profile.role) ||
      (profile.role === "puskesmas" && site.clinic_uid !== account.uid)) return false;
  const activeKader = (person: DocumentData | undefined, uid: string) =>
    !!person && person.uid === uid && person.role === "cadre" && person.posyandu_id === pos &&
    person.account_status === "active" && !!person.consent_accepted_at;
  return activeKader(creator, profile.created_by_uid) && activeKader(owner, site.owner_uid) &&
    recipients.has(owner!.phone);
}

// Only explicitly approved phones may bootstrap a new account. A first
// login by a managed member must resolve to an existing Firebase UID.
export async function allowedAccount(db: Firestore, auth: Auth, phone: string,
  recipients: ReadonlySet<string>): Promise<UserRecord | null> {
  if (/^\+628100000010[1-4]$/.test(phone)) throw denied();
  const account = await auth.getUserByPhoneNumber(phone).catch(error => {
    if (error.code === "auth/user-not-found") return null;
    throw error;
  });
  if (!account || !account.customClaims?.role) {
    if (!recipients.has(phone) || account?.disabled) throw denied();
    if (account && (await db.doc("users/" + account.uid).get()).exists) throw denied();
    return account;
  }
  const profile = (await db.doc("users/" + account.uid).get()).data();
  if (!profile || !liveSite.test(profile.posyandu_id)) throw denied();
  const site = (await db.doc("posyandus/" + profile.posyandu_id).get()).data();
  if (!site?.owner_uid || !profile.created_by_uid) throw denied();
  const creator = (await db.doc("users/" + profile.created_by_uid).get()).data();
  const owner = profile.created_by_uid === site.owner_uid ? creator :
    (await db.doc("users/" + site.owner_uid).get()).data();
  if (!eligibleProfile(profile, account, recipients, site, creator, owner)) throw denied();
  return account;
}

export function managedRole(role: unknown) {
  return typeof role === "string" && managedRoles.has(role);
}
