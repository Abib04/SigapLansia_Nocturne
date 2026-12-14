import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, GeoPoint, Timestamp, getFirestore } from "firebase-admin/firestore";
import { area, demoProject, requireDemo, Role } from "../domain";

import { answers, jakartaDateKey, summary, week } from "../engines/sevenDaySummary";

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
  const day = jakartaDateKey();
  const marker = db.doc("demo_state/fixtures_" + day);
  if (!(await marker.get()).exists) {
    for (const [index] of elders.entries()) {
      const ref = db.doc(`elders/elder_${index + 1}`);
      await db.runTransaction(async tx => {
        const item = await tx.get(ref);
        const uid = item.get("assigned_caregiver_uid") ?? item.get("assigned_volunteer_uid");
        const account = people.find(person => person[0] === uid);
        if (!account || item.get("posyandu_id") !== area || !item.get("active")) return;
        const records = await tx.getAll(...week(day).map(key => db.doc(`daily_checks/${ref.id}_${key}`)));
        const history = [];
        for (const [offset, record] of records.entries()) {
          const date_key = week(day)[offset];
          if (record.exists) {
            history.push({date_key, flag_level: record.get("flag_level")});
            continue;
          }
          if (offset === 0 && [0, 13, 17].includes(index)) continue;
          const fields = answers({medication_taken: (index + offset) % 11 !== 0,
            nutrition_status: (index + offset) % 9 === 0 ? "not_eating" : "ate_well",
            daily_condition: (index + offset) % 13 === 0 ? "has_complaint" : "normal"});
          const time = Math.min(Date.now(), Date.parse(date_key + "T08:00:00+07:00") + index * 60000);
          tx.create(record.ref, {...fields, elder_id: ref.id, posyandu_id: area, date_key,
            submitted_by_uid: uid, submitted_by_name: account[1], submitted_by_role: account[2],
            seeded: true, created_at: Timestamp.fromMillis(time)});
          history.push({date_key, flag_level: fields.flag_level});
        }
        tx.update(ref, {last_check_date_key: history[0].date_key, last_check_flag: history[0].flag_level});
        tx.set(ref.collection("emergency_cards").doc("current"), {
          seven_day_summary: summary(day, history), summary_updated_at: created,
        }, {merge: true});
      });
    }
    await marker.set({created_at: created});
  }
  console.log("Ready: 18 synthetic elders, 8 accounts. Verification codes appear in the Auth emulator.");
}

seed().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
