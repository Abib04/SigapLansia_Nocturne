import { initializeApp } from "firebase-admin/app";
import { demoProject } from "./domain";

initializeApp({projectId: demoProject});
export {getSession, activateMyAccount, registerCaregiver, linkFamily, saveElder} from "./callables/access";
export { submitDailyCheck } from "./callables/checks";
export { acknowledgeMissedAlert, resolveMissedAlert } from "./callables/alertFollowUp";
export { submitComplaint, followUpComplaint, resolveComplaint } from "./callables/complaints";
export { referComplaint, replyToReferral, updateEmergencyCard } from "./callables/referrals";
export {verifyVolunteer, sendVolunteerInvitation, respondVolunteerInvitation,
  cancelVolunteerInvitation, unlinkVolunteer} from "./callables/volunteers";
export { onDailyCheckWrite } from "./triggers/onDailyCheckWrite";
export { onComplaintChanged } from "./triggers/sessionChanges";
export { resetDemoSeed } from "./callables/demoControls";
export { morningReminderJob, missedCheckSweepJob, fcmRetrySweepJob, triggerDemoMissedCheckSweep } from "./jobs/handlers";
