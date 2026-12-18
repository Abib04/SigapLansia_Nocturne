const {test} = require("node:test");
const assert = require("node:assert/strict");
const {phoneNumber, elderFields, caregiverFields} = require("../lib/domain");

test("Birth dates use completed WIB years and never trust a supplied age", () => {
  const row = {full_name:"Test", gender:"female", lives_alone:true,
    location:"RW 09", address:"Jalan A", birth_date:"1952-05-14", age:1};
  assert.equal(elderFields(row, "2026-05-13").age, 73);
  assert.equal(elderFields(row, "2026-05-14").age, 74);
  assert.equal(elderFields({...row, birth_date:"1952-02-29"}, "2026-03-01").age, 74);
  for (const birth_date of ["1953-02-29", "1952-04-31", "04/03/1952", "2027-01-01", "1900-02-03", null]) {
    assert.throws(() => elderFields({...row, birth_date}, "2026-05-14"));
  }
  assert.throws(() => elderFields({...row, location:" "}, "2026-05-14"));
});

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
