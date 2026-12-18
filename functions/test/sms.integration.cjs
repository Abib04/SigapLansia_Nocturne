const {test, after, before} = require('node:test');
const assert = require('node:assert/strict');
const {once} = require('node:events');
const {randomBytes} = require('node:crypto');
const {startVps} = require('../lib/vps/runtime');
startVps(true);
const {getFirestore} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {smsLogin} = require('../lib/vps/sms');
const {verifyNow} = require('../lib/vps/messageCentral');
const {loadTraccarConfig} = require('../lib/vps/traccar');
const {adminApi} = require('../lib/vps/admin');
const {zenzivaSender} = require('../lib/vps/zenziva');
const {apiServer} = require('../lib/vps/http');
const {routes} = require('../lib/vps/routes');
const db = getFirestore(), auth = getAuth();
const a = '+6281000000711', b = '+6281000000712', c = '+6281000000713';
let time=Date.parse('2026-12-17T09:00:00+07:00'), base, reject=false;
const sends = [];
// Exercise the actual request encoding and response parser. Never call a
// provider from the emulator, even if the machine has live credentials.
const send = zenzivaSender('fixture-user','fixture+pass&key',async (url,options)=>{
  const request=new Request(url,options);
  assert.equal(request.url,'https://console.zenziva.net/masking/api/sendOTP/');
  assert.equal(request.method,'POST');
  assert.equal(request.headers.get('content-type'),'application/x-www-form-urlencoded');
  const fields=await request.formData();
  assert.equal(fields.get('passkey'),'fixture+pass&key');
  const to=fields.get('to');
  const code=fields.get('message').match(/\b\d{6}\b/)[0];
  sends.push({phone:to.replace(/^0/,'+62'),code});
  return Response.json(reject ? {status:'0',text:'API key tidak memiliki akses OTP'} :
    {status:'1',to,messageId:String(sends.length),text:'Success'});
});
const controls = {secret:randomBytes(32), recipients:new Set([a,b,c]), dailyLimit:3, send};
const server=apiServer(routes,new Set(),smsLogin(db,auth,controls,()=>time));

before(async()=>{
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  base='http://127.0.0.1:'+server.address().port;
});
after(async()=>{
  server.close();server.closeAllConnections();
  await db.terminate();
});
async function call(route,data,expected=200,token){
  const headers={'Content-Type':'application/json'};
  if(token) headers.Authorization='Bearer '+token;
  const res=await fetch(base+'/v1/'+route,{method:'POST',headers,body:JSON.stringify({data})});
  const body=await res.json();
  if(expected) assert.equal(res.status,expected,route+' '+(body.error?.message??''));
  return {status:res.status,...body};
}
const request=(phone,expected)=>call('requestSms',{phone,consent:true},expected);
const verify=(phone,challenge,code,expected)=>call('verifySms',{phone,challenge,code},expected);

async function exchange(token){
  const res=await fetch('http://127.0.0.1:19199/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=demo',
    {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token,returnSecureToken:true})});
  assert.equal(res.status,200,'custom sign-in');
  return res.json();
}
async function refresh(refreshToken){
  const res=await fetch('http://127.0.0.1:19199/securetoken.googleapis.com/v1/token?key=demo',
    {method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body:new URLSearchParams({grant_type:'refresh_token',refresh_token:refreshToken})});
  assert.equal(res.status,200,'refresh');
  return (await res.json()).id_token;
}

