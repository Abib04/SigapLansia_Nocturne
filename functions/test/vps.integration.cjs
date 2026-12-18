const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const {once} = require('node:events');
const {startVps} = require('../lib/vps/runtime');
startVps(true);
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {requireDemo, inArea} = require('../lib/domain');
const {apiServer, webOrigins} = require('../lib/vps/http');
const {routes, withCarePush} = require('../lib/vps/routes');
const {provision} = require('../lib/vps/provision');
const {pushDispatch} = require('../lib/vps/push');
const {runJob} = require('../lib/jobs/schedule');
const {scheduler} = require('../lib/vps/clock');
const {jakartaDateKey} = require('../lib/engines/sevenDaySummary');
const db = getFirestore();
const server = apiServer(routes, webOrigins('https://demo.example.org'));
const auth = 'http://127.0.0.1:19199';
const phones = {SIGAP_FAMILY_PHONE:'+6281000000101', SIGAP_NEIGHBOR_PHONE:'+6281000000102',
  SIGAP_KADER_PHONE:'+6281000000103', SIGAP_PUSKESMAS_PHONE:'+6281000000104'};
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
  await call(await login('+6281000000109'),'getSession',{},403);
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
  await assert.rejects(provision({SIGAP_KADER_PHONE:'+6281000000109'}));
  await assert.rejects(provision({SIGAP_KADER_PHONE:'+16505550103'}));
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
  await runJob(db,'morning',new Date(jakartaDateKey()+'T08:30:00+07:00'),dispatch);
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

const newKader = {name:'Ayu',posyandu_name:'Posyandu A',locality:'Kelurahan A',consent:true};
const senior = {full_name:'Sari',gender:'female',age:70,address:'Jalan A',lives_alone:true,latitude:-7.8,longitude:110.3};
const activate = {confirmed:true,consent:true};
async function signup(number, data = newKader) {
  const otpSession = await login(number);
  await call(otpSession,'registerCadre',data);
  // Reload claims, as the client does after enrollment.
  return login(number);
}
test('Kader enrollment is scoped to the verified phone and an empty Posyandu, even with a duplicate name', async () => {
  const unregistered = await login('+6281000000201');
  await call(unregistered,'getSession',{},403);
  await call(unregistered,'registerCadre',{...newKader,role:'puskesmas'},400);
  await call(unregistered,'registerCadre',{...newKader,posyandu_id:'other'},400);
  await call(unregistered,'registerCadre',{...newKader,consent:false},400);
  await call(cadre,'registerCadre',newKader,400);
  await call(cadre,'registerCaregiver',{name:'Neighbor',type:'neighbor',phone:'+6281000000201'},400);
  const [left,right] = await Promise.all(['+6281000000201','+6281000000202'].map(num=>signup(num)));
  const session = await call(left,'getSession');
  assert.equal(session.profile.owner,true);
  assert.equal(session.profile.posyandu_name,newKader.posyandu_name);
  assert.deepEqual(session.elders,[]);
  await call(left,'registerCadre',newKader,409);
  const {id} = await call(left,'saveElder',senior);
  await call(right,'saveElder',{...senior,elder_id:id},403);
  const [own, other] = await Promise.all([call(left,'getSession'),call(right,'getSession')]);
  assert.deepEqual(own.elders.map(e=>e.id),[id]);
  assert.deepEqual(other.elders,[]);
  const {code} = await call(left,'inviteCadre',{phone:'+6281000000203'});
  const signupWithCode = {name:'Rekan', invitation:code, consent:true};
  await call(await login('+6281000000204'),'registerCadre',signupWithCode,400);
  const colleague = await signup('+6281000000203',signupWithCode);
  const joined = await call(colleague,'getSession');
  assert.equal(joined.profile.owner,false);
  assert.deepEqual(joined.elders.map(e=>e.id),[id]);
  await call(colleague,'inviteCadre',{phone:'+6281000000205'},400);
  assert.ok((await db.collection('cadre_invitations').get()).docs.some(d=>d.get('used_at')));
});

