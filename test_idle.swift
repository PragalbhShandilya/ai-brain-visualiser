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
function verifySuppressed(bad){clearAmbient();confirmAmbient(bad,100);check(ambientNext===Infinity&&!ambientFlash(20000),'invalid idle snapshot enabled ambient');}
for(const bad of [
 {...good,connected:false},{...good,model_ready:false},{...good,identity_verified:false},{...good,loaded_available:false},
 {...good,active:[{id:1}]},{...good,runner:{...good.runner,active:true}},{...good,runner:{...good.runner,available:false}},
 {...good,runner:{...good.runner,found:false}},{...good,runner:{...good.runner,cpu:null}},{...good,recent:[{status:'error / disconnected'}]}
])verifySuppressed(bad);
for(const mode of ['jarvis','ultron']){
 setMode(mode,false);resetActivity();ambientRandom=random(8282);
 let seen=0,last=-Infinity;const start=performance.now(),seq=sequence;
 for(let now=start;now<start+160000;now+=50){
  if(now%250===0)confirmAmbient(good,now);
  const before=ambientNext,light=collectPathFlashes(now);
  if(ambientSignal&&ambientSignal.start===now){
    check(now-start>=2500&&now-last>=2500,'ambient too frequent');
    last=now;seen++;const path=ambientSignal.path;
    check(path.length>=3&&path.length<=64&&path.every((h,i)=>geom.routing.adj[h.from].includes(h)&&(!i||path[i-1].to===h.from)),'detached ambient route');
    const best=routeShortest(geom,path[0].from,path[path.length-1].to);
    check(Math.abs(path.reduce((a,h)=>a+h.edge.arcLength,0)-best.reduce((a,h)=>a+h.edge.arcLength,0))<1e-8,'ambient route not shortest');
  }
  check([...light.edgePower.values()].every(v=>v<=.58)&&edgeAfterglow.size===0,'ambient not subtle or polluted active afterglow');
 }
 check(seen>=1&&seen<=64,'idle flash rarity invalid');
 check(sequence===seq&&activityHistory.size===0&&pulse===0&&targetEnergy===0&&trackSignals.length===0,'invented usage or blended telemetry');
 clearAmbient();confirmAmbient(good,0);check(!ambientFlash(21000),'stale snapshot rendered ambient');
 confirmAmbient(good,21000);setRenderVisibility(false);check(ambientNext===Infinity&&!ambientSignal,'hidden state retained ambient');
 setRenderVisibility(true);confirmAmbient(good,22000);time+=500;addPulse(1);check(ambientNext===Infinity&&!ambientSignal,'real activity retained ambient');
 resetActivity();confirmAmbient({...good,loaded:[],runner:{...good.runner,found:false,cpu:null}},23000);check(Number.isFinite(ambientNext),'confirmed unloaded state not supported');
}
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: rare decorative shortest-route glows, strict idle/stale/failure/hidden gating, separate observed telemetry.")
