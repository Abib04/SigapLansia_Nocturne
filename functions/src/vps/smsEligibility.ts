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
  const pos = account.customClaims.posyandu_id;
  if (account.disabled || typeof pos !== "string" || !liveSite.test(pos)) throw denied();
  // Read both documents together, then cross-check the claim against the profile.
  const [member, centre] = await db.getAll(db.doc("users/" + account.uid), db.doc("posyandus/" + pos));
  const profile = member.data(), site = centre.data();
  if (!profile || profile.posyandu_id !== pos || !site?.owner_uid || !profile.created_by_uid) throw denied();
  // Only managed accounts need a creator/owner check. Never cache access across requests.
  const ids = profile.role === "cadre" ? [] : [...new Set<string>([profile.created_by_uid, site.owner_uid])];
  const staff = ids.length ? await db.getAll(...ids.map(id => db.doc("users/" + id))) : [];
  const creator = staff[0]?.data();
  const owner = profile.created_by_uid === site.owner_uid ? creator : staff[1]?.data();
  if (!eligibleProfile(profile, account, recipients, site, creator, owner)) throw denied();
  return account;
}

export function managedRole(role: unknown) {
  return typeof role === "string" && managedRoles.has(role);
}
