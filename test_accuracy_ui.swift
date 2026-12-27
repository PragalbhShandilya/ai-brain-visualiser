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
const base={model:"demo:7b",installed_models:[{name:"demo:7b",loaded:true}],model_ready:true,discovery_available:true,loaded_available:true,identity_verified:true,active:[],recent:[],runner:{available:true,found:true,active:false,cpu:0,samples:0,observed_seconds:0},fragments:0,total_input:3,total_output:5,input_reports:1,output_reports:1,cached_reports:0,counts_missing:0,finished:1,failed:0,requests:3,connected:true,bridge:false,loaded:[],selection_epoch:1,activity_revision:0};
const row={id:2,model:"demo:7b",model_match:true,client:"Local client",endpoint:"/api/chat",fragments:10,live_packets:0,elapsed:4,first:1,progress_age:3};
render({...base,active:[row],fragments:10});
time+=250;row.fragments=11;row.progress_age=.1;render({...base,active:[row],fragments:11});
check(activityHistory.size>0&&trackSignals.length>0,'fixture activity unavailable');
time+=250;
const mismatch={...row,model_match:false,fragments:0,progress_age:null,first:null};
render({...base,active:[mismatch],fragments:11,activity_revision:1});
check(trackSignals.length===0&&activityHistory.size===0,'mismatch revision did not clear activity despite net counter equality');
check(el('mode').textContent==='Model mismatch'&&el('modelSetupNote').textContent.startsWith('Model mismatch')&&el('history').children[0].children[5].textContent==='—','mismatch displayed as waiting or zero events');
check(el('statusText').textContent==='Model mismatch'&&el('active').textContent==='0'&&el('routeCoverage').textContent.includes('excluded'),'mismatch appeared as active or routed coverage');
const finishedPhase={...row,status:'complete',prompt_eval:2,prompt_rate:150,eval:1,rate:40};
render({...base,recent:[finishedPhase]});
check(el('promptRate').textContent==='150.0'&&el('generationRate').textContent==='40.0'&&el('promptEval').textContent==='2.00'&&el('generationEval').textContent==='1.00','native phase displays missing');
render({...base,active:[{...row,fragments:0,live_packets:0}],recent:[finishedPhase]});
check(el('promptRate').textContent==='150.0'&&el('generationRate').textContent==='40.0'&&el('statusText').textContent==='Waiting for first output','waiting lacks prior native phases or honest status');
render({...base,recent:[{...finishedPhase,endpoint:'/v1/chat/completions'}]});
check(el('promptRate').textContent==='—'&&el('generationRate').textContent==='—','compatible phase display');
render({...base,recent:[finishedPhase]});
monitorDisconnected();
check(el('promptRate').textContent==='—'&&el('generationRate').textContent==='—','stale phase rates survived disconnect');
check(el('scopeTotalLabel').textContent==='Last reported tokens — session'&&el('total').textContent==='8','stale totals not marked/preserved');
render({...base,connected:false});
check(el('scopeTotalLabel').textContent==='Last reported tokens — session','provider offline totals not marked');
render(base);
check(el('scopeTotalLabel').textContent==='Reported tokens — session','reconnect failed to restore primary label');
""")
if let f=failure {print(f);exit(1)}
print("PASS: mismatch clears old activity even with unchanged aggregate fragments, visible rejected status, stale totals labelled and preserved")
