const {test} = require('node:test');
const assert = require('node:assert/strict');
const {zenzivaSender,loadSmsConfig,ZenzivaFailure} = require('../lib/vps/zenziva');
const phone = '+6281000000711';

test('Zenziva SMS OTP uses the dedicated HTTPS route with a local destination and no redirects',async()=>{
  let calls=0;
  const sender=zenzivaSender('test-user','mock-api',async(url,init)=>{
    ++calls;
    assert.equal(url,'https://console.zenziva.net/masking/api/sendOTP/');
    assert.equal(init.method,'POST');
    assert.equal(init.redirect,'error');
    assert.ok(init.signal instanceof AbortSignal);
    assert.ok(init.body instanceof URLSearchParams);
    const {message,...other}=Object.fromEntries(init.body.entries());
    assert.deepEqual(other,{userkey:'test-user',passkey:'mock-api',to:'081000000711'});
    assert.match(message,/SigapLansia: 012345/);
    assert(message.length<=160);
    return Response.json({status:'1',messageId:'123'});
  });
  await sender(phone,'012345');
  await assert.rejects(sender('+16505550101','123456'));
  await assert.rejects(sender(phone,'12345a'));
  assert.equal(calls,1);
});
test('OTP wire format keeps both credentials out of the URL and round-trips reserved characters',async()=>{
  const user='account+&=%', pass='test+/&%3D=?';
  let wire;
  const sender=zenzivaSender(user,pass,async(url,init)=>{
    wire=new Request(url,init);
    return Response.json({status:'1',messageId:'157365',to:'081000000711',text:'Success'});
  });
  await sender(phone,'001234');
  assert.equal(wire.url,'https://console.zenziva.net/masking/api/sendOTP/');
  assert.equal(wire.method,'POST');
  assert.equal(wire.headers.get('content-type'),'application/x-www-form-urlencoded');
  assert.equal(wire.headers.get('accept'),'application/json');
  const fields=new URLSearchParams(await wire.text());
  assert.deepEqual([...fields.keys()].sort(),['message','passkey','to','userkey']);
  assert.equal(fields.get('userkey'),user);
  assert.equal(fields.get('passkey'),pass);
  assert.equal(fields.get('to'),'081000000711');
  assert.match(fields.get('message'),/001234/);
});
test('only an explicit invalid key response is classified as a bad key',async()=>{
  const cases=[
    [200,'Userkey invalid','key'], [200,'API key tidak memiliki akses OTP','access'],
    [200,'Sender ID belum aktif untuk userkey','sender'], [200,'Passkey: saldo kurang','balance'],
    [200,'Invalid phone number for API key','phone'], [200,'Check userkey','rejected'],
    [401,'','auth'],[403,'','access'],[429,'','limit'],[502,'','uncertain'],
  ];
  for(const [http,text,reason] of cases){
    let calls=0;
    const send=zenzivaSender('test','private',async()=>{
      ++calls;
      return Response.json({status:0,text:text+' private'},{status:http});
    });
    await assert.rejects(send(phone,'123456'),error=>{
      assert.ok(error instanceof ZenzivaFailure);
      assert.equal(error.reason,reason);
      assert.doesNotMatch(error.message+JSON.stringify(error),/private|123456|081000000711/);
      return true;
    });
    assert.equal(calls,1);
  }
});
test('recognize local or international receipts and fail closed on a different number',async()=>{
  for(const to of ['081000000711','6281000000711',phone]){
    await zenzivaSender('test','mock',async()=>Response.json({status:1,messageId:123,to}))(phone,'123456');
  }
  await assert.rejects(zenzivaSender('test','mock',async()=>Response.json({
    status:'1',messageId:'123',to:'081000000712',
  }))(phone,'123456'),{reason:'uncertain'});
});
test('transport errors are redacted and ambiguous responses never trigger a second SMS',async()=>{
  const failures=[()=>Response.json({status:'0',text:'private'}),()=>Response.json({status:'1'}),
    ()=>Response.json({status:'1',messageId:'12'},{status:503}),()=>new Response('not JSON'),
    ()=>{throw new Error('private');}];
  let calls=0;
  for(const failure of failures){
    const send=zenzivaSender('test','secret',async()=>{calls++;return failure()});
    await assert.rejects(send(phone,'123456'),{message:'SMS submission not confirmed.'});
  }
  assert.equal(calls,failures.length);
});
test('SMS credentials require explicit Indonesian team members, a secret and a bounded quota',()=>{
  const cfg={secret:'f'.repeat(64),userkey:'test',passkey:'mock',dailyLimit:5,phones:[phone]};
  assert.ok(loadSmsConfig(cfg).recipients.has(phone));
  for(const override of [{dailyLimit:0},{dailyLimit:11},{dailyLimit:2.5},{phones:[]},{phones:['*']},
    {phones:['+6281000000103']},{phones:['+16505550101']},{secret:''},{userkey:''},{passkey:'bad\nvalue'}]){
    assert.throws(()=>loadSmsConfig({...cfg,...override}),/Invalid SMS credential/);
  }
});