test('only two unauthenticated SMS endpoints, strict consent, destination and request shape',async()=>{
  await call('getSession',{},401);
  await call('requestSms',{phone:a,consent:false},400);
  await call('requestSms',{phone:a,consent:true,role:'cadre'},400);
  await request('+6281000000101',400);
  await request('+16505550101',400);
  await call('verifySms',{phone:a,challenge:'bad',code:'abcdef'},400);
  assert.equal(sends.length,0);
});
test('concurrent request and OTP replay, custom login, claim refresh and assigned roles',async()=>{
  const batch=await Promise.all([request(a,0),request(a,0)]);
  assert.deepEqual(batch.map(x=>x.status).sort(),[200,429]);
  const {result}=batch.find(x=>x.status===200);
  assert.deepEqual(Object.keys(result),['challenge']);
  assert.equal(sends.length,1);
  assert.equal(sends[0].phone,a);
  const {code}=sends.at(-1);
  assert.match(code,/^\d{6}$/);
  const documents=await db.collection('sms_gate').get();
  for(const doc of documents.docs){
    assert(!doc.id.includes(a));
    assert(!Object.values(doc.data()).some(v=>v===code || v===a));
  }
  await verify(b,result.challenge,code,400);
  const attempts=await Promise.all([verify(a,result.challenge,code,0),verify(a,result.challenge,code,0)]);
  assert.deepEqual(attempts.map(x=>x.status).sort(),[200,400]);
  const session=await exchange(attempts.find(x=>x.status===200).result.token);
  await call('registerCadre',{name:'Test Owner',consent:true,posyandu_name:'Local Centre',locality:'Bandung'},200,session.idToken);
  const owner=await refresh(session.refreshToken);
  const profile=(await call('getSession',{},200,owner)).result.profile;
  assert.equal(profile.role,'cadre');
  const untrusted=await exchange(await auth.createCustomToken(profile.uid));
  await call('getSession',{},403,untrusted.idToken);
  await call('registerClinic',{name:'Test Nurse',clinic_name:'Local Clinic',phone:b},200,owner);
  const booked=await auth.getUserByPhoneNumber(b);
  const sent=await request(b);
  const staff=await exchange((await verify(b,sent.result.challenge,sends.at(-1).code)).result.token);
  const staffProfile=(await call('getSession',{},200,await refresh(staff.refreshToken))).result.profile;
  assert.equal(staffProfile.uid,booked.uid);
  assert.equal(staffProfile.role,'puskesmas');
  await call('setManagedAccess',{uid:booked.uid,enabled:false},200,owner);
  await call('getSession',{},403,staff.idToken);
});
test('provider failures consume budget without leaking details or accepting undelivered codes',async()=>{
  reject=true;
  assert.equal((await request(c,503)).error.message,'SMS delivery unavailable.');
  reject=false;
  time+=61000;
  await request(a,429);
  assert.equal(sends.length,3);
});
test('five incorrect attempts, resends, five-minute expiry and daily rollover',async()=>{
  time+=86400000;
  const ticket=(await request(c)).result.challenge;
  const original=sends.at(-1).code;
  const other=original==='000000'?'111111':'000000';
  for(let i=0;i<5;i++) await verify(c,ticket,other,400);
  await verify(c,ticket,original,400);
  time+=60001;
  const ticket2=(await request(c)).result.challenge;
  const second=sends.at(-1).code;
  time+=60001;
  const ticket3=(await request(c)).result.challenge;
  await verify(c,ticket2,second,400);
  time+=300000;
  await verify(c,ticket3,sends.at(-1).code,400);
});

