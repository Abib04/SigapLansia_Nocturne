import {
 createIcons, ArrowDown, ArrowRight, ArrowUp, ArrowUpRight, BellRing, BatteryFull,
 Check, ChevronDown, ChevronRight, ClipboardCheck, Download, FileHeart, Globe,
 HeartHandshake, HeartPulse, Menu, Play, Plus, RotateCcw, RotateCw, Signal,
 Wifi, X, ShieldCheck, Pill, Utensils, Smile, Clock, UserRound, MessagesSquare,
 CircleCheck, Smartphone, Info, Sun, Sunset, Moon
} from 'lucide';

const $ = q => document.querySelector(q);
const $$ = q => [...document.querySelectorAll(q)];
const icons = {ArrowDown,ArrowRight,ArrowUp,ArrowUpRight,BellRing,BatteryFull,Check,ChevronDown,ChevronRight,ClipboardCheck,Download,FileHeart,Globe,HeartHandshake,HeartPulse,Menu,Play,Plus,RotateCcw,RotateCw,Signal,Wifi,X,ShieldCheck,Pill,Utensils,Smile,Clock,UserRound,MessagesSquare,CircleCheck,Smartphone,Info,Sun,Sunset,Moon};
const paint = () => createIcons({icons, attrs:{'aria-hidden':'true'}, nameAttr:'data-lucide'});
const ic = name => `<i data-lucide="${name}"></i>`;
let english = false, current = 0, yaw = -18;
const t = (id,en) => english ? en : id;
const modal = $('#modal');
const cardTypes=['check','alarm','health','community'];
let modelLib;
const copy = () => [
 ['clipboard-check', t('Cek Harian','Daily Check'),t('Catat kabar lansia lewat tiga pertanyaan sederhana.','Share a daily update in three simple questions.'),
 t('Keluarga atau tetangga terverifikasi mencatat apakah lansia sudah minum obat, makan dengan baik, dan memiliki keluhan.','A family member or verified neighbor checks in about medication, meals, and any concerns.'),
 t('Satu catatan per lansia setiap hari. Jawaban yang memerlukan perhatian ditandai untuk ditinjau.','Each older adult gets one check per day. Responses that need attention are flagged for review.')],
 ['bell-ring',t('Pengingat & Alert','Reminders & Alerts'),t('Ingat waktu cek dan ketahui siapa yang perlu dihubungi.','Get check-in reminders and see who needs a call.'),
 t('Pukul 08.30 WIB, pendamping diingatkan jika cek belum masuk. Pukul 16.00 WIB, kader melihat siapa saja yang belum memberi kabar.','Caregivers are reminded at 08:30 WIB if a check is missing. At 16:00 WIB, volunteers see who still needs a check-in.'),
 t('Lansia yang tinggal sendiri diprioritaskan. Kader mencatat hasil telepon atau kunjungan agar tindak lanjutnya jelas.','People who live alone come first. A volunteer records the outcome of a call or visit for the rest of the team.')],
 ['file-heart',t('Kartu Darurat','Emergency Card'),t('Buka ringkasan tujuh hari terakhir, bahkan saat offline.','Access the last seven days of updates even when offline.'),
 t('Kartu menyatukan kontak keluarga, informasi yang dilaporkan pendamping, dan riwayat cek tujuh hari.','The card brings together family contacts, caregiver-reported information and seven days of check-ins.'),
 t('Buka kartu saat terhubung agar salinan terakhir tersimpan di perangkat. Ringkasan ini tidak memberikan diagnosis.','Open the card online first to save a copy to the device. This summary provides no diagnosis.')],
 ['heart-handshake',t('Tindak Lanjut','Follow-up'),t('Ikuti penanganan keluhan dari laporan hingga selesai.','Follow a concern from the first report to resolution.'),
 t('Kader menerima keluhan, menghubungi keluarga, lalu mencatat tindak lanjut. Jika diperlukan, kader dapat meneruskan laporan ke Puskesmas simulasi.','A volunteer receives a concern, contacts the family and records the follow-up. They can also forward the report to a simulated clinic.'),
 t('SIMULATED V1 WORKFLOW · Balasan Puskesmas adalah contoh koordinasi. Tidak ada pengiriman ke layanan kesehatan nyata.','SIMULATED V1 WORKFLOW · The clinic response illustrates coordination. No information is sent to an actual clinic.')]
];
const steps = () => [
 [t('Keluarga & tetangga','Family & neighbors'), t('Pendamping yang sudah terhubung mengisi cek harian dan menyampaikan keluhan jika ada.','Linked family members and verified neighbors share a check-in and report any concerns.')],
 [t('Kader Posyandu','Posyandu volunteer'), t('Kader memeriksa laporan yang belum masuk dan mencatat hasil telepon atau kunjungan.','Volunteers review missed check-ins and record the outcome of a phone call or visit.')],
 [t('Puskesmas (simulasi)','Puskesmas (simulation)'), t('Dalam simulasi, petugas membalas rujukan. Kader meninjau balasan dan menyelesaikan laporan.','In the simulation, clinic staff respond to a referral. The volunteer reviews the response and closes the case.')]
];
const questions = () => [
 [t('Siapa yang bisa menggunakan SigapLansia?','Who can use SigapLansia?'),t('Keluarga dan tetangga terverifikasi mendampingi lansia yang ditautkan oleh kader Posyandu. Kader mengelola data dan tindak lanjut. Peran Puskesmas masih disimulasikan.','Families and verified neighbors support older adults linked to them by Posyandu volunteers. Volunteers manage profiles and follow-up. Clinic coordination is simulated.')],
 [t('Bagaimana cara mendaftar?','How do I sign up?'),t('Untuk mendaftar sebagai Kader, minta tim SigapLansia mengizinkan nomor Indonesia (+62) milikmu. Kader bisa membuat Posyandu atau bergabung lewat undangan. Setelah Kader mendaftarkan pendamping dan petugas Puskesmas, mereka bisa masuk dengan nomor masing-masing.', 'To register as a Kader, ask the team to approve your Indonesian number (+62). A Kader can create a Posyandu or join by invitation. Caregivers and clinic staff can sign in once their Kader registers them.')],
 [t('Apakah bisa digunakan tanpa internet?','Can I use it offline?'),t('Kartu Darurat yang pernah dibuka dapat dilihat kembali di perangkat yang sama. Cek harian yang mengantre perlu disinkronkan kembali saat online. Masuk dan memperbarui data memerlukan internet.','You can reopen a saved Emergency Card on the same device. Queued daily check-ins need to sync once online. Internet access is required for sign-in and updates.')],
 [t('Apa yang terjadi jika cek harian terlewat?','What if a daily check is missed?'),t('Jika cek belum masuk pukul 16.00 WIB, laporan masuk ke daftar tindak lanjut kader. Kader bisa menelepon atau berkunjung. Peringatan ini menandakan kabar belum diterima.','At 16:00 WIB a missing check appears on the volunteer follow-up list. Volunteers can call or visit. The alert means an update has not arrived yet.')],
 [t('Apakah demo ini menggunakan data asli?','Does the demo use real data?'),t('Semua contoh memakai data fiktif. Jawaban demo web hanya ada selama sesi di halaman ini dan tidak dikirim ke Firebase. Jangan memasukkan informasi kesehatan pribadi saat mencoba aplikasi.','All examples are fictional. Web demo answers stay in this page and are never sent to Firebase. Please keep personal health information out of the pilot.')]
];
function renderSections(){
 $('#cards').innerHTML = copy().map(([icon,title,desc],i)=>`<button class="card" data-open="${cardTypes[i]}"><span class="card-icon" data-model="${cardTypes[i]}" aria-hidden="true">${ic(icon)}</span><span class="go">${ic('arrow-up-right')}</span><strong>${title}</strong><span class="desc">${desc}</span></button>`).join('');
 $('#questions').innerHTML = questions().map(([title,answer])=>`<details name="questions"><summary>${title}${ic('plus')}</summary><p>${answer}</p></details>`).join('');
 $('#steps').innerHTML=steps().map(([name,text],i)=>`<button data-step="${i}" aria-controls="screen"><span class="num">0${i+1}</span><span><strong>${name}</strong><small>${text}</small></span>${ic('chevron-right')}</button>`).join('');
 renderPhone();
 modelLib?.mount();
}
const phone=$('#phone'), spin=$('#spin');
for(let n=-9;n<=9;n+=1.5){
 const side=document.createElement('div');side.className='phone-face';side.style.setProperty('--z',n+'px');phone.prepend(side);
}
function turn(angle){
 yaw=angle;
 phone.style.setProperty('--yaw',yaw+'deg');
 $('#screen').inert=Math.cos(yaw*Math.PI/180)<0;
}
function renderPhone(){
 $$('#steps button').forEach((e,i)=>{
   e.setAttribute('aria-pressed',String(i===current));e.classList.toggle('active',i===current);e.querySelector('small').hidden = i!==current;
 });
 const data=[
  [t('Halo, Ratna!','Hello, Ratna!'),t('Cek harian','Daily check'),t('Ibu Siti','Ibu Siti'),t('3 pertanyaan hari ini','3 questions today'),[['pill',t('Minum obat','Medication')],['utensils',t('Makan dengan baik','Meals')],['smile',t('Kondisi hari ini','Daily condition')]],t('Mulai cek','Start check')],
  [t('Halo, Dewi!','Hello, Dewi!'),t('Belum ada kabar','Missing check-in'),t('Ibu Lastri','Ibu Lastri'),t('Tinggal sendiri · Prioritas 1','Lives alone · Priority 1'),[['clock',t('Belum dicek · 16.00 WIB','Check missing · 16:00 WIB')],['user-round',t('Hubungi keluarga','Contact family')],['clipboard-check',t('Catat tindak lanjut','Log follow-up')]],t('Tinjau laporan','Review alert')],
  [t('Rujukan masuk','New referral'),'SIMULATED V1 WORKFLOW',t('Ibu Siti','Ibu Siti'),t('Dari Kader Dewi','From volunteer Dewi'),[['file-heart',t('Ringkasan 7 hari','7-day overview')],['messages-square',t('Koordinasi kunjungan','Coordinate visit')],['clipboard-check',t('Catatan kader','Volunteer notes')]],t('Tentang simulasi','About this simulation')]
 ][current];
 $('#screen').innerHTML=`<div class="preview-brand"><img src="./assets/sigap-header.png" alt="SigapLansia" width="840" height="184"> <span>Demo</span></div><h3>${data[0]}</h3><div class="preview-patch">${data[1]}<b>${data[2]}</b>${data[3]}</div>${data[4].map(([ico,label])=>`<div class="preview-row">${ic(ico)}<b>${label}</b></div>`).join('')}<button class="preview-btn" data-open="${['demo','alarm','community'][current]}">${data[5]}</button><div class="preview-line">${t('Pratinjau · Data contoh','Preview · Sample data')}</div>`;
 paint();
}
$('#steps').onclick=e=>{
 const b=e.target.closest('[data-step]');if(!b)return;
 current=Number(b.dataset.step);
 turn(360*Math.round(yaw/360)+[-18,14,-12][current]);
 renderPhone();
};
let gesture;
spin.onpointerdown=e=>{
 if(e.button!==0||e.target.closest('button'))return;
 gesture={pos:e.clientX,base:yaw};spin.setPointerCapture(e.pointerId);spin.classList.add('grabbing');
};
spin.onpointermove=e=>{if(gesture) turn(gesture.base+(e.clientX-gesture.pos)*.82)};
spin.onlostpointercapture=()=>{
 if(!gesture)return;
 spin.classList.remove('grabbing');gesture=null;
 const snap=180*Math.round(yaw/180);
 turn(snap+(snap%360===0?[-18,14,-12][current]:-10));
};
$('#turn-left').onclick=()=>turn(yaw-180);
$('#turn-right').onclick=()=>turn(yaw+180);
const action=(text,action,icon='arrow-right')=>`<button class="button" data-act="${action}">${text}${ic(icon)}</button>`;
const label=(icon,text)=>`<span class="label">${ic(icon)}${text}</span>`;
const panel=$('#panel');
function show(content){
 panel.innerHTML=content;
 panel.querySelector('h2').id='modal-heading';
 paint();
 if(!modal.open)modal.showModal();
 modal.scrollTop=0;
 const title=$('#modal-heading');title.tabIndex=-1;title.focus({preventScroll:true});
}
const quiz=()=>[
 ['pill',t('Apakah Ibu Siti sudah minum obat hari ini?','Has Ibu Siti taken her medication today?'),t('Sudah','Yes'),t('Belum','Not yet'),t('Obat','Medication')],
 ['utensils',t('Bagaimana makan Ibu Siti hari ini?','How has Ibu Siti been eating today?'),t('Makan dengan baik','Eating well'),t('Tidak makan','Not eating'),t('Makan','Meals')],
 ['smile',t('Bagaimana kondisi Ibu Siti hari ini?','How is Ibu Siti feeling today?'),t('Seperti biasa','As usual'),t('Ada keluhan','Has a concern'),t('Kondisi','Condition')]
];
let index=0,answers=[];
function ask(){
 const rows=quiz();
 if(index===rows.length){
   const flag=answers.includes(1);
   show(`${label('circle-check',t('Hasil simulasi','Demo result'))}<h2>${t('Cek harian selesai','Daily check complete')}</h2>
   <p>${t('Ringkasan Ibu Siti hari ini','Today’s summary for Ibu Siti')}</p>${rows.map((q,i)=>`<div class="outcome"><span>${q[4]}</span><b class="${answers[i]?'attn':''}">${q[answers[i]+2]}</b></div>`).join('')}
   <div class="box"><b>${flag?t('Perlu perhatian','Needs attention'):t('Seperti biasa','As usual')}</b>${flag?t('Ada jawaban yang perlu ditinjau pendamping. Tidak ada laporan yang dikirim dari demo ini.','A caregiver should review the flagged answers. This demo sends no reports.'):t('Semua jawaban tercatat di simulasi. Di aplikasi, cek ini masuk ke ringkasan tujuh hari.','All answers are in the demo. In the app, this check appears in the seven-day summary.')}</div>
   ${action(t('Selesai','Done'),'close','check')}<button class="minor" data-act="restart">${t('Ulangi demo','Restart demo')}</button>`);return;
 }
 const q=rows[index];
 show(`${label('clipboard-check',t('Demo cek harian','Daily check demo')+' · '+(index+1)+'/3')}
  <div class="progress">${rows.map((_,i)=>`<span class="${index>=i?'done':''}"></span>`).join('')}</div>
  <div class="q-icon">${ic(q[0])}</div><h2>${q[1]}</h2>
  <p>${t('Data contoh · Jawaban tidak dikirim.','Sample data · Answers stay on this page.')}</p>
  ${[0,1].map(i=>`<button class="option" data-choice="${i}" aria-pressed="${answers[index]===i}">${q[2+i]}</button>`).join('')}
  ${action(index===2?t('Lihat ringkasan','View summary'):t('Lanjut','Next'),'next')}
  ${index?`<button class="minor" data-act="back">${t('Kembali','Back')}</button>`:''}`);
 $('[data-act=next]').disabled=answers[index]===undefined;
}
function openPanel(kind){
 if(kind==='demo'){index=0;answers=[];ask();return}
 if(kind==='download'){
  const cta=__APK__?`<a class="button" download href="${__APK__}">${ic('download')} ${t('Unduh APK','Download APK')} · ${english?__APK_MB__:__APK_MB__.replace('.',',')} MB</a>`:`<p>${t('APK tersedia pada rilis publik.','APK available on the public release.')}</p>`;
  show(`${label('smartphone',t('Android · Versi uji','Android · Test build'))}<h2>${t('SigapLansia untuk Android','SigapLansia for Android')}</h2>
  <p>1.0.0 (build 14) · Android 7.0+ · ARMv7, ARM64, x86-64</p>
  <p>${t('APK ini memakai tanda tangan pengembangan. Gunakan data lansia fiktif saat menguji aplikasi.','This APK is signed with a development key. Use fictional senior records during testing.')}</p>
  ${cta}
  <p>${t('Buka aplikasi setelah memperbarui. Izinkan notifikasi dan aktifkan banner atau notifikasi mengambang di pengaturan HP.', 'Open the app after updating. Allow notifications and enable banners or floating notifications in your phone settings.')}</p>
  <div class="box"><b>${t('Pendaftaran Kader','Kader registration')}</b>${t('Untuk membuat Posyandu, ketuk “Need an account? Contact your volunteer” lalu “Register as a Kader”. Pendamping dan petugas Puskesmas masuk dengan nomor Indonesia (+62) yang didaftarkan Kader.', 'To create a Posyandu, tap “Need an account? Contact your volunteer” and then “Register as a Kader”. Caregivers and clinic staff sign in with the Indonesian number (+62) registered by their Kader.')}</div>
  <p><b>${t('OTP lewat SMS','SMS verification')}</b> ${t('Gunakan nomor Kader yang disetujui tim atau nomor yang didaftarkan Kader. Traccar Cloud meneruskan nomor dan kode ke HP tim yang mengirim SMS. Masukkan enam digit hanya di aplikasi. Jangan balas SMS atau bagikan kode.', 'Use an approved Kader number or a number registered by your Kader. Traccar Cloud forwards your number and code to the team phone that sends the SMS. Enter the six digits in the app only. Never reply or share the code.')}</p>
  <button class="minor" data-act="restart">${t('Coba demo web','Try the web demo')}</button>`);return;
 }
 if(kind==='privacy'){
  show(`${label('shield-check','SigapLansia')}<h2>${t('Privasi & data uji','Privacy & test data')}</h2>
  <p>${t('Demo web ini berjalan di browser. Jawaban hilang saat demo ditutup. Halaman ini tidak memakai pelacak iklan. Server dapat mencatat permintaan halaman dan unduhan.','The web demo runs in your browser. Closing it clears the answers. This page uses no ad trackers. The server may log page visits and downloads.')}</p>
  <p>${t('Saat kamu meminta OTP, Traccar Cloud dan HP tim menerima nomor tujuan serta kode untuk mengirim SMS. Server SigapLansia memeriksa kode. Firebase Authentication mengelola akun dan menyimpan nomor untuk login.', 'When you request a code, Traccar Cloud and the team phone receive your number and code to send an SMS. SigapLansia checks the code. Firebase Authentication manages your account and stores your number for sign-in.')}</p>
  <p>${t('Laporan uji tersimpan di Firestore dan kartu terakhir bisa tersimpan di ponsel. Gunakan data lansia fiktif.', 'Firestore stores test reports and your device may retain the latest card. Use fictional senior records.')}</p>
  <p>${t('Layanan ini membantu koordinasi. Peran Puskesmas hanya simulasi dan tidak memberikan diagnosis.','This service helps coordinate care. Clinic interactions are simulated and provide no diagnosis.')}</p>${action(t('Tutup','Close'),'close','check')}`);return;
 }
 const [icon,title,desc,extra,note]=copy()[cardTypes.indexOf(kind)];
 show(`${label(icon,t('Fitur utama','Feature'))}<h2>${title}</h2><p>${extra}</p><div class="box">${note}</div>
 ${kind==='check'?action(t('Coba cek harian','Try daily check'),'restart'):action(t('Lihat cara kerja','See how it works'),'workflow')}`);
}
panel.addEventListener('click',e=>{
 const choice=e.target.closest('[data-choice]');
 if(choice){
  answers[index]=Number(choice.dataset.choice);
  $$('.option').forEach((el,i)=>el.setAttribute('aria-pressed',String(i===answers[index])));
  $('[data-act=next]').disabled=false;return;
 }
 const a=e.target.closest('[data-act]')?.dataset.act;
 if(a==='next'&&answers[index]!==undefined){index++;ask()}
 if(a==='back'&&index>0){index--;ask()}
 if(a==='restart')openPanel('demo');
 if(a==='workflow'){
  const key=$('#modal-heading').innerText;
  const active=copy().findIndex(item=>item[1]===key);
  modal.close();
  $$('#steps button')[[0,1,0,2][active]??0].click();
  location.hash='cara-kerja';
  $('#cara-kerja').scrollIntoView();
 }
 if(a==='close')modal.close();
});
$('.close').onclick=()=>modal.close();
modal.onclick=e=>{if(e.target===modal)modal.close()};
modal.onclose=()=>{answers=[];index=0;panel.replaceChildren()};
// These are illustrative checkpoints. The web scene never creates an alert.
function renderTime(){
 const period=document.body.dataset.time;
 const [symbol,feature,time,description]={
   morning:['bell-ring','check','08.30',t('Waktunya cek harian','Time for a daily check')],
   evening:['messages-square','alarm','16.00',t('Kader cek laporan masuk','Volunteers review updates')],
   night:['file-heart','health','20.00',t('Lihat ringkasan 7 hari','View the 7-day summary')]
 }[period];
 const notice=$('.notice');
 notice.dataset.open=feature;
 $('.update-symbol').innerHTML=ic(symbol);
 $('.update-copy small').textContent=time+' WIB';
 $('.update-copy strong').textContent=description;
 $('#periods').setAttribute('aria-label',t('Waktu dalam simulasi','Example time of day'));
 $$('#periods button').forEach(button=>{
   button.setAttribute('aria-pressed',String(button.dataset.time===period));
 });
 paint();
}
$('#periods').onclick=e=>{
 const choice=e.target.closest('button[data-time]');
 if(!choice || choice.dataset.time===document.body.dataset.time)return;
 document.body.dataset.time=choice.dataset.time;
 renderTime();
 if(!matchMedia('(prefers-reduced-motion:reduce)').matches){
   $('.update').animate([{opacity:.4,translate:'0 8px'},{opacity:1,translate:'0 0'}],{duration:360,easing:'ease-out'});
 }
};
function revealOnScroll(){
 if(!('IntersectionObserver' in window))return;
 const observer=new IntersectionObserver(entries=>{
   for(const entry of entries)if(entry.isIntersecting){
     entry.target.classList.add('entering');
     observer.unobserve(entry.target);
   }
 },{threshold:.08});
 $$('.section h2,#cards,.stage,#questions,.cta').forEach(node=>observer.observe(node));
}
const language=$('#lang'), languages=$('#languages'), menu=$('.menu'), navigation=$('nav');
function toggleLanguage(open){languages.hidden=!open;language.setAttribute('aria-expanded',String(open))}
function toggleMenu(open){navigation.classList.toggle('open',open);menu.setAttribute('aria-expanded',String(open))}
const originals=new Map($$('[data-en]').map(node=>[node,node.textContent]));
function translate(code){
 english=code==='en';document.documentElement.lang=code;
 document.title='SigapLansia — '+t('Selalu Dekat, Selalu Sigap','Stay Close, Stay Ready');
 originals.forEach((s,el)=>el.textContent=english?el.dataset.en:s);
 $('#lang span').textContent=code.toUpperCase();
 for(const [selector,id,en] of [
  ['.top-cta','Unduh APK','Get APK'],['.close','Tutup','Close'],['#lang','Pilih bahasa','Choose language'],['nav','Navigasi','Navigation'],
  ['#turn-left','Putar ke kiri','Rotate left'],['#turn-right','Putar ke kanan','Rotate right'],['footer a:last-child','Kembali ke atas','Back to top']
 ]) $(selector).setAttribute('aria-label',t(id,en));
 $$('[data-lang]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.lang===code)));
 renderSections();
 renderTime();
}
document.addEventListener('click',e=>{
 const target=e.target;
 toggleLanguage(Boolean(target.closest('#lang'))&&languages.hidden);
 toggleMenu(Boolean(target.closest('.menu'))&&!navigation.classList.contains('open'));
 const choice=target.closest('[data-lang]');if(choice){translate(choice.dataset.lang);language.focus()}
 const open=target.closest('[data-open]');if(open)openPanel(open.dataset.open);
});
document.addEventListener('keydown',e=>{
 if(e.key==='Escape'){toggleMenu(false);toggleLanguage(false)}
});
const links=$$('nav a');
const sections=links.map(a=>$(a.hash));
let activeSection='';
const header=$('header');
function onScroll(){
 header.classList.toggle('scrolled',scrollY>36);
 const active=sections.filter(section=>section.getBoundingClientRect().top<=innerHeight*.32).pop()||sections[0];
 if(active.id===activeSection)return;
 activeSection=active.id;
 links.forEach(a=>a.toggleAttribute('aria-current',false));
 links[sections.indexOf(active)].setAttribute('aria-current','location');
}
window.addEventListener('scroll',onScroll,{passive:true});
window.addEventListener('resize',()=>{if(innerWidth>800)toggleMenu(false);onScroll()});
translate('id');
revealOnScroll();
onScroll();
if(location.hash==='#demo')openPanel('demo');
import('./models.js').then(lib=>{modelLib=lib;lib.mount()}).catch(()=>document.body.classList.add('static-mode'));
