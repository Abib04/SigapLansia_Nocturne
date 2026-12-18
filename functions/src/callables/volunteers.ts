import { FieldValue, getFirestore, Transaction } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { currentArea, field } from "../domain";
import { areaElder, cadreActor, documentId, member, Request } from "./access";

const db = getFirestore();
const invitations = db.collection("volunteer_invitations");
const unavailable = () => new HttpsError("failed-precondition", "Assignment changed. Refresh and try again.");
const denied = () => new HttpsError("permission-denied", "Invitation unavailable.");
function refresh(tx: Transaction, uid: string) {
  tx.set(db.doc("sync_hints/" + uid), { changed_at: FieldValue.serverTimestamp() });
}
async function volunteer(tx: Transaction, id: unknown) {
  const ref = db.doc("users/" + documentId(id));
  const user = (await tx.get(ref)).data();
  if (
    !user ||
    user.uid !== ref.id ||
    user.posyandu_id !== currentArea() ||
    user.role !== "neighbor" ||
    !["active", "pending_activation"].includes(user.account_status)
  )
    throw denied();
  return { ref, user };
}
export const verifyVolunteer = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const actor = await cadreActor(tx, request);
    const { ref, user } = await volunteer(tx, request.data?.uid);
    if (request.data.identity_checked !== true || request.data.relationship_checked !== true) {
      throw new HttpsError("invalid-argument", "Confirm identity and community relationship.");
    }
    if (user.verification_status === "pending") {
      tx.update(ref, {
        verification_status: "verified",
        verified_by: actor.uid,
        verified_at: FieldValue.serverTimestamp(),
      });
      refresh(tx, ref.id);
    } else if (user.verification_status !== "verified") throw unavailable();
    return { verified: true };
  }),
);

export const sendVolunteerInvitation = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const actor = await cadreActor(tx, request);
    const { ref, user } = await volunteer(tx, request.data?.uid);
    const elder = await areaElder(tx, documentId(request.data.elder_id));
    if (user.verification_status !== "verified") throw unavailable();
    if (elder.get("lives_alone") !== true || elder.get("assigned_volunteer_uid")) throw unavailable();
    if (user.assigned_elder_count >= 3)
      throw new HttpsError("failed-precondition", "Capacity reached (3/3).");
    const pending = await tx.get(
      invitations.where("elder_id", "==", elder.id).where("status", "==", "pending"),
    );
    if (!pending.empty) {
      if (pending.docs[0].get("volunteer_uid") === ref.id) return { invitation_id: pending.docs[0].id };
      throw unavailable();
    }
    const invitation = invitations.doc();
    // Concurrent sends for the same senior must conflict even when the
    // initial pending query returned no documents for either transaction.
    tx.update(elder.ref, { updated_at: FieldValue.serverTimestamp() });
    refresh(tx, ref.id);
    tx.create(invitation, {
      status: "pending",
      volunteer_uid: ref.id,
      elder_id: elder.id,
      elder_name: elder.get("full_name"),
      posyandu_id: currentArea(),
      cadre_uid: actor.uid,
      distance_meters: 120, // Synthetic demo value. No device location is collected.
      inviter: actor.name,
      duties: "Complete daily checks and report concerns to the Kader.",
      created_at: FieldValue.serverTimestamp(),
    });
    return { invitation_id: invitation.id };
  }),
);

export const respondVolunteerInvitation = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const { uid, active, data, ref } = await member(tx, request);
    if (!active || data.role !== "neighbor" || data.verification_status !== "verified") throw denied();
    const doc = invitations.doc(documentId(request.data?.invitation_id));
    const invitation = (await tx.get(doc)).data();
    if (!invitation || invitation.posyandu_id !== currentArea() || invitation.volunteer_uid !== uid) throw denied();
    if (invitation.status !== "pending") throw unavailable();
    const choice = field(request.data.response, "response", 12);
    if (!["accept", "decline"].includes(choice))
      throw new HttpsError("invalid-argument", "Choose accept or decline.");
    if (choice === "accept") {
      const elder = await areaElder(tx, invitation.elder_id);
      if (elder.get("lives_alone") !== true || elder.get("assigned_volunteer_uid")) throw unavailable();
      const linked = await tx.get(
        db.collection("elders").where("assigned_volunteer_uid", "==", uid).where("active", "==", true),
      );
      if (
        !Number.isInteger(data.assigned_elder_count) ||
        data.assigned_elder_count < 0 ||
        data.assigned_elder_count >= 3 ||
        linked.size >= 3
      )
        throw new HttpsError("failed-precondition", "Capacity reached (3/3).");
      tx.update(ref, { assigned_elder_count: linked.size + 1 });
      tx.update(elder.ref, { assigned_volunteer_uid: uid, updated_at: FieldValue.serverTimestamp() });
    }
    const status = choice === "accept" ? "accepted" : "declined";
    refresh(tx, invitation.cadre_uid);
    tx.update(doc, { status, responded_at: FieldValue.serverTimestamp() });
    return { status };
  }),
);

export const cancelVolunteerInvitation = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const actor = await cadreActor(tx, request);
    const ref = invitations.doc(documentId(request.data?.invitation_id));
    const item = (await tx.get(ref)).data();
    if (!item || item.posyandu_id !== currentArea() || item.status !== "pending") throw unavailable();
    refresh(tx, item.volunteer_uid);
    tx.update(ref, {
      status: "cancelled",
      cancelled_by: actor.uid,
      responded_at: FieldValue.serverTimestamp(),
    });
    return { cancelled: true };
  }),
);

export const unlinkVolunteer = onCall((request: Request) =>
  db.runTransaction(async (tx) => {
    const actor = await cadreActor(tx, request);
    const elder = await areaElder(tx, documentId(request.data?.elder_id));
    const uid = documentId(request.data.uid);
    if (elder.get("assigned_volunteer_uid") !== uid) throw unavailable();
    const ref = db.doc("users/" + uid);
    const user = (await tx.get(ref)).data();
    if (user?.role !== "neighbor" || user.posyandu_id !== currentArea()) throw denied();
    const linked = await tx.get(
      db.collection("elders").where("assigned_volunteer_uid", "==", uid).where("active", "==", true),
    );
    tx.update(elder.ref, {
      assigned_volunteer_uid: null,
      unlinked_by: actor.uid,
      updated_at: FieldValue.serverTimestamp(),
    });
    tx.update(ref, { assigned_elder_count: Math.max(0, linked.size - 1) });
    refresh(tx, uid);
    return { unlinked: true };
  }),
);
