const {test} = require('node:test');
const assert = require('node:assert/strict');
const {Timestamp} = require('firebase-admin/firestore');
const {startVps} = require('../lib/vps/runtime');

// No Firebase credentials, network clients or real tokens are used by these tests.
Object.assign(process.env, {
  GCLOUD_PROJECT:'demo-sigaplansia-vps',
  FIREBASE_AUTH_EMULATOR_HOST:'127.0.0.1:19199',
  FIRESTORE_EMULATOR_HOST:'127.0.0.1:18080',
});
startVps(true);
const {area} = require('../lib/domain');
const {queueOutcome, queueReminder, deliverNotifications} = require('../lib/engines/caregiverPush');
const {pushDispatch} = require('../lib/vps/push');

// A single worker over synthetic rows. The integration suite exercises real
// Firestore transactions, overlapping workers and the API's access checks.
function fixture() {
  const member = {account_status:'active',consent_accepted_at:Timestamp.now(),posyandu_id:area};
  const elder = {active:true,posyandu_id:area,assigned_caregiver_uid:'family',assigned_volunteer_uid:'neighbor'};
  const rows = new Map([
    ['users/family',{...member,role:'family'}],
    ['users/neighbor',{...member,role:'neighbor',verification_status:'verified'}],
    ['elders/one',elder],
    ['push_devices/first',{uid:'family',token:'fake-family'}],
    ['push_devices/second',{uid:'neighbor',token:'fake-neighbor'}],
  ]);
  function doc(path) {
    const ref = {path,id:path.split('/')[1]};
    ref.get = () => ({ref,exists:rows.has(path),data:()=>rows.get(path),get:key=>rows.get(path)?.[key]});
    return ref;
  }
  const tx = {
    get:ref=>ref.get(),getAll:(...refs)=>refs.map(ref=>ref.get()),
    create(ref,data) { assert.equal(rows.has(ref.path),false); rows.set(ref.path,data); },
    update(ref,data) { rows.set(ref.path,{...rows.get(ref.path),...data}); },
  };
  const db = {
    doc,runTransaction:fn=>fn(tx),
    collection:name=>({
      doc:id=>doc(name+'/'+id),
      where(field,op,value) {
        assert.equal(op,'==');
        const docs = [...rows].filter(([key,row])=>key.startsWith(name+'/') && row[field] === value)
          .map(([key])=>doc(key).get());
        const query = {get:()=>({docs,empty:!docs.length,size:docs.length}),limit:()=>query};
        return query;
      },
    }),
  };
  return {db,tx,elder,rows};
}

test('morning job recovers after FCM failure without re-sending an accepted reminder', async () => {
  const {db,rows} = fixture();
  let time = Date.parse('2030-03-01T08:30:00+07:00');
  const attempts = [];
  const send = pushDispatch(db,async m=>{
    attempts.push(m);
    if (attempts.length === 1) throw new Error('simulated offline');
    return 'ok';
  });
  for (let i=0;i<3;i++) {
    await queueReminder(db,'family','2030-03-01',['one']);
    await deliverNotifications(db,send,()=>time);
    time += 300000;
  }
  assert.equal(attempts.length,2);
  assert.equal(attempts[1].android.notification.tag,'reminder');
  for (const {android} of attempts) {
    assert.equal(android.priority, 'high');
    assert.equal(android.notification.channelId, 'sigaplansia_care');
    assert.equal(android.notification.priority, 'high');
    assert.equal(android.notification.defaultSound, true);
    assert.equal(android.notification.defaultVibrateTimings, true);
  }
  assert.equal(rows.get('notifications/reminder_family_2030-03-01').push_status,'accepted');
});

test('follow-up results reach both assigned Caregiver types and exclude patient details', async () => {
  const {db,tx,elder} = fixture();
  const sent = [];
  const send = pushDispatch(db,async m=>{ sent.push(m); return 'ok'; });
  for (const kind of ['completed','escalated','contact','report','closed']) {
    queueOutcome(db,tx,kind,'private-source','one',{...elder,full_name:'Private name'});
  }
  await deliverNotifications(db,send);
  await deliverNotifications(db,send);
  for (const role of ['family','neighbor']) {
    const messages = sent.filter(m=>m.token==='fake-'+role);
    assert.equal(messages.length,5);
    assert.equal(new Set(messages.map(m=>m.android.notification.tag)).size,5);
    assert.equal(new Set(messages.map(m=>m.notification.body)).size,5);
  }
  assert.doesNotMatch(JSON.stringify(sent),/private|posyandu|assigned_|symptom/i);
});

test('different Posyandu, paused, unverified, withdrawn consent and removed links block results', async () => {
  for (const change of [{posyandu_id:'other'},{account_status:'paused'},{verification_status:'pending'},
    {consent_accepted_at:null}]) {
    const {db,tx,elder,rows} = fixture();
    queueOutcome(db,tx,'completed','alert','one',elder);
    elder.assigned_caregiver_uid = null;
    Object.assign(rows.get('users/neighbor'),change);
    let calls = 0;
    await deliverNotifications(db,async ()=>{calls++;return {accepted:true};});
    assert.equal(calls,0);
    const states = [...rows.values()].filter(row=>row.kind).map(row=>row.push_status);
    assert.deepEqual(states,['cancelled','cancelled']);
  }
});

test('an unexpired lease blocks a second worker, an abandoned lease recovers within the same budget', async () => {
  const {db,tx,elder,rows} = fixture();
  queueOutcome(db,tx,'completed','alert','one',{...elder,assigned_volunteer_uid:null});
  const key = [...rows.keys()].find(key=>key.startsWith('notifications/'));
  const now = Date.now();
  Object.assign(rows.get(key),{push_status:'sending',push_attempts:1,claim_expires_at:Timestamp.fromMillis(now+120000)});
  let calls = 0;
  const send = async ()=>{calls++;return {accepted:true};};
  await deliverNotifications(db,send,()=>now);
  assert.equal(calls,0);
  await deliverNotifications(db,send,()=>now+300000);
  assert.equal(calls,1);
  assert.equal(rows.get(key).push_attempts,2);
});
