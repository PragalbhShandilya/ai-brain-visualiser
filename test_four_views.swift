import Foundation
import JavaScriptCore
let prelude="""
var AbortController=class{abort(){}},clearTimeout=function(id){if(typeof timers!=="undefined")timers.delete(id)};
var elements={}, time=1000;
function fakeNode(id){return {children:[],textContent:'',listeners:{},classList:{add(){},remove(){}},setAttribute(k,v){this[k]=v},addEventListener(k,f){this.listeners[k]=f},getBoundingClientRect(){return {width:900,height:650,left:0,top:0}},getContext(){return context},setPointerCapture(){},hasPointerCapture(){return true},releasePointerCapture(){},focus(){},get lastElementChild(){return {remove:()=>this.children.pop()}},replaceChildren(){this.children=[]},append(x){this.children.push(x)}}}
var context=new Proxy({createRadialGradient(){return {addColorStop(){}}},createLinearGradient(){return {addColorStop(){}}}},{get(o,k){return o[k]||function(){}},set(o,k,v){o[k]=v;return true}})
var document={documentElement:{dataset:{}},getElementById(id){return elements[id]||(elements[id]=fakeNode(id))},createElement(tag){return fakeNode(tag)}}
var window={devicePixelRatio:1,innerWidth:1200},localStorage={getItem(){return null},setItem(){}},location={origin:'http://127.0.0.1:11435'},performance={now(){return time}},ResizeObserver=class{observe(){}},rafSerial=0,rafPending=new Map(),requestAnimationFrame=function(f){rafPending.set(++rafSerial,f);return rafSerial},cancelAnimationFrame=function(id){rafPending.delete(id)},timerSerial=0,timers=new Map(),setTimeout=function(fn,delay){timers.set(++timerSerial,{fn,delay});return timerSerial},pendingFetch=[],fetch=function(){return new Promise(resolve=>pendingFetch.push(resolve))}
function check(x,s){if(!x)throw Error(s)}
"""

let html=try String(contentsOfFile:"index.html",encoding:.utf8)
let script=html.components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0]
var contexts:[JSContext]=[],failure:String?=nil
func run(_ c:JSContext,_ code:String,_ label:String){
 c.evaluateScript(code)
 if let f=failure {print("FAIL "+label+": "+f);exit(1)}
}
for i in 0..<4 {
 let c=JSContext()!;c.exceptionHandler={_,e in failure=e?.toString() ?? "JS error"}
 run(c,prelude,"prelude")
 if i>0 {run(c,"location.search='?view=secondary'","secondary")}
 run(c,script,"renderer")
 contexts.append(c)
}
let shared="""
const reqs=Array.from({length:4},(_,i)=>({id:i+1,model:'fixture',model_match:true,client:'fixture'+i,endpoint:'/v1/responses',elapsed:8,first:1,fragments:10+i,live_packets:2,live_tokens:5+i,progress_age:1,input:null,output:null}));
let state={instance_id:'shared',selection_epoch:1,activity_revision:0,model:'fixture',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:reqs,recent:[],requests:4,finished:0,failed:0,fragments:46,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:true,active:false,cpu:0,samples:0,observed_seconds:0},resources:{cpu_percent:90,age:.1}};
"""
for (i,c) in contexts.enumerated(){
 run(c,shared,"fixture")
 run(c,"var viewIndex=\(i);setMode(viewIndex%2?'ultron':'jarvis',false);setZoom(1+viewIndex*.2);orientation=qAxis([0,1,0],viewIndex*.5);if(viewIndex>0){windowFocus=focusedRequestKey(state,reqs[viewIndex-1]);focusRevision++;}render(state);setRenderForeground(viewIndex===0);check(pendingFetch.length===1&&rafPending.size===1,'initial poll/RAF count');check(el('active').textContent===(viewIndex===0?'4':'1'),'scope counts');check(renderPressure,'pressure missing');","isolated init")
}
for step in 0..<24 {
 let who=step%4
 for (i,c) in contexts.enumerated() {
  run(c,"{time+=250;const oldSequence=sequence;reqs[\(who)].fragments+=3;reqs[\(who)].live_tokens+=3;reqs[\(who)].progress_age=.1;state.fragments+=3;reqs.forEach((r,j)=>{if(j!==\(who))r.progress_age=1;});render(state);const shouldFire=renderVisible&&(viewIndex===0||viewIndex-1===\(who));check((sequence>oldSequence)===shouldFire,'cross-window activity leak');check(rafPending.size===(renderVisible?1:0),'RAF callback count');check(trackSignals.length<=135&&edgeAfterglow.size<=900,'unbounded visual allocation');}","round \(step) view \(i)")
 }
 if step==5 {run(contexts[2],"setRenderVisibility(false);check(!renderVisible&&rafPending.size===0&&trackSignals.length===0,'hidden render not cleared');check(telemetryDelay(state)===1250,'hidden poll cadence');","hide")}
 if step==11 {run(contexts[2],"setRenderVisibility(true);check(renderVisible&&rafPending.size===1,'resume RAF missing');check(telemetryWake,'resume poll not coalesced');","resume")}
 if step==15 {run(contexts[3],"setRenderVisibility(false);check(!renderVisible&&rafPending.size===0,'closed animation not stopped');","close emulation")}
}
for (i,c) in contexts.enumerated(){
 run(c,"check(visualMode===(viewIndex%2?'ultron':'jarvis')&&Math.abs(zoomTarget-(1+viewIndex*.2))<1e-9,'camera/theme state leaked');check(Math.abs(orientation[0]-Math.cos(viewIndex*.25))<1e-9,'camera changed unexpectedly');check(telemetryInFlight&&pendingFetch.length===1,'multiple simultaneous polls');check(timers.size<=2,'unbounded polling timers');","state independent \(i)")
}
for (i,c) in contexts.enumerated(){
 run(c,"time+=250;state.active=reqs.slice(1);state.recent=[{...reqs[0],status:'complete',input:31,output:17,cached:2}];state.finished=1;state.total_input=31;state.total_output=17;state.input_reports=1;state.output_reports=1;render(state);if(viewIndex===1)check(el('active').textContent==='0'&&el('totalOut').textContent==='17'&&targetEnergy===0,'completed focused counts incorrect');else if(viewIndex>1)check(el('active').textContent==='1'&&el('totalOut').textContent==='—','unrelated scope inherited completed totals');","completion \(i)")
 run(c,"time+=250;state.instance_id='new-helper';state.selection_epoch=2;state.activity_revision=1;state.recent=[];render(state);if(viewIndex>0)check(el('active').textContent==='0'&&el('totalOut').textContent==='—'&&targetEnergy===0,'reused request identity leaked');","epoch \(i)")
}
print("PASS: four independent render contexts, shared request updates, focused isolation, pressure, 24 update rounds, hide/resume, bounded RAF/polls/afterglow, completed and epoch scope safety.")
