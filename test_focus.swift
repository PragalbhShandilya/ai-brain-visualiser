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
var window={devicePixelRatio:1,innerWidth:1200},localStorage={getItem(){return null},setItem(){}},location={origin:'http://127.0.0.1:11435',search:'?view=secondary'},performance={now(){return time}},ResizeObserver=class{observe(){}},rafSerial=0,rafPending=new Map(),requestAnimationFrame=function(f){rafPending.set(++rafSerial,f);return rafSerial},cancelAnimationFrame=function(id){rafPending.delete(id)},setTimeout=function(){},fetch=function(){return new Promise(()=>{})}
function check(x,s){if(!x)throw Error(s)}
""")
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
c.evaluateScript(html.components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0])
if let f=failure {print(f);exit(1)}

c.evaluateScript("""
check(secondaryWindow,'secondary URL ignored');
check(!el('windowFocusSection').hidden&&el('connectDetails').hidden&&el('otherDiscovery').hidden,'secondary controls incorrect');
const a={id:1,model:'modelA',model_match:true,fragments:5,live_packets:2,live_tokens:4,progress_age:.1};
const b={id:2,model:'modelA',model_match:true,fragments:12,live_packets:3,live_tokens:13,progress_age:.1};
const state={instance_id:'owned',selection_epoch:6,active:[a,b],recent:[],total_input:99,total_output:98,runner:{active:true,available:true},ai_power:{watts:8},power:{watts:20}};
let v=projectWindowFocus(state);check(v.active.length===2&&v.total_input===99,'aggregate scope lost');
windowFocus=focusedRequestKey(state,a);focusRevision++;
v=projectWindowFocus(state);
check(v.active.length===1&&v.active[0].id===1&&v.fragments===5&&!v.runner.available&&v.ai_power===null&&v.power.watts===20,'request scope leaked global activity or model power');
check(v.input_reports===0&&v.output_reports===0,'unreported active counts shown as exact');
windowFocus=focusedRequestKey(state,b);focusRevision++;
v=projectWindowFocus(state);check(v.active.length===1&&v.active[0].id===2&&v.fragments===12,'second concurrent request focus wrong');
const ended={...state,active:[a],recent:[{...b,status:'complete',input:23,output:14,cached:3}]};
v=projectWindowFocus(ended);check(v.active.length===0&&v.recent.length===1&&v.total_input===23&&v.total_output===14&&v.cached_reports===1&&v.finished===1,'completed counts incorrect');
const failed={...ended,recent:[{...b,status:'error / disconnected',input:23,output:14}]};
v=projectWindowFocus(failed);check(v.input_reports===0&&v.output_reports===0&&v.failed===1,'failed usage included');
const newEpoch={...state,selection_epoch:7};
v=projectWindowFocus(newEpoch);check(v.active.length===0&&v.requests===0&&v.input_reports===0&&el('requestFocusNote').textContent.includes('unavailable'),'reused IDs leaked across selection');
const newInstance={...state,instance_id:'different'};
v=projectWindowFocus(newInstance);check(v.active.length===0&&v.requests===0,'reused IDs leaked across helper restart');
check(focusedRequestKey(state,{...a,model_match:false})===null&&focusedRequestKey(state,{...a,model_match:undefined})===null&&focusedRequestKey(state,{...a,id:Number.MAX_SAFE_INTEGER+1})===null,'mismatched or unsafe request eligible');
windowFocus='';v=projectWindowFocus(state);check(v.active.length===2&&v.total_output===98,'aggregate restore failed');
""")
if let f=failure {print(f);exit(1)}
print("PASS: Secondary window request focus, scoped identities/counters, aggregate restore, unknown/failure safety")
