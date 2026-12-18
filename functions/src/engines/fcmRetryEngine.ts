import { Firestore, Timestamp } from "firebase-admin/firestore";
import { currentArea, requireDemo } from "../domain";
import { requireBackend } from "../vps/runtime";

export type Result = {accepted: true} | {
  accepted: false; transient: boolean; retryAfterMs?: number; reason?: "no-device";
};
type State = {
  push_attempts: number;
  push_status: string;
  expires_at: Timestamp;
  next_retry_at?: Timestamp | null;
  claim_expires_at?: Timestamp | null;
};

export function claimPush(item: State, now: number) {
  if (!["pending", "sending"].includes(item.push_status)) return null;
  if (item.expires_at.toMillis() <= now) return {push_status: "expired", claim_expires_at: null};
  if (item.push_status === "sending" && (item.claim_expires_at?.toMillis() ?? 0) > now) return null;
  if (item.push_attempts >= 3) return {push_status: "failed", claim_expires_at: null};
  if ((item.next_retry_at?.toMillis() ?? 0) > now) return null;
  return {push_status: "sending", push_attempts: item.push_attempts + 1,
    sending_at: Timestamp.fromMillis(now), last_attempt_at: Timestamp.fromMillis(now),
    claim_expires_at: Timestamp.fromMillis(now + 120000), next_retry_at: null};
}

export function finishPush(attempt: number, result: Result, now: number, expiry: number, jitter = Math.random()) {
  const release = {claim_expires_at: null, next_retry_at: null};
  if (now >= expiry) return {...release, push_status: "expired"};
  if (result.accepted) return {...release, push_status: "accepted", last_push_error: null};
  if (!result.transient || attempt >= 3) {
    return {...release, push_status: "failed", last_push_error: result.transient ? "limit" : result.reason ?? "permanent"};
  }
  const delay = Math.max(result.retryAfterMs ?? 0, Math.min(600000, 60000 * 2 ** (attempt - 1)) + Math.floor(jitter * 10000));
  return {claim_expires_at: null, push_status: "pending", last_push_error: "transient",
    next_retry_at: Timestamp.fromMillis(Math.min(expiry, now + delay))};
}

export type Dispatch = (id: string, recipient: string, message: string,
  delivery?: {kind: "reminder" | "result" | "check"; remaining: number}) => Promise<Result>;

export function localDispatch(db: Firestore): Dispatch {
  return async (id, recipient, message) => {
    requireDemo();
    if (!recipient) return {accepted: false, transient: false};
    const profile = await db.doc("users/" + recipient).get();
    if (!profile.exists || profile.get("posyandu_id") !== currentArea() || profile.get("account_status") !== "active" ||
        !profile.get("consent_accepted_at") || (profile.get("role") === "neighbor" &&
        profile.get("verification_status") !== "verified")) return {accepted: false, transient: false};
    const ref = db.collection("demo_notifications").doc(id);
    await db.runTransaction(async tx => {
      if (!(await tx.get(ref)).exists) {
        tx.create(ref, {recipient, message, simulated: true, created_at: Timestamp.now()});
      }
    });
    return {accepted: true};
  };
}

export async function retrySweep(db: Firestore, dispatch: Dispatch, clock = Date.now) {
  requireBackend();
  const queue = await db.collection("alerts").where("posyandu_id", "==", currentArea()).where("push_status", "in", ["pending", "sending"]).get();
  for (const doc of queue.docs) {
    const claim = await db.runTransaction(async tx => {
      const data = (await tx.get(doc.ref)).data();
      if (!data || data.posyandu_id !== currentArea() || data.resolved || data.status !== "open") return;
      const changes = claimPush(data as State, clock());
      if (!changes) return;
      tx.update(doc.ref, changes);
      if (changes.push_status === "sending") {
        return {attempt: changes.push_attempts!, recipient: data.cadre_uid as string};
      }
      return undefined;
    });
    if (!claim) continue;
    let result: Result;
    try {
      result = await dispatch(doc.id, claim.recipient, "A check needs follow-up. Open SigapLansia.");
    } catch {
      result = {accepted: false, transient: true};
    }
    await db.runTransaction(async tx => {
      const fresh = (await tx.get(doc.ref)).data();
      if (!fresh || fresh.push_status !== "sending" || fresh.push_attempts !== claim.attempt) return;
      tx.update(doc.ref, finishPush(claim.attempt, result, clock(), fresh.expires_at.toMillis()));
    });
  }
}
