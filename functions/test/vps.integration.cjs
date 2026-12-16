const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const {once} = require('node:events');
const {startVps} = require('../lib/vps/runtime');
startVps(true);
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {requireDemo} = require('../lib/domain');
const {apiServer, webOrigins} = require('../lib/vps/http');
const {routes} = require('../lib/vps/routes');
const {provision} = require('../lib/vps/provision');
const {pushDispatch} = require('../lib/vps/push');
const {runJob} = require('../lib/jobs/schedule');
const {scheduler} = require('../lib/vps/clock');
const {jakartaDateKey} = require('../lib/engines/sevenDaySummary');
const db = getFirestore();
const server = apiServer(routes, webOrigins('https://demo.example.org'));
const auth = 'http://127.0.0.1:19199';
const phones = {SIGAP_FAMILY_PHONE:'+16505550101', SIGAP_NEIGHBOR_PHONE:'+16505550102',
  SIGAP_KADER_PHONE:'+16505550103', SIGAP_PUSKESMAS_PHONE:'+16505550104'};
let base, family, cadre, neighbor, nurse;
const post = async (url, body) => (await fetch(url, {
  method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(body),
})).json();
async function login(phoneNumber) {
  const accounts = auth + '/identitytoolkit.googleapis.com/v1/accounts:';
  const {sessionInfo} = await post(accounts+'sendVerificationCode?key=demo', {phoneNumber});
  const codes = await (await fetch(auth+'/emulator/v1/projects/demo-sigaplansia-vps/verificationCodes')).json();
  const match = codes.verificationCodes.find(item => item.sessionInfo === sessionInfo);
  assert.ok(match, 'Expected an isolated emulator verification session');
  const user = await post(accounts+'signInWithPhoneNumber?key=demo', {sessionInfo,code:match.code});
  assert.ok(user.idToken, 'Expected a local user');
  return user.idToken;
}
async function call(token, name, data = {}, expected = 200) {
  const headers = {'Content-Type':'application/json'};
  if (token) headers.Authorization = 'Bearer ' + token;
  const res = await fetch(base+'/v1/'+name, {method:'POST', headers, body:JSON.stringify({data})});
  const body = await res.json();
  assert.equal(res.status,expected,name+' '+(body.error?.message ?? ''));
  return body.result ?? body.error;
}
before(async () => {
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  base = 'http://127.0.0.1:'+server.address().port;
  await provision({SIGAP_FAMILY_PHONE:phones.SIGAP_FAMILY_PHONE});
  await provision(phones);
  [family,neighbor,cadre,nurse] = await Promise.all(Object.values(phones).map(login));
});
after(async () => {
  server.close();
  server.closeAllConnections();
  await db.terminate();
});

test('loopback API, CORS, credential checks and separation from demo tools', async () => {
  assert.equal((await fetch(base+'/healthz')).status,200);
  assert.throws(() => requireDemo());
  for (const route of ['resetDemoSeed','triggerDemoMissedCheckSweep','provision','runJob']) {
    await call(cadre,route,{},404);
  }
  await call(null,'getSession',{},401);
  await call('invalid','getSession',{},401);
  await call(family,'getSession',[],400);
  await call(await login('+16505550109'),'getSession',{},403);
  for (const [origin,status] of [['https://demo.example.org',204],['https://other.example.org',403]]) {
    const r = await fetch(base+'/v1/getSession', {method:'OPTIONS',headers:{Origin:origin}});
    assert.equal(r.status,status);
  }
  const direct = await fetch('http://127.0.0.1:18080/v1/projects/demo-sigaplansia-vps/databases/(default)/documents/elders/pilot_family',
    {headers:{Authorization:'Bearer '+family}});
  assert.equal(direct.status,403);
});

test('consent, operator provisioning, role scoping and cheap session refresh', async () => {
  const before = await call(family,'getSession');
  assert.equal(before.profile.active,false);
  assert.equal(before.elders.length,0);
  const device = {enabled:true,token:'synthetic-device-before-activation-0000'};
  await call(cadre,'updatePushDevice',device,403);
  await call(family,'activateMyAccount',{confirmed:true},400);
  for (const token of [family,cadre,neighbor,nurse]) {
    await call(token,'activateMyAccount',{confirmed:true,consent:true});
  }
  await provision(phones);
  await call(neighbor,'updatePushDevice',device,403);
  await assert.rejects(provision({SIGAP_KADER_PHONE:phones.SIGAP_FAMILY_PHONE}));
  const {elders,revision} = await call(family,'getSession');
  assert.deepEqual(elders.map(e=>e.id),['pilot_family']);
  assert.equal((await call(family,'getSession',{if_revision:revision})).unchanged,true);
  const dashboard = await call(cadre,'getSession');
  assert.equal(dashboard.elders.length,2);
  assert.equal(dashboard.allow_demo,false);
  assert.equal(dashboard.allow_reset,false);
  await call(family,'saveElder',{role:'cadre'},403);
  await call(family,'registerCaregiver',{role:'cadre'},403);
  assert.equal((await call(nurse,'getSession')).elders.length,0);
});

