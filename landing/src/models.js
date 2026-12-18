import {
 DirectionalLight, ExtrudeGeometry, Group, HemisphereLight, LatheGeometry, Mesh, MeshStandardMaterial,
 OrthographicCamera, Scene, Shape, SphereGeometry, TorusGeometry, Vector2, WebGLRenderer
} from 'three';
import {RoundedBoxGeometry} from 'three/addons/geometries/RoundedBoxGeometry.js';

const scene=new Scene();
const camera=new OrthographicCamera(-1.46,1.46,1.46,-1.46,.1,40);
camera.position.z=8;
scene.add(new HemisphereLight(0xfffaff,0xd7e3ff,1.65));
const illuminate=(color,p,x,y,z)=>{
 const lamp=new DirectionalLight(color,p);lamp.position.set(x,y,z);scene.add(lamp);
};
illuminate(0xfff7f4,2.15,-4,7,4);
illuminate(0xdaf7ff,2.1,2.5,3,-4);
illuminate(0xffe2cd,.48,3,-2,3);
const materials=new Map();
function mat(color){
 if(!materials.has(color))materials.set(color,new MeshStandardMaterial({color,roughness:.34,metalness:.035}));
 return materials.get(color);
}
const sphere=new SphereGeometry(1,40,24);
const objects={};
function model(kind){
 let group=new Group();
 function put(geometry,color,x=0,y=0,z=0){
   const obj=new Mesh(geometry,mat(color));obj.position.set(x,y,z);group.add(obj);return obj;
 }
 const ball=(color,x,y,z,r)=>put(sphere,color,x,y,z).scale.setScalar(r);
 const box=(c,w,h,d,r,x=0,y=0,z=0)=>put(new RoundedBoxGeometry(w,h,d,5,r),c,x,y,z);
 const ring=(c,r,t,x,y,z)=>put(new TorusGeometry(r,t,16,56),c,x,y,z);
 function badge(path,color,size=.14,d=.16){
   const geo=new ExtrudeGeometry(path,{curveSegments:24,depth:d,bevelEnabled:true,bevelSegments:12,bevelSize:size,bevelThickness:size*1.6});
   geo.center();return put(geo,color);
 }
 const tick=(x,y,z,scale)=>{
   const a=box(0xffffff,.17*scale,.53*scale,.125*scale,.06,x-.216*scale,y-.077*scale,z);
   const b=box(0xffffff,.17*scale,.9*scale,.126*scale,.06,x+.133*scale,y+.047*scale,z);
   a.rotation.z=Math.PI/4;b.rotation.z=-Math.PI/4;
 };
 const heart=(c)=>{
   const p=new Shape();
   p.moveTo(0,.58);p.bezierCurveTo(.62,1.26,1.46,.32,.74,-.39);
   p.bezierCurveTo(.56,-.57,.24,-.81,.08,-.91);
   p.quadraticCurveTo(0,-.97,-.08,-.91);
   p.bezierCurveTo(-.24,-.81,-.56,-.57,-.74,-.39);
   p.bezierCurveTo(-1.46,.32,-.62,1.26,0,.58);
   return badge(p,c,.185,.19);
 };
 if(kind==='butterfly'){
   const body=put(sphere,0x48322d);
   body.scale.set(.077,.48,.068);
   const outline=new Shape();
   outline.moveTo(0,.08);
   outline.bezierCurveTo(.14,.6,.6,1.06,1.04,.95);
   outline.bezierCurveTo(1.25,.88,1.15,.29,.66,.04);
   outline.bezierCurveTo(1.11,-.38,.62,-.93,.3,-.67);
   outline.quadraticCurveTo(.1,-.52,0,.08);
   const foil=new ExtrudeGeometry(outline,{depth:.016,bevelEnabled:false,curveSegments:12});
   const wings=[];
   for(const side of [-1,1]){
     const pivot=new Group();
     group.add(pivot);
     pivot.scale.x=side;
     const edge=new Mesh(foil,mat(0x542a18));
     const amber=new Mesh(foil,mat(0xff9527));
     amber.position.set(.026,.01,.018);
     amber.scale.set(.87,.88,1);
     pivot.add(edge,amber);
     for(const [x,y] of [[.79,.74],[.94,.54],[.57,-.48]]){
       const spot=new Mesh(sphere,mat(0xfff1ae));
       spot.position.set(x,y,.042);spot.scale.set(.048,.052,.01);
       pivot.add(spot);
     }
     const antenna=put(sphere,0x462d1f,.093*side,.52,0);
     antenna.scale.set(.019,.19,.016);
     antenna.rotation.z=-side*.46;
     wings.push(pivot);
   }
   group.userData.flap=phase=>{
     const angle=.58+.43*Math.sin(phase);
     wings[0].rotation.y=angle;
     wings[1].rotation.y=-angle;
   };
 } else if (kind==='heart'){
   heart(0xff405b);group.scale.set(1.02,1.02,1.45);
 } else if(kind==='chat'){
   const path=new Shape();path.moveTo(-.92,.05);
   path.bezierCurveTo(-.92,1.04,.92,1.04,.92,.05);
   path.bezierCurveTo(.92,-.47,.4,-.7,-.1,-.67);
   path.quadraticCurveTo(-.45,-.88,-.68,-.83);
   path.quadraticCurveTo(-.48,-.61,-.57,-.52);
   path.quadraticCurveTo(-.92,-.33,-.92,.05);
   badge(path,0x287bf6,.16,.19);
   for(const x of [-.46,0,.46]) ball(0xffffff,x,.07,.35,.144);
   group.scale.setScalar(1.1);
 } else if(kind==='plus'){
   const p=new Shape();
   const pts=[[-.21,.92],[.21,.92],[.21,.21],[.92,.21],[.92,-.21],[.21,-.21],[.21,-.92],[-.21,-.92],[-.21,-.21],[-.92,-.21],[-.92,.21],[-.21,.21]];
   pts.forEach(([x,y],i)=>i?p.lineTo(x,y):p.moveTo(x,y));p.closePath();
   badge(p,0x28cdb1,.115,.24);
 } else if(kind==='check'){
   box(0x2974ea,1.72,2.12,.4,.2);
   box(0xe5f6ff,1.42,1.71,.17,.08,0,-.04,.21);
   box(0x8cc7fa,.72,.31,.23,.10,0,.91,.28);
   for(let i=0;i<3;i++){
     box(0x6aa4df,.69,.11,.1,.045,-.12,.44-i*.366,.31);
     ball(0x2773dd,-.53,.44-i*.366,.315,.067);
   }
   ball(0x18c68d,.62,-.54,.47,.57);
   tick(.62,-.54,1.02,.8);
 } else if(kind==='alarm'){
   const points=[[.007,-.75],[.82,-.75],[.97,-.72],[1,-.64],[.98,-.55],[.8,-.42],[.74,-.23],[.70,.33],[.66,.54],[.56,.73],[.4,.86],[.17,.95],[.007,.96]].map(([x,y])=>new Vector2(x,y));
   const bell=new LatheGeometry(points,64);bell.computeVertexNormals();
   put(bell,0xffab1a);
   ring(0xff9024,.2,.091,0,1,0);
   ball(0xf27620,0,-.8,0,.31);
   ball(0xff4c51,.67,.58,.48,.433);
   ball(0xfff8ea,.67,.58,.52,.457).set(0.46,0.46,.39);
   ball(0xff424d,.67,.58,.67,.40);
 } else if(kind==='health'){
   box(0x138d8f,.94,.65,.38,.17,0,.77,-.06);
   box(0xe6f9f3,.51,.31,.39,.08,0,.787,-.06);
   box(0x139f91,2.12,1.58,.88,.22,0,-.14,-.095);
   box(0x27c3ad,2.12,1.58,.46,.212,0,-.14,.246);
   box(0xffffff,.97,.32,.16,.065,0,-.14,.51);
   box(0xffffff,.32,.97,.16,.065,0,-.14,.515);
 } else {
   const p=new Shape();
   p.moveTo(0,1);p.quadraticCurveTo(.4,.67,.92,.65);
   p.bezierCurveTo(.96,-.35,.55,-.79,0,-1.08);
   p.bezierCurveTo(-.55,-.79,-.96,-.35,-.92,.65);
   p.quadraticCurveTo(-.4,.67,0,1);
   badge(p,0x7952dc,.13,.3);
   const h=heart(0xfffafc);h.scale.setScalar(.53);h.position.set(0,.06,.47);
 }
 return group;
}
const tilts={butterfly:[.24,-.2,-.6],heart:[.18,-.37,-.26],chat:[.02,.37,.16],plus:[.18,-.5,-.27],check:[-.1,-.4,-.16],alarm:[-.2,.25,.28],health:[.18,-.4,-.11],community:[-.14,.39,.16]};
const quiet=matchMedia('(prefers-reduced-motion:reduce)');
let renderer,observer,items=[],timer=0,last=0,px=0,py=0;
function request(){if(!timer&&!document.hidden)timer=requestAnimationFrame(render)}
function render(ms){
 timer=0;
 if(ms-last<34&&!quiet.matches){request();return}
 last=ms;
 const time=ms*.001;
 let again=false;
 for(const item of items){
   if(!item.visible)continue;
   const {el,kind,ctx,canvas,id}=item;
   const obj=objects[kind]??=model(kind);
   const [x,y,z]=tilts[kind];
   const mouse=quiet.matches?0:1;
   const idle=el.classList.contains('float')&&mouse===1;
   const target=mouse*(item.focus?1:0);
   item.boost+=.2*(target-item.boost);
   if(!idle && Math.abs(item.boost-target)<.005 && !item.dirty)continue;
   item.dirty=false;
   const progress=time*1.42+id*1.88;
   obj.rotation.set(x+(idle?py*.18:0)-.17*item.boost,y+(idle?px*.32+Math.sin(progress)*.12:0)+.68*item.boost,z+(idle?Math.cos(progress)*.08:0));
   if(kind==='butterfly'){
     obj.userData.flap(idle?time*12+id*2:0);
     obj.rotation.z+=id%2?1.5:0;
   }
   obj.position.y=idle?Math.sin(progress)*.105:item.boost*.11;
   scene.add(obj);renderer.render(scene,camera);scene.remove(obj);
   ctx.clearRect(0,0,canvas.width,canvas.height);
   ctx.drawImage(renderer.domElement,0,0,canvas.width,canvas.height);
   if(!canvas.isConnected){
     el.replaceChildren(canvas);
     el.classList.add('rendered');
   }
   if(idle||Math.abs(item.boost-target)>.005)again=true;
 }
 if(again)request();
}
export function mount(){
 const gl=document.createElement('canvas');
 if(!renderer){
   const context=gl.getContext('webgl2',{alpha:true,antialias:true,powerPreference:'low-power'});
   if(!context){document.body.classList.add('static-mode');return}
   renderer=new WebGLRenderer({canvas:gl,context,alpha:true,antialias:true});
   renderer.setSize(340,340,false);
   observer=new IntersectionObserver(entries=>{
     for(const entry of entries){
       const item=items.find(i=>i.el===entry.target);
       if(item){item.visible=entry.isIntersecting;item.dirty=true;}
     }
     request();
   },{rootMargin:'40px'});
   addEventListener('pointermove',event=>{
     if(event.pointerType==='touch')return;
     px=event.clientX/innerWidth*2-1;py=event.clientY/innerHeight*2-1;
   },{passive:true});
   document.addEventListener('visibilitychange',request);
   quiet.addEventListener('change',()=>{items.forEach(i=>i.dirty=true);request()});
 }
 items=items.filter(item=>{if(item.el.isConnected)return true;observer.unobserve(item.el);return false});
 for(const el of document.querySelectorAll('[data-model]')){
   if(items.some(i=>i.el===el))continue;
   const canvas=document.createElement('canvas');
   canvas.width=canvas.height=el.dataset.model==='butterfly'?144:(el.classList.contains('float')?320:245);
   const item={el,kind:el.dataset.model,canvas,ctx:canvas.getContext('2d'),visible:false,dirty:true,id:items.length,focus:false,boost:0};
   items.push(item);
   observer.observe(el);
   const parent=el.closest('button');
   if(parent)for(const name of ['pointerenter','pointerleave','focus','blur'])parent.addEventListener(name,()=>{
     item.focus=name==='pointerenter'||name==='focus';item.dirty=true;request();
   });
 }
 request();
}
