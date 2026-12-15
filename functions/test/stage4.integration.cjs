const { test } = require("node:test");
const assert = require("node:assert/strict");
const { db, consent, login, call, access, post, functions } = require("./emulator.cjs");
const { jakartaDateKey, week } = require("../lib/engines/sevenDaySummary");
let family, kader, nurse, neighbor, other;
async function activate(phone) {
  const token = await login(phone);
  await call(token, "activateMyAccount", consent);
  return token;
}
const session = (token) => call(token, "getSession");
const cardPath = "elders/elder_1/emergency_cards/current";
test("Only linked family edits reported facts, without changing the derived card", async () => {
  [family, kader, nurse, neighbor, other] = await Promise.all(
    [1, 3, 4, 2, 6].map((n) => activate("+62811100000" + n)),
  );
  const input = {
    elder_id: "elder_1",
    blood_type: "A",
    conditions: ["Sample condition"],
    allergies: ["Demo allergy"],
    medications: ["Example item"],
  };
  const before = (await db.doc(cardPath).get()).get("seven_day_summary");
  for (const actor of [other, kader, neighbor, nurse])
    await call(actor, "updateEmergencyCard", input, "PERMISSION_DENIED");
  await call(neighbor, "updateEmergencyCard", { ...input, elder_id: "elder_14" }, "PERMISSION_DENIED");
  for (const key of ["seven_day_summary", "verification_status", "care_contacts", "nik"]) {
    await call(family, "updateEmergencyCard", { ...input, [key]: "forged" }, "INVALID_ARGUMENT");
  }
  await call(family, "updateEmergencyCard", input);
  assert.equal(await access(family, cardPath, "PATCH"), 403);
  const row = (await db.doc(cardPath).get()).data();
  assert.deepEqual(row.seven_day_summary, before);
  assert.equal(row.verification_status, "caregiver_reported");
  assert.equal(row.nik, undefined);
  const card = (await session(family)).elders.find((e) => e.id === "elder_1").card;
  assert.deepEqual(card.medications, input.medications);
  assert.equal(card.seven_day_summary.length, 7);
});

test("Assigned nurse receives a limited, dated snapshot. Duplicate replies and early closure are blocked", async () => {
  const { complaint_id } = await call(family, "submitComplaint", {
    elder_id: "elder_1",
    submission_id: "stage4",
    category: "other",
    onset_label: "Today",
    symptom_summary: "Family requested contact.",
  });
  const input = { complaint_id, reason: "The family would like to coordinate a visit." };
  await call(kader, "referComplaint", input, "FAILED_PRECONDITION");
  await call(kader, "followUpComplaint", { complaint_id, notes: "Contacted the family.", home_visit: false });
  await call(family, "referComplaint", input, "PERMISSION_DENIED");
  await Promise.all([1, 2].map(() => call(kader, "referComplaint", { ...input, nurse_uid: "other" })));
  const ref = db.doc("complaints/" + complaint_id);
  const member = await session(nurse);
  assert.deepEqual(member.elders, []);
  assert.equal(member.complaints, undefined);
  const assigned = member.referrals.find((r) => r.id === complaint_id);
  assert.equal(assigned.context.reason, input.reason);
  assert.deepEqual(
    assigned.context.history.map((x) => x.date_key),
    week(jakartaDateKey()),
  );
  assert.equal(assigned.context.history[0].status, "missed");
  assert.deepEqual(assigned.context.allergies, ["Demo allergy"]);
  assert.deepEqual(assigned.context.medications, ["Example item"]);
  for (const key of [
    "address",
    "phone",
    "contact_phone",
    "care_contacts",
    "elder_id",
    "reporter_name",
    "submitted_by_name",
  ])
    assert.ok(!JSON.stringify(assigned).includes('"' + key + '"'));
  assert.equal(await access(nurse, ref.path), 403);
  assert.equal(await access(nurse, cardPath), 403);
  const reply = { complaint_id, reply: "schedule" };
  await ref.update({ nurse_uid: "other" });
  assert.ok(!(await session(nurse)).referrals.some((r) => r.id === complaint_id));
  await call(nurse, "replyToReferral", reply, "PERMISSION_DENIED");
  await ref.update({ nurse_uid: "nurse1" });
  await call(
    kader,
    "resolveComplaint",
    { complaint_id, notes: "Too early to close." },
    "FAILED_PRECONDITION",
  );
  await call(kader, "replyToReferral", reply, "PERMISSION_DENIED");
  await call(nurse, "replyToReferral", { ...reply, reply: "custom" }, "INVALID_ARGUMENT");
  await Promise.all([1, 2].map(() => call(nurse, "replyToReferral", reply)));
  await call(nurse, "replyToReferral", { ...reply, reply: "update" }, "FAILED_PRECONDITION");
  for (const token of [kader, family]) {
    const summary = (await session(token)).complaints.find((r) => r.id === complaint_id);
    assert.equal(summary.status, "puskesmas_reply");
    assert.match(summary.timeline.at(-1).note, /visit time/);
    assert.equal(summary.referral_context, undefined);
  }
  const close = { complaint_id, notes: "Family confirmed a visit." };
  await call(nurse, "resolveComplaint", close, "PERMISSION_DENIED");
  await call(kader, "resolveComplaint", close);
  assert.ok(!(await session(nurse)).referrals.some((r) => r.id === complaint_id));
  assert.deepEqual(
    (await ref.get()).get("timeline").map((r) => r.status),
    ["submitted", "pending_review", "follow_up", "referred_to_nurse", "puskesmas_reply", "resolved"],
  );
});

