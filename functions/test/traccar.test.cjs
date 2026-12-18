const {test} = require('node:test');
const assert = require('node:assert/strict');
const {loadTraccarConfig, traccarConfig} = require('../lib/vps/traccar');
const phone = '+6281000000901';
const settings = {phones:[phone], dailyLimit:5, secret:'a'.repeat(64),
  cloudToken:'test-gateway:'+'x'.repeat(128)};

test('Traccar requests SIM 1 on the fixed cloud endpoint for one short SMS', async()=>{
  let calls=0;
  const config=loadTraccarConfig(settings, async(url, options)=>{
    calls++;
    assert.equal(url,'https://www.traccar.org/sms/');
    assert.equal(options.method,'POST');
    assert.equal(options.headers.Authorization,settings.cloudToken);
    assert.equal(options.headers['Content-Type'],'application/json');
    assert.equal(options.redirect,'error');
    assert.equal(options.cache,'no-store');
    assert.ok(options.signal instanceof AbortSignal);
    const body=JSON.parse(options.body);
    assert.deepEqual(Object.keys(body).sort(),['message','slot','to']);
    assert.equal(body.slot,0);
    assert.equal(body.to,phone);
    assert.match(body.message,/SigapLansia: 012345\./);
    assert.match(body.message,/^[A-Za-z0-9 .,:\-]{1,160}$/);
    return new Response(null,{status:204});
  });
  await config.send(phone,'012345');
  await assert.rejects(config.send('+16505550102','123456'));
  await assert.rejects(config.send(phone,'123456\n'));
  assert.equal(calls,1);
});

test('Traccar rejects malformed credentials and conflicts before dispatch',()=>{
  for(const changes of [{cloudToken:'uuid'},{cloudToken:settings.cloudToken+'\r\nx'},
    {secret:'short'},{dailyLimit:11},{phones:[]},{phones:['+6281000000101']}]){
    assert.throws(()=>loadTraccarConfig({...settings,...changes}),/Invalid Traccar/);
  }
  process.env.SIGAP_TRACCAR_SMS='1';
  process.env.SIGAP_MESSAGECENTRAL_SMS='1';
  assert.throws(()=>traccarConfig(),/Invalid Traccar/);
});

test('Traccar outages never retry, echo upstream details or fall back',async()=>{
  for(const status of [0,301,401,429,500]){
    let attempted=0;
    const config=loadTraccarConfig(settings,async()=>{
      attempted++;
      if(!status) throw Error(settings.cloudToken);
      return new Response('sensitive',{status});
    });
    await assert.rejects(config.send(phone,'123456'),{message:'Traccar did not confirm SMS submission.'});
    assert.equal(attempted,1);
  }
});
