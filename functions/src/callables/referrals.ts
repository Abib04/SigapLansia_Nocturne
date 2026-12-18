import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { currentArea, clinicRole, isPilotArea } from "../domain";
import { referralRecipient, referralContext, reportedFields } from "../engines/cards";
import { event, observation } from "../engines/complaintModel";
import { areaElder, cadreActor, documentId, member, Request } from "./access";

const db = getFirestore();
const denied = () => new HttpsError("permission-denied", "This referral is unavailable.");

export const referComplaint = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const actor = await cadreActor(tx, request);
    const ref = db.doc("complaints/" + documentId(request.data?.complaint_id));
    const report = (await tx.get(ref)).data();
    if (!report || report.posyandu_id !== currentArea()) throw denied();
    const senior = await areaElder(tx, report.elder_id);
    const reason = observation(request.data.reason);
    const nurseId = await referralRecipient(db, tx);
    if (!nurseId) throw new HttpsError("failed-precondition", "Register a Puskesmas contact before referring a report.");
    if (
      report.nurse_uid === nurseId &&
      report.cadre_uid === actor.uid &&
      report.referral_context?.reason === reason
    ) {
      return { status: report.status };
    }
    if (report.status !== "follow_up" || report.nurse_uid) {
      throw new HttpsError("failed-precondition", "A recorded follow-up is required before referral.");
    }
    const recipient = (await tx.get(db.doc("users/" + nurseId))).data();
    if (
      recipient?.uid !== nurseId ||
      recipient.role !== clinicRole() ||
      recipient.posyandu_id !== currentArea() ||
      !["pending_activation", "active"].includes(recipient.account_status)
    )
      throw denied();
    if (!isPilotArea() && (recipient.account_status !== "active" || !recipient.consent_accepted_at)) {
      throw new HttpsError("failed-precondition", "The Puskesmas contact must confirm their profile before receiving referrals.");
    }
    const snapshot = await referralContext(db, tx, senior.data()!, report, reason);
    const status = "referred_to_nurse";
    tx.update(ref, {
      status,
      nurse_uid: nurseId,
      cadre_uid: actor.uid,
      referral_context: snapshot,
      is_simulated_referral: isPilotArea(),
      updated_at: FieldValue.serverTimestamp(),
      timeline: [...report.timeline, event(actor, status, reason)],
    });
    return { status };
  }),
);

// Only server-defined coordination messages can be attributed to the designated Puskesmas contact.
const replies = {
  contact: "The Kader will contact the family to coordinate a visit.",
  schedule: "Please confirm an available visit time with the family.",
  update: "Please share a follow-up update with the Kader after the visit.",
};

export const replyToReferral = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const { uid, active, data } = await member(tx, request);
    if (!active || data.role !== clinicRole()) throw denied();
    const ref = db.doc("complaints/" + documentId(request.data?.complaint_id));
    const item = (await tx.get(ref)).data();
    if (
      !item ||
      item.posyandu_id !== currentArea() ||
      item.nurse_uid !== uid ||
      !item.referral_context ||
      item.is_simulated_referral !== isPilotArea()
    )
      throw denied();
    await areaElder(tx, item.elder_id);
    const key = documentId(request.data.reply);
    if (!Object.hasOwn(replies, key)) throw new HttpsError("invalid-argument", "Select a coordination note.");
    const note = replies[key as keyof typeof replies];
    if (item.nurse_notes === note) return { status: item.status };
    if (item.status !== "referred_to_nurse") {
      throw new HttpsError("failed-precondition", "A reply is already recorded. Refresh the referral.");
    }
    const status = "puskesmas_reply";
    tx.update(ref, {
      status,
      nurse_notes: note,
      updated_at: FieldValue.serverTimestamp(),
      timeline: [...item.timeline, event({ uid, name: data.name, role: data.role }, status, note)],
    });
    return { status };
  }),
);

export const updateEmergencyCard = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const { uid, active, data } = await member(tx, request);
    if (!active || data.role !== "family") throw denied();
    const senior = await areaElder(tx, documentId(request.data?.elder_id));
    if (senior.get("assigned_caregiver_uid") !== uid) throw denied();
    const { elder_id: _id, ...input } = request.data;
    const fields = reportedFields(input);
    tx.set(
      senior.ref.collection("emergency_cards").doc("current"),
      { ...fields, reported_by_uid: uid, reported_at: FieldValue.serverTimestamp() },
      { merge: true },
    );
    return { saved: true };
  }),
);
