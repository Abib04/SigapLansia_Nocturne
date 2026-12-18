import {area, inArea} from "../domain";
import {FieldValue, Firestore} from "firebase-admin/firestore";
import {jakartaDateKey} from "../engines/sevenDaySummary";
import {Dispatch} from "../engines/fcmRetryEngine";
import {Job, runJob} from "../jobs/schedule";
import {invalidate} from "./revision";

// One small Node service, no second scheduler process. Recover same-day jobs
// after a restart. Alert and reminder document IDs make retries idempotent.
export function scheduler(db: Firestore, dispatch: Dispatch) {
  let active = false;
  let last = -1;
  const done = new Map<Job, string>();
  return async function tick(now: Date) {
    const minute = Math.floor(now.getTime() / 60000);
    if (active || minute === last) return;
    active = true;
    last = minute;
    try {
      const day = jakartaDateKey(now);
      const time = new Date(now.getTime() + 7 * 3600000).toISOString().slice(11, 16);
      for (const job of ["morning", "sweep", "retry"] as const) {
        if (job === "morning" && (time < "08:30" || time >= "16:00")) continue;
        if (job === "sweep" && time < "16:00") continue;
        if (job === "retry" && minute % 5 !== 0) continue;
        if (job !== "retry" && done.get(job) === day) continue;
        try {
          const marker = db.doc("scheduler/" + job);
          if (job === "retry" || (await marker.get()).get("date_key") !== day) {
            const sites = await db.collection("posyandus").select().get();
            for (const id of [area, ...sites.docs.map(site => site.id)]) {
              await inArea(id, () => runJob(db, job, now, dispatch));
            }
            if (job !== "retry") {
              invalidate();
              await marker.set({date_key: day, finished_at: FieldValue.serverTimestamp()});
            }
          }
          done.set(job, day);
        } catch {
          console.error("Scheduled operation failed", job);
        }
      }
    } finally { active = false; }
  };
}

export function startClock(db: Firestore, dispatch: Dispatch) {
  const tick = scheduler(db, dispatch);
  const timer = setInterval(() => void tick(new Date()), 15000);
  void tick(new Date());
  return () => clearInterval(timer);
}
