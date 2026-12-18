import {getAuth} from "firebase-admin/auth";
import {FieldValue, GeoPoint, getFirestore} from "firebase-admin/firestore";
import {area, Role} from "../domain";
import {isVps, startVps} from "./runtime";

const slots: [Role, string, string, string][] = [
  ["family", "SIGAP_FAMILY_PHONE", "Ratna Sari", "+6281000000101"],
  ["neighbor", "SIGAP_NEIGHBOR_PHONE", "Bima Pratama", "+6281000000102"],
  ["cadre", "SIGAP_KADER_PHONE", "Dewi Kartika", "+6281000000103"],
  ["nurse_simulated", "SIGAP_PUSKESMAS_PHONE", "Budi Santoso", "+6281000000104"],
];

// Operator-only, additive bootstrap. Never take a role, UID or code from a client.
export async function provision(env: NodeJS.ProcessEnv) {
  if (!isVps()) throw new Error("A configured VPS runtime is required.");
  const requested = slots.filter(([, key]) => !!env[key]);
  // The same four Firebase test identities are shown in the Android pilot.
  // A changed environment file must not silently swap their roles.
  if (!requested.length || requested.some(([, key, , phone]) => env[key] !== phone)) {
    throw new Error("Use the configured Indonesian test number for each role.");
  }
  const db = getFirestore();
  const auth = getAuth();
  for (const [role, , name, phone] of requested) {
    const slot = db.doc("pilot_accounts/" + role);
    const existing = await slot.get();
    if (existing.exists && existing.get("phone") !== phone) throw new Error("Pilot slot already assigned.");
    const account = await auth.getUserByPhoneNumber(phone).catch(err => {
      if (err.code !== "auth/user-not-found" || existing.exists) throw err;
      return auth.createUser({phoneNumber: phone, displayName: name});
    });
    const {uid, customClaims} = account;
    if (account.disabled || (customClaims?.role && customClaims.role !== role)) {
      throw new Error("Account unavailable.");
    }
    const ref = db.doc("users/" + uid);
    await db.runTransaction(async tx => {
      const [link, profile] = await tx.getAll(slot, ref);
      if (link.exists || profile.exists) {
        if (link.get("uid") !== uid || link.get("phone") !== phone ||
            profile.get("uid") !== uid || profile.get("role") !== role || profile.get("phone") !== phone ||
            profile.get("posyandu_id") !== area || profile.get("created_by_uid") !== "vps-pilot") {
          throw new Error("Conflicting pilot profile.");
        }
        return;
      }
      if (customClaims?.role) throw new Error("Existing role cannot be reassigned.");
      tx.create(slot, {uid, phone});
      tx.create(ref, {uid, name, role, phone, posyandu_id: area, account_status: "pending_activation",
        verification_status: role === "neighbor" ? "pending" : "verified", consent_accepted_at: null,
        assigned_elder_count: 0, created_by_uid: "vps-pilot", created_at: FieldValue.serverTimestamp()});
    });
    if (!customClaims?.role) await auth.setCustomUserClaims(uid, {...customClaims, role});
  }
  await db.runTransaction(async tx => {
    const [family, kader] = await tx.getAll(db.doc("pilot_accounts/family"), db.doc("pilot_accounts/cadre"));
    const ids = ["pilot_family", "pilot_alone"];
    const seniors = await tx.getAll(...ids.map(id => db.doc("elders/" + id)));
    for (const [i, senior] of seniors.entries()) {
      const familyUid = i === 0 ? family.get("uid") ?? null : null;
      const cadreUid = kader.get("uid") ?? null;
      if (!senior.exists) {
        tx.create(senior.ref, {elder_id: senior.id, vps_pilot: true, active: true, posyandu_id: area,
          full_name: i ? "Lastri" : "Siti Aminah", age: i ? 82 : 74, gender: "female", lives_alone: i === 1,
          address: "Gedongkiwo, Mantrijeron (synthetic)", lat_lng: new GeoPoint(-7.8172 + i * 0.0001, 110.3568),
          updated_at: FieldValue.serverTimestamp(),
          assigned_caregiver_uid: familyUid, family_relationship: familyUid ? "Child" : null,
          assigned_cadre_uid: cadreUid, assigned_volunteer_uid: null});
      } else {
        if (!senior.get("vps_pilot") || senior.get("posyandu_id") !== area) throw new Error("Conflicting senior.");
        if (cadreUid && !senior.get("assigned_cadre_uid")) tx.update(senior.ref, {assigned_cadre_uid: cadreUid});
        if (familyUid && !senior.get("assigned_caregiver_uid")) {
          tx.update(senior.ref, {assigned_caregiver_uid: familyUid, family_relationship: "Child"});
        }
      }
    }
  });
}

if (require.main === module) {
  startVps();
  provision(process.env).then(() => console.log("Synthetic pilot accounts ready."), () => {
    console.error("Pilot setup failed. Check test numbers, existing roles and permissions.");
    process.exitCode = 1;
  }).finally(() => getFirestore().terminate());
}
