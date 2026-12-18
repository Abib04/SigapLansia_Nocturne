import { DocumentData, Firestore, Transaction } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { ageOn, currentArea, isPilotArea, clinicRole, field } from "../domain";
import { isVps } from "../vps/runtime";
import { jakartaDateKey, readHistories, summary, week } from "./sevenDaySummary";

export const nurseId = "nurse1";
export async function referralRecipient(db: Firestore, tx: Transaction): Promise<string | null> {
  if (!isVps()) return nurseId;
  if (!isPilotArea()) return (await tx.get(db.doc("posyandus/" + currentArea()))).get("clinic_uid") ?? null;
  const recipient = await tx.get(db.doc("pilot_accounts/nurse_simulated"));
  return recipient.get("uid") ?? null;
}
export function reportedFields(input: Record<string, unknown>) {
  const allowed = ["blood_type", "conditions", "allergies", "medications"];
  if (Object.keys(input).some((key) => !allowed.includes(key))) {
    throw new HttpsError("invalid-argument", "Only family-reported fields can be edited.");
  }
  const blood = field(input.blood_type, "blood type", 8);
  if (!["Unknown", "A", "B", "AB", "O", "A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"].includes(blood)) {
    throw new HttpsError("invalid-argument", "Choose a listed blood type.");
  }
  function lines(key: string) {
    const values = input[key];
    if (!Array.isArray(values) || values.length > 10)
      throw new HttpsError("invalid-argument", "Use up to ten entries per field.");
    return values.map((value) => field(value, key, 120));
  }
  return {
    blood_type: blood,
    verification_status: blood === "Unknown" ? "unknown" : "caregiver_reported",
    conditions: lines("conditions"),
    allergies: lines("allergies"),
    medications: lines("medications").map((name) => ({ name })),
  };
}

export function cardFacts(data: DocumentData = {}) {
  const list = (x: unknown) => (Array.isArray(x) ? x.filter((v) => typeof v === "string") : []);
  const meds = Array.isArray(data.medications) ? data.medications : [];
  return {
    allergies: list(data.allergies),
    medications: meds.map((m) =>
      typeof m === "string" ? m : [m.name, m.dosage, m.schedule].filter(Boolean).join(" · "),
    ),
  };
}

export function referralSnapshot(
  senior: DocumentData,
  report: DocumentData,
  card: DocumentData,
  history: DocumentData[],
  reason: string,
  today: string,
) {
  return {
    reason,
    elder_name: senior.full_name,
    age: senior.age,
    category: report.category,
    onset_label: report.onset_label,
    observation: report.symptom_summary || "",
    follow_up: report.cadre_notes || "",
    ...cardFacts(card),
    history: week(today).map((date_key) => {
      const row = history.find((r) => r.date_key === date_key);
      if (!row) return { date_key, status: "missed" };
      const { medication_taken, nutrition_status, daily_condition, flag_level } = row;
      return { date_key, status: flag_level, medication_taken, nutrition_status, daily_condition };
    }),
  };
}

export async function referralContext(
  db: Firestore,
  tx: Transaction,
  senior: DocumentData,
  report: DocumentData,
  reason: string,
) {
  const day = jakartaDateKey();
  const id = senior.elder_id;
  const card = (await tx.get(db.doc("elders/" + id + "/emergency_cards/current"))).data() ?? {};
  const history = (await readHistories(db, tx, [id], day)).get(id) ?? [];
  if (senior.has_birth_date) {
    const birth = (await tx.get(db.doc("elders/" + id + "/registration/private"))).get("birth_date");
    senior = {...senior, age: ageOn(birth, day)};
  }
  return referralSnapshot(senior, report, card, history, reason, day);
}

export async function readCards(
  db: Firestore,
  tx: Transaction,
  seniors: DocumentData[],
  today: string,
  histories: Awaited<ReturnType<typeof readHistories>>,
) {
  const result = new Map<string, DocumentData>();
  if (!seniors.length) return result;
  const nurseId = await referralRecipient(db, tx);
  const contacts = new Set<string>(nurseId ? [nurseId] : []);
  for (const s of seniors) {
    if (s.assigned_cadre_uid) contacts.add(s.assigned_cadre_uid);
    if (s.assigned_caregiver_uid) contacts.add(s.assigned_caregiver_uid);
  }
  const people = new Map<string, DocumentData>();
  for (const doc of await tx.getAll(...Array.from(contacts, (id) => db.doc("users/" + id)))) {
    const user = doc.data();
    if (
      user &&
      user.uid === doc.id &&
      user.posyandu_id === currentArea() &&
      user.verification_status === "verified" &&
      user.account_status === "active" &&
      user.consent_accepted_at
    )
      people.set(doc.id, user);
  }
  const cards = await tx.getAll(
    ...seniors.map((s) => db.doc("elders/" + s.elder_id + "/emergency_cards/current")),
  );
  for (const [i, s] of seniors.entries()) {
    const c = cards[i].data() ?? {};
    const care_contacts = [];
    for (const [id, role] of [
      [s.assigned_caregiver_uid, "family"],
      [s.assigned_cadre_uid, "cadre"],
      [nurseId, clinicRole()],
    ]) {
      const user = id ? people.get(id) : undefined;
      if (user?.role === role) care_contacts.push({ role, name: user!.name, phone: user!.phone });
    }
    result.set(s.elder_id, {
      blood_type: c.blood_type ?? "Unknown",
      verification_status: c.verification_status ?? "unknown",
      conditions: c.conditions ?? [],
      ...cardFacts(c),
      care_contacts,
      seven_day_summary: summary(today, histories.get(s.elder_id) ?? []),
      updated_ms: Math.max(c.reported_at?.toMillis() ?? 0, c.summary_updated_at?.toMillis() ?? 0) || null,
    });
  }
  return result;
}
