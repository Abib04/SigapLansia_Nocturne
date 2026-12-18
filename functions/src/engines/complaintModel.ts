import {createHash} from "node:crypto";
import {DocumentData, FieldValue, Firestore, Timestamp, Transaction} from "firebase-admin/firestore";
import {HttpsError} from "firebase-functions/v2/https";
import {currentArea, isPilotArea, field} from "../domain";

export type Actor = {uid: string; name: string; role: string};
export type Payload = Record<string, unknown>;
const categories = ["not_eating", "cough_cold", "dizziness", "insomnia", "fever", "other"];

export function complaintFields(input: Payload, notes: unknown) {
  const category = field(input.category, "category", 32);
  if (!categories.includes(category)) throw new HttpsError("invalid-argument", "Choose a complaint category.");
  const onset_label = field(input.onset_label, "onset", 80);
  const symptom_summary = notes == null || notes === "" ? "" : field(notes, "observation", 400);
  return {category, onset_label, symptom_summary};
}

export function observation(value: unknown) {
  const note = field(value, "observation", 400);
  if (Array.from(note).length < 10) throw new HttpsError("invalid-argument", "Enter at least 10 characters.");
  return note;
}

export function reportId(source: "alert" | "caregiver", ...keys: string[]) {
  return source + "_" + createHash("sha256").update(JSON.stringify(keys)).digest("hex");
}

export function event(actor: Actor, status: string, note: string) {
  // Firestore cannot put serverTimestamp transforms inside an array.
  return {status, actor_uid: actor.uid, actor_name: actor.name, actor_role: actor.role, note, at: Timestamp.now()};
}

export function newComplaint(id: string, elder: DocumentData, actor: Actor,
  fields: ReturnType<typeof complaintFields>, alertId: string | null) {
  const now = FieldValue.serverTimestamp();
  return {
    complaint_id: id, elder_id: elder.elder_id, elder_name: elder.full_name, posyandu_id: currentArea(),
    reporter_uid: actor.uid, reporter_name: actor.name, source_alert_id: alertId,
    cadre_uid: alertId ? actor.uid : elder.assigned_cadre_uid, nurse_uid: null,
    ...fields, status: "pending_review", cadre_notes: null, home_visit_logged: false,
    resolution_notes: null, referral_context: null, nurse_notes: null, is_simulated_referral: isPilotArea(),
    timeline: [
      event(actor, "submitted", fields.symptom_summary),
      event({uid: "system", name: "SigapLansia", role: "system"}, "pending_review", "Added to the Kader inbox."),
    ],
    created_at: now, updated_at: now,
  };
}

export async function readComplaints(db: Firestore, tx: Transaction, ids: string[]) {
  const reports = [];
  for (let i = 0; i < ids.length; i += 30) {
    const rows = await tx.get(db.collection("complaints").where("posyandu_id", "==", currentArea())
      .where("elder_id", "in", ids.slice(i, i + 30)));
    for (const row of rows.docs) {
      const data = row.data();
      reports.push({
        id: row.id, elder_id: data.elder_id, status: data.status, category: data.category,
        onset_label: data.onset_label, symptom_summary: data.symptom_summary,
        reporter_name: data.reporter_name, source_alert_id: data.source_alert_id ?? null,
        home_visit_logged: data.home_visit_logged, updated_ms: data.updated_at.toMillis(),
        timeline: data.timeline.map((item: DocumentData) => ({
          status: item.status, actor_name: item.actor_name, actor_role: item.actor_role,
          at_ms: item.at.toMillis(), note: item.note,
        })),
      });
    }
  }
  return reports.sort((a, b) => b.updated_ms - a.updated_ms || a.id.localeCompare(b.id));
}
