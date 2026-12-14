const {test, before} = require("node:test");
const assert = require("node:assert/strict");
const {Timestamp} = require("firebase-admin/firestore");
const {db, consent, login, call, access} = require("./emulator.cjs");
const {jakartaDateKey, week} = require("../lib/engines/sevenDaySummary");
const {runMissedCheckSweep, morningReminders} = require("../lib/engines/missedCheckEngine");
const {runJob} = require("../lib/jobs/schedule");
const {retrySweep} = require("../lib/engines/fcmRetryEngine");

let family, neighbor, cadre, nurse;
const day = jakartaDateKey();
const observation = {elder_id: "elder_1", date_key: day, submission_id: "first",
  medication_taken: true, nutrition_status: "ate_well", daily_condition: "has_complaint",
  submitted_by_role: "cadre", flag_level: "normal"};
const checkPath = "daily_checks/elder_1_" + day;
const alertPath = "alerts/elder_1_" + day + "_missed";

before(async () => {
  [family, neighbor, cadre, nurse] = await Promise.all([1,2,3,4].map(number => login("+62811100000" + number)));
  await call(family, "submitDailyCheck", observation, "PERMISSION_DENIED");
  for (const actor of [family, neighbor, cadre, nurse]) await call(actor, "activateMyAccount", consent);
});

test("15 of 18 checked, projected seven days, no reminder to already checked accounts", async () => {
  const overview = await call(cadre, "getSession");
  assert.equal(overview.allow_demo, true);
  assert.equal(overview.elders.length, 18);
  assert.equal(overview.elders.filter(row => row.history.some(check => check.date_key === day)).length, 15);
  const caregivers = await call(family, "getSession");
  assert.equal(caregivers.elders.find(row => row.id === "elder_1").history.length, 6);
  assert.equal(caregivers.alerts, undefined);
  const recipients = [];
  await morningReminders(db, async (id, uid, message) => {
    recipients.push(uid);
    assert.ok(!message.includes("Siti"));
    return {accepted: true};
  });
  assert.deepEqual(recipients.sort(), ["family1", "neighbor1"]);
  await runJob(db, "morning", new Date(day + "T08:30:00+07:00"));
  assert.equal((await call(family, "getSession")).reminder, true);
});

test("Authority, malformed inputs, expired forms and link removal block server writes", async () => {
  for (const actor of [cadre, nurse, neighbor]) await call(actor, "submitDailyCheck", observation, "PERMISSION_DENIED");
  for (const actor of [family, neighbor, nurse]) await call(actor, "triggerDemoMissedCheckSweep", {}, "PERMISSION_DENIED");
  await call(family, "submitDailyCheck", {...observation, medication_taken: null}, "INVALID_ARGUMENT");
  await call(family, "submitDailyCheck", {...observation, date_key: week(day)[1]}, "FAILED_PRECONDITION");
  await db.doc("elders/elder_1").update({assigned_caregiver_uid: null});
  await call(family, "submitDailyCheck", observation, "PERMISSION_DENIED");
  await db.doc("elders/elder_1").update({assigned_caregiver_uid: "family1"});
  assert.equal((await db.doc(checkPath).get()).exists, false);
  assert.equal(await access(family, checkPath, "PATCH"), 403);
});

test("Concurrent demo sweeps create exactly two P1 and one P2, never a duplicate", async () => {
  const results = await Promise.all([1,2].map(() => call(cadre, "triggerDemoMissedCheckSweep")));
  assert.equal(results[0].created + results[1].created, 3);
  const session = await call(cadre, "getSession");
  assert.deepEqual(session.alerts.map(row => row.priority_rank), ["P1","P1","P2"]);
  assert.equal((await call(cadre, "triggerDemoMissedCheckSweep")).created, 0);
  assert.equal(await access(cadre, alertPath), 200);
  assert.equal(await access(family, alertPath), 403);
  assert.equal(await access(cadre, alertPath, "PATCH"), 403);
});

