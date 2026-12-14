import { initializeApp } from "firebase-admin/app";
import { demoProject } from "./domain";

initializeApp({projectId: demoProject});
export {getSession, activateMyAccount, registerCaregiver, linkFamily, saveElder} from "./callables/access";
export { submitDailyCheck } from "./callables/checks";
export { acknowledgeMissedAlert, resolveMissedAlert } from "./callables/alertFollowUp";
export { submitComplaint, followUpComplaint, resolveComplaint } from "./callables/complaints";
export { onDailyCheckWrite } from "./triggers/onDailyCheckWrite";
export { morningReminderJob, missedCheckSweepJob, fcmRetrySweepJob, triggerDemoMissedCheckSweep } from "./jobs/handlers";