test("Identity checks precede invitation. Declining leaves verification and the directory unchanged", async () => {
  const token = await login("+628111000008");
  await call(token, "activateMyAccount", consent);
  const ref = db.doc("users/neighbor2");
  const invite = { uid: "neighbor2", elder_id: "elder_18" };
  await ref.update({ verification_status: "pending" });
  await call(kader, "sendVolunteerInvitation", invite, "FAILED_PRECONDITION");
  await call(kader, "verifyVolunteer", invite, "INVALID_ARGUMENT");
  const checks = { uid: "neighbor2", identity_checked: true, relationship_checked: true };
  await call(family, "verifyVolunteer", checks, "PERMISSION_DENIED");
  await call(kader, "verifyVolunteer", checks);
  const { invitation_id } = await call(kader, "sendVolunteerInvitation", invite);
  const view = await session(token);
  assert.deepEqual(Object.keys(view.invitations[0]).sort(), ["duties", "elder_name", "id", "inviter"]);
  assert.equal(view.elders.length, 2);
  assert.equal(await access(token, "elders/elder_18/emergency_cards/current"), 403);
  assert.equal(await access(neighbor, "volunteer_invitations/" + invitation_id), 403);
  await call(
    neighbor,
    "respondVolunteerInvitation",
    { invitation_id, response: "accept" },
    "PERMISSION_DENIED",
  );
  await call(token, "respondVolunteerInvitation", { invitation_id, response: "decline" });
  await call(
    token,
    "respondVolunteerInvitation",
    { invitation_id, response: "accept" },
    "FAILED_PRECONDITION",
  );
  assert.equal((await ref.get()).get("verification_status"), "verified");
  assert.equal((await session(token)).elders.length, 2);
});

test("Concurrent invitations for the same senior reserve only one pending assignment", async () => {
  const senior = db.doc("elders/elder_3");
  const send = (uid) =>
    post(functions + "/sendVolunteerInvitation", { data: { uid, elder_id: "elder_3" } }, kader);
  assert.equal((await send("neighbor1")).error?.status, "FAILED_PRECONDITION");
  await senior.update({ lives_alone: true });
  const results = await Promise.all([send("neighbor1"), send("neighbor2")]);
  assert.equal(results.filter((x) => x.result?.invitation_id).length, 1);
  assert.equal(results.filter((x) => x.error?.status === "FAILED_PRECONDITION").length, 1);
  const pending = (await session(kader)).invitations.filter((i) => i.elder_id === "elder_3");
  assert.equal(pending.length, 1);
  const retry = await send(pending[0].volunteer_uid);
  assert.equal(retry.result.invitation_id, pending[0].id);
  await call(kader, "cancelVolunteerInvitation", { invitation_id: pending[0].id });
  const next = await send("neighbor1");
  await senior.update({ lives_alone: false });
  const decline = { invitation_id: next.result.invitation_id };
  await call(neighbor, "respondVolunteerInvitation", { ...decline, response: "accept" }, "FAILED_PRECONDITION");
  await call(neighbor, "respondVolunteerInvitation", { ...decline, response: "decline" });
});

