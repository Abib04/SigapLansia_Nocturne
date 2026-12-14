const assert = require("node:assert/strict");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {requireDemo, demoProject, area} = require("../lib/domain");

requireDemo();
initializeApp({projectId: demoProject});
const db = getFirestore();
const auth = "http://127.0.0.1:9099";
const functions = `http://127.0.0.1:5001/${demoProject}/us-central1`;
const documents = `http://127.0.0.1:8080/v1/projects/${demoProject}/databases/(default)/documents`;
const consent = {confirmed: true, consent: true};

async function post(url, body, token) {
  const headers = {"Content-Type": "application/json"};
  if (token) headers.Authorization = "Bearer " + token;
  const response = await fetch(url, {method: "POST", headers, body: JSON.stringify(body)});
  return response.json();
}

async function login(phoneNumber) {
  const identity = auth + "/identitytoolkit.googleapis.com/v1/accounts:";
  const {sessionInfo} = await post(identity + "sendVerificationCode?key=demo", {phoneNumber});
  assert.ok(sessionInfo, "Expected emulator verification session");
  const codes = await (await fetch(`${auth}/emulator/v1/projects/${demoProject}/verificationCodes`)).json();
  const match = codes.verificationCodes.find(item => item.sessionInfo === sessionInfo);
  assert.ok(match, "Expected local verification code");
  const login = await post(identity + "signInWithPhoneNumber?key=demo", {sessionInfo, code: match.code});
  assert.ok(login.idToken, "Expected authenticated user");
  return login.idToken;
}

async function call(token, name, data = {}, expected = null) {
  const response = await post(functions + "/" + name, {data}, token);
  assert.equal(response.error?.status ?? null, expected, name + " " + (response.error?.message ?? ""));
  return response.result;
}

async function access(token, path, method = "GET") {
  const headers = {"Content-Type": "application/json"};
  if (token) headers.Authorization = "Bearer " + token;
  return (await fetch(documents + "/" + path, {headers, method, body: method === "PATCH" ? '{"fields":{}}' : undefined})).status;
}

module.exports = {db, area, consent, login, call, access, post, functions};
