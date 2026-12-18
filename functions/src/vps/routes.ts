import {registerCadre, registerClinic, inviteCadre, setManagedAccess} from "./enrollment";
import {getFirestore} from "firebase-admin/firestore";
import {getApp} from "firebase-admin/app";
import {project} from "./runtime";
import {deliverNotifications} from "../engines/caregiverPush";
import type {Dispatch} from "../engines/fcmRetryEngine";
import {getSession, registerCaregiver, activateMyAccount, linkFamily, saveElder, member} from "../callables/access";
import {submitDailyCheck} from "../callables/checks";
import {acknowledgeMissedAlert, resolveMissedAlert} from "../callables/alertFollowUp";
import {submitComplaint, followUpComplaint, resolveComplaint} from "../callables/complaints";
import {referComplaint, replyToReferral, updateEmergencyCard} from "../callables/referrals";
import {verifyVolunteer, sendVolunteerInvitation, respondVolunteerInvitation,
  cancelVolunteerInvitation, unlinkVolunteer} from "../callables/volunteers";
import {jakartaDateKey} from "../engines/sevenDaySummary";
import {revision, invalidate} from "./revision";
import {updatePushDevice, pushDispatch} from "./push";
import type {Route} from "./http";

// Explicit API surface. No fixture, reset, job, trigger, or unrestricted role assignment.
const writes = {registerCaregiver, activateMyAccount, linkFamily, saveElder,
  submitDailyCheck, acknowledgeMissedAlert, resolveMissedAlert, submitComplaint,
  followUpComplaint, resolveComplaint, referComplaint, replyToReferral, updateEmergencyCard,
  verifyVolunteer, sendVolunteerInvitation, respondVolunteerInvitation,
  cancelVolunteerInvitation, unlinkVolunteer};

const operations = new Map<string, Route>();
for (const [name, action] of Object.entries(writes)) {
  operations.set(name, {async run(req) {
    const result = await action.run(req);
    invalidate();
    return result;
  }});
}
for (const [name, submit] of Object.entries({registerCadre, registerClinic, inviteCadre, setManagedAccess})) {
  operations.set(name,{async run(req) {
    const result = await submit(req);
    invalidate();
    return result;
  }});
}
operations.set("updatePushDevice", {run: updatePushDevice});
operations.set("getSession", {async run(req) {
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

// Start delivery only after a successful commit. An FCM outage must not
// turn a saved action into an API error. The clock recovers pending work.
export function withCarePush(dispatch: Dispatch) {
  const result = new Map(operations);
  for (const name of ["submitDailyCheck", "resolveMissedAlert", "followUpComplaint", "resolveComplaint"]) {
    const action = operations.get(name)!;
    result.set(name, {async run(req) {
      const saved = await action.run(req);
      void deliverNotifications(getFirestore(), dispatch).catch(() => {
        console.error("Care notification deferred to scheduled retry");
      });
      return saved;
    }});
  }
  return result;
}

export const routes = getApp().options.projectId === project ?
  withCarePush(pushDispatch(getFirestore())) : operations;
