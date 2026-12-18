import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {currentArea} from "../domain";
import {complaintFields, event, newComplaint, observation, reportId} from "../engines/complaintModel";
import {areaElder, cadreActor, documentId, member, Request} from "./access";
import {queueOutcome} from "../engines/caregiverPush";

export const submitComplaint = onCall(async (request: Request) => {
  const db = getFirestore();
  const input = request.data ?? {};
  return db.runTransaction(async tx => {
    const {uid, data, active} = await member(tx, request);
    const senior = await areaElder(tx, documentId(input.elder_id));
    const linked = data.role === "family" && senior.get("assigned_caregiver_uid") === uid;
    const volunteer = data.role === "neighbor" && data.verification_status === "verified" &&
      senior.get("assigned_volunteer_uid") === uid;
    if (!active || !(linked || volunteer)) throw new HttpsError("permission-denied", "Assignment unavailable.");

    const fields = complaintFields(input, input.symptom_summary);
    const ref = db.collection("complaints").doc(reportId("caregiver", uid, senior.id, documentId(input.submission_id)));
    const existing = (await tx.get(ref)).data();
    if (existing) {
      if (existing.posyandu_id !== currentArea() || existing.reporter_uid !== uid || existing.elder_id !== senior.id ||
          Object.entries(fields).some(([key, value]) => existing[key] !== value)) {
        throw new HttpsError("already-exists", "This report was already sent. Refresh your reports.");
      }
    } else {
      tx.create(ref, newComplaint(ref.id, senior.data()!, {uid, name: data.name, role: data.role}, fields, null));
    }
    return {complaint_id: ref.id};
  });
});

function updateComplaint(target: "follow_up" | "resolved") {
  return onCall(async (request: Request) => {
    const db = getFirestore();
    const input = request.data ?? {};
    return db.runTransaction(async tx => {
      const actor = await cadreActor(tx, request);
      const ref = db.collection("complaints").doc(documentId(input.complaint_id));
      const report = (await tx.get(ref)).data();
      if (!report || report.posyandu_id !== currentArea()) throw new HttpsError("permission-denied", "Report unavailable.");
      const elder = await areaElder(tx, report.elder_id);
      const note = observation(input.notes);
      const follow = target === "follow_up";
      if (follow && typeof input.home_visit !== "boolean") {
        throw new HttpsError("invalid-argument", "Specify whether a home visit was made.");
      }
      const last = report.timeline.at(-1);
      if (report.status === target && last.actor_uid === actor.uid && last.note === note &&
          (!follow || report.home_visit_logged === input.home_visit)) return {status: target};
      const allowed = follow ? report.status === "pending_review" :
        ["follow_up", "puskesmas_reply"].includes(report.status);
      if (!allowed) throw new HttpsError("failed-precondition", "Report status changed. Refresh and check the timeline.");
      queueOutcome(db, tx, follow ? "report" : "closed", ref.id, elder.id, elder.data()!);
      tx.update(ref, {
        status: target, updated_at: FieldValue.serverTimestamp(), cadre_uid: actor.uid,
        ...(follow ? {cadre_notes: note, home_visit_logged: input.home_visit} :
          {resolution_notes: note, resolved_at: FieldValue.serverTimestamp()}),
        timeline: [...report.timeline, event(actor, target, note)],
      });
      return {status: target};
    });
  });
}

export const followUpComplaint = updateComplaint("follow_up");
export const resolveComplaint = updateComplaint("resolved");
