import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { cadre, Request } from "../callables/access";
import { demoMode, runMissedCheckSweep } from "../engines/missedCheckEngine";
import { Job, schedules, runJob } from "./schedule";

function scheduled(job: Job) {
  return onSchedule({schedule: schedules[job], timeZone: "Asia/Jakarta"},
    async () => runJob(getFirestore(), job, new Date()));
}

export const morningReminderJob = scheduled("morning");
export const missedCheckSweepJob = scheduled("sweep");
export const fcmRetrySweepJob = scheduled("retry");

export const triggerDemoMissedCheckSweep = onCall(async (request: Request) => {
  if (!demoMode()) throw new HttpsError("permission-denied", "Demo controls are disabled.");
  const db = getFirestore();
  await db.runTransaction(tx => cadre(tx, request));
  return runMissedCheckSweep(db);
});
