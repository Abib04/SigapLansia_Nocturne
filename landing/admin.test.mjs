import {chromium} from 'playwright-core';
import {mkdir} from 'node:fs/promises';
import assert from 'node:assert/strict';
import {preview} from './preview.mjs';

const live=process.argv.includes('--public');
const server=live?null:await preview();
const origin=live?'https://sigaplansia.my.id':'http://127.0.0.1:'+server.address().port;
const out=live?'build/admin-public':'build/admin-test';
await mkdir(out,{recursive:true});
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_EXECUTABLE||
  'C:/Program Files/Google/Chrome/Application/chrome.exe',args:['--disable-background-networking']});
try {
  const page=await browser.newPage({viewport:{width:1366,height:820}});
  const errors=[];
  page.on('pageerror',err=>errors.push(err.message));
  page.setDefaultTimeout(live?60000:7000);
  page.on('requestfailed',req=>console.log('Network error',new URL(req.url()).pathname,req.failure()?.errorText));
  const users=['Dewi Utami','Lina Sari','Aditya Hasan','Nadia Putri','Anita Wulandari'].map((name,i)=>({
    id:String(i),name,role:['cadre','neighbor','family','puskesmas','family'][i],siteId:String(i%2),
    site:i%2?'Posyandu Mawar':'Posyandu Melati',suffix:'123'+i,created:Date.now()-86400000*i,
    signedIn:i===1?null:Date.now()-3600000*i,status:i===1?'pending_activation':i===4?'paused':'active',
    linked:true,allowed:i!==4,version:'test',verified:i!==1,
  }));
  let loggedIn=false;
  if(!live)await page.route('**/dashboard/api',route=>{
    const data=route.request().postDataJSON().data;
    if(data.action==='login')loggedIn=true;
    if(!loggedIn)return route.fulfill({status:401,json:{error:{}}});
    if(data.action==='logout')loggedIn=false;
    const row=users.find(u=>u.id===data.id);
    if(data.action==='rename')row.name=data.name;
    if(data.action==='pause')row.status='admin_paused';
    if(data.action==='resume')row.status='active';
    if(data.action==='blockSms'){row.allowed=false;row.blocked=true}
    if(data.action==='unblockSms'){row.allowed=true;row.blocked=false}
    return route.fulfill({json:{result:{rows:users,at:Date.now(),expires:Date.now()+1800000,used:1,limit:5}}});
  });
  const snap=async name=>{
    await page.evaluate(()=>document.fonts.ready);
    const size=await page.evaluate(()=>[document.documentElement.scrollWidth,window.innerWidth]);
    assert.equal(...size);
    await page.screenshot({path:out+'/'+name+'.png',fullPage:true});
  };
  const first=page.waitForResponse(r=>r.url()===origin+'/dashboard/api');
  await page.goto(origin+'/dashboard',{waitUntil:'domcontentloaded'});
  assert.equal((await first).status(),401);
  await page.waitForSelector('#auth');
  assert.equal(await page.locator('#records tr').count(),0);
  await snap('login');
  await page.setViewportSize({width:360,height:800});
  await snap('login-mobile');
  if(!live) {
    await page.fill('#password','test-interface-only');
    await page.click('#login button[type=submit]');
    await page.waitForSelector('#records tr');
    for(const width of [320,390,768,1024,1366]){
      await page.setViewportSize({width,height:860});
      await snap('accounts-'+width);
    }
    await page.selectOption('#status','never');
    assert.equal(await page.locator('#records tr').count(),1);
    await page.fill('#query','0000');
    await page.click('#clear');
    await page.fill('#query','1231');
    await page.click('.manage');
    await snap('detail');
    await page.click('[data-do=rename]');
    await page.fill('#new-name','Lisa <img src=x>');
    await page.click('#confirm button[type=submit]');
    await page.waitForSelector('#records b:has-text("Lisa")');
    assert.equal(await page.locator('#records img').count(),0);
    for (const action of ['pause','resume','blockSms','unblockSms']) {
      await page.click('.manage');
      await page.click('[data-do='+action+']');
      const refreshed=page.waitForResponse(r=>r.url()===origin+'/dashboard/api'&&r.request().postDataJSON().data.action==='list');
      await page.click('#confirm button[type=submit]');
      await refreshed;
      await page.waitForSelector('#refresh:enabled');
    }
    await page.click('#logout');
    await page.waitForSelector('#auth');
    assert.equal(await page.locator('#records tr').count(),0);
  }
  assert.deepEqual(errors,[]);
  console.log('Admin checks passed',live?'public login and anonymous rejection':'login, screens, filters, rename, pause, resume, SMS controls, logout');
} finally {await browser.close();server?.close()}
