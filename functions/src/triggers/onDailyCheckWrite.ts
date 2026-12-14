import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { area, requireDemo } from "../domain";
import { jakartaDateKey, readHistories, summary } from "../engines/sevenDaySummary";

export const onDailyCheckWrite = onDocumentCreated("daily_checks/{id}", async event => {
  requireDemo();
  const check = event.data?.data();
  if (!check || check.posyandu_id !== area || check.seeded === true) return;
  const db = getFirestore();
  const elder = db.doc("elders/" + check.elder_id);
  await db.runTransaction(async tx => {
    const record = await tx.get(elder);
    if (!record.exists || record.get("posyandu_id") !== area) return;
    const today = jakartaDateKey();
    const history = (await readHistories(db, tx, [elder.id], today)).get(elder.id) ?? [];
    history.sort((first, second) => second.date_key.localeCompare(first.date_key));
    if (history.length) {
      tx.update(elder, {last_check_date_key: history[0].date_key, last_check_flag: history[0].flag_level});
    }
    tx.set(elder.collection("emergency_cards").doc("current"), {
      seven_day_summary: summary(today, history), summary_updated_at: FieldValue.serverTimestamp(),
    }, {merge: true});
  });
});
