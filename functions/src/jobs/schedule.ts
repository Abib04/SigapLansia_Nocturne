import { Firestore } from "firebase-admin/firestore";
import { morningReminders, runMissedCheckSweep } from "../engines/missedCheckEngine";
import { Dispatch, localDispatch, retrySweep } from "../engines/fcmRetryEngine";
import { jakartaDateKey } from "../engines/sevenDaySummary";
import { deliverNotifications } from "../engines/caregiverPush";

export const schedules = {
  morning: "30 8 * * *",
  sweep: "0 16 * * *",
  retry: "*/5 * * * *",
};
export type Job = keyof typeof schedules;

export function dueJobs(now: Date): Job[] {
  const time = new Date(now.getTime() + 7 * 3600000).toISOString().slice(11, 16);
  const jobs: Job[] = [];
  if (time === "08:30") jobs.push("morning");
  if (time === "16:00") jobs.push("sweep");
  if (Number(time.slice(3)) % 5 === 0) jobs.push("retry");
  return jobs;
}

export async function runJob(db: Firestore, name: Job, now: Date, dispatch: Dispatch = localDispatch(db)) {
  const day = jakartaDateKey(now);
  const offset = now.getTime() - Date.now();
  const clock = () => Date.now() + offset;
  switch (name) {
    case "morning": await morningReminders(db, dispatch, day, clock); break;
    case "sweep": await runMissedCheckSweep(db, day); break;
    case "retry":
      await retrySweep(db, dispatch, clock);
      await deliverNotifications(db, dispatch, clock);
      break;
  }
}
