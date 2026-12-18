import {createIcons, ShieldCheck, LogOut, LockKeyhole, Eye, EyeOff, ArrowRight, RefreshCw,
  Users, UserCheck, Clock, MessageSquare, Search, ChevronLeft, ChevronRight, X, Pencil} from 'lucide';
const $ = selector => document.querySelector(selector);
const icons = {ShieldCheck,LogOut,LockKeyhole,Eye,EyeOff,ArrowRight,RefreshCw,Users,UserCheck,
  Clock,MessageSquare,Search,ChevronLeft,ChevronRight,X,Pencil};
const paint = () => createIcons({icons,attrs:{'aria-hidden':'true'}});
const roleNames = {cadre:'Kader',family:'Caregiver · Keluarga',neighbor:'Caregiver · Tetangga',puskesmas:'Puskesmas'};
const states = {active:'Aktif',pending_activation:'Belum aktivasi',paused:'Dijeda',admin_paused:'Dijeda admin'};
const modal=$('#detail'), size=10;
let rows=[], page=0, selected, action, loading=false, revision=0, expiry, notification;
const paused = user=>['paused','admin_paused'].includes(user.status);
const text = (selector,value)=>{$(selector).textContent=value};
function message(selector,value='') {
  text(selector,value);
  $(selector).hidden=!value;
}
function node(tag,value,cls='') {
  const el=document.createElement(tag);
  el.textContent=value;
  el.className=cls;
  return el;
}
function when(value,year=false) {
  if(!value)return 'Belum masuk';
  return new Date(value).toLocaleString('id-ID',{timeZone:'Asia/Jakarta',day:'numeric',month:'short',
    ...(year?{year:'numeric'}:{}),hour:'2-digit',minute:'2-digit'});
}
async function api(data) {
  const res=await fetch('/dashboard/api',{method:'POST',cache:'no-store',redirect:'error',
    headers:{'Content-Type':'application/json','X-Sigap-Admin':'1'},body:JSON.stringify({data}),
    signal:AbortSignal.timeout(25000)});
  if(!res.ok) throw Object.assign(new Error(),{status:res.status});
  return (await res.json()).result;
}
function errorText(error) {
  return ({403:'Sandi belum cocok. Periksa lagi.',429:'Terlalu banyak percobaan. Tunggu 15 menit.',
    404:'Akses admin belum diaktifkan di server.',409:'Akun sudah berubah. Tutup detail dan segarkan daftar.',
    400:'Periksa isian dan coba lagi.'})[error.status] || 'Tidak dapat menghubungi server. Silakan coba lagi.';
}
function maskPassword() {
  $('#password').type='password';
  $('#view').setAttribute('aria-label','Tampilkan sandi');
  $('#view').replaceChildren(icon('eye'));
  paint();
}
function loginScreen(note='') {
  revision++;
  clearTimeout(expiry);
  modal.close();
  $('#panel').hidden=$('#logout').hidden=$('#splash').hidden=true;
  $('#auth').hidden=false;
  rows=[]; selected=null; page=0;
  $('#login').reset(); maskPassword();
  $('#records').replaceChildren();
  $('#site').length=1;
  for(const selector of ['#total','#active','#pending','#usage','#updated','#count'])text(selector,'');
  $('#query').value=$('#role').value=$('#status').value='';
  message('#problem');message('#auth-error',note);message('#toast');
}
function icon(name) {
  const i=document.createElement('i');i.dataset.lucide=name;return i;
}
$('#view').onclick=()=>{
  if($('#password').type==='text')return maskPassword();
  $('#password').type='text';
  $('#view').setAttribute('aria-label','Sembunyikan sandi');
  $('#view').replaceChildren(icon('eye-off'));paint();
};
$('#login').onsubmit=async event=>{
  event.preventDefault();
  const submit=$('#login button[type=submit]');
  submit.disabled=true;
  message('#auth-error');
  const password=$('#password').value;
  $('#password').value='';
  maskPassword();
  try {
    await api({action:'login',password});
    await refresh();
  } catch(err) {message('#auth-error',errorText(err))}
  finally {submit.disabled=false}
};
$('#logout').onclick=async()=>{
  $('#logout').disabled=true;
  try {await api({action:'logout'}); loginScreen()}
  catch(err) {if(err.status===401)loginScreen();else message('#problem','Gagal keluar. Periksa koneksi dan coba lagi.')}
  finally {$('#logout').disabled=false}
};
async function refresh() {
  if(loading || modal.open)return;
  const current=revision;
  loading=$('#refresh').disabled=true;
  try {
    const result=await api({action:'list'});
    if(current!==revision)return;
    clearTimeout(expiry);
    expiry=setTimeout(()=>loginScreen('Sesi berakhir. Silakan masuk kembali.'),Math.max(0,result.expires-result.at));
    rows=result.rows;
    $('#auth').hidden=$('#splash').hidden=true;
    $('#panel').hidden=$('#logout').hidden=false;
    message('#problem');
    text('#updated','Diperbarui '+when(result.at)+' WIB');
    text('#total',rows.length);
    text('#active',rows.filter(user=>user.status==='active').length);
    text('#pending',rows.filter(user=>user.status==='pending_activation').length);
    text('#usage',result.used+' / '+result.limit);
    const site=$('#site'), previous=site.value;
    site.length=1;
    const sites=new Map(rows.map(row=>[row.siteId,row.site]));
    for(const [id,name] of sites)site.add(new Option(name,id));
    if(sites.has(previous))site.value=previous;
    render();
  }catch(err){
    if(current!==revision)return;
    if(err.status===401)loginScreen($('#panel').hidden?'':'Sesi sudah berakhir. Masuk kembali.');
    else if($('#panel').hidden)loginScreen(errorText(err));
    else message('#problem',errorText(err));
  }finally{loading=$('#refresh').disabled=false}
}
function render() {
  const query=$('#query').value.trim().toLocaleLowerCase('id');
  const status=$('#status').value;
  const items=rows.filter(user=> (!query || user.name.toLocaleLowerCase('id').includes(query) || user.suffix.includes(query))
    && (!$('#site').value || user.siteId===$('#site').value)
    && (!$('#role').value || user.role===$('#role').value)
    && (!status || (status==='never' ? !user.signedIn : status==='nosms' ? !user.allowed :
      status==='paused' ? paused(user) : user.status===status)));
  page=Math.max(0,Math.min(page,Math.ceil(items.length/size)-1));
  $('#records').replaceChildren();
  for(const row of items.slice(page*size,(page+1)*size)){
    const tr=document.createElement('tr');
    const cell=(...children)=>{const td=tr.insertCell();td.append(...children);return td};
    const person=node('div','','person'), info=node('div','');
    info.append(node('b',row.name),node('small','•••• '+row.suffix));
    const initials=row.name.trim().split(/\s+/).slice(0,2).map(s=>s[0]).join('').toUpperCase();
    person.append(node('span',initials,'avatar '+row.role),info);
    cell(person);
    cell(node('b',roleNames[row.role]),node('small',row.site));
    cell(node('span',states[row.status],'pill '+row.status));
    cell(node('span',when(row.signedIn))).className='last';
    cell(node('span',row.allowed?'Diizinkan':'Dibatasi','sms '+(row.allowed?'ok':'')));
    const view=node('button','Kelola','manage');
    view.setAttribute('aria-label','Kelola '+row.name);
    view.onclick=()=>openUser(row);
    cell(view);
    $('#records').append(tr);
  }
  $('#empty').hidden=!!items.length;
  $('#clear').hidden=!rows.length;
  text('#empty h2',rows.length?'Tidak ada hasil':'Belum ada akun');
  text('#empty p',rows.length?'Coba kata kunci atau filter lain.':'Pendaftaran baru akan muncul di sini.');
  text('#count',items.length?(page*size+1)+'–'+Math.min(items.length,(page+1)*size)+' dari '+items.length+' akun':'0 akun');
  $('#prev').disabled=page===0;
  $('#next').disabled=(page+1)*size>=items.length;
}
for(const id of ['query','role','site','status'])$('#'+id).oninput=()=>{page=0;render()};
$('#clear').onclick=()=>{$('#query').value=$('#site').value=$('#role').value=$('#status').value='';render()};
$('#prev').onclick=()=>{page--;render()};
$('#next').onclick=()=>{page++;render()};
$('#refresh').onclick=refresh;
function openUser(row){
  selected=row;
  text('#detail-name',row.name);
  text('#identity',roleNames[row.role]+' · •••• '+row.suffix);
  const dl=$('dl');
  dl.replaceChildren();
  function fact(label,value){dl.append(node('dt',label),node('dd',value))}
  fact('Posyandu',row.site);
  fact('Status akun',states[row.status]);
  fact('Terdaftar',row.created?when(row.created,true):'Tidak tersedia');
  fact('Login terakhir',when(row.signedIn,true));
  if(row.role==='neighbor')fact('Verifikasi Kader',row.verified?'Terverifikasi':'Menunggu verifikasi');
  fact('Izin SMS',row.blocked?'Diblokir admin':paused(row)?'Akun dijeda':!row.linked?'Periksa akun Firebase':
    row.allowed?'Diizinkan':'Periksa izin Posyandu dan Kader');
  for(const [id,type,caption] of [
    ['#toggle-sms',row.blocked?'unblockSms':'blockSms',row.blocked?'Buka blokir SMS':'Blokir SMS'],
    ['#toggle-account',paused(row)?'resume':'pause',paused(row)?'Pulihkan akun':'Jeda akun']]){
    $(id).dataset.do=type;text(id,caption);
  }
  $('#cancel').click();
  modal.showModal();
}
modal.onclose=()=>{
  selected=null;
  $('#new-name').value='';
  text('#detail-name','');text('#identity','');$('dl').replaceChildren();
};
$('#close').onclick=()=>modal.close();
$('#cancel').onclick=()=>{
  $('#confirm').hidden=true; $('#actions').hidden=false; message('#update-error');
};
$('#actions').onclick=event=>{
  const btn=event.target.closest('[data-do]');
  if(!btn)return;
  action=btn.dataset.do;
  $('#actions').hidden=true;$('#confirm').hidden=false;
  text('#confirm-label',action==='rename'?'Nama baru':btn.textContent.trim()+'?');
  const input=$('#new-name');
  input.hidden=input.disabled=action!=='rename';
  input.value=selected.name;
  const warnings={
    pause:'Pengguna tidak bisa mengakses layanan atau meminta OTP sampai akun dipulihkan.',
    resume:'Akses kembali sesuai peran dan persetujuan pengguna.',
    blockSms:'Permintaan OTP baru akan ditolak. Sesi yang sudah aktif tetap berjalan.',
    unblockSms:'Aturan Posyandu dan batas SMS harian tetap berlaku.',
  };
  text('#warning',warnings[action]||'');
  if(action==='rename')input.focus();
};
$('#confirm').onsubmit=async event=>{
  event.preventDefault();
  const button=$('#confirm button[type=submit]');
  button.disabled=true;
  const current=revision;
  try{
    await api({action,id:selected.id,version:selected.version,...(action==='rename'?{name:$('#new-name').value.trim()}:{})});
    if(current!==revision)return;
    modal.close();
    message('#toast','Perubahan disimpan');
    clearTimeout(notification);notification=setTimeout(()=>message('#toast'),3200);
    await refresh();
  }catch(err){
    if(err.status===401)loginScreen('Sesi berakhir. Silakan masuk kembali.');
    else message('#update-error',errorText(err));
  }finally{button.disabled=false}
};
window.addEventListener('pageshow',event=>{if(event.persisted){loginScreen();refresh()}});
setInterval(()=>{if(!document.hidden && !$('#panel').hidden)refresh()},60000);
paint();
refresh();
