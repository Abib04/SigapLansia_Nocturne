import { chromium } from 'playwright-core';
import assert from 'node:assert/strict';
import { preview } from './preview.mjs';
import { mkdir, readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
const published=process.argv.includes('--public');
const server=published?null:await preview();
process.chdir(fileURLToPath(new URL('.',import.meta.url)));
const url=published?'https://sigaplansia.my.id':'http://127.0.0.1:'+server.address().port;
const browser=await chromium.launch({executablePath:process.env.CHROME_EXECUTABLE||'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,args:['--enable-unsafe-swiftshader','--use-angle=swiftshader','--disable-background-networking']});
const errors=[];
const results=published?'build/test-public':'build/test';
await mkdir(results,{recursive:true});
console.log('Testing',url);
async function open(width,height,fallback=false){
 const page=await browser.newPage({viewport:{width,height},reducedMotion:'reduce'});
 if(fallback)await page.addInitScript(()=>{
   const get=HTMLCanvasElement.prototype.getContext;
   HTMLCanvasElement.prototype.getContext=function(type,...args){
     return type==='webgl2'?null:get.call(this,type,...args);
   };
 });
 page.setDefaultTimeout(published?30000:7000);
 page.on('pageerror',e=>{console.error(e.message);errors.push(e.message)});
 page.on('console',m=>{if(m.type()==='error')console.log(m.text().slice(0,140))});
 page.on('request',r=>{if(!r.url().startsWith(url+'/'))errors.push('external request')});
 page.on('response',r=>{if(r.status()>=400)errors.push(r.url())});
 await page.goto(url+(fallback?'#demo':''),{waitUntil:'networkidle'});
 await page.evaluate(()=>document.fonts.ready);
 return page;
}
async function snap(page,name){
 await page.screenshot({path:results+'/'+name+'.png'});
 const box=await page.evaluate(()=>[innerWidth,document.documentElement.scrollWidth,document.querySelectorAll('[data-model] canvas').length]);
 console.log(name,...box);
 assert.equal(box[0],box[1]);
}
try {
 const page=await open(1440,965);
 const garden=await page.locator('#periods').count();
 assert.equal(garden,1);
 assert.equal(await page.getAttribute('link[rel="icon"]','href'),'./assets/sigap-favicon.png');
 assert.equal(await page.getAttribute('link[rel="apple-touch-icon"]','href'),'./assets/sigap-touch.png');
 assert.equal(await page.getAttribute('meta[property="og:image"]','content'),'https://sigaplansia.my.id/assets/sigap-share.png');
 assert.equal(await page.locator('img[src$="mark.svg"]').count(),0);
 for(const sel of ['header .brand img','footer .brand img','.preview-brand img','.back img']){
   const el=page.locator(sel);
   await el.evaluate(i=>i.decode());
   assert.equal(await el.getAttribute('alt'),'SigapLansia');
   assert.equal(await el.getAttribute('src'),sel==='.back img'?'./assets/sigap-wordmark.png':'./assets/sigap-header.png');
 }
 assert(await page.isVisible('.family-scene'));
 assert.match(await page.textContent('#family-title'),/Ibu dan anak/);
 assert.equal(await page.locator('.portrait,.island').count(),0);
 const animated='.first-wing';
 await page.waitForSelector(animated+'.rendered canvas');
 await snap(page,'desktop');
 const mobile=await open(390,844);
 await snap(mobile,'mobile');
 if(garden){
   for(const [period,feature] of [['evening','alarm'],['night','health'],['morning','check']]){
     await page.click('#periods [data-time="'+period+'"]');
     assert.equal(await page.getAttribute('body','data-time'),period);
     assert.equal(await page.locator('#periods [aria-pressed=true]').count(),1);
     assert.equal(await page.locator('.notice').getAttribute('data-open'),feature);
     if(period!=='morning')await snap(page,period);
     await page.click('.notice');
     assert(await page.isVisible('dialog'));
     await page.keyboard.press('Escape');
   }
   await mobile.click('#periods [data-time="night"]');
   await snap(mobile,'mobile-night');
   await mobile.click('#periods [data-time="morning"]');
   await page.setViewportSize({width:1366,height:768});
   await snap(page,'laptop');
   const controls=await page.locator('#periods').boundingBox();
   assert(controls.y+controls.height<=768);
   await page.setViewportSize({width:1440,height:965});
 }
 await page.locator('#fitur').scrollIntoViewIfNeeded();
 await page.evaluate(()=>document.querySelector('#fitur').scrollIntoView());
 await page.waitForTimeout(500);await snap(page,'features');
 await page.evaluate(()=>document.querySelector('#cara-kerja').scrollIntoView());
 await page.waitForTimeout(450);await snap(page,'phone');
 await page.click('[data-step="2"]');
 assert.match(await page.innerText('#screen'),/SIMULATED V1 WORKFLOW/);
 await page.click('#turn-left');
 assert(await page.locator('#screen').evaluate(el=>el.inert));
 await page.click('#turn-right');
 for (const step of [2,1,0]){
   await page.click('[data-step="'+step+'"]');
   await page.click('#screen .preview-btn');
   assert(await page.isVisible('dialog'));
   await page.keyboard.press('Escape');
 }
 await page.locator('#beranda').evaluate(e=>e.scrollIntoView());
 await page.click('.primary-demo');
 await snap(page,'demo');
 for(const arr of [[0,1,0],[0,0,0]]){
   for(const a of arr){
     assert(await page.isDisabled('[data-act=next]'));
     await page.click('[data-choice="'+a+'"]');await page.click('[data-act=next]');
   }
   assert.equal(await page.locator('.outcome').count(),3);
   assert.match(await page.locator('#panel .box b').textContent(),arr.includes(1)?/Perlu perhatian/:/Seperti biasa/);
   if(arr.includes(1))await page.click('[data-act=restart]');
 }
 await page.click('[data-act=close]');
 for(const card of await page.locator('.card').all()){
   await card.click();assert(await page.isVisible('dialog'));await page.keyboard.press('Escape');
 }
 await mobile.click('.menu');await mobile.click('nav a[href="#faq"]');
 await mobile.click('summary >> nth=1');assert(await mobile.isVisible('details[open] p'));
 await mobile.click('.top-cta');
 assert.match(await mobile.innerText('dialog'),/Pendaftaran Kader/);
 assert.match(await mobile.innerText('dialog'),/build 15/);
 assert.match(await mobile.innerText('dialog'),/ARMv7, ARM64, x86-64/);
 assert.match(await mobile.innerText('dialog'),/Need an account\? Contact your volunteer.*Register as a Kader/);
 assert.match(await mobile.innerText('dialog'),/OTP lewat SMS/);
 assert.match(await mobile.innerText('dialog'),/didaftarkan Kader/);
 assert.match(await mobile.innerText('dialog'),/Traccar Cloud.*HP tim/);
 assert.doesNotMatch(await mobile.innerText('dialog'),/Message Central/);
 assert.doesNotMatch(await mobile.innerText('dialog'),/Empat akun uji|kode uji/);
 assert.match(await mobile.innerText('dialog'),/Indonesia \(\+62\)/);
 if(await mobile.locator('a[download]').count())assert.match(await mobile.innerText('dialog'),/60,9 MB/);
 await mobile.keyboard.press('Escape');
 await mobile.click('[data-open="privacy"]');
 assert.match(await mobile.innerText('dialog'),/Traccar Cloud.*HP tim.*Firebase Authentication/);
 await mobile.keyboard.press('Escape');
 await mobile.click('#lang');await mobile.click('[data-lang=en]');
 assert.match(await mobile.textContent('#family-title'),/grandmother/);
 assert.match(await mobile.locator('h1').innerText(),/Stay Close/);
 await mobile.click('.top-cta');await snap(mobile,'download');
 const link=mobile.locator('a[download]');
 if(published)assert.equal(await link.count(),1);
 assert.match(await mobile.innerText('dialog'),/Kader registration/);
 assert.match(await mobile.innerText('dialog'),/Traccar Cloud.*team phone/);
 if(await link.count()){
   assert.match(await link.innerText(),/60\.9 MB/);
   const [d]=await Promise.all([mobile.waitForEvent('download'),link.click()]);
   assert.equal(await d.failure(),null);
   assert.equal(d.suggestedFilename(),'SigapLansia-1.0.0-15-universal.apk');
   const digest=createHash('sha256').update(await readFile(await d.path())).digest('hex');
   assert.equal(digest,'c1819d597cc28bca47f38885f0e179908ec4d97ab63600414bcdfd1ae734b045');
   console.log('Verified downloaded registration APK',digest);
 }
 await mobile.keyboard.press('Escape');
 for (const w of [320,360,710,768,1024,1280,1920]){
   await mobile.setViewportSize({width:w,height:850});await mobile.evaluate(()=>window.scrollTo(0,0));
   await snap(mobile,'en-'+w)
 }
 const fallback=await open(375,812,true);
 assert(await fallback.isVisible('[data-act=next]'));
 await fallback.keyboard.press('Escape');
 await fallback.waitForSelector('body.static-mode');
 assert.match(await fallback.locator(garden?'.stage-heart':'.heart').evaluate(el=>getComputedStyle(el).backgroundImage),/heart\.webp/);
 await snap(fallback,'fallback');
 await mobile.close();
 await fallback.close();
 await page.evaluate(()=>window.scrollTo(0,0));
 await page.emulateMedia({reducedMotion:'no-preference'});
 const movingModel=page.locator(animated+' canvas');
 const before=await movingModel.evaluate(el=>el.toDataURL());
 await page.mouse.move(145,120);
 await page.waitForFunction(({selector,data})=>document.querySelector(selector).toDataURL()!==data,{selector:animated+' canvas',data:before});
 await page.emulateMedia({reducedMotion:'reduce'});
 await page.locator('#spin').evaluate(el=>el.scrollIntoView({block:'center'}));
 const bounds=await page.locator('#spin').boundingBox();
 await page.mouse.move(bounds.x+35,bounds.y+160);
 await page.mouse.down();
 await page.mouse.move(bounds.x+235,bounds.y+160,{steps:8});
 await page.mouse.up();
 assert(await page.locator('#screen').evaluate(el=>el.inert));
 await page.click('#turn-right');
 assert(!await page.locator('#screen').evaluate(el=>el.inert));
 console.log('Passed moving WebGL and phone drag checks.');
 assert.deepEqual(errors,[]);
 console.log('Passed landing page checks.');
} finally {await browser.close();server?.close()}