test('atomic Daily Check and seven-day summary, replay and concurrent writes', async () => {
  const input = {elder_id:'pilot_family', submission_id:'attempt1', date_key:jakartaDateKey(),
    medication_taken:true, nutrition_status:'ate_well', daily_condition:'normal'};
  await call(family,'submitDailyCheck',{...input,elder_id:'pilot_alone'},403);
  await call(neighbor,'submitDailyCheck',input,403);
  const results = await Promise.all(['first','second'].map(submission_id =>
    call(family,'submitDailyCheck',{...input,submission_id})));
  assert.deepEqual(results.map(r=>r.duplicate).sort(),[false,true]);
  const summary = (await db.doc('elders/pilot_family/emergency_cards/current').get()).get('seven_day_summary');
  assert.equal(summary.length,7);
  assert.equal(summary[0].status,'normal');
});

test('pending neighbor requires verification and invitation before check access', async () => {
  const uid = (await call(neighbor,'getSession')).profile.uid;
  const elder_id = 'pilot_alone';
  await call(cadre,'verifyVolunteer',{uid,identity_checked:true,relationship_checked:true});
  const {invitation_id} = await call(cadre,'sendVolunteerInvitation',{uid,elder_id});
  await call(neighbor,'respondVolunteerInvitation',{invitation_id,response:'accept'});
  assert.equal((await call(neighbor,'getSession')).elders[0].id,elder_id);
});

test('reminders, missed sweep, mocked push, retry and claim ownership', async () => {
  const messages = [];
  const dispatch = pushDispatch(db, async ({notification}) => { messages.push(notification.body);return 'fake'; });
  const device = {enabled:true,token:'synthetic-device-token-padding-123456'};
  await call(cadre,'updatePushDevice',device);
  await runJob(db,'morning',new Date(),dispatch);
  assert.equal((await call(neighbor,'getSession')).reminder,true);
  for (const job of ['sweep','sweep','retry','retry']) await runJob(db,job,new Date(),dispatch);
  const {alerts} = await call(cadre,'getSession');
  assert.equal(alerts.length,1);
  assert.equal(alerts[0].priority_rank,'P1');
  assert.equal(alerts[0].push_status,'accepted');
  assert.equal(messages.length,1);
  await call(cadre,'updatePushDevice',{...device,enabled:false});
  const alert_id = alerts[0].id;
  await call(family,'acknowledgeMissedAlert',{alert_id},403);
  await call(cadre,'acknowledgeMissedAlert',{alert_id});
  await call(cadre,'resolveMissedAlert',{alert_id,submission_id:'done',outcome:'resolved_safe',
    follow_up_method:'phone_call',follow_up_notes:'Synthetic coordination note.'});
});

test('late Kader registration retries only eligible open alerts, without resetting attempts', async () => {
  const {profile,revision}=await call(cadre,'getSession');
  const tpl=(await db.collection('alerts').limit(1).get()).docs[0].data();
  const fixtures=[
    {cadre_uid:null,last_push_error:'permanent'},
    {cadre_uid:profile.uid,last_push_error:'no-device'},
    {cadre_uid:'another-cadre'},
    {cadre_uid:profile.uid,last_push_error:'permanent'},
    {push_attempts:3},
    {status:'acknowledged'},
    {expires_at:Timestamp.fromMillis(0)},
    {posyandu_id:'other'},
    {elder_id:'not-assigned'},
    {push_status:'accepted'},
  ];
  const refs=fixtures.map((_,index)=>db.doc('alerts/late_'+index));
  const device={enabled:true,token:'synthetic-late-registration-token-0000'};
  const messages=[];
  const send=pushDispatch(db,async m=>{messages.push(m);return 'accepted';});
  assert.equal((await send('missed',profile.uid,'Generic')).reason,'no-device');
  try {
    await Promise.all(refs.map((ref,i)=>ref.create({...tpl,status:'open',resolved:false,
      cadre_uid:null,push_status:'failed',push_attempts:1,expires_at:Timestamp.fromMillis(Date.now()+60000),
      ...fixtures[i]})));
    await call(family,'updatePushDevice',device);
    assert.equal((await refs[0].get()).get('push_status'),'failed');
    await call(cadre,'updatePushDevice',device);
    await call(family,'updatePushDevice',{...device,enabled:false});
    assert.notEqual((await call(cadre,'getSession',{if_revision:revision})).unchanged,true);
    const rows=await db.getAll(...refs);
    assert.deepEqual(rows.filter(r=>r.get('push_status')==='pending').map(r=>r.id),['late_0','late_1']);
    assert.equal(rows[0].get('cadre_uid'),profile.uid);
    assert.equal(rows[0].get('push_attempts'),1);
    await Promise.all([1,2].map(()=>runJob(db,'retry',new Date(),send)));
    assert.equal(messages.length,2);
    assert.equal(messages[0].token,device.token);
    assert.equal(messages[0].notification.body,'A check needs follow-up. Open SigapLansia.');
    assert.equal((await refs[0].get()).get('push_attempts'),2);
    await call(cadre,'updatePushDevice',device);
    assert.equal((await refs[0].get()).get('push_status'),'accepted');
  } finally {
    await call(cadre,'updatePushDevice',{...device,enabled:false});
    await Promise.all(refs.map(r=>r.delete()));
  }
});

