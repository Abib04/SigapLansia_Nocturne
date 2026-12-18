import { HttpsError } from "firebase-functions/v2/https";
import type { DocumentData, Firestore, Transaction } from "firebase-admin/firestore";
import { currentArea } from "../domain";

export function jakartaDateKey(now = new Date()) {
  return new Date(now.getTime() + 7 * 3600000).toISOString().slice(0, 10);
}

export function week(day: string) {
  const start = Date.parse(day + "T00:00:00Z");
  return Array.from({length: 7}, (_, offset) => new Date(start - offset * 86400000).toISOString().slice(0, 10));
}

export function answers(input: Record<string, unknown>) {
  const medication = input.medication_taken;
  const nutrition = input.nutrition_status;
  const condition = input.daily_condition;
  if (typeof medication !== "boolean" || (nutrition !== "ate_well" && nutrition !== "not_eating") ||
      (condition !== "normal" && condition !== "has_complaint")) {
    throw new HttpsError("invalid-argument", "Choose one answer for each question.");
  }
  return {
    medication_taken: medication, nutrition_status: nutrition, daily_condition: condition,
    flag_level: medication && nutrition === "ate_well" && condition === "normal" ? "normal" : "attention",
  };
}

export function projectCheck(data: DocumentData) {
  const {date_key, medication_taken, nutrition_status, daily_condition, flag_level, submitted_by_name} = data;
  return {date_key, medication_taken, nutrition_status, daily_condition, flag_level, submitted_by_name,
    created_ms: data.created_at.toMillis()};
}

export async function readHistories(db: Firestore, tx: Transaction, ids: string[], day: string) {
  const histories = new Map<string, ReturnType<typeof projectCheck>[]>();
  const keys = week(day);
  const refs = ids.flatMap(id => keys.map(date => db.doc(`daily_checks/${id}_${date}`)));
  if (!refs.length) return histories;
  const checks = await tx.getAll(...refs);
  for (const doc of checks) {
    const item = doc.data();
    if (!item || item.posyandu_id !== currentArea() || doc.id !== `${item.elder_id}_${item.date_key}`) continue;
    const history = histories.get(item.elder_id) ?? [];
    history.push(projectCheck(item));
    histories.set(item.elder_id, history);
  }
  return histories;
}

export function summary(day: string, history: {date_key: string; flag_level: string}[]) {
  return week(day).map(date_key => ({
    date_key,
    day_label: new Date(date_key + "T00:00:00Z").toLocaleDateString("en-GB", {weekday: "short", timeZone: "UTC"}),
    status: history.find(item => item.date_key === date_key)?.flag_level ?? "missed",
  }));
}
