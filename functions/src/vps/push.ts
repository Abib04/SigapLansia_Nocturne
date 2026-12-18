import {createHash} from "node:crypto";
import {FieldValue, Firestore, getFirestore, Timestamp, Transaction} from "firebase-admin/firestore";
import {getMessaging, Message} from "firebase-admin/messaging";
import {HttpsError} from "firebase-functions/v2/https";
import {currentArea, field} from "../domain";
import {member, Request} from "../callables/access";
import {Dispatch} from "../engines/fcmRetryEngine";
import {resumeNotifications} from "../engines/caregiverPush";
import {jakartaDateKey} from "../engines/sevenDaySummary";
import {invalidate} from "./revision";

// A device can join after the 16:00 sweep, even before the first Kader
// account has been provisioned. Keep the original alert and attempt budget.
async function readMissedToResume(db: Firestore, tx: Transaction, uid: string) {
  const today = jakartaDateKey();
  const rows = await tx.get(db.collection("alerts").where("date_key", "==", today)
    .where("posyandu_id", "==", currentArea()).where("push_status", "==", "failed"));
  const candidates = rows.docs.filter(doc => {
    const a = doc.data();
    return a.alert_type === "missed" && a.status === "open" && a.resolved === false &&
      a.expires_at instanceof Timestamp && a.expires_at.toMillis() > Date.now() &&
      a.push_attempts < 3 && (a.cadre_uid == null ||
        (a.cadre_uid === uid && a.last_push_error === "no-device"));
  });
  if (!candidates.length) return [];
  const seniors = await tx.getAll(...candidates.map(row => db.collection("elders").doc(row.get("elder_id"))));
  return candidates.filter((_, i) => seniors[i].get("active") === true &&
    seniors[i].get("posyandu_id") === currentArea() && seniors[i].get("assigned_cadre_uid") === uid);
}

// Tokens are private to the server. A device changing accounts has one owner.
export async function updatePushDevice(req: Request) {
  const token = field(req.data.token, "device token", 4096);
  if (token.length < 32 || typeof req.data.enabled !== "boolean") {
    throw new HttpsError("invalid-argument", "Invalid device settings.");
  }
  const db = getFirestore();
  const ref = db.collection("push_devices").doc(createHash("sha256").update(token).digest("hex"));
  const resumed = await db.runTransaction(async tx => {
    const actor = await member(tx, req);
    let changed = false;
    if (!req.data.enabled) {
      if ((await tx.get(ref)).get("uid") === actor.uid) tx.delete(ref);
    } else {
      if (!actor.active || (actor.data.role === "neighbor" && actor.data.verification_status !== "verified")) {
        throw new HttpsError("permission-denied", "Activate your account first.");
      }
      // Read missed alerts before the notification queue starts writing.
      const missed = actor.data.role === "cadre" ? await readMissedToResume(db, tx, actor.uid) : [];
      if (["cadre", "family", "neighbor"].includes(actor.data.role)) await resumeNotifications(db, tx, actor.uid);
      for (const alert of missed) {
        tx.update(alert.ref, {cadre_uid: actor.uid, push_status: "pending",
          next_retry_at: null, claim_expires_at: null, last_push_error: null});
      }
      changed = missed.length > 0;
      tx.set(ref, {uid: actor.uid, token, updated_at: FieldValue.serverTimestamp()});
    }
    return changed;
  });
  if (resumed) invalidate();
  return {updated: true};
}

export function pushDispatch(db: Firestore,
  send: (message: Message) => Promise<string> = message => getMessaging().send(message)): Dispatch {
  return async (id, recipient, message, delivery) => {
    const failed = {accepted: false, transient: false} as const;
    const unavailable = {...failed, reason: "no-device"} as const;
    if (!recipient) return unavailable;
    const user = (await db.doc("users/" + recipient).get()).data();
    const caregiver = delivery?.kind === "reminder" || delivery?.kind === "result";
    if (!caregiver && user?.posyandu_id === currentArea() && user.role === "cadre" &&
        user.account_status === "pending_activation") return unavailable;
    if (!user || user.posyandu_id !== currentArea() || user.account_status !== "active" ||
        !(user.consent_accepted_at instanceof Timestamp) ||
        (caregiver ? !["family", "neighbor"].includes(user.role) : user.role !== "cadre") ||
        (user.role === "neighbor" && user.verification_status !== "verified")) return failed;
    // Dispatch is transport-only. The queue owns deduplication and retries.
    const tag = delivery?.kind === "result" || delivery?.kind === "check" ? id : delivery?.kind ?? "follow-up";
    const ttl = Math.min(30 * 60 * 1000, delivery?.remaining ?? Infinity);
    const devices = await db.collection("push_devices").where("uid", "==", recipient).limit(10).get();
    if (devices.empty) return unavailable;
    let accepted = false, transient = false, invalid = 0;
    for (const device of devices.docs) {
      try {
        await send({token: device.get("token"), notification: {title: "SigapLansia", body: message},
          android: {
            ttl, priority: "high",
            notification: {
              tag, channelId: "sigaplansia_care", priority: "high",
              defaultSound: true, defaultVibrateTimings: true,
            },
          }});
        accepted = true;
      } catch (err) {
        const code = (err as {code?: string}).code;
        if (code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token") {
          invalid++;
          await device.ref.delete({lastUpdateTime: device.updateTime}).catch(() => {});
        } else if (code !== "messaging/mismatched-credential" && code !== "messaging/invalid-argument") {
          transient = true;
        }
      }
    }
    if (invalid === devices.size) return unavailable;
    return accepted ? {accepted: true} : {accepted: false, transient};
  };
}
