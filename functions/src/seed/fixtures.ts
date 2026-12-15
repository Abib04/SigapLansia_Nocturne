import {
  DocumentData,
  FieldValue,
  Firestore,
  GeoPoint,
  Timestamp,
  Transaction,
} from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { area, requireDemo, Role } from "../domain";
import { answers, jakartaDateKey, summary, week } from "../engines/sevenDaySummary";
import { event, newComplaint } from "../engines/complaintModel";
import { referralSnapshot } from "../engines/cards";

export const people: [string, string, Role][] = [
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
  "Siti Aminah",
  "Hendra",
  "Sri Lestari",
  "Hadi Wijaya",
  "Wati Rahma",
  "Agus Pranoto",
  "Ratih Utami",
  "Joko Purnomo",
  "Nina Safitri",
  "Darto Saputra",
  "Ika Kartini",
  "Slamet Riyadi",
  "Narti Wulandari",
  "Hasan Basri",
  "Tini Hartati",
  "Yuni Astuti",
  "Rukmini",
  "Lastri",
];

export function demoSenior(index: number) {
  const family = index === 1 ? "family1" : index < 13 ? "family" + (1 + (index % 3)) : null;
  return {
    elder_id: "elder_" + (index + 1),
    full_name: elders[index],
    age: index === 0 ? 74 : index === 1 ? 79 : 65 + index,
    gender: [1, 3, 5, 7, 9, 11, 13].includes(index) ? "male" : "female",
    address: `Gedongkiwo, RT ${index + 1}, Mantrijeron, Yogyakarta`,
    lat_lng: new GeoPoint(-7.8172 + index * 0.0001, 110.3568),
    active: true,
    posyandu_id: area,
    lives_alone: index >= 13,
    assigned_caregiver_uid: family,
    family_relationship: family ? "Child" : null,
    assigned_volunteer_uid: index < 13 || index === 17 ? null : index < 15 ? "neighbor1" : "neighbor2",
    assigned_cadre_uid: index < 9 ? "cadre1" : "cadre2",
    updated_at: FieldValue.serverTimestamp(),
  };
}

const signs = [
  ["Facial drooping or slurred speech", "Wajah merot atau bicara pelo"],
  ["Severe shortness of breath", "Sesak napas berat"],
  ["Chest pain or pressure", "Nyeri atau rasa tertekan di dada"],
  ["Unconsciousness or fainting", "Penurunan kesadaran atau pingsan"],
  ["Fall or head injury", "Jatuh atau cedera kepala"],
  ["Sudden seizure", "Kejang mendadak"],
];