test('Only local Kader can manage accounts. Pauses override existing tokens and consent must precede referrals', async () => {
  const left = await signup('+6281000000211');
  const right = await signup('+6281000000212');
  const form = {full_name:senior.full_name, gender:senior.gender, address:senior.address,
    birth_date:'1952-05-14', location:'RW 09, Gedongkiwo', lives_alone:true};
  await call(left,'saveElder',{...form, birth_date:'1952-02-30'},400);
  await call(left,'saveElder',{...form, latitude:0},400);
  const {id:elder_id} = await call(left,'saveElder',form);
  const row = (await call(left,'getSession')).elders[0];
  assert.equal(row.birth_date,form.birth_date);
  assert.equal(row.location,form.location);
  assert.equal(row.latitude,null);
  assert.equal(row.longitude,null);
  assert.equal((await db.doc('elders/'+elder_id).get()).get('birth_date'),undefined);
  await call(right,'saveElder',{...form,elder_id,birth_date:'1951-02-25'},403);
  await call(left,'saveElder',{...form,elder_id,birth_date:'1953-05-14'});
  assert.equal((await call(left,'getSession')).elders[0].age,row.age-1);
  const caregiver = {name:'Dina',phone:'+6281000000213',type:'family',elder_id,relationship:'Child'};
  await call(left,'registerCaregiver',caregiver);
  const user = await login(caregiver.phone);
  await call(user,'registerCadre',newKader,409);
  assert.deepEqual((await call(user,'getSession')).elders,[]);
  await call(user,'activateMyAccount',activate);
  const linked = (await call(user,'getSession')).elders[0];
  assert.equal(linked.birth_date,undefined);
  assert.equal(linked.family_uid,undefined);
  const directory = await call(left,'getSession');
  assert.equal(directory.elders[0].family_uid,directory.managed.find(m=>m.role==='family').uid);
  assert.equal(linked.age,row.age-1);
  const clinic = {name:'Rina',phone:'+6281000000214',clinic_name:'Puskesmas A'};
  await call(user,'registerClinic',clinic,403);
  await call(right,'registerClinic',{...clinic,phone:caregiver.phone},409);
  await call(left,'registerClinic',clinic);
  await call(left,'registerClinic',{...clinic,phone:'+6281000000215'},400);
  const staff = await login(clinic.phone);
  const clinicSession = await call(staff,'getSession');
  assert.equal(clinicSession.profile.role,'puskesmas');
  assert.equal(clinicSession.profile.clinic_name,clinic.clinic_name);
  assert.equal(clinicSession.profile.active,false);
  const members = (await call(left,'getSession')).managed;
  assert.equal(members.length,2);
  assert.deepEqual((await call(right,'getSession')).managed,[]);
  const uid = members.find(m=>m.role==='puskesmas').uid;
  const disable = {uid,enabled:false};
  await call(right,'setManagedAccess',disable,400);
  await call(user,'setManagedAccess',disable,400);
  await call(left,'setManagedAccess',disable);
  await call(staff,'getSession',{},403);
  await call(left,'setManagedAccess',{uid,enabled:true});
  assert.equal((await call(staff,'getSession')).profile.active,false);
  const {complaint_id} = await call(user,'submitComplaint',{submission_id:'report2',elder_id,
    category:'other',onset_label:'Today',symptom_summary:'A synthetic observation.'});
  const notes = 'An example observation for follow-up.';
  await call(left,'followUpComplaint',{complaint_id,notes,home_visit:false});
  await call(left,'referComplaint',{complaint_id,reason:notes},400);
  await call(staff,'activateMyAccount',activate);
  await call(left,'referComplaint',{complaint_id,reason:notes});
  const inbox = await call(staff,'getSession');
  assert.deepEqual(inbox.elders,[]);
  assert.deepEqual(inbox.referrals.map(r=>r.id),[complaint_id]);
  await call(nurse,'replyToReferral',{complaint_id,reply:'contact'},403);
  await call(staff,'replyToReferral',{complaint_id,reply:'contact'});
  const caregiverUid = members.find(m=>m.role==='family').uid;
  const session = await call(user,'getSession');
  await call(left,'setManagedAccess',{uid:caregiverUid,enabled:false});
  await call(user,'getSession',{if_revision:session.revision},403);
  await call(left,'setManagedAccess',{uid:caregiverUid,enabled:true});
  assert.equal((await call(user,'getSession')).elders[0].id,elder_id);
});