test('VerifyNow to custom Firebase session, scoped Kader membership, concurrent verification and expiry',async()=>{
  const phone='+6281000000791', other='+6281000000792';
  let sent=0, checked=0, instant=time+86400000;
  let block, resume;
  const service=verifyNow('fixture', async url=>{
    const send=url.pathname.endsWith('/send');
    if(send) sent++;
    else checked++;
    if(!send && block) {
      const entered=block;
      block=null;
      await new Promise(resolve=>{resume=resolve;entered()});
    }
    if(url.searchParams.get('code')==='111111') throw new Error('provider secret');
    if(url.searchParams.get('code')==='000000') return Response.json({responseCode:702});
    return Response.json({responseCode:200,data:{responseCode:'200',
      verificationId:send?String(sent):url.searchParams.get('verificationId'),
      mobileNumber:phone.slice(3),timeout:'90',verificationStatus:send?null:'VERIFICATION_COMPLETED'}});
  });
  const config={secret:randomBytes(32),recipients:new Set([phone,other]),dailyLimit:5,service};
  const api=apiServer(routes,new Set(),smsLogin(db,auth,config,()=>instant));
  api.listen(0,'127.0.0.1');
  await once(api,'listening');
  const previous=base;
  base='http://127.0.0.1:'+api.address().port;
  try {
    const ticket=(await request(phone)).result;
    assert.deepEqual(Object.keys(ticket),['challenge']);
    const {challenge}=ticket;
    await request(phone,429);
    await verify(other,challenge,'012345',400);
    assert.equal(checked,0);
    const doc=(await db.collection('sms_gate').where('challenge','==',challenge).get()).docs[0];
    assert.equal(doc.get('proof'),undefined);
    assert(!JSON.stringify(doc.data()).includes(phone));
    await verify(phone,challenge,'000000',400);
    const error=await verify(phone,challenge,'111111',503);
    assert(!JSON.stringify(error).includes('provider secret'));
    await assert.rejects(auth.getUserByPhoneNumber(phone),{code:'auth/user-not-found'});
    const attempts=await Promise.all([verify(phone,challenge,'012345',0),verify(phone,challenge,'012345',0)]);
    assert.deepEqual(attempts.map(x=>x.status).sort(),[200,400]);
    await verify(phone,challenge,'012345',400);
    assert.equal(checked,3);
    const session=await exchange(attempts.find(x=>x.status===200).result.token);
    await call('registerCadre',{name:'Test Kader',consent:true,posyandu_name:'VerifyNow Centre',
      locality:'Bandung'},200,session.idToken);
    const profile=(await call('getSession',{},200,await refresh(session.refreshToken))).result.profile;
    assert.equal(profile.role,'cadre');
    assert.equal(profile.uid,(await auth.getUserByPhoneNumber(phone)).uid);

    // A delayed successful response cannot overwrite a newer challenge.
    instant+=61000;
    const second=(await request(phone)).result.challenge;
    const entered=new Promise(resolve=>{block=resolve});
    const delayed=verify(phone,second,'012345',400);
    await entered;
    instant+=61000;
    const third=(await request(phone)).result.challenge;
    resume();
    await delayed;
    instant+=90001;
    await verify(phone,third,'012345',400);
    assert.equal(checked,4);
    assert.equal(sent,3);
    instant+=86400000;
    const fourth=(await request(phone)).result.challenge;
    for(let i=0;i<5;i++) await verify(phone,fourth,'000000',400);
    await verify(phone,fourth,'012345',400);
    assert.equal(checked,9);
  } finally {
    resume?.();
    base=previous;
    api.close();
    api.closeAllConnections();
  }
});

