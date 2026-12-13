import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, GeoPoint, getFirestore } from "firebase-admin/firestore";
import { area, demoProject, requireDemo, Role } from "../domain";

const people: [string, string, Role][] = [
  ["family1", "Ratna Sari", "family"],
  ["neighbor1", "Bima Pratama", "neighbor"],
  ["cadre1", "Dewi Kartika", "cadre"],
  ["nurse1", "Budi Santoso", "nurse_simulated"],
  ["cadre2", "Rina Lestari", "cadre"],
  ["family2", "Ayu Lestari", "family"],
  ["family3", "Danu Wibowo", "family"],
  ["neighbor2", "Sri Wahyuni", "neighbor"],
];

const elders = [
  "Siti Aminah", "Hendra", "Sri Lestari", "Hadi Wijaya", "Wati Rahma",
  "Agus Pranoto", "Ratih Utami", "Joko Purnomo", "Nina Safitri", "Darto Saputra",
  "Ika Kartini", "Slamet Riyadi", "Narti Wulandari", "Hasan Basri", "Tini Hartati",
  "Yuni Astuti", "Rukmini", "Lastri",
];

async function seed() {
  requireDemo();
  initializeApp({projectId: demoProject});
  const auth = getAuth();
  const db = getFirestore();
  const created = FieldValue.serverTimestamp();
  for (const [index, [uid, name, role]] of people.entries()) {
    const phone = `+62811100000${index + 1}`;
    const user = await auth.getUser(uid).catch(async error => {
      if (error.code !== "auth/user-not-found") throw error;
      return auth.createUser({uid, displayName: name, phoneNumber: phone});
    });
    if (user.phoneNumber !== phone) throw new Error("Unexpected demo identity");
    await auth.setCustomUserClaims(uid, {role});
    const profile = db.collection("users").doc(uid);
    if (!(await profile.get()).exists) {
      await profile.create({
        uid, name, role, phone, posyandu_id: area, verification_status: "verified",
        account_status: "pending_activation", consent_accepted_at: null,
        assigned_elder_count: role === "neighbor" ? 2 : 0,
        created_by_uid: "demo-seed", created_at: created,
      });
    }
  }
  for (const [index, name] of elders.entries()) {
    const elder = db.collection("elders").doc(`elder_${index + 1}`);
    if ((await elder.get()).exists) continue;
    const family = index < 13 ? `family${1 + index % 3}` : null;
    await elder.create({
      elder_id: elder.id, full_name: name, age: index === 0 ? 74 : index === 1 ? 79 : 65 + index,
      gender: [1, 3, 5, 7, 9, 11, 13].includes(index) ? "male" : "female",
      address: `Gedongkiwo, RT ${index + 1}, Mantrijeron, Yogyakarta`,
      lat_lng: new GeoPoint(-7.8172 + index * 0.0001, 110.3568),
      active: true, posyandu_id: area, lives_alone: index >= 13,
      assigned_caregiver_uid: index === 1 ? "family1" : family,
      family_relationship: family ? "Child" : null,
      assigned_volunteer_uid: index < 13 || index === 17 ? null : index < 15 ? "neighbor1" : "neighbor2",
      assigned_cadre_uid: index < 9 ? "cadre1" : "cadre2", updated_at: created,
    });
  }
  console.log("Ready: 18 synthetic elders, 8 accounts. Verification codes appear in the Auth emulator.");
}

seed().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
