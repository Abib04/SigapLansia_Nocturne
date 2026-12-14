const {test, before} = require("node:test");
const assert = require("node:assert/strict");
const {db, consent, login, call, post, functions, access, area} = require("./emulator.cjs");
const {reportId} = require("../lib/engines/complaintModel");

let family, neighbor, kader, nurse, other, winner, loser, first, second, third;
const follow = {follow_up_method: "home_visit", follow_up_notes: "Met the family at the house."};
const report = {category: "other", onset_label: "This morning", symptom_summary: "Family requested a visit."};
const act = (actor, row, id, outcome, fields = {}, error = null) => call(actor, "resolveMissedAlert",
  {alert_id: row.id, ...follow, submission_id: id, outcome, ...fields}, error);
const claim = (actor, row, error) => call(actor, "acknowledgeMissedAlert", {alert_id: row.id}, error);
const current = async row => (await db.doc("alerts/" + row.id).get()).data();

before(async () => {
  [family, neighbor, kader, nurse, other] = await Promise.all([1,2,3,4,5].map(n => login("+62811100000" + n)));
  await claim(kader, {id: "unknown"}, "PERMISSION_DENIED");
  for (const actor of [family, neighbor, kader, nurse, other]) await call(actor, "activateMyAccount", consent);
  await call(kader, "triggerDemoMissedCheckSweep");
  const {alerts} = await call(kader, "getSession");
  assert.equal(alerts.length, 3);
  first = alerts.find(row => row.elder_id === "elder_1");
  [second, third] = alerts.filter(row => row !== first);
});

test("Only one active area Kader wins the claim, with a named conflict and immutable ownership", async () => {
  for (const actor of [family, nurse, neighbor]) await claim(actor, first, "PERMISSION_DENIED");
  await act(kader, first, "before", "resolved_safe", {}, "FAILED_PRECONDITION");
  const actors = [kader, other];
  const results = await Promise.all(actors.map(token => post(functions + "/acknowledgeMissedAlert",
    {data: {alert_id: first.id}}, token)));
  const i = results.findIndex(r => r.result);
  assert.notEqual(i, -1);
  winner = actors[i];
  loser = actors[1-i];
  const saved = await current(first);
  assert.equal(saved.status, "acknowledged");
  assert.ok(saved.acknowledged_at.toMillis() >= saved.triggered_at.toMillis());
  assert.equal(results[1-i].error.status, "ALREADY_EXISTS");
  assert.equal(results[1-i].error.message, "Already claimed by Cadre " + saved.acknowledged_by_name);
  await claim(winner, first);
  await act(loser, first, "wrong", "resolved_safe", {}, "FAILED_PRECONDITION");
  assert.deepEqual((await current(first)).acknowledged_at, saved.acknowledged_at);
});

test("Method and ten trimmed characters required. Unreachable is an idempotent attempt, not closure", async () => {
  for (const fields of [{follow_up_method:"sms"}, {follow_up_notes:"  123456789  "}]) {
    await act(winner, first, "bad", "resolved_safe", fields, "INVALID_ARGUMENT");
  }
  await act(winner, first, "bad", "unknown", {}, "INVALID_ARGUMENT");
  const attempt = {follow_up_method: "phone_call", follow_up_notes: "No answer on the first call."};
  for (let i=0; i<2; i++) await act(winner, first, "try1", "unreachable", attempt);
  const row = await current(first);
  assert.equal(row.status, "acknowledged");
  assert.equal(row.resolved, false);
  assert.equal(row.attempts.length, 1);
  assert.equal(row.attempts[0].actor_uid, row.acknowledged_by_uid);
});

test("Failed escalation leaves the claim intact. Concurrent retries yield one linked report", async () => {
  await act(winner, first, "escalate", "escalated_to_complaint", {category: "other"}, "INVALID_ARGUMENT");
  const ref = db.doc("complaints/" + reportId("alert", first.id));
  await ref.create({posyandu_id: area, reserved: true});
  await act(winner, first, "escalate", "escalated_to_complaint", report, "ALREADY_EXISTS");
  assert.equal((await current(first)).status, "acknowledged");
  assert.equal((await current(first)).attempts.length, 1);
  await ref.delete();
  const both = await Promise.all([1,2].map(() => act(winner, first, "escalate", "escalated_to_complaint", report)));
  assert.ok(both.every(row => row.complaint_id === ref.id));
  const row = await current(first);
  assert.equal(row.attempts.length, 2);
  assert.equal(row.resolved, true);
  assert.equal(row.escalated_complaint_id, ref.id);
  assert.equal((await ref.get()).get("source_alert_id"), first.id);
  assert.equal((await db.collection("complaints").get()).size, 1);
  await act(winner, first, "again", "escalated_to_complaint", report, "FAILED_PRECONDITION");
  const {alerts, complaints} = await call(kader, "getSession");
  const item = alerts.find(a => a.id === first.id);
  assert.ok(item.resolved_ms >= item.acknowledged_ms);
  assert.equal(item.attempts.length, 2);
  assert.equal(complaints[0].source_alert_id, first.id);
});

