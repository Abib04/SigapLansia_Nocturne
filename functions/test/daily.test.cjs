const {test} = require("node:test");
const assert = require("node:assert/strict");
const {Timestamp} = require("firebase-admin/firestore");
const {answers, jakartaDateKey, summary, week} = require("../lib/engines/sevenDaySummary");
const {claimPush, finishPush} = require("../lib/engines/fcmRetryEngine");
const {priority, demoMode} = require("../lib/engines/missedCheckEngine");
const {dueJobs} = require("../lib/jobs/schedule");

test("Daily Check uses all three explicit answers and ignores forged flags", () => {
  for (const medication_taken of [true, false]) {
    for (const nutrition_status of ["ate_well", "not_eating"]) {
      for (const daily_condition of ["normal", "has_complaint"]) {
        const result = answers({medication_taken, nutrition_status, daily_condition, flag_level: "normal"});
        assert.equal(result.flag_level, medication_taken && nutrition_status === "ate_well" &&
          daily_condition === "normal" ? "normal" : "attention");
      }
    }
  }
  assert.throws(() => answers({medication_taken: "true"}));
});

test("WIB midnight crosses year boundary and a missing day is never normal", () => {
  assert.equal(jakartaDateKey(new Date("2026-12-31T16:59:59Z")), "2026-12-31");
  assert.equal(jakartaDateKey(new Date("2026-12-31T17:00:00Z")), "2027-01-01");
  const rows = summary("2027-01-01", [{date_key: "2026-12-31", flag_level: "attention"}]);
  assert.equal(rows.length, 7);
  assert.equal(rows[0].status, "missed");
  assert.equal(rows[1].status, "attention");
  assert.equal(week("2027-01-01")[6], "2026-12-26");
});

test("WIB schedule covers reminders, cutoff and five-minute retries", () => {
  assert.deepEqual(dueJobs(new Date("2026-12-13T01:30:00Z")), ["morning", "retry"]);
  assert.deepEqual(dueJobs(new Date("2026-12-13T08:59:59Z")), []);
  assert.deepEqual(dueJobs(new Date("2026-12-13T09:00:00Z")), ["sweep", "retry"]);
  assert.deepEqual(dueJobs(new Date("2026-12-13T09:05:00Z")), ["retry"]);
  assert.equal(priority(true), "P1");
  assert.equal(priority(false), "P2");
  assert.equal(demoMode(), false);
});

test("Delivery lease, Retry-After, expiry and hard three-attempt cap", () => {
  const pending = {push_attempts: 0, push_status: "pending", expires_at: Timestamp.fromMillis(9000000)};
  const claimed = claimPush(pending, 10);
  assert.equal(claimed.push_attempts, 1);
  const sending = {...pending, ...claimed};
  assert.equal(claimPush(sending, 120009), null);
  assert.equal(claimPush(sending, 120010).push_attempts, 2);
  const retry = finishPush(1, {accepted: false, transient: true, retryAfterMs: 210000}, 100, 9000000, 0);
  assert.equal(retry.next_retry_at.toMillis(), 210100);
  assert.equal(claimPush({...sending, ...retry}, 210099), null);
  assert.equal(finishPush(3, {accepted: false, transient: true}, 0, 1000).push_status, "failed");
  assert.equal(claimPush({...pending, push_attempts: 3}, 0).push_status, "failed");
  assert.equal(claimPush(pending, 9000000).push_status, "expired");
  assert.equal(finishPush(1, {accepted: false, transient: false}, 10, 200).push_status, "failed");
  assert.equal(claimPush({...pending, push_status: "accepted"}, 1), null);
});
