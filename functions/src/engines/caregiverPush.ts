import {createHash} from "node:crypto";
import {DocumentData, FieldValue, Firestore, Timestamp, Transaction} from "firebase-admin/firestore";
import {currentArea} from "../domain";
import {isVps} from "../vps/runtime";
import {claimPush, Dispatch, finishPush, Result} from "./fcmRetryEngine";

const messages = {
  check: "A Caregiver submitted a Daily Check. Open SigapLansia.",
  reminder: "A daily check is due. Open SigapLansia.",
  completed: "Your Kader has completed a follow-up.",
  escalated: "Your Kader has opened a report after a follow-up. Open SigapLansia.",
  contact: "A follow-up needs your attention. Please contact your Kader.",
  report: "Your Kader has updated a report. Open SigapLansia.",
  closed: "Your Kader has closed a report. Open SigapLansia.",
};
type Kind = keyof typeof messages;
type Notification = {
  kind: Kind;
  recipient: string;
  posyandu_id: string;
  elder_ids: string[];
  date_key?: string;
  push_status: string;
  push_attempts: number;
  expires_at: Timestamp;
  next_retry_at?: Timestamp | null;
  claim_expires_at?: Timestamp | null;
};

function pending(kind: Kind, recipient: string, elderIds: string[], expires: number) {
  return {kind, recipient, elder_ids: elderIds, posyandu_id: currentArea(), queue_area: currentArea(),
    push_status: "pending", push_attempts: 0, expires_at: Timestamp.fromMillis(expires),
    created_at: FieldValue.serverTimestamp()};
}

// Keep the ID that build 6 uses for its in-app reminder. Its existence is
// separate from the delivery state. Never re-send pre-upgrade records.
export async function queueReminder(db: Firestore, uid: string, day: string, elderIds: string[]) {
  const ref = db.doc("notifications/reminder_" + uid + "_" + day);
  await db.runTransaction(async tx => {
    if ((await tx.get(ref)).exists) return;
    tx.create(ref, {...pending("reminder", uid, elderIds, Date.parse(day + "T16:00:00+07:00")), date_key: day});
  });
}

// The source update and its outbox entries commit together. No network
// delivery in a transaction (Firestore can re-run transaction callbacks).
export function queueOutcome(db: Firestore, tx: Transaction, kind: Exclude<Kind,"reminder" | "check">,
  sourceId: string, elderId: string, elder: DocumentData) {
  if (!isVps()) return;
  const recipients = new Set([elder.assigned_caregiver_uid, elder.assigned_volunteer_uid]);
  for (const uid of recipients) {
    if (!uid) continue;
    const key = createHash("sha256").update(JSON.stringify([currentArea(), kind, sourceId, uid])).digest("hex");
    tx.create(db.doc("notifications/result_" + key), pending(kind, uid, [elderId], Date.now() + 86400000));
  }
}

// One receipt per newly committed senior/day, regardless of network replays.
// A hashed tag keeps both the senior and account IDs out of the FCM payload.
export function queueDailyCheck(db: Firestore, tx: Transaction, elderId: string, day: string, uid: unknown) {
  if (!isVps() || typeof uid !== "string" || !uid) return;
  const key = createHash("sha256").update(JSON.stringify([currentArea(), elderId, day])).digest("hex");
  const midnight = Date.parse(day + "T00:00:00+07:00") + 86400000;
  tx.create(db.doc("notifications/check_" + key), {...pending("check", uid, [elderId], midnight), date_key: day});
}

