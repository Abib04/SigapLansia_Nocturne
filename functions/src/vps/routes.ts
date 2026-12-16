import {getFirestore} from "firebase-admin/firestore";
import {getSession, registerCaregiver, activateMyAccount, linkFamily, saveElder, member} from "../callables/access";
import {submitDailyCheck} from "../callables/checks";
import {acknowledgeMissedAlert, resolveMissedAlert} from "../callables/alertFollowUp";
import {submitComplaint, followUpComplaint, resolveComplaint} from "../callables/complaints";
import {referComplaint, replyToReferral, updateEmergencyCard} from "../callables/referrals";
import {verifyVolunteer, sendVolunteerInvitation, respondVolunteerInvitation,
  cancelVolunteerInvitation, unlinkVolunteer} from "../callables/volunteers";
import {jakartaDateKey} from "../engines/sevenDaySummary";
import {revision, invalidate} from "./revision";
import {updatePushDevice} from "./push";
import type {Route} from "./http";

// Explicit API surface. No fixture, reset, job, trigger, or role bootstrap routes.
const writes = {registerCaregiver, activateMyAccount, linkFamily, saveElder,
  submitDailyCheck, acknowledgeMissedAlert, resolveMissedAlert, submitComplaint,
  followUpComplaint, resolveComplaint, referComplaint, replyToReferral, updateEmergencyCard,
  verifyVolunteer, sendVolunteerInvitation, respondVolunteerInvitation,
  cancelVolunteerInvitation, unlinkVolunteer};

export const routes = new Map<string, Route>();
for (const [name, action] of Object.entries(writes)) {
  routes.set(name, {async run(req) {
    const result = await action.run(req);
    invalidate();
    return result;
  }});
}
routes.set("updatePushDevice", {run: updatePushDevice});
routes.set("getSession", {async run(req) {
  // The existing dashboard polls. Recheck membership but avoid reading all
  // seven days per senior on every unchanged poll. Manual refresh is full.
  const stamp = revision() + ":" + jakartaDateKey() + ":" + Math.floor(Date.now() / 300000);
  if (req.data.if_revision === stamp) {
    const actor = await getFirestore().runTransaction(tx => member(tx, req));
    if (actor.active && (actor.data.role !== "neighbor" || actor.data.verification_status === "verified")) {
      return {unchanged: true};
    }
  }
  return {...await getSession.run(req), revision: stamp};
}});
