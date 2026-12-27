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
function measureCadence(hz){lastVSync=0;vsyncHistory=[];framesSinceRate=0;nativeRefresh=60;refreshBackoff=0;renderCost=0;heavyFrames=0;for(let i=1;i<=48;i++)observeVSync(1000+i*1000/hz);return nativeRefresh;}
for(const hz of [60,90,120,144]){check(measureCadence(hz)===hz,'RAF cadence not detected '+hz);check(paceInterval(false,true)===(hz>120?2000/hz:0),'unnecessary high refresh cap');check(Math.abs(paceInterval(true,false)-1000*Math.ceil(hz/30)/hz)<1e-9,'idle steady display divisor changed');}
measureCadence(120);for(let i=0;i<30;i++)observeRenderCost(12);check(refreshBackoff>0&&Math.abs(paceInterval(false,true)-1000/60)<1e-9,'over-budget refresh not reduced');
check(backingScale(1710,1107,2)===2&&backingScale(500,600,1)===1&&backingScale(500,600,3)===3,'Retina scale not preserved');
check(backingScale(5000,3000,3)**2*5000*3000<=8000001,'oversized canvas escaped pixel budget');
function elapsedFor(hz){resetView();resetActivity();lastFrame=0;motionClock=0;nativeRefresh=hz;refreshBackoff=0;drag={};for(let i=0;i<=hz;i++)frame(20000+i*1000/hz);drag=null;return motionClock;}
check(Math.abs(elapsedFor(60)-elapsedFor(120))<1,'motion depends on refresh rate');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: 60/90/120/144 Hz cadence, budget fallback, native Retina + buffer cap, frame-time invariant motion.")
