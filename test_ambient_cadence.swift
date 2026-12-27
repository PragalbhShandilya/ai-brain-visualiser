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
const state={connected:true,model_ready:true,identity_verified:true,loaded_available:true,active:[],recent:[],loaded:[],runner:{available:true,found:false,cpu:null,active:false}};
var metrics=[];
setMode('jarvis',false);
for(const seed of [731,1937,4181,7327,9901,19273]){
 resetActivity();ambientRandom=random(seed);let attempts=0,events=0,last=0,maxGap=0,short=0;
 for(let now=0;now<=120000;now+=50){
  motionClock=now;confirmAmbient(state,now);if(now>=ambientNext)attempts++;
  ambientFlash(now);
  if(ambientSignal&&ambientSignal.start===now){
   events++;maxGap=Math.max(maxGap,now-last);last=now;const path=ambientSignal.path;
   if(path.length<10)short++;
   check(path.length>=5&&path.length<=64&&path.every((h,i)=>geom.routing.adj[h.from].includes(h)&&(!i||path[i-1].to===h.from)),'ambient path detached');
   const exact=routeShortest(geom,path[0].from,path[path.length-1].to);
   check(Math.abs(exact.reduce((s,h)=>s+h.edge.arcLength,0)-path.reduce((s,h)=>s+h.edge.arcLength,0))<1e-8,'ambient not exact shortest');
  }
 }
 metrics.push({seed,attempts,events,maxGap,short});
 check(events/attempts>=.90&&maxGap<=10000,'idle cadence missed too often: '+seed);
 check(activityHistory.size===0&&trackSignals.length===0&&targetEnergy===0&&pulse===0,'ambient contaminated telemetry');
}
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print(c.evaluateScript("JSON.stringify(metrics)")!.toString()!)
print("PASS: six seeded amber idle cadences, bounded and accurate shortest routes, no real activity.")