test('Expired invitations are rejected and scheduled follow-up stays in the owning Posyandu', async () => {
  const owner = await signup('+6281000000221');
  const peer = await signup('+6281000000222');
  const phone = '+6281000000223';
  const {code} = await call(owner,'inviteCadre',{phone});
  const ownerId = (await call(owner,'getSession')).profile.uid;
  const invites = await db.collection('cadre_invitations').where('created_by_uid','==',ownerId).get();
  assert.equal(invites.size,1);
  await invites.docs[0].ref.update({expires_at:Timestamp.fromMillis(Date.now()-1000)});
  const expired = await login(phone);
  await call(expired,'registerCadre',{name:'Rini',invitation:code,consent:true},400);
  await call(expired,'getSession',{},403);
  const {id} = await call(owner,'saveElder',senior);
  const nextDay = jakartaDateKey(new Date(Date.now()+86400000));
  const deliveries = [];
  const tick = scheduler(db,async (key, recipient) => {
    deliveries.push({key,recipient});
    return {accepted:true};
  });
  await tick(new Date(nextDay+'T16:00:00+07:00'));
  const [left,right] = await Promise.all([call(owner,'getSession'),call(peer,'getSession')]);
  assert.equal(left.alerts.length,1);
  assert.equal(left.alerts[0].elder_id,id);
  assert.deepEqual(right.alerts,[]);
  assert.deepEqual(deliveries.filter(row=>row.key===left.alerts[0].id),[{key:left.alerts[0].id,recipient:ownerId}]);
});

// The HTTP API, Firestore transactions and retry jobs are real. Only the
// final FCM transport is replaced, so the suite cannot notify a device.
async function notificationFixture(index, {device = true} = {}) {
  const owner = await signup('+628100000055' + index);
  const {id: elder_id} = await call(owner, 'saveElder', senior);
  const phone = '+628100000056' + index;
  await call(owner, 'registerCaregiver', {name:'Sample', phone, type:'family', elder_id, relationship:'Family'});
  const carer = await login(phone);
  await call(carer, 'activateMyAccount', activate);
  const {uid} = (await call(carer, 'getSession')).profile;
  const site = (await db.doc('users/' + uid).get()).get('posyandu_id');
  const token = 'synthetic-caregiver-not-a-real-token-' + index;
  const enroll = () => call(carer, 'updatePushDevice', {enabled:true, token});
  if (device) await enroll();
  const day = jakartaDateKey();
  const at = time => new Date(day + 'T' + time + ':00+07:00');
  const job = (name, time, dispatch) => inArea(site, () => runJob(db, name, at(time), dispatch));
  const rows = async () => (await db.collection('notifications').where('recipient','==',uid).get()).docs;
  const reminder = db.doc('notifications/reminder_' + uid + '_' + day);
  return {owner, elder_id, carer, uid, site, token, enroll, day, job, rows, reminder};
}

test('Daily Check notifies only the assigned Kader once after commit, even with simultaneous retries', async () => {
  const {owner, carer, site, elder_id, day, job} = await notificationFixture(9);
  const token = 'synthetic-kader-receipt-device-0009';
  await call(owner, 'updatePushDevice', {enabled:true, token});
  const uid = (await call(owner,'getSession')).profile.uid;
  const messages = [];
  const dispatch = pushDispatch(db, async message => {
    const saved = await db.doc('daily_checks/'+elder_id+'_'+day).get();
    messages.push({message, saved:saved.exists});
    return 'ok';
  });
  const action = withCarePush(dispatch).get('submitDailyCheck');
  const decoded = await getAuth().verifyIdToken(carer);
  const data = {elder_id, date_key:day, submission_id:'check_receipt',
    medication_taken:true, nutrition_status:'ate_well', daily_condition:'normal'};
  const submit = input => inArea(site, () => action.run({auth:{uid:decoded.uid,token:decoded},data:input}));
  const rows = async () => (await db.collection('notifications').where('recipient','==',uid).get()).docs;
  await assert.rejects(submit({...data,date_key:'2000-01-01'}));
  assert.equal((await rows()).length,0);
  await Promise.all([submit(data), submit(data)]);
  assert.equal((await submit({...data,submission_id:'another_check'})).duplicate,true);
  for (let i=0; i<80 && (await rows())[0]?.get('push_status') !== 'accepted'; i++) {
    await new Promise(resolve => setTimeout(resolve,50));
  }
  const receipts = await rows();
  assert.equal(receipts.length,1);
  assert.equal(receipts[0].get('push_status'),'accepted','immediate send');
  assert.equal(receipts[0].get('push_attempts'),1);
  await job('retry','21:00',dispatch);
  assert.equal(messages.length,1);
  const [{message,saved}] = messages;
  assert.equal(saved,true);
  assert.equal(message.token,token);
  assert.equal(message.android.priority,'high');
  assert.equal(message.android.notification.channelId,'sigaplansia_care');
  assert.match(message.android.notification.tag,/^check_[a-f0-9]{64}$/);
  assert.equal(message.notification.body,'A Caregiver submitted a Daily Check. Open SigapLansia.');
  assert.ok(!JSON.stringify(message).includes(elder_id));
  assert.equal(message.data,undefined);
  const session = await call(owner,'getSession');
  assert.equal(session.elders[0].assigned_to_me,true);
  assert.equal(session.elders[0].history.length,1);
  assert.equal((await call(carer,'getSession')).elders[0].assigned_to_me,undefined);
});

