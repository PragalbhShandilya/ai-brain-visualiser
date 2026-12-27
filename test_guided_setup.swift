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
const row={...fixture,version:'gemma-native-1',provider:'ollama',health_age:0,connected:false,model_ready:false,identity_verified:false,discovery_available:false,loaded_available:false,installed_models:[]};
let result=guidedSetupState(row);
check(result.autoOffer&&result.runtime.text.includes('No Ollama runtime detected')&&result.model.text.includes('Awaiting')&&!result.showOllama,'offline guide');
result=guidedSetupState({...row,health_age:null});check(!result.autoOffer&&result.runtime.state==='pending','initial stale assumed absent');
result=guidedSetupState({...row,connected:true});check(result.runtime.state==='ready'&&result.model.text.includes('inventory unavailable'),'API reach vs discovery');
result=guidedSetupState({...row,connected:true,discovery_available:true,loaded_available:true});check(result.model.text.includes('No confirmed installed'),'empty confirmed inventory');
const installed={...row,connected:true,discovery_available:true,loaded_available:true,installed_models:[{name:'fixture'}]};
result=guidedSetupState(installed);check(result.model.text.includes('Choose'),'installed not selected');
result=guidedSetupState({...installed,model_ready:true});check(!result.showOllama&&result.model.text.includes('unverified'),'unverified identity');
const ready={...installed,model_ready:true,identity_verified:true};
result=guidedSetupState(ready);check(!result.autoOffer&&result.showOllama&&result.usage.state==='pending','ready no route');
result=guidedSetupState({...ready,runner:{active:true}});check(result.usage.text.includes('Runner activity only')&&!result.usage.text.includes('received'),'runner only');
result=guidedSetupState({...ready,input_reports:1});check(result.usage.state==='ready','reported counts missing');
result=guidedSetupState({...row,external_route:{enabled:true,usage:{input_reports:0,output_reports:0}}});check(!result.autoOffer&&result.runtime.text.includes('unverified')&&result.usage.state==='pending','external route misrepresented');
result=guidedSetupState({...row,external_route:{enabled:true,usage:{input_reports:1,output_reports:0}}});check(result.usage.state==='ready','external final report not shown');
result=guidedSetupState(row,true);check(!result.autoOffer&&result.model.text.includes('aggregate')&&result.usage.text.includes('no per-model'),'llama aggregate claimed model');
check(guidedSetupState(null).runtime.text.includes('unavailable'),'monitor disconnected');
el('guidedSetup').hidden=true;refreshGuidedSetup({...row,health_age:null});check(el('guidedSetup').hidden,'initial guide opened');
refreshGuidedSetup(row);check(!el('guidedSetup').hidden&&guidedSetupObserved,'first definitive offline not offered');
el('guidedSetupToggle').listeners.click();check(el('guidedSetup').hidden&&guidedSetupChoice===false,'dismiss did not stick');
refreshGuidedSetup(row);check(el('guidedSetup').hidden,'dismissed guide reopened');
el('guidedSetupToggle').listeners.click();refreshGuidedSetup(ready);check(!el('guidedSetup').hidden&&!el('guidedOllamaSteps').hidden,'explicit guide ready');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS guided setup status matrix and per-window choice, no inferred counts or runtime identity.")