test("Two invitations at 2/3 can only add one link. Unlink releases exactly one slot", async () => {
  await db.doc("elders/elder_2").update({ lives_alone: true });
  await db.doc("elders/elder_3").update({ lives_alone: true });
  const invite = (id) => call(kader, "sendVolunteerInvitation", { uid: "neighbor1", elder_id: id });
  const requests = await Promise.all(["elder_18", "elder_2"].map(invite));
  const response = (i) => ({ invitation_id: requests[i].invitation_id, response: "accept" });
  const results = await Promise.all(
    [0, 1].map((i) => post(functions + "/respondVolunteerInvitation", { data: response(i) }, neighbor)),
  );
  assert.equal(results.filter((x) => x.result?.status === "accepted").length, 1);
  assert.equal(results.filter((x) => x.error?.status === "FAILED_PRECONDITION").length, 1);
  const winner = results.findIndex((x) => x.result);
  const elder_id = ["elder_18", "elder_2"][winner];
  const account = db.doc("users/neighbor1");
  assert.equal((await account.get()).get("assigned_elder_count"), 3);
  assert.equal((await session(neighbor)).elders.length, 3);
  await call(neighbor, "respondVolunteerInvitation", response(1 - winner), "FAILED_PRECONDITION");
  await call(
    kader,
    "sendVolunteerInvitation",
    { uid: "neighbor1", elder_id: "elder_3" },
    "FAILED_PRECONDITION",
  );
  const remove = { uid: "neighbor1", elder_id };
  await call(kader, "unlinkVolunteer", remove);
  await call(kader, "unlinkVolunteer", remove, "FAILED_PRECONDITION");
  assert.equal((await account.get()).get("assigned_elder_count"), 2);
  assert.equal(await access(neighbor, "elders/" + elder_id), 403);
  assert.equal(await access(neighbor, "elders/" + elder_id + "/emergency_cards/current"), 403);
  await call(kader, "cancelVolunteerInvitation", response(1 - winner));
  assert.equal((await session(neighbor)).invitations.length, 0);
  assert.equal(await access(neighbor, "sync_hints/family1"), 403);
});

test("Only an authorized demo Kader can reset fixtures, and only with confirmation", async () => {
  const current = await session(kader);
  await call(family, "resetDemoSeed", { confirmed: true }, "PERMISSION_DENIED");
  if (!current.allow_reset) {
    await call(kader, "resetDemoSeed", { confirmed: true }, "PERMISSION_DENIED");
    assert.notEqual(process.env.DEMO_MODE, "true");
    return;
  }
  await call(kader, "resetDemoSeed", {}, "FAILED_PRECONDITION");
  await call(kader, "resetDemoSeed", { confirmed: true });
  const restored = await session(kader);
  assert.equal(restored.elders.length, 18);
  assert.equal(restored.alerts.length, 0);
  assert.deepEqual(restored.complaints.map((x) => x.status).sort(), ["pending_review", "referred_to_nurse"]);
  assert.equal(restored.invitations.length, 1);
  assert.equal((await session(neighbor)).invitations.length, 1);
  assert.equal((await session(nurse)).referrals[0].context.history.length, 7);
  const sweep = await call(kader, "triggerDemoMissedCheckSweep");
  assert.equal(sweep.p1, 2);
  assert.equal(sweep.p2, 1);
  assert.equal((await db.collection("danger_signs_ref").get()).size, 6);
  const sign = (await db.doc("danger_signs_ref/DS01").get()).data();
  assert.equal(sign.display_order, 1);
  assert.ok(sign.label_id && sign.label_en);
  assert.match(sign.kemenkes_ref, /^Pending/);
  assert.equal(await access(family, "danger_signs_ref/DS01"), 200);
  assert.equal(await access(family, "danger_signs_ref/DS01", "PATCH"), 403);
});

test("Reset clears pilot reminders and alert deliveries without touching unrelated records", async (t) => {
  const actor = await activate("+628111000003");
  const parent = await activate("+628111000001");
  if (!(await session(actor)).allow_reset) return t.skip("Demo reset disabled");
  const { runJob } = require("../lib/jobs/schedule");
  const notifications = db.collection("demo_notifications");
  const outside = notifications.doc("reset_test_outside");
  const unrelated = notifications.doc("reset_test_other");
  t.after(async () => Promise.all([outside.delete(), unrelated.delete()]));
  await outside.set({ recipient: "outside_pilot", simulated: true });
  await unrelated.set({ recipient: "family1", simulated: false });
  await call(actor, "resetDemoSeed", { confirmed: true });
  await runJob(db, "morning", new Date());
  assert.equal((await session(parent)).reminder, true);
  await call(actor, "triggerDemoMissedCheckSweep");
  await runJob(db, "retry", new Date());
  const alert = (await session(actor)).alerts.find((a) => a.elder_id === "elder_1");
  assert.equal(alert.push_status, "accepted");
  const delivery = notifications.doc(alert.id);
  assert.equal((await delivery.get()).exists, true);
  await call(actor, "resetDemoSeed", { confirmed: true });
  assert.equal((await session(parent)).reminder, false);
  assert.equal((await delivery.get()).exists, false);
  assert.equal((await outside.get()).exists, true);
  assert.equal((await unrelated.get()).exists, true);
});