for (const sim of [false,true]) test((sim?'Traccar':'VerifyNow') +
  ' opens first SMS for Kader-managed members, denies strangers and honors admin blocks',async()=>{
  const [owner,neighbor,clinic,family]=[1,2,3,4].map(i=>(sim?'+628100000090':'+628100000080')+i);
  const requested=[];
  let pin='012345';
  const config=sim ? loadTraccarConfig({cloudToken:'test-gateway:'+'x'.repeat(128),
    secret:randomBytes(32).toString('hex'),phones:[owner],dailyLimit:5},async(url,init)=>{
    const {to,message,slot}=JSON.parse(init.body);
    assert.equal(slot,0,'All team OTP requests must use SIM 1');
    requested.push(to);
    pin=message.match(/\b\d{6}\b/)[0];
    return new Response(null,{status:200});
  }) : {secret:randomBytes(32),recipients:new Set([owner]),dailyLimit:5,service:{
    async start(phone){requested.push(phone);return {verificationId:String(requested.length),ttlMs:60000}},
    async validate(phone,id,code){return requested[Number(id)-1]===phone && code==='012345'}
  }};
  const request=(phone,expected)=>call('requestSms',{phone,consent:true,...(sim?{provider:'traccar'}:{})},expected);
  let at=time+(sim?11:10)*86400000;
  const api=apiServer(routes,new Set(),smsLogin(db,auth,config,()=>at));
  api.listen(0,'127.0.0.1');
  await once(api,'listening');
  const previous=base;
  base='http://127.0.0.1:'+api.address().port;
  async function login(phone) {
    const {challenge}=(await request(phone)).result;
    if(sim){
      const doc=(await db.collection('sms_gate').where('challenge','==',challenge).get()).docs[0].data();
      assert.equal(doc.provider,'traccar');
      assert.match(doc.proof,/^[a-f0-9]{64}$/);
      assert.ok(!Object.values(doc).includes(pin));
      await verify(phone,challenge,pin==='000000'?'111111':'000000',400);
    }
    const result=await verify(phone,challenge,pin);
    if(sim) await verify(phone,challenge,pin,400);
    return exchange(result.result.token);
  }
  try {
    await call('requestSms',{phone:owner,consent:true,...(sim?{}:{provider:'traccar'})},400);
    await call('requestSms',{phone:owner,consent:false,provider:'traccar'},400);
    await request(neighbor,400);
    await request('+6281000000791',400);
    const session=await login(owner);
    await call('registerCadre',{name:'Test Admin',consent:true,posyandu_name:'Test Site',locality:'Bandung'},200,session.idToken);
    const token=await refresh(session.refreshToken);
    await call('registerCaregiver',{name:'New Neighbor',type:'neighbor',phone:neighbor},200,token);
    await call('registerClinic',{name:'Test Staff',clinic_name:'Clinic',phone:clinic},200,token);
    const elder=(await call('saveElder',{full_name:'Sari',gender:'female',age:70,address:'Jalan A',
      lives_alone:true,latitude:-7.8,longitude:110.3},200,token)).result;
    await call('registerCaregiver',{name:'New Family',type:'family',phone:family,elder_id:elder.id,relationship:'Son'},200,token);
    for(const [phone,role] of [[neighbor,'neighbor'],[clinic,'puskesmas'],[family,'family']]){
      const authSession=await login(phone);
      const before=(await call('getSession',{},200,authSession.idToken)).result.profile;
      assert.equal(before.role,role);
      assert.equal(before.active,false);
      await call('activateMyAccount',{confirmed:true,consent:true},200,authSession.idToken);
      const after=(await call('getSession',{},200,await refresh(authSession.refreshToken))).result.profile;
      assert.equal(after.active,true);
      if(role==='neighbor') assert.equal(after.verified,false);
    }
    at+=61000;
    const ticket=(await request(neighbor)).result.challenge;
    const {uid}=await auth.getUserByPhoneNumber(neighbor);
    await call('setManagedAccess',{uid,enabled:false},200,token);
    await verify(neighbor,ticket,pin,400);
    await request(neighbor,400);
    await request(family,429);
    assert.deepEqual(requested,[owner,neighbor,clinic,family,neighbor]);
    await checkAdminPanel(config, owner, neighbor, family, clinic, token, request);
  } finally {
    base=previous;api.close();api.closeAllConnections();
  }
});

test('Traccar preserves usage, enforces cooldown, five per phone and ten per WIB day',async()=>{
  const [one,two,three]=['+6281000000951','+6281000000952','+6281000000953'];
  let instant=Date.parse('2031-01-01T23:30:00+07:00'), sent=0;
  const config=loadTraccarConfig({cloudToken:'test-gateway:'+'x'.repeat(128),
    secret:randomBytes(32).toString('hex'),phones:[one,two,three],dailyLimit:10},
    async()=>{sent++;return new Response(null,{status:200})});
  const sms=smsLogin(db,auth,config,()=>instant);
  const data=phone=>({phone,consent:true,provider:'traccar'});
  const before=smsLogin(db,auth,{...config,dailyLimit:5},()=>instant);
  await assert.rejects(sms.request(data(one),()=>true),{code:'unavailable'});
  assert.equal(sent,0);
  for(let i=0;i<3;i++) {
    await before.request(data(one));
    instant+=60000;
  }
  const api=apiServer(routes,new Set(),sms);
  api.listen(0,'127.0.0.1');
  await once(api,'listening');
  const previous=base;
  base='http://127.0.0.1:'+api.address().port;
  const send=(phone,status)=>call('requestSms',data(phone),status);
  try {
    await send(one);
    instant+=59999;
    assert.equal((await send(one,429)).error.details.reason,'cooldown');
    instant++;
    await send(one);
    instant+=60000;
    assert.equal((await send(one,429)).error.details.reason,'phone_daily');
    assert.equal(sent,5);
    for(let i=0;i<4;i++) {
      await send(two);
      instant+=60000;
    }
    const race=await Promise.all([send(two,0),send(three,0)]);
    assert.deepEqual(race.map(r=>r.status).sort(),[200,429]);
    assert.equal(race.find(r=>r.status===429).error.details.reason,'team_daily');
    assert.equal((await send(three,429)).error.details.reason,'team_daily');
    assert.equal(sent,10);
    assert.equal((await db.doc('sms_gate/budget').get()).get('used'),10);
    instant=Date.parse('2031-01-02T00:00:00+07:00');
    await send(one);
    assert.equal((await db.doc('sms_gate/budget').get()).get('used'),1);
    assert.equal(sent,11);
  } finally {
    base=previous;api.close();api.closeAllConnections();
  }
});

