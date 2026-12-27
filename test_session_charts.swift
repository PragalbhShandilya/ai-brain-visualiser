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
const state={...fixture,version:'gemma-native-1',provider:'ollama',selection_epoch:1,model_ready:true,identity_verified:true,finished:0,failed:0,input_reports:0,output_reports:0,requests:1,total_input:0,total_output:0,recent:[],resources:{age:0,memory_used_bytes:8589934592,memory_total_bytes:17179869184},power:{watts:20,source:'adapter_input',charging:false,age:0},ai_power:{watts:10,source:'adapter_input',baseline_watts:10,baseline_samples:6,active_samples:3}};
el('sessionCharts').hidden=true;
render(state);check(historyOllama.length===1&&historyOllama[0].input===null&&historyOllama[0].output===null&&historyOllama[0].energy===null&&historyOllama[0].ram===8,'unknown values or RAM wrong');
for(let i=1;i<=6;i++){time+=500;state.power.age=i===6?0:i*.5;render(state)}
check(Math.abs(historyEnergyWh-10*3/3600)<1e-10&&historyEnergyMs===3000,'duplicate sample or integration math');
const energy=historyEnergyWh;
state.ai_power=null;time+=500;render(state);
state.ai_power={watts:10,source:'adapter_input',baseline_watts:10,baseline_samples:6,active_samples:3};state.power.age=0;time+=3000;render(state);
check(historyEnergyWh===energy,'bridged invalid gap');
state.power.charging=true;time+=500;render(state);check(historyPowerPrevious===null,'charging not excluded');state.power.charging=false;
state.active=[];state.finished=1;state.input_reports=1;state.output_reports=0;state.total_input=0;
state.recent=[{id:1,status:'complete',model_match:true,input:0,output:null,rate:12,elapsed:5}];
time+=5000;render(state);let point=historyOllama.at(-1);
check(point.input===0&&point.output===null&&point.native===12&&point.wall===undefined,'zero vs unknown or native rate');
state.finished=2;state.requests=2;state.output_reports=1;state.total_output=30;state.recent=[{id:2,status:'complete',model_match:true,input:null,output:30,elapsed:10}];
time+=5000;render(state);point=historyOllama.at(-1);check(point.wall===3&&point.native===undefined,'wall rate conflated');
el('sessionCharts').hidden=false;historyPaint(time,true);
check(el('historyTokensLine').d.includes('M')&&el('historyTokensAlt').d.includes('M')&&el('historyTokensValue').textContent.includes('30'),'chart rendering');
const before=historyOllama.length;
setRenderVisibility(false);time+=10000;render(state);check(historyOllama.length===before,'hidden recorded history');
setRenderVisibility(true);time+=5000;render(state);check(historyOllama.at(-1).gap===true,'hidden gap not marked');
llamaTracking=true;projectLlamaMetrics({processed_input:100,processed_output:50,active_requests:1,queued_requests:0},time);check(historyLlama.at(-1).input===null,'llama baseline treated as count');
time+=2000;projectLlamaMetrics({processed_input:110,processed_output:55,active_requests:1,queued_requests:0,output_tokens_per_second:4},time);check(historyLlama.at(-1).input===10&&historyLlama.at(-1).output===5&&historyLlama.at(-1).speed===4&&historyOllama.at(-1).output===30,'provider mixing');
stopLlamaMetrics();check(historyLlama.length===0&&historyOllama.length>0,'llama stop affected Ollama');
for(let i=0;i<150;i++){time+=5000;render(state)}check(historyOllama.length===120,'unbounded history');
state.selection_epoch=2;state.finished=0;state.requests=0;state.input_reports=0;state.output_reports=0;state.total_input=state.total_output=0;state.recent=[];
time+=5000;render(state);check(historyOllama.length===1&&historyEnergyWh===0&&historyEnergyMs===0,'scope reset wrong');
monitorDisconnected();check(historyOllama.at(-1).input===null&&historyPowerPrevious===null,'disconnect stale or bridged');
check(Object.keys(historyOllama.at(-1)).every(k=>['bucket','gap','input','output','finished','inputReports','outputReports','native','wall','ram','energy'].includes(k)),'private fields retained');

""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS bounded session charts: reported zero/unknown, rates separate, conservative energy, hidden/gaps, source isolation, scope reset, disconnect.")
