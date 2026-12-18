const {test} = require('node:test');
const assert = require('node:assert/strict');
const {verifyNow, loadMessageCentralConfig} = require('../lib/vps/messageCentral');

const phone = '+6281000000791';
const token = 'MC_' + 'x'.repeat(40);
const data = {verificationId: '5824', mobileNumber: phone.slice(3), responseCode:'200', timeout:'60'};
const complete = {...data, verificationStatus:'VERIFICATION_COMPLETED'};
const ok = details => Response.json({responseCode:200, message:'SUCCESS', data:details});

test('VerifyNow uses one Indonesian six-digit SMS and validates its bound ID on the same HTTPS host',async()=>{
  const requests=[];
  const service=verifyNow(token,async(url,init)=>{
    requests.push(new Request(url,init));
    return ok(requests.length===1 ? {...data, verificationId:5824} : {...complete, mobileNumber:phone.slice(1)});
  });
  const receipt=await service.start(phone);
  assert.deepEqual(receipt,{verificationId:'5824',ttlMs:60000});
  assert.equal(await service.validate(phone,receipt.verificationId,'012345'),true);
  assert.deepEqual(requests.map(r=>r.method),['POST','GET']);
  for(const req of requests) {
    assert.equal(new URL(req.url).origin,'https://cpaas.messagecentral.com');
    assert.equal(req.headers.get('authToken'),token);
    assert.equal(req.redirect,'error');
    assert.equal(req.cache,'no-store');
    assert(!req.url.includes(token));
  }
  assert.equal(new URL(requests[0].url).pathname,'/verification/v3/send');
  assert.deepEqual(Object.fromEntries(new URL(requests[0].url).searchParams),
    {countryCode:'62',mobileNumber:phone.slice(3),flowType:'SMS',otpLength:'6'});
  assert.equal(new URL(requests[1].url).pathname,'/verification/v3/validateOtp');
  assert.deepEqual(Object.fromEntries(new URL(requests[1].url).searchParams),{verificationId:'5824',code:'012345'});
});
test('expired, wrong, pending, already verified, forged or mismatched receipts cannot authorize login',async()=>{
  const check=async reply=>verifyNow(token,async()=>reply).validate(phone,'5824','123456');
  for(const responseCode of [505,700,702,703,705,800]) {
    assert.equal(await check(Response.json({responseCode,data:complete})),false);
    assert.equal(await check(ok({...complete,responseCode})),false);
  }
  for(const changes of [{verificationId:'5825'},{verificationStatus:'PENDING'},{verificationStatus:undefined}]) {
    assert.equal(await check(ok({...complete,...changes})),false);
  }
  for(const changes of [{verificationId:null},{mobileNumber:'81234567890'},{responseCode:null},{errorMessage:'failure'}]) {
    await assert.rejects(check(ok({...complete,...changes})),/not confirmed/);
  }
});
test('provider errors, timeouts, invalid numbers and ambiguous responses fail closed without leaking credentials or retrying',async()=>{
  let calls=0;
  const failed=verifyNow(token,async()=>{calls++;throw new Error(token+phone)});
  await assert.rejects(failed.start('+16505550101'),/not confirmed/);
  assert.equal(calls,0);
  await assert.rejects(failed.start(phone),{message:'VerifyNow request not confirmed.'});
  assert.equal(calls,1);
  for(const reply of [new Response('',{status:401}),new Response('bad-json'),ok({}),ok({...data,timeout:'NaN'}),
    ok({...data,timeout:0}),ok({...data,mobileNumber:'81234567890'}),Response.json({responseCode:506,data})]) {
    await assert.rejects(verifyNow(token,async()=>reply).start(phone),/not confirmed/);
  }
});
test('Message Central requires a complete server token, a bounded budget and approved Indonesian numbers',()=>{
  const good={authToken:token, secret:'e'.repeat(64),phones:[phone],dailyLimit:5};
  assert(loadMessageCentralConfig(good).recipients.has(phone));
  for(const bad of [{authToken:'MC_xx••••xxx'},{authToken:'C-12345'},{secret:''},{phones:[]},
    {phones:['+6281000000103']},{phones:['+16505550101']},{dailyLimit:11}]) {
    assert.throws(()=>loadMessageCentralConfig({...good,...bad}),/configuration/);
  }
});