async function checkAdminPanel(config, owner, neighbor, family, clinic, appToken, request) {
  const password=randomBytes(18).toString('hex');
  const salt=randomBytes(16);
  const digest=require('node:crypto').scryptSync(password,salt,32,{N:32768,r:8,p:3,maxmem:67108864});
  let now=Date.now();
  const admin=adminApi(db,auth,{salt:salt.toString('hex'),digest:digest.toString('hex')},config,()=>now);
  const http=apiServer(routes,new Set(),undefined,admin);
  http.listen(0,'127.0.0.1');
  await once(http,'listening');
  let cookie='';
  const run=(data,status=200,extra={})=>new Promise((resolve,reject)=>{
    const req=require('node:http').request({host:'127.0.0.1',port:http.address().port,path:'/dashboard/api',
      method:'POST',headers:{Host:'sigaplansia.my.id',Origin:'https://sigaplansia.my.id',
        'X-Sigap-Admin':'1','Content-Type':'application/json',Cookie:cookie,...extra}},res=>{
      let body='';
      res.on('data',chunk=>body+=chunk);
      res.on('end',()=>{
        try {
          assert.equal(res.statusCode,status,'admin '+data.action+' '+res.statusCode);
          assert.equal(res.headers['cache-control'],'no-store');
          if(res.headers['set-cookie']){
            const raw=res.headers['set-cookie'][0];
            assert.match(raw,/; Secure; HttpOnly; SameSite=Strict/);
            cookie=raw.split(';')[0];
          }
          resolve(JSON.parse(body).result);
        }catch(error){reject(error)}
      });
    });
    req.on('error',reject);
    req.end(JSON.stringify({data}));
  });
  try {
    await run({action:'list'},401);
    await run({action:'list'},403,{authorization:'Bearer '+appToken});
    await run({action:'login',password},403,{origin:'https://other.test'});
    await run({action:'login',password:'incorrect'},403);
    await run({action:'login',password});
    const list=async()=> (await run({action:'list'})).rows;
    const rows=await list();
    assert(!JSON.stringify(rows).includes(owner));
    const row=(items,phone)=>items.find(x=>x.suffix===phone.slice(-4));
    assert.equal(row(rows,owner).role,'cadre');
    assert.equal(row(rows,clinic).allowed,true);
    const paused=row(rows,neighbor);
    assert.equal(paused.status,'paused');
    assert.equal(paused.allowed,false);
    await run({action:'resume',id:paused.id,version:paused.version});
    const current=row(rows,family);
    assert.equal(current.allowed,true);
    const op={action:'pause',id:current.id,version:current.version};
    await run(op,403,{origin:'https://other.test'});
    await run(op);
    await run(op,409);
    await call('setManagedAccess',{uid:current.id,enabled:true},400,appToken);
    await request(family,400);
    const modify=async(action,values={})=>{
      const {id,version}=row(await list(),family);
      await run({action,id,version,...values});
    };
    await modify('resume');
    await modify('blockSms');
    await request(family,400);
    await modify('unblockSms');
    await modify('rename',{name:'Anita'});
    assert.equal(row(await list(),family).name,'Anita');
    assert.equal(row(await list(),family).allowed,true);
    await run({action:'setRole'},400);
    const saved=cookie;
    await run({action:'logout'});
    await run({action:'list'},401,{cookie:saved});
    await run({action:'login',password});
    now+=31*60000;
    await run({action:'list'},401);
    for(let i=0;i<5;i++) await run({action:'login',password:'wrong'},403);
    await run({action:'login',password},429);
  } finally {http.close();http.closeAllConnections()}
}