async function stillEligible(db: Firestore, tx: Transaction, item: Notification) {
  const uid = item.recipient;
  const user = (await tx.get(db.collection("users").doc(uid))).data();
  if (!user || user.posyandu_id !== currentArea() || user.account_status !== "active" ||
      !(user.consent_accepted_at instanceof Timestamp)) return false;
  if (item.kind === "check") {
    if (user.role !== "cadre" || item.elder_ids.length !== 1 || !item.date_key) return false;
    const id = item.elder_ids[0];
    const [senior, check] = await tx.getAll(db.doc("elders/" + id), db.doc("daily_checks/" + id + "_" + item.date_key));
    return senior.get("active") === true && senior.get("posyandu_id") === currentArea() &&
      senior.get("assigned_cadre_uid") === uid && check.get("posyandu_id") === currentArea() &&
      check.get("elder_id") === id && check.get("date_key") === item.date_key;
  }
  if (!(user.role === "family" || (user.role === "neighbor" && user.verification_status === "verified"))) return false;
  const link = user.role === "family" ? "assigned_caregiver_uid" : "assigned_volunteer_uid";
  for (const id of item.elder_ids) {
    const senior = (await tx.get(db.collection("elders").doc(id))).data();
    if (!senior?.active || senior.posyandu_id !== currentArea() || senior[link] !== uid) continue;
    if (item.kind !== "reminder") return true;
    const key = id + "_" + item.date_key;
    const [check, alert] = await tx.getAll(db.doc("daily_checks/" + key), db.doc("alerts/" + key + "_missed"));
    if (!check.exists && !alert.exists) return true;
  }
  return false;
}

// A phone may register after the first attempt. Preserve the original
// expiry and attempt count. All eligibility checks run again at dispatch.
export async function resumeNotifications(db: Firestore, tx: Transaction, uid: string) {
  const waiting = await tx.get(db.collection("notifications").where("waiting_uid", "==", uid));
  for (const doc of waiting.docs) {
    const item = doc.data();
    if (item.recipient !== uid || item.posyandu_id !== currentArea() ||
        item.push_status !== "failed" || item.last_push_error !== "no-device" || item.push_attempts >= 3) continue;
    const expired = item.expires_at.toMillis() <= Date.now();
    tx.update(doc.ref, {waiting_uid: FieldValue.delete(), push_status: expired ? "expired" : "pending",
      ...(!expired ? {queue_area: currentArea(), next_retry_at: null} : {})});
  }
}

// Single-field queue indexes keep the sweep scoped and exclude history.
// The lease protects concurrent sweeps and lets the scheduler recover after a crash.
export async function deliverNotifications(db: Firestore, dispatch: Dispatch, clock = Date.now) {
  if (!isVps()) return;
  const queue = await db.collection("notifications").where("queue_area", "==", currentArea()).get();
  for (const {ref} of queue.docs) {
    const claim = await db.runTransaction(async tx => {
      const item = (await tx.get(ref)).data() as Notification | undefined;
      if (!item || item.posyandu_id !== currentArea() || !Object.hasOwn(messages, item.kind)) return;
      const changes = claimPush(item, clock());
      if (!changes) return;
      if (changes.push_status !== "sending") {
        tx.update(ref, {...changes, queue_area: FieldValue.delete()});
        return;
      }
      if (!(await stillEligible(db, tx, item))) {
        tx.update(ref, {queue_area: FieldValue.delete(), push_status: "cancelled",
          claim_expires_at: null, next_retry_at: null});
        return;
      }
      tx.update(ref, changes);
      return {item, attempt: changes.push_attempts!};
    });
    if (!claim) continue;
    const {item, attempt} = claim;
    const expiry = item.expires_at.toMillis();
    let result: Result = {accepted: false, transient: false};
    try {
      const remaining = expiry - clock();
      if (remaining > 0) {
        result = await dispatch(ref.id, item.recipient, messages[item.kind],
          {kind: item.kind === "check" || item.kind === "reminder" ? item.kind : "result", remaining});
      }
    } catch {
      result = {accepted: false, transient: true};
    }
    await db.runTransaction(async tx => {
      const fresh = (await tx.get(ref)).data();
      if (fresh?.push_status !== "sending" || fresh.push_attempts !== attempt) return;
      const changes = finishPush(attempt, result, clock(), expiry);
      const noDevice = changes.push_status === "failed" && !result.accepted &&
        result.reason === "no-device" && attempt < 3;
      // Registration and a failed send can overlap. If registration committed
      // first it could not see a waiting row, so leave this one in the queue.
      if (noDevice) {
        const devices = await tx.get(db.collection("push_devices").where("uid", "==", item.recipient).limit(1));
        if (!devices.empty) {
          tx.update(ref, {...changes, push_status: "pending"});
          return;
        }
      }
      tx.update(ref, {...changes, ...(changes.push_status !== "pending" ? {queue_area: FieldValue.delete()} : {}),
        ...(noDevice ? {waiting_uid: item.recipient} : {})});
    });
  }
}