test('Daily Check waits for a Kader device and cancels a retry on reassignment', async () => {
  const {owner, carer, elder_id, day, job} = await notificationFixture(0);
  const uid = (await call(owner,'getSession')).profile.uid;
  await call(carer,'submitDailyCheck',{elder_id,date_key:day,submission_id:'check_waiting',
    medication_taken:false,nutrition_status:'ate_well',daily_condition:'normal'});
  const [receipt] = (await db.collection('notifications').where('recipient','==',uid).get()).docs;
  let calls = 0;
  const dispatch = pushDispatch(db, async () => { calls++; throw new Error('temporary outage'); });
  await job('retry','10:00',dispatch);
  assert.equal((await receipt.ref.get()).get('last_push_error'),'no-device');
  assert.equal(calls,0);
  await call(owner,'updatePushDevice',{enabled:true,token:'synthetic-kader-receipt-device-0000'});
  assert.equal((await receipt.ref.get()).get('push_status'),'pending');
  await job('retry','10:05',dispatch);
  assert.equal(calls,1);
  await db.doc('elders/'+elder_id).update({assigned_cadre_uid:'anotherKader'});
  await job('retry','10:10',dispatch);
  assert.equal((await receipt.ref.get()).get('push_status'),'cancelled');
  assert.equal((await call(owner,'getSession')).elders[0].assigned_to_me,false);
  assert.equal(calls,1);
});

test('08:30 WIB retries a failed send once, including concurrent workers and a replayed morning job', async () => {
  const {job, reminder, token, carer, rows} = await notificationFixture(1);
  const attempts = [];
  const dispatch = pushDispatch(db, async message => {
    attempts.push(message);
    if (attempts.length === 1) throw Object.assign(new Error('offline'), {code:'messaging/server-unavailable'});
    return 'accepted';
  });
  await job('morning','08:30',dispatch);
  assert.equal((await reminder.get()).get('push_status'),'pending');
  assert.equal((await call(carer,'getSession')).reminder,true);
  await job('retry','08:30',dispatch);
  assert.equal(attempts.length,1);
  await Promise.all([job('retry','08:35',dispatch),job('retry','08:35',dispatch)]);
  await job('morning','08:40',dispatch);
  assert.equal(attempts.length,2);
  assert.ok(attempts.every(m => m.token === token && m.android.notification.tag === 'reminder'));
  const [row] = await rows();
  assert.equal(row.get('push_attempts'),2);
  assert.equal(row.get('push_status'),'accepted');
  assert.equal(row.get('queue_area'),undefined);
  assert.equal((await rows()).length,1);
});

test('stop morning attempts when checked, expired, or after three failures', async () => {
  for (const [id,status] of [[2,'cancelled'],[3,'expired'],[4,'failed']]) {
    const {job, reminder, carer, elder_id, day} = await notificationFixture(id);
    let count = 0;
    const dispatch = pushDispatch(db, async () => { count++; throw new Error('simulated outage'); });
    await job('morning',id === 3 ? '15:59' : '08:30',dispatch);
    if (id === 2) {
      await call(carer,'submitDailyCheck',{elder_id,date_key:day,submission_id:'dailyBeforeRetry',
        medication_taken:true,nutrition_status:'ate_well',daily_condition:'normal'});
      assert.equal((await call(carer,'getSession')).reminder,false);
    }
    const times = id === 3 ? ['16:00','16:05'] : ['08:35','08:40','08:45','09:00'];
    for (const time of times) await job('retry',time,dispatch);
    const row = await reminder.get();
    assert.equal(row.get('push_status'),status);
    assert.equal(row.get('queue_area'),undefined);
    assert.equal(count,id === 4 ? 3 : 1);
  }
});