test("Family and verified neighbor race, trigger refreshes summary, late check leaves alert open", async () => {
  await db.doc("elders/elder_1").update({assigned_volunteer_uid: "neighbor1"});
  const written = await Promise.all([call(family, "submitDailyCheck", observation),
    call(neighbor, "submitDailyCheck", {...observation, submission_id: "second"})]);
  assert.equal(written.filter(item => item.duplicate).length, 1);
  assert.deepEqual(written[0].check, written[1].check);
  assert.equal(written[0].check.flag_level, "attention");
  const existing = (await db.doc(checkPath).get()).data();
  assert.ok(["family","neighbor"].includes(existing.submitted_by_role));
  const retry = await call(existing.submitted_by_role === "family" ? family : neighbor,
    "submitDailyCheck", {...observation, submission_id: existing.submission_id});
  assert.equal(retry.duplicate, false);
  assert.equal((await db.doc(alertPath).get()).get("status"), "open");
  const cardPath = "elders/elder_1/emergency_cards/current";
  for (let index = 0; index < 50; index++) {
    if ((await db.doc(cardPath).get()).get("seven_day_summary")[0].status === "attention") break;
    await new Promise(resolve => setTimeout(resolve, 300));
  }
  const strip = (await db.doc(cardPath).get()).get("seven_day_summary");
  assert.equal(strip.length, 7);
  assert.equal(strip[0].status, "attention");
  assert.equal((await db.doc("elders/elder_1").get()).get("last_check_date_key"), day);
  assert.equal((await db.collection("complaints").get()).size, 0);
  assert.equal(await access(family, checkPath), 200);
  assert.equal(await access(nurse, checkPath), 403);
  assert.equal(await access(family, cardPath), 200);
  assert.equal(await access(nurse, cardPath), 403);
  await db.doc("elders/elder_1").update({assigned_volunteer_uid: null});
  assert.equal(await access(neighbor, checkPath), 403);
});

test("Lease excludes a second worker, retries stop at three, expiry keeps the alert", async () => {
  let now = Date.parse(day + "T16:00:00+07:00");
  const clock = () => now;
  const attempts = {};
  const dispatch = async (id, recipient, message) => {
    assert.equal(message, "A check needs follow-up. Open SigapLansia.");
    attempts[id] = (attempts[id] ?? 0) + 1;
    return {accepted: false, transient: true};
  };
  await Promise.all([retrySweep(db, dispatch, clock), retrySweep(db, dispatch, clock)]);
  assert.deepEqual(Object.values(attempts), [1,1,1]);
  for (let iteration = 0; iteration < 4; iteration++) {
    now += 300000;
    await retrySweep(db, dispatch, clock);
  }
  assert.deepEqual(Object.values(attempts), [3,3,3]);
  assert.equal((await db.doc(alertPath).get()).get("push_status"), "failed");
  await db.doc(alertPath).update({push_status: "pending", expires_at: Timestamp.fromMillis(now)});
  await retrySweep(db, dispatch, clock);
  assert.equal((await db.doc(alertPath).get()).get("push_status"), "expired");
  assert.equal((await db.doc(alertPath).get()).get("status"), "open");
});

test("With one extra check before cutoff the same scheduled engine skips that senior", async () => {
  const tomorrow = jakartaDateKey(new Date(Date.now() + 86400000));
  const fixtures = (await db.collection("daily_checks").where("date_key", "==", day).get()).docs;
  assert.equal(fixtures.length, 16);
  const batch = db.batch();
  for (const doc of fixtures) {
    batch.create(db.doc("daily_checks/" + doc.get("elder_id") + "_" + tomorrow),
      {...doc.data(), seeded: true, date_key: tomorrow});
  }
  await batch.commit();
  await runJob(db, "sweep", new Date(tomorrow + "T16:00:00+07:00"));
  const queue = await db.collection("alerts").where("date_key", "==", tomorrow).get();
  assert.deepEqual(queue.docs.map(doc => doc.get("priority_rank")), ["P1","P1"]);
  assert.equal((await runMissedCheckSweep(db,tomorrow)).created,0);
  const accepted = queue.docs[0];
  await accepted.ref.update({cadre_uid: "cadre1"});
  await runJob(db, "retry", new Date(tomorrow + "T16:05:00+07:00"));
  assert.equal((await accepted.ref.get()).get("push_status"), "accepted");
  assert.equal((await db.doc("demo_notifications/" + accepted.id).get()).get("simulated"), true);
});
