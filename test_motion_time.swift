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
let file=CommandLine.arguments.count>1 ? CommandLine.arguments[1]:"index.html"
let html=try String(contentsOfFile:file,encoding:.utf8)
c.evaluateScript("var testCandidate="+(file=="index.html" ? "true":"false"))
c.evaluateScript(html.components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0])
if let f=failure {print(f);exit(1)}
c.evaluateScript("""
var metrics=[];const strict=typeof testCandidate!=="undefined"&&testCandidate;
for(const mode of ['jarvis','ultron']){
 const results=[];
 for(const hz of [20,30,60,120]){
  setMode(mode,false);resetActivity();resetView();renderForeground=true;renderPressure=false;refreshBackoff=0;nativeRefresh=hz;
  const before=orientation.slice();angularVelocity=[0,4,0];targetEnergy=.8;zoomLevel=1;zoomTarget=1.6;lastFrame=1000;nextFrame=0;previousInterval=0;motionClock=0;
  for(let i=1;i<=hz;i++){time=1000+i*1000/hz;frame(time);}
  const angle=2*Math.acos(clamp(Math.abs(orientation.reduce((sum,x,i)=>sum+x*before[i],0)),0,1)),lambda=mode==="jarvis"?1.08:.72;
  const exact=4*(1-Math.exp(-lambda))/lambda;
  if(strict){check(Math.abs(angle-exact)<1e-7,'rate-dependent inertia '+hz);check(Math.abs(motionClock-1000)<1e-7,'material clock slow under cadence '+hz);check(Math.abs(visualEnergy-.8*(1-Math.exp(-1000/130)))<1e-7,'load smoothing rate-dependent');}
  results.push([hz,angle.toFixed(4),motionClock.toFixed(1)]);
 }
 let worstByHz=[];
 for(const hz of [20,30,60,120]){
  let worst=1;
  for(let shift=0;shift<1000/hz;shift+=.5){let peak=0;
   for(let ms=shift;ms<=150;ms+=1000/hz)peak=Math.max(peak,directionalEnvelope(ms,0,70,190));
   worst=Math.min(worst,peak);
  }
  worstByHz.push([hz,worst.toFixed(3)]);if(strict)check(worst>.80,'missed flash peak '+hz);
 }
 check(directionalEnvelope(260,0,70,190)===0,'flash persisted past lifetime');
 metrics.push({mode,results,worstByHz});
}
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print(c.evaluateScript("JSON.stringify(metrics)")!.toString()!)
print("PASS: inertial angle, motion clock and directional flash peak across 20/30/60/120Hz; synthetic elapsed and phase robustness.")
