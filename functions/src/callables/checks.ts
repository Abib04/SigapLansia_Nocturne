import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { currentArea } from "../domain";
import { answers, jakartaDateKey, projectCheck, readHistories, summary } from "../engines/sevenDaySummary";
import { isVps } from "../vps/runtime";
import { queueDailyCheck } from "../engines/caregiverPush";
import { areaElder, documentId, member, Request } from "./access";

export const submitDailyCheck = onCall(async (request: Request) => {
  const db = getFirestore();
  const input = request.data ?? {};
  const id = documentId(input.elder_id);
  const submission = documentId(input.submission_id);
  const result = await db.runTransaction(async tx => {
    const actor = await member(tx, request);
    const elder = await areaElder(tx, id);
    const role = actor.data.role;
    const family = role === "family" && elder.get("assigned_caregiver_uid") === actor.uid;
    const neighbor = role === "neighbor" && actor.data.verification_status === "verified" &&
      elder.get("assigned_volunteer_uid") === actor.uid;
    if (!actor.active || !(family || neighbor)) {
      throw new HttpsError("permission-denied", "This assignment is unavailable.");
    }
    const day = jakartaDateKey();
    if (input.date_key !== day) {
      throw new HttpsError("failed-precondition", "The original WIB day has ended. Start a new check.");
    }
    const fields = answers(input);
    const ref = db.doc(`daily_checks/${id}_${day}`);
    const old = (await tx.get(ref)).data();
    if (old) {
      if (old.posyandu_id !== currentArea() || old.elder_id !== id) throw new HttpsError("permission-denied", "Outside area.");
      return {ref, duplicate: old.submission_id !== submission || old.submitted_by_uid !== actor.uid};
    }
    // The VPS has no Firestore trigger. Commit the projection and check together.
    if (isVps()) {
      const history = (await readHistories(db, tx, [id], day)).get(id) ?? [];
      queueDailyCheck(db, tx, id, day, elder.get("assigned_cadre_uid"));
      tx.update(elder.ref, {last_check_date_key: day, last_check_flag: fields.flag_level});
      tx.set(elder.ref.collection("emergency_cards").doc("current"), {
        seven_day_summary: summary(day, [{date_key: day, flag_level: fields.flag_level}, ...history]),
        summary_updated_at: FieldValue.serverTimestamp(),
      }, {merge: true});
    }
    tx.create(ref, {...fields, date_key: day, elder_id: id, posyandu_id: currentArea(), submission_id: submission,
      submitted_by_uid: actor.uid, submitted_by_role: role, submitted_by_name: actor.data.name,
      created_at: FieldValue.serverTimestamp()});
    return {ref, duplicate: false};
  });
  return {duplicate: result.duplicate, check: projectCheck((await result.ref.get()).data()!)};
});
