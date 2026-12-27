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
const good={connected:true,model_ready:true,identity_verified:true,loaded_available:true,active:[],recent:[],loaded:[{}],runner:{available:true,found:true,cpu:0,active:false}};
for(const mode of ['jarvis','ultron']){
 setMode(mode,false);resetActivity();resetView();time+=100;frame(time);
 canvas.listeners.pointerdown({button:0,pointerType:'mouse',pointerId:1,clientX:430,clientY:300});
 time+=16;canvas.listeners.pointermove({pointerId:1,clientX:510,clientY:370});
 const rotated=orientation.slice(),clockBefore=motionClock;time+=16;addPulse(1.2);frame(time);
 const routes=trackSignals.slice();let lit=false;
 for(let i=0;i<25;i++){time+=17;frame(time);if(collectPathFlashes(time).edgePower.size)lit=true;}
 check(drag&&motionClock>clockBefore+100&&lit,'active motion froze during held drag');
 check(routes.every(s=>s.path.every(h=>geom.routing.adj[h.from].includes(h))),'invalid active route while dragging');
 check(orientation.every((x,i)=>Math.abs(x-rotated[i])<1e-10),'automatic orbit competed with user drag');
 // Same held pointer: simulate confirmed idle and a rare decorative firing.
 resetActivity();ambientRandom=random(8282);let seen=false;
 for(let i=0;i<2500;i++){time+=34;confirmAmbient(good,time);frame(time);
   if(ambientSignal){check(ambientSignal.path.every(h=>geom.routing.adj[h.from].includes(h)),'detached ambient route');seen=true;break;}
 }
 check(seen&&drag&&motionClock>clockBefore+4000,'idle firing froze during held drag');
 check(sequence>0&&activityHistory.size===0&&pulse===0&&targetEnergy===0,'idle glow changed observed stats');
 const priorClock=motionClock;time+=17;canvas.listeners.pointermove({pointerId:1,clientX:580,clientY:390});frame(time);
 time+=5;canvas.listeners.pointerup({pointerId:1,clientX:580,clientY:390});time+=17;frame(time);
 check(!drag&&Math.hypot(...angularVelocity)>.02&&motionClock-priorClock<100,'drag release lost momentum or jumped clock');
}
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: held drag continues active and idle path flashes; material clock, camera ownership and momentum preserved.")
