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
const fixture={instance_id:'fixture',selection_epoch:1,activity_revision:0,model:'fixture',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[{id:1,model_match:true,endpoint:'/v1/responses',client:'A',elapsed:4,first:1,fragments:3,live_tokens:2,live_packets:2,progress_age:.1}],recent:[],requests:1,finished:0,failed:0,fragments:3,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:true,active:false,cpu:0,samples:0,observed_seconds:0}};
function drain(){if(!rafPending.size)return;check(rafPending.size===1,'more than one RAF');const [id,cb]=[...rafPending][0];rafPending.delete(id);cb(time);}
check(!visualPaused,'pause changed default');
render(fixture);time+=250;fixture.fragments+=3;fixture.active[0].fragments+=3;render(fixture);check(sequence>0,'active fixture absent');
drain();time+=20;drain();const seq=sequence,clock=motionClock;
setRenderPaused(true);check(visualPaused&&rafPending.size===1&&trackSignals.length===0&&targetEnergy===0,'pause cleanup');
drain();check(rafPending.size===0&&motionClock===clock&&canvas['aria-label'].includes('paused'),'continuous render remained after pause');
for(let i=0;i<12;i++){time+=250;fixture.fragments+=2;fixture.active[0].fragments+=2;fixture.active[0].live_tokens+=2;render(fixture);check(rafPending.size===0&&sequence===seq&&trackSignals.length===0&&targetEnergy===0,'telemetry scheduled canvas or pulse while paused');}
check(el('fragments').textContent==='30'&&activityHistory.size>0,'paused telemetry not maintained');
const q=orientation.slice();canvas.listeners.pointerdown({button:0,pointerType:'mouse',pointerId:1,clientX:430,clientY:300});time+=16;canvas.listeners.pointermove({pointerId:1,clientX:510,clientY:370});
check(rafPending.size===1,'manual drag static redraw absent');drain();check(rafPending.size===0&&motionClock===clock&&orientation.some((x,i)=>Math.abs(x-q[i])>.001),'paused manual drag not static');
time+=5;canvas.listeners.pointerup({pointerId:1,clientX:510,clientY:370});drain();check(Math.hypot(...angularVelocity)===0&&rafPending.size===0,'paused release created momentum');
setZoom(1.6);drain();check(zoomLevel===1.6&&rafPending.size===0,'manual zoom not static');
setMode('ultron',false);drain();check(visualPaused&&visualMode==='ultron'&&rafPending.size===0,'mode change resumed');
setRenderVisibility(false);check(rafPending.size===0&&visualPaused,'hide changed pause');
time+=15000;setRenderVisibility(true);drain();check(visualPaused&&rafPending.size===0&&motionClock===clock,'show resumed paused renderer');
setRenderPaused(false);check(!visualPaused&&rafPending.size===1&&!canvas['aria-label'].includes('paused'),'resume not scheduling');drain();check(motionClock===clock&&sequence===seq&&trackSignals.length===0,'resume jumped/replayed');
time+=250;fixture.fragments+=4;fixture.active[0].fragments+=4;render(fixture);check(sequence===seq+1&&trackSignals.length>0,'fresh progress missing after resume');
llamaTracking=true;projectLlamaMetrics({processed_input:100,processed_output:50,active_requests:2,queued_requests:0},time);
setVisualSource('llamacpp');setRenderPaused(true);drain();const serverSeq=sequence;
time+=2000;projectLlamaMetrics({processed_input:120,processed_output:55,active_requests:3,queued_requests:0},time);
check(llamaVisualPhase==='Processing'&&sequence===serverSeq&&targetEnergy===0&&rafPending.size===0,'paused llama gauge turned into pulses');
setRenderPaused(false);drain();check(sequence===serverSeq&&targetEnergy>0,'resume replayed server pulse or lost fresh processing state');
time+=2000;projectLlamaMetrics({processed_input:140,processed_output:65,active_requests:1,queued_requests:0},time);check(sequence===serverSeq+1,'new server observation not visualised');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: per-window explicit pause cancels continuous RAF and stale pulses, telemetry stays current, static drag/zoom/mode, hide/resume and both source states.")