test('unreachable stays open, one final result goes only to the assigned Caregiver despite replay', async () => {
  const {job, owner, token, rows, site} = await notificationFixture(5);
  const messages = [];
  const dispatch = pushDispatch(db, async message => { messages.push(message); return 'ok'; });
  await job('sweep','16:00',dispatch);
  const alert_id = (await call(owner,'getSession')).alerts[0].id;
  await call(owner,'acknowledgeMissedAlert',{alert_id});
  const log = {alert_id,follow_up_method:'phone_call',follow_up_notes:'Synthetic private note.'};
  await call(owner,'resolveMissedAlert',{...log,submission_id:'attempt01',outcome:'unreachable'});
  assert.equal((await rows()).length,0);
  const data = {...log,submission_id:'attempt02',outcome:'resolved_safe'};
  const action = withCarePush(dispatch).get('resolveMissedAlert');
  const decoded = await getAuth().verifyIdToken(owner);
  const req = {auth:{uid:decoded.uid,token:decoded},data};
  await inArea(site, () => action.run(req));
  await call(owner,'resolveMissedAlert',data);
  for (let i=0; i<60 && (await rows())[0]?.get('push_status') !== 'accepted'; i++) {
    await new Promise(resolve => setTimeout(resolve,50));
  }
  assert.equal((await rows())[0]?.get('push_status'),'accepted','immediate dispatch after commit');
  await job('retry','16:10',dispatch);
  assert.equal((await rows()).length,1);
  assert.equal(messages.length,1);
  assert.equal(messages[0].token,token);
  assert.match(messages[0].notification.body,/completed a follow-up/);
  assert.doesNotMatch(JSON.stringify(messages[0]),/Sari|Synthetic private|resolved_safe/);
});

test('report changes resume on device registration and stop if the assignment is revoked', async () => {
  const {job, owner, carer, elder_id, token, rows, enroll} = await notificationFixture(6,{device:false});
  const messages = [];
  const dispatch = pushDispatch(db, async message => { messages.push(message); return 'ok'; });
  const {complaint_id} = await call(carer,'submitComplaint',{submission_id:'report01',elder_id,
    category:'other',onset_label:'Today',symptom_summary:'Private observation.'});
  const data = {complaint_id,notes:'Synthetic private notes.',home_visit:false};
  await call(owner,'followUpComplaint',data);
  await call(owner,'followUpComplaint',data);
  await job('retry','10:00',dispatch);
  assert.equal((await rows())[0].get('last_push_error'),'no-device');
  await enroll();
  await job('retry','10:05',dispatch);
  assert.equal(messages.length,1);
  assert.equal(messages[0].token,token);
  assert.match(messages[0].notification.body,/updated a report/);
  assert.equal((await rows())[0].get('push_attempts'),2);
  await call(owner,'resolveComplaint',data);
  await call(owner,'resolveComplaint',data);
  const failed = pushDispatch(db, async () => {throw new Error('temporary outage');});
  await job('retry','10:10',failed);
  await db.doc('elders/' + elder_id).update({assigned_caregiver_uid:null});
  await job('retry','10:15',dispatch);
  const results = await rows();
  assert.equal(results.length,2);
  assert.equal(results.find(r=>r.get('kind')==='closed').get('push_status'),'cancelled');
  assert.equal(messages.length,1);
});

test('a token registered during a no-device attempt is picked up by the next retry', async () => {
  const {job,enroll,token,reminder} = await notificationFixture(7,{device:false});
  await job('morning','08:30',async () => {
    await enroll();
    return {accepted:false,transient:false,reason:'no-device'};
  });
  assert.equal((await reminder.get()).get('push_status'),'pending');
  const messages = [];
  const send = pushDispatch(db,async m=>{messages.push(m); return 'ok';});
  await job('retry','08:35',send);
  await job('retry','08:40',send);
  assert.equal(messages.length,1);
  assert.equal(messages[0].token,token);
  assert.equal((await reminder.get()).get('push_attempts'),2);
});

test('an obsolete token is removed and an eligible replacement resumes only unexpired work', async () => {
  const {job,carer,reminder,token} = await notificationFixture(8);
  await job('morning','08:30',pushDispatch(db,async () => {
    throw Object.assign(new Error('obsolete'),{code:'messaging/registration-token-not-registered'});
  }));
  assert.equal((await db.collection('push_devices').where('token','==',token).get()).size,0);
  assert.equal((await reminder.get()).get('last_push_error'),'no-device');
  await reminder.update({expires_at:Timestamp.fromMillis(0)});
  await call(carer,'updatePushDevice',{enabled:true,token:token+'-replacement'});
  assert.equal((await reminder.get()).get('push_status'),'expired');
  let count = 0;
  await job('retry','08:35',async ()=>{count++;return {accepted:true};});
  assert.equal(count,0);
});
