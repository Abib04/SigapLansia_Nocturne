const {test} = require("node:test");
const assert = require("node:assert/strict");
const {phoneNumber, elderFields, caregiverFields} = require("../lib/domain");

test("Indonesian mobile numbers have one representation", () => {
  for (const phone of ["0811 1000-001", "8111000001", "628111000001", "+628111000001"]) {
    assert.equal(phoneNumber(phone), "+628111000001");
  }
  for (const phone of ["081", "+128111000001", "0811ABC0000", null]) assert.throws(() => phoneNumber(phone));
});

test("Caregivers cannot request staff claims, bypass an invitation or omit a family link", () => {
  const input = {name: "Test", phone: "08111000001"};
  for (const type of ["cadre", "nurse_simulated", "family"]) assert.throws(() => caregiverFields({...input, type}));
  assert.throws(() => caregiverFields({...input, type: "neighbor", elder_id: "elder_1"}));
  assert.equal(caregiverFields({...input, type: "neighbor", role: "cadre"}).role, "neighbor");
});

test("The elder form accepts only operational fields", () => {
  const row = {full_name: "Test", age: 77, address: "Gedongkiwo", gender: "female", lives_alone: true};
  assert.deepEqual(elderFields({...row, diagnosis: "ignored", assigned_caregiver_uid: "x"}), row);
  assert.throws(() => elderFields({...row, age: -1}));
  assert.throws(() => elderFields({...row, lives_alone: "yes"}));
});
