import {FieldValue, getFirestore, Timestamp, Transaction} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {currentArea, field} from "../domain";
import {complaintFields, newComplaint, observation, reportId} from "../engines/complaintModel";
import {areaElder, cadreActor, documentId, Request} from "./access";
import {queueOutcome} from "../engines/caregiverPush";

async function scopedAlert(tx: Transaction, request: Request) {
  const actor = await cadreActor(tx, request);
  const ref = getFirestore().collection("alerts").doc(documentId(request.data?.alert_id));
  const alert = (await tx.get(ref)).data();
  if (!alert || alert.posyandu_id !== currentArea() || alert.alert_type !== "missed") {
    throw new HttpsError("permission-denied", "Alert unavailable.");
  }
  const elder = await areaElder(tx, alert.elder_id);
  return {actor, ref, alert, elder};
}

export const acknowledgeMissedAlert = onCall((request: Request) =>
  getFirestore().runTransaction(async tx => {
    const {actor, ref, alert} = await scopedAlert(tx, request);
    if (alert.status !== "open" || alert.resolved || alert.acknowledged_by_uid) {
      if (alert.status === "acknowledged" && alert.acknowledged_by_uid === actor.uid) {
        return {status: "acknowledged"};
      }
      throw new HttpsError("already-exists", alert.resolved ? "Alert already closed." :
        "Already claimed by Cadre " + alert.acknowledged_by_name);
    }
    tx.update(ref, {status: "acknowledged", acknowledged_by_uid: actor.uid,
      acknowledged_by_name: actor.name, acknowledged_at: FieldValue.serverTimestamp()});
    return {status: "acknowledged"};
  }));

export const resolveMissedAlert = onCall((request: Request) =>
  getFirestore().runTransaction(async tx => {
    const {actor, ref, alert, elder} = await scopedAlert(tx, request);
    if (alert.acknowledged_by_uid !== actor.uid) {
      throw new HttpsError("failed-precondition", "Only the Kader who claimed this alert can follow up.");
    }
    const input = request.data;
    const method = field(input.follow_up_method, "follow-up method", 32);
    const notes = observation(input.follow_up_notes);
    const outcome = field(input.outcome, "outcome", 40);
    const id = documentId(input.submission_id);
    if (!["phone_call", "home_visit", "neighbor_check"].includes(method) ||
        !["unreachable", "resolved_safe", "escalated_to_complaint", "emergency_triggered"].includes(outcome)) {
      throw new HttpsError("invalid-argument", "Choose a method and an outcome.");
    }
    const fields = outcome === "escalated_to_complaint" ? complaintFields(input, notes) : null;
    const attempts = alert.attempts ?? [];
    const prior = attempts.find((entry: {submission_id: string}) => entry.submission_id === id);
    if (prior) {
      if (prior.outcome !== outcome || prior.method !== method || prior.note !== notes ||
          prior.category !== fields?.category || prior.onset_label !== fields?.onset_label) {
        throw new HttpsError("already-exists", "This action was already recorded. Refresh the alert.");
      }
      return {status: alert.status, complaint_id: alert.escalated_complaint_id ?? null};
    }
    if (alert.status !== "acknowledged" || alert.resolved) {
      throw new HttpsError("failed-precondition", "Alert already closed. Refresh the queue.");
    }
    const complaintId = fields ? reportId("alert", ref.id) : null;
    if (fields && complaintId) {
      const complaint = getFirestore().collection("complaints").doc(complaintId);
      if ((await tx.get(complaint)).exists) {
        throw new HttpsError("already-exists", "A report already exists for this alert. Refresh the queue.");
      }
      tx.create(complaint, newComplaint(complaintId, elder.data()!, actor, fields, ref.id));
    }
    const terminal = outcome !== "unreachable";
    if (terminal) {
      const kind = complaintId ? "escalated" : outcome === "emergency_triggered" ? "contact" : "completed";
      queueOutcome(getFirestore(), tx, kind, ref.id, elder.id, elder.data()!);
    }
    const status = terminal ? outcome : "acknowledged";
    const at = FieldValue.serverTimestamp();
    tx.update(ref, {
      status, follow_up_method: method, follow_up_notes: notes,
      attempts: [...attempts, {submission_id: id, actor_uid: actor.uid, actor_name: actor.name, method,
        note: notes, outcome, at: Timestamp.now(), ...(fields ? {category: fields.category, onset_label: fields.onset_label} : {})}],
      ...(terminal ? {resolved: true, resolved_at: at, resolution_outcome: outcome,
        escalated_complaint_id: complaintId} : {}),
      ...(outcome === "emergency_triggered" ? {emergency_triggered_at: at} : {}),
    });
    return {status, complaint_id: complaintId};
  }));
