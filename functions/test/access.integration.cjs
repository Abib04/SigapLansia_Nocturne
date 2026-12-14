const {test} = require("node:test");
const assert = require("node:assert/strict");
const {db, area, consent, login, call, access, post, functions} = require("./emulator.cjs");

test("OTP, consent, linked records and direct Firestore permissions", async () => {
  await call(null, "getSession", {}, "UNAUTHENTICATED");
  const family = await login("+628111000001");
  assert.deepEqual((await call(family, "getSession")).elders, []);
  assert.equal(await access(family, "elders/elder_1"), 403);
  await call(family, "activateMyAccount", {confirmed: true}, "FAILED_PRECONDITION");
  await call(family, "activateMyAccount", {...consent, uid: "cadre1"});
  const session = await call(family, "getSession");
  assert.ok(session.elders.some(elder => elder.id === "elder_1"));
  assert.ok(!session.elders.some(elder => elder.id === "elder_3"));
  assert.equal(await access(null, "elders/elder_1"), 403);
  assert.equal(await access(family, "elders/elder_1"), 200);
  assert.equal(await access(family, "elders/elder_3"), 403);
  assert.equal(await access(family, "users/family1", "PATCH"), 403);
  await call(family, "saveElder", {}, "PERMISSION_DENIED");
  await call(family, "registerCaregiver", {}, "PERMISSION_DENIED");
  const profile = db.doc("users/family1");
  for (const patch of [{account_status: "disabled"}, {posyandu_id: "outside"}, {role: "cadre"}]) {
    await profile.update(patch);
    await call(family, "getSession", {}, "PERMISSION_DENIED");
    await profile.update({account_status: "active", posyandu_id: area, role: "family"});
  }
});

test("Only assigned and verified neighbors see seniors. Simulated nurses have no directory", async () => {
  const neighbor = await login("+628111000002");
  await call(neighbor, "activateMyAccount", consent);
  assert.equal((await call(neighbor, "getSession")).elders.length, 2);
  await db.doc("users/neighbor1").update({verification_status: "pending"});
  assert.deepEqual((await call(neighbor, "getSession")).elders, []);
  assert.equal(await access(neighbor, "elders/elder_14"), 403);
  await db.doc("users/neighbor1").update({verification_status: "verified"});
  const nurse = await login("+628111000004");
  await call(nurse, "activateMyAccount", consent);
  assert.deepEqual((await call(nurse, "getSession")).elders, []);
  assert.equal(await access(nurse, "elders/elder_1"), 403);
  await call(nurse, "linkFamily", {}, "PERMISSION_DENIED");
});

test("Cadres register only Caregivers, handle duplicates, and cannot overwrite a concurrent link", async () => {
  const cadre = await login("+628111000003");
  await call(cadre, "saveElder", {}, "PERMISSION_DENIED");
  await call(cadre, "activateMyAccount", consent);
  assert.equal((await call(cadre, "getSession")).elders.length, 18);
  assert.equal(await access(cadre, "elders/elder_1", "PATCH"), 403);
  const sample = {full_name: "Test", age: 71, gender: "male", address: "Gedongkiwo",
    lives_alone: true, latitude: -7.81, longitude: 110.35, diagnosis: "ignored"};
  const {id} = await call(cadre, "saveElder", sample);
  await call(cadre, "saveElder", {...sample, age: 72, elder_id: id});
  const elder = await db.doc("elders/" + id).get();
  assert.equal(elder.get("age"), 72);
  assert.equal(elder.get("diagnosis"), undefined);
  await db.doc("elders/" + id).update({posyandu_id: "other"});
  await call(cadre, "saveElder", {...sample, elder_id: id}, "PERMISSION_DENIED");
  await db.doc("elders/" + id).update({posyandu_id: area});
  const family = {name: "New family", phone: "+628111000011", type: "family", relationship: "Child", elder_id: id};
  await call(await login(family.phone), "getSession", {}, "PERMISSION_DENIED");
  await call(cadre, "registerCaregiver", {...family, type: "cadre"}, "INVALID_ARGUMENT");
  await call(cadre, "registerCaregiver", family);
  await call(cadre, "registerCaregiver", {...family, phone: "08111000011"}, "ALREADY_EXISTS");
  const user = await login(family.phone);
  await call(user, "activateMyAccount", consent);
  assert.deepEqual((await call(user, "getSession")).elders.map(item => item.id), [id]);
  const other = await login("+628111000005");
  await call(other, "activateMyAccount", consent);
  const links = await Promise.all([cadre, other].map((token, index) => post(functions + "/linkFamily",
    {data: {uid: "family" + (index + 1), relationship: "Child", elder_id: "elder_18"}}, token)));
  assert.equal(links.filter(item => item.result?.linked).length, 1);
  assert.equal(links.filter(item => item.error?.status === "ALREADY_EXISTS").length, 1);
  const neighbor = {name: "New neighbor", phone: "+628111000012", type: "neighbor"};
  await call(cadre, "registerCaregiver", neighbor);
  const pending = await login(neighbor.phone);
  await call(pending, "activateMyAccount", consent);
  const session = await call(pending, "getSession");
  assert.equal(session.profile.verified, false);
  assert.deepEqual(session.elders, []);
});