test("Safe and emergency outcomes record times and never synthesize a Daily Check", async () => {
  for (const [alert, outcome] of [[second, "resolved_safe"], [third, "emergency_triggered"]]) {
    await claim(kader, alert);
    await act(kader, alert, "finish", outcome, {follow_up_method:"neighbor_check"});
    const row = await current(alert);
    assert.equal(row.resolution_outcome, outcome);
    assert.equal(row.resolved, true);
    assert.ok(row.resolved_at.toMillis());
    if (alert === third) assert.ok(row.emergency_triggered_at.toMillis());
    assert.equal((await db.doc("daily_checks/" + alert.elder_id + "_" + alert.date_key).get()).exists, false);
  }
  assert.equal((await db.collection("complaints").get()).size, 1);
});

test("Current links, verification and service area govern complaints. No direct writes", async () => {
  const payload = {...report, elder_id: "elder_1", submission_id: "report1"};
  for (const actor of [kader, neighbor, nurse]) await call(actor, "submitComplaint", payload, "PERMISSION_DENIED");
  for (const extra of [{onset_label:" "}, {category:"unlisted"}]) {
    await call(family, "submitComplaint", {...payload, ...extra}, "INVALID_ARGUMENT");
  }
  const submit = () => call(family, "submitComplaint", {...payload, reporter_uid:"x", status:"resolved"});
  const [a, b] = await Promise.all([submit(), submit()]);
  assert.equal(a.complaint_id, b.complaint_id);
  const ref = db.doc("complaints/" + a.complaint_id);
  assert.equal((await ref.get()).get("reporter_uid"), "family1");
  assert.equal((await ref.get()).get("status"), "pending_review");
  assert.equal(await access(family, ref.path), 200);
  assert.equal(await access(kader, ref.path), 200);
  for (const user of [nurse, neighbor]) assert.equal(await access(user, ref.path), 403);
  assert.equal(await access(kader, ref.path, "PATCH"), 403);
  assert.equal((await call(family, "getSession")).complaints.length, 2);
  assert.equal((await call(neighbor, "getSession")).complaints.length, 0);
  await ref.update({posyandu_id:"other"});
  await call(kader, "followUpComplaint", {complaint_id:ref.id}, "PERMISSION_DENIED");
  assert.equal(await access(kader, ref.path), 403);
  await ref.update({posyandu_id:area});
  await db.doc("elders/elder_1").update({assigned_caregiver_uid:null});
  assert.equal((await call(family, "getSession")).complaints.length, 0);
  assert.equal(await access(family, ref.path), 403);
  await db.doc("elders/elder_1").update({assigned_caregiver_uid:"family1"});
  const volunteer = {...payload, elder_id:"elder_14", symptom_summary:""};
  await call(neighbor, "submitComplaint", volunteer);
  await db.doc("users/neighbor1").update({verification_status:"pending"});
  await call(neighbor, "submitComplaint", volunteer, "PERMISSION_DENIED");
});

test("Only Kader can follow up and close a complaint. History keeps real steps once", async () => {
  const id = (await current(first)).escalated_complaint_id;
  const input = {complaint_id:id, notes:"Visited the family this afternoon.", home_visit:true};
  await call(kader, "resolveComplaint", input, "FAILED_PRECONDITION");
  const finish = {...input, notes:"Family confirmed the visit was completed."};
  for (const actor of [family,nurse]) await call(actor, "followUpComplaint", input, "PERMISSION_DENIED");
  for (let i=0;i<2;i++) await call(kader,"followUpComplaint",input);
  await call(family, "resolveComplaint", finish, "PERMISSION_DENIED");
  await call(kader, "resolveComplaint", {...finish, notes:"  "}, "INVALID_ARGUMENT");
  for (let i=0;i<2;i++) await call(kader,"resolveComplaint",finish);
  const item = (await call(family, "getSession")).complaints.find(row => row.id === id);
  assert.equal(item.status, "resolved");
  assert.equal(item.home_visit_logged, true);
  assert.deepEqual(item.timeline.map(entry => entry.status), ["submitted","pending_review","follow_up","resolved"]);
  assert.ok(item.timeline.every(entry => entry.at_ms && entry.actor_name));
  assert.equal(item.timeline.at(-1).note, finish.notes);
});
