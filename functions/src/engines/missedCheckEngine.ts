import { DocumentData, Firestore, Timestamp, FieldValue, Transaction } from "firebase-admin/firestore";
import { currentArea, demoProject } from "../domain";
import { isVps, requireBackend } from "../vps/runtime";
import { Dispatch } from "./fcmRetryEngine";
import { jakartaDateKey } from "./sevenDaySummary";
import { deliverNotifications, queueReminder } from "./caregiverPush";

export function demoMode() {
  return !isVps() && process.env.FUNCTIONS_EMULATOR === "true" && process.env.GCLOUD_PROJECT === demoProject &&
    process.env.DEMO_MODE !== "false";
}

export function priority(livesAlone: boolean) {
  return livesAlone ? "P1" : "P2";
}

async function missing(db: Firestore, day: string, mode: "remind" | "alert") {
  requireBackend();
  const all = await db.collection("elders").where("posyandu_id", "==", currentArea()).where("active", "==", true).get();
  const results = [];
  for (const senior of all.docs) {
    const outcome = await db.runTransaction(async tx => {
      const key = senior.id + "_" + day;
      const alert = db.doc("alerts/" + key + "_missed");
      const [fresh, check, existing] = await tx.getAll(senior.ref, db.doc("daily_checks/" + key), alert);
      const elder = fresh.data();
      if (!elder?.active || elder.posyandu_id !== currentArea() || check.exists || existing.exists) return;
      const rank = priority(elder.lives_alone);
      if (mode === "alert") {
        tx.create(alert, {
          elder_id: senior.id, elder_name: elder.full_name, lives_alone: elder.lives_alone,
          posyandu_id: currentArea(), cadre_uid: elder.assigned_cadre_uid, date_key: day, alert_type: "missed",
          priority_rank: rank, status: "open", resolved: false, triggered_at: FieldValue.serverTimestamp(),
          push_status: "pending", push_attempts: 0, claim_expires_at: null, next_retry_at: null,
          expires_at: Timestamp.fromDate(new Date(day + "T23:59:59+07:00")),
          acknowledged_by_uid: null, acknowledged_at: null, resolved_at: null, attempts: [],
        });
      }
      return {rank, id: senior.id, recipients: [elder.assigned_caregiver_uid, elder.assigned_volunteer_uid] as (string | null)[]};
    });
    if (outcome) results.push(outcome);
  }
  return results;
}

export async function runMissedCheckSweep(db: Firestore, day = jakartaDateKey()) {
  const created = await missing(db, day, "alert");
  const p1 = created.filter(row => row.rank === "P1").length;
  return {created: created.length, p1, p2: created.length - p1, date_key: day};
}

export async function morningReminders(db: Firestore, dispatch: Dispatch, day = jakartaDateKey(), clock = Date.now) {
  const targets = await missing(db, day, "remind");
  const groups = new Map<string, string[]>();
  for (const row of targets) {
    for (const uid of new Set(row.recipients)) {
      if (uid) {
        const ids = groups.get(uid) ?? [];
        ids.push(row.id);
        groups.set(uid, ids);
      }
    }
  }
  for (const [uid, ids] of groups) {
    if (isVps()) await queueReminder(db, uid, day, ids);
    else await dispatch(`reminder_${uid}_${day}`, uid, "A daily check is due. Open SigapLansia.");
  }
  if (isVps()) await deliverNotifications(db, dispatch, clock);
}

export async function readQueue(db: Firestore, tx: Transaction, ids: Set<string>) {
  const snapshot = await tx.get(db.collection("alerts").where("posyandu_id", "==", currentArea()));
  return snapshot.docs.filter(doc => ids.has(doc.get("elder_id"))).map(doc => {
    const data = doc.data();
    const {elder_id, elder_name, priority_rank, status, date_key, push_attempts, push_status, triggered_at} = data;
    return {id: doc.id, elder_id, elder_name, priority_rank, status, date_key,
      acknowledged_by_uid: data.acknowledged_by_uid ?? null,
      acknowledged_by_name: data.acknowledged_by_name ?? null,
      acknowledged_ms: data.acknowledged_at?.toMillis() ?? null,
      resolved_ms: data.resolved_at?.toMillis() ?? null,
      escalated_complaint_id: data.escalated_complaint_id ?? null,
      attempts: (data.attempts ?? []).map((attempt: DocumentData) => ({
        actor_name: attempt.actor_name, method: attempt.method, note: attempt.note,
        outcome: attempt.outcome, at_ms: attempt.at.toMillis(),
      })),
      push_attempts, push_status, simulated_push: !isVps(), triggered_ms: triggered_at.toMillis()};
  }).sort((left, right) => left.priority_rank.localeCompare(right.priority_rank) ||
    right.triggered_ms - left.triggered_ms || left.id.localeCompare(right.id));
}