export async function writeFixtures(db: Firestore, tx: Transaction, extended: boolean, reset = false) {
  requireDemo();
  const day = jakartaDateKey();
  const marker = db.doc("demo_state/fixtures_" + day);
  if (!reset && (await tx.get(marker)).exists) return;
  // Scope reset to the isolated pilot. All fixture writes and removals commit together.
  const next = new Map<string, DocumentData>();
  const stale = new Set<string>();
  const dates = week(day);
  const before = await tx.get(db.collection("elders").where("posyandu_id", "==", area));
  if (!reset && !before.empty) return;
  if (reset) {
    for (const row of before.docs) {
      stale.add(row.ref.path);
      stale.add(row.ref.path + "/emergency_cards/current");
    }
    for (const name of ["daily_checks", "alerts", "volunteer_invitations", "complaints"]) {
      const rows = await tx.get(db.collection(name).where("posyandu_id", "==", area));
      for (const r of rows.docs) stale.add(r.ref.path);
    }
    // Local notifications are keyed by the alert or reminder, not the area.
    // Restrict cleanup to simulated deliveries for this pilot's recipients.
    const members = await tx.get(db.collection("users").where("posyandu_id", "==", area));
    const recipients = members.docs.map((r) => r.id);
    for (let start = 0; start < recipients.length; start += 30) {
      const deliveries = await tx.get(
        db.collection("demo_notifications").where("recipient", "in", recipients.slice(start, start + 30)),
      );
      for (const delivery of deliveries.docs) {
        if (delivery.get("simulated") === true) stale.add(delivery.ref.path);
      }
    }
    for (const r of members.docs) {
      tx.set(db.doc("sync_hints/" + r.id), { changed_at: FieldValue.serverTimestamp() });
      if (r.get("role") !== "neighbor") continue;
      const fixture = ["neighbor1", "neighbor2"].includes(r.id);
      tx.update(r.ref, {
        assigned_elder_count: fixture ? 2 : 0,
        ...(fixture ? { verification_status: "verified" } : {}),
      });
    }
  }
  for (const [i] of elders.entries()) {
    const elder = demoSenior(i);
    const id = elder.elder_id;
    const uid = elder.assigned_caregiver_uid ?? elder.assigned_volunteer_uid;
    const account = people.find((p) => p[0] === uid);
    const history: DocumentData[] = [];
    for (const [offset, date_key] of dates.entries()) {
      if (!account || (offset === 0 && [0, 13, 17].includes(i))) continue;
      const fields = answers({
        medication_taken: (i + offset) % 11 !== 0,
        nutrition_status: (i + offset) % 9 === 0 ? "not_eating" : "ate_well",
        daily_condition: (i + offset) % 13 === 0 ? "has_complaint" : "normal",
      });
      const time = Math.min(Date.now(), Date.parse(date_key + "T08:00:00+07:00") + i * 60000);
      const record = {
        ...fields,
        elder_id: id,
        posyandu_id: area,
        date_key,
        submitted_by_uid: uid,
        submitted_by_name: account[1],
        submitted_by_role: account[2],
        seeded: true,
        created_at: Timestamp.fromMillis(time),
      };
      next.set("daily_checks/" + id + "_" + date_key, record);
      history.push(record);
    }
    const card = {
      blood_type: i < 2 ? "A" : "Unknown",
      verification_status: i < 2 ? "caregiver_reported" : "unknown",
      allergies: i < 2 ? ["Sample allergy " + (i + 1)] : [],
      conditions: i < 2 ? ["Demo condition"] : [],
      medications: i < 2 ? [{ name: "Demo medication " + (i + 1) }] : [],
      seven_day_summary: summary(
        day,
        history.map((r) => ({ date_key: r.date_key, flag_level: r.flag_level })),
      ),
      summary_updated_at: FieldValue.serverTimestamp(),
    };
    next.set("elders/" + id, {
      ...elder,
      last_check_date_key: history[0]?.date_key ?? null,
      last_check_flag: history[0]?.flag_level ?? null,
    });
    next.set("elders/" + id + "/emergency_cards/current", card);
    if (extended && i < 2) {
      const reportId = "demo_" + id;
      const report = newComplaint(
        reportId,
        elder,
        { uid: "family1", name: people[0][1], role: "family" },
        {
          category: i === 0 ? "not_eating" : "dizziness",
          onset_label: "This morning",
          symptom_summary: i === 0 ? "Loss of appetite." : "Dizziness and fatigue.",
        },
        null,
      );
      if (i === 1) {
        const actor = { uid: "cadre1", name: people[2][1], role: "cadre" };
        const reason = "Coordinate a visit with the family.";
        const notes = "Family requested a visit.";
        report.timeline.push(event(actor, "follow_up", notes), event(actor, "referred_to_nurse", reason));
        Object.assign(report, {
          status: "referred_to_nurse",
          cadre_notes: notes,
          nurse_uid: "nurse1",
          referral_context: referralSnapshot(
            elder,
            { ...report, cadre_notes: notes },
            card,
            history,
            reason,
            day,
          ),
        });
      }
      next.set("complaints/" + reportId, report);
    }
  }
  if (extended)
    next.set("volunteer_invitations/demo_neighbor", {
      elder_id: "elder_18",
      elder_name: elders[17],
      cadre_uid: "cadre2",
      distance_meters: 120,
      inviter: people[4][1],
      posyandu_id: area,
      volunteer_uid: "neighbor1",
      status: "pending",
      duties: "Complete daily checks and report concerns to the Kader.",
      created_at: FieldValue.serverTimestamp(),
    });
  signs.forEach(([label_en, label_id], index) => {
    const sign_code = "DS0" + (index + 1);
    next.set("danger_signs_ref/" + sign_code, {
      sign_code,
      label_en,
      label_id,
      kemenkes_ref: "Pending Stage 2 Official Kemenkes Source Review",
      requires_immediate_119: true,
      display_order: index + 1,
    });
  });
  const remove = Array.from(stale).filter((path) => !next.has(path));
  if (next.size + remove.length > 450)
    throw new HttpsError("failed-precondition", "Too many demo records. Start fresh emulators.");
  for (const path of remove) tx.delete(db.doc(path));
  for (const [path, value] of next) tx.set(db.doc(path), value);
  tx.set(marker, { extended, created_at: FieldValue.serverTimestamp() });
}
