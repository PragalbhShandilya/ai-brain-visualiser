import Foundation
import JavaScriptCore
let c=JSContext()!
var failure:String?=nil
c.exceptionHandler={_,e in failure=e?.toString() ?? "JS error"}
c.evaluateScript("""
var AbortController=class{abort(){}},clearTimeout=function(){};
var elements={}, time=1000;
function fakeNode(id){return {children:[],textContent:'',listeners:{},classList:{add(){},remove(){}},setAttribute(k,v){this[k]=v},addEventListener(k,f){this.listeners[k]=f},getBoundingClientRect(){return {width:900,height:650,left:0,top:0}},getContext(){return context},setPointerCapture(){},hasPointerCapture(){return true},releasePointerCapture(){},focus(){},get lastElementChild(){return {remove:()=>this.children.pop()}},replaceChildren(){this.children=[]},append(x){this.children.push(x)}}}
var context=new Proxy({createRadialGradient(){return {addColorStop(){}}},createLinearGradient(){return {addColorStop(){}}}},{get(o,k){return o[k]||function(){}},set(o,k,v){o[k]=v;return true}})
var document={documentElement:{dataset:{}},getElementById(id){return elements[id]||(elements[id]=fakeNode(id))},createElement(tag){return fakeNode(tag)}}
var window={devicePixelRatio:1,innerWidth:1200},localStorage={getItem(){return null},setItem(){}},location={origin:'http://127.0.0.1:11435'},performance={now(){return time}},ResizeObserver=class{observe(){}},rafSerial=0,rafPending=new Map(),requestAnimationFrame=function(f){rafPending.set(++rafSerial,f);return rafSerial},cancelAnimationFrame=function(id){rafPending.delete(id)},setTimeout=function(){},fetch=function(){return new Promise(()=>{})}
function check(x,s){if(!x)throw Error(s)}
""")
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
c.evaluateScript(html.components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0])
if let f=failure {print(f);exit(1)}
c.evaluateScript("""
const results=[];
const externalPressure=(cpu,age=.1)=>updateRenderPressure({active:[],runner:{active:false},resources:{cpu_percent:cpu,age}});
visualSource="llamacpp";llamaTracking=true;llamaVisualSnapshot={active:1,queued:0,time};
externalPressure(90);check(renderPressure&&paceInterval(false,false)>30,"fresh selected llama processing not pressure paced");
externalPressure(65);check(renderPressure,"external pressure hysteresis lost");
externalPressure(59);check(!renderPressure,"external pressure did not clear");
llamaVisualSnapshot={active:0,queued:2,time};externalPressure(90);check(!renderPressure,"queued external activity falsely busy");
llamaVisualSnapshot={active:0,queued:0,time};externalPressure(90);check(!renderPressure,"idle external activity falsely busy");
llamaVisualSnapshot={active:1,queued:0,time:time-llamaVisualFreshness-1};externalPressure(90);check(!renderPressure,"stale external activity falsely busy");
llamaVisualSnapshot={active:1,queued:0,time:time+1};externalPressure(90);check(!renderPressure,"future external activity falsely busy");
llamaVisualSnapshot={active:1,queued:0,time};externalPressure(90,10);check(!renderPressure,"stale Mac CPU falsely pressured");
visualSource="ollama";externalPressure(90);check(!renderPressure,"unselected external source falsely busy");
llamaTracking=false;llamaVisualSnapshot=null;
for(const mode of ['jarvis','ultron']){
 setMode(mode,false);resetView();resetActivity();setRenderForeground(true);
 nativeRefresh=60;refreshBackoff=0;updateRenderPressure({active:[{id:1}],resources:{cpu_percent:90,age:.1}});
 check(renderPressure&&paceInterval(false,false)>30,'75+% pressure did not cap cadence');
 updateRenderPressure({active:[{id:1}],resources:{cpu_percent:65,age:.1}});check(renderPressure,'pressure hysteresis absent');
 let route=[],rng=random(73);for(let k=0;k<16&&!route.length;k++)route=chooseRoute(geom,rng,true);check(route.length>4,'no active route fixture');
 time=10000;targetEnergy=.8;visualEnergy=.8;modeSince=time-500;
 let drawn=0,maxPower=0,visibleFrames=0,clockStart=motionClock;
 lastFrame=0;nextFrame=0;previousInterval=0;
 scheduleTrack(route,time+8,random(541),true);
 for(let j=0;j<=60;j++){
  time=10000+j*1000/60;const before=lastFrame;frame(time);
  if(lastFrame===time&&before!==lastFrame){
   drawn++;const lit=collectPathFlashes(time).edgePower;
   const p=Math.max(0,...route.map(h=>lit.get(h.edge)||0));maxPower=Math.max(maxPower,p);if(p>.15)visibleFrames++;
  }
 }
 check(drawn>=29&&drawn<=32,'pressure pacing not stable 30Hz: '+drawn);
 check(maxPower>.80&&visibleFrames>=3,'pressure erased or dimmed the flash');
 check(motionClock-clockStart>=960&&motionClock-clockStart<=1000,'material clock slowed under pressure');
 collectPathFlashes(time+2000);check(trackSignals.length===0,'expired directional flash retained');
 // Held drag must get native cadence while high pressure, without competing rotation.
 time+=17;canvas.listeners.pointerdown({button:0,pointerType:'mouse',pointerId:1,clientX:430,clientY:300});
 time+=17;canvas.listeners.pointermove({pointerId:1,clientX:520,clientY:370});
 const camera=orientation.slice(),material=motionClock;let interactive=0;
 for(let i=0;i<30;i++){time+=1000/60;const before=lastFrame;frame(time);if(lastFrame===time&&before!==time)interactive++;}
 check(interactive>=29&&motionClock-material>=470,'held drag stalled under pressure');
 check(orientation.every((x,i)=>Math.abs(x-camera[i])<1e-9),'camera rotated against held drag');
 time+=17;canvas.listeners.pointermove({pointerId:1,clientX:570,clientY:410});time+=3;canvas.listeners.pointerup({pointerId:1,clientX:570,clientY:410});
 check(Math.hypot(...angularVelocity)>.08,'release lost momentum');
 updateRenderPressure({active:[{id:1}],resources:{cpu_percent:80,age:10}});check(!renderPressure,'stale pressure persisted');
 // Visibility transition zeroes lastFrame and velocity, so multi-second
 // suspension cannot carry a large dt or stale firing into resumed view.
 setRenderVisibility(false);let heldClock=motionClock;time+=55000;setRenderVisibility(true);frame(time);
 check(motionClock===heldClock&&Math.hypot(...angularVelocity)===0,'hidden resume jumped or retained inertia');
 results.push({mode,drawn,maxPower,visibleFrames,interactive});
}
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print(c.evaluateScript("JSON.stringify(results)")!.toString()!)
print("PASS: selected fresh external processing pressure gate, Ollama pressure 30Hz, retained ordered directional flash, native drag cadence, stale pressure and hidden resume.")