test('family-reported card changes reach Kader only through an authorized refresh', async () => {
  const {revision}=await call(cadre,'getSession');
  const card={elder_id:'pilot_family',blood_type:'Unknown',conditions:[],allergies:['Synthetic example'],medications:[]};
  for(const actor of [neighbor,cadre,nurse]) await call(actor,'updateEmergencyCard',card,403);
  await call(family,'updateEmergencyCard',{...card,seven_day_summary:[]},400);
  await call(family,'updateEmergencyCard',card);
  const updated=await call(cadre,'getSession',{if_revision:revision});
  const saved=updated.elders.find(e=>e.id===card.elder_id).card;
  assert.deepEqual(saved.allergies,card.allergies);
  assert.equal(saved.seven_day_summary.length,7);
  assert.equal(saved.seven_day_summary[0].status,'normal');
  assert.equal((await call(neighbor,'getSession')).elders.some(e=>e.id===card.elder_id),false);
});

test('family report, Kader referral, simulated nurse response and closure', async () => {
  const {complaint_id} = await call(family,'submitComplaint',{submission_id:'report1',elder_id:'pilot_family',
    category:'other',onset_label:'Today',symptom_summary:'A synthetic observation.'});
  const notes = 'A synthetic follow-up observation.';
  await call(cadre,'followUpComplaint',{complaint_id,notes,home_visit:false});
  await call(cadre,'referComplaint',{complaint_id,reason:notes});
  const inbox=await call(nurse,'getSession');
  assert.equal(inbox.referrals[0].id,complaint_id);
  assert.equal(inbox.referrals[0].context.history.length,7);
  assert.deepEqual(inbox.referrals[0].context.allergies,['Synthetic example']);
  await call(family,'replyToReferral',{complaint_id,reply:'contact'},403);
  await call(nurse,'replyToReferral',{complaint_id,reply:'contact'});
  assert.equal((await call(family,'getSession')).complaints[0].status,'puskesmas_reply');
  await call(cadre,'resolveComplaint',{complaint_id,notes});
  assert.equal((await call(nurse,'getSession')).referrals.length,0);
  assert.equal((await call(family,'getSession')).complaints[0].status,'resolved');
});

test('unlink invalidates an existing neighbor session and refuses pending writes', async () => {
  const {profile,revision}=await call(neighbor,'getSession');
  const elder_id='pilot_alone';
  await call(cadre,'unlinkVolunteer',{uid:profile.uid,elder_id});
  const next=await call(neighbor,'getSession',{if_revision:revision});
  assert.equal(next.elders.length,0);
  await call(neighbor,'submitDailyCheck',{elder_id,submission_id:'queued',date_key:jakartaDateKey(),
    medication_taken:true,nutrition_status:'ate_well',daily_condition:'normal'},403);
  assert.equal((await call(cadre,'getSession')).neighbors.find(n=>n.uid===profile.uid).count,0);
});

test('WIB clock honors both cutoffs and persists completed jobs across restarts', async () => {
  const dispatch = async () => ({accepted:true});
  const tick = scheduler(db, dispatch);
  const day = jakartaDateKey();
  const at = (hm) => new Date(day+'T'+hm+':00+07:00');
  const morning = db.doc('scheduler/morning');
  const sweep = db.doc('scheduler/sweep');
  await tick(at('08:29'));
  assert.equal((await morning.get()).exists,false);
  await tick(at('08:30'));
  assert.equal((await morning.get()).get('date_key'),day);
  await tick(at('15:59'));
  assert.equal((await sweep.get()).exists,false);
  await tick(at('16:00'));
  const first = await sweep.get();
  assert.equal(first.get('date_key'),day);
  await scheduler(db,dispatch)(at('16:02'));
  assert.ok(first.updateTime.isEqual((await sweep.get()).updateTime));
});

test('revoked access applies on the next request', async () => {
  const {profile,revision} = await call(family,'getSession');
  await db.doc('users/'+profile.uid).update({account_status:'blocked'});
  await call(family,'getSession',{if_revision:revision},403);
  await getAuth().updateUser(profile.uid,{disabled:true});
  await call(family,'getSession',{},401);
});
