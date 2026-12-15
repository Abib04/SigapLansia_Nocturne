import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { area, requireDemo } from "../domain";

// A per-user, timestamp-only signal. Clients reload the authorized projection.
export const onComplaintChanged = onDocumentWritten("complaints/{id}", async (event) => {
  requireDemo();
  const db = getFirestore();
  const item = event.data?.after.data() ?? event.data?.before.data();
  if (!item || item.posyandu_id !== area) return;
  const senior = (await db.doc("elders/" + item.elder_id).get()).data();
  if (!senior || senior.posyandu_id !== area) return;
  const staff = await db
    .collection("users")
    .where("posyandu_id", "==", area)
    .where("role", "==", "cadre")
    .get();
  const ids = new Set(staff.docs.map((doc) => doc.id));
  for (const id of [senior.assigned_caregiver_uid, senior.assigned_volunteer_uid, item.nurse_uid])
    if (id) ids.add(id);
  const changes = db.batch();
  for (const id of ids) changes.set(db.doc("sync_hints/" + id), { changed_at: FieldValue.serverTimestamp() });
  await changes.commit();
});
