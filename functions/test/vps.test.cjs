const {test} = require('node:test');
const assert = require('node:assert/strict');
const {getApps} = require('firebase-admin/app');
const {startVps, isVps, project} = require('../lib/vps/runtime');
const {webOrigins} = require('../lib/vps/http');

test('VPS startup fails closed when project or emulator settings are mixed', () => {
  const previous = process.env;
  try {
    process.env = {GCLOUD_PROJECT:project,FIREBASE_AUTH_EMULATOR_HOST:'127.0.0.1:19199',
      GOOGLE_APPLICATION_CREDENTIALS:__filename};
    assert.throws(() => startVps(), /Invalid VPS/);
    assert.throws(() => startVps(true), /isolated/);
    process.env = {GCLOUD_PROJECT:project};
    assert.throws(() => startVps(), /Invalid VPS/);
    process.env = {GCLOUD_PROJECT:'demo-sigaplansia',GOOGLE_APPLICATION_CREDENTIALS:__filename};
    assert.throws(() => startVps(), /Invalid VPS/);
    assert.equal(isVps(),false);
    assert.equal(getApps().length,0);
  } finally { process.env = previous; }
});

test('Web origins must be explicit HTTPS origins', () => {
  assert.equal(webOrigins().size,0);
  assert.deepEqual([...webOrigins('https://one.example.org, https://two.example.org')],
    ['https://one.example.org','https://two.example.org']);
  for (const value of ['*','http://one.example.org','https://one.example.org/path','https://user@one.example.org']) {
    assert.throws(() => webOrigins(value));
  }
});
