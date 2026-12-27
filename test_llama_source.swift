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
const fixture={instance_id:'fixture',selection_epoch:1,activity_revision:0,model:'fixture',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[],recent:[],requests:0,finished:0,failed:0,fragments:0,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:false,active:false,cpu:null,samples:0,observed_seconds:0}};
const row=(a,q=0,i=100,o=50)=>({processed_input:i,processed_output:o,active_requests:a,queued_requests:q});
check(visualSource==="ollama"&&el('brainSourceBadge').hidden!==false,'external not default');
setVisualSource("llamacpp");check(visualSource==="ollama",'unopted source accepted');
render(fixture);llamaTracking=true;const seq0=sequence;
projectLlamaMetrics(row(2,1),time);check(sequence===seq0&&el('llamaIn').textContent==='—','metrics-only fabricated pulse or baseline');
setVisualSource('llamacpp');
check(visualSource==='llamacpp'&&el('brainSourceBadge').textContent.includes('Processing')&&sequence===seq0+1&&targetEnergy>0,'fresh processing did not flash');
check(activityHistory.size===0&&el('totalOut').textContent==='—','server inserted Ollama usage');
const seq1=sequence;
time+=250;fixture.active=[{id:5,model_match:true,endpoint:'/v1/responses',elapsed:5,first:1,fragments:3,live_tokens:2,live_packets:2,progress_age:.1}];fixture.fragments=3;fixture.requests=1;render(fixture);
check(sequence===seq1&&activityHistory.size>0&&el('active').textContent==='1','Ollama history disrupted or overlay pulsed');
check(el('statusText').textContent.startsWith('Ollama ·')&&el('usageSourceHeading').textContent==='Ollama usage'&&el('timelineSourceHeading').textContent.includes('Ollama'),'source label ambiguous');
time+=2000;projectLlamaMetrics(row(0,3),time);check(llamaVisualPhase==='Queued'&&sequence===seq1&&targetEnergy===0&&trackSignals.length===0&&ambientNext===Infinity,'queue emitted work');
time+=2000;projectLlamaMetrics(row(0,0),time);check(llamaVisualPhase==='Idle'&&Number.isFinite(ambientNext),'confirmed idle no decorative chance');
ambientRandom=random(1132);let decorative=0;
for(let i=0;i<500;i++){time+=50;if(i%40===0)projectLlamaMetrics(row(0,0),time);const lit=collectPathFlashes(time);if(ambientSignal?.start===time)decorative++;check(sequence===seq1&&targetEnergy===0,'idle decorative counted as real');}
check(decorative>0,'server idle glows never fired');
time+=2000;projectLlamaMetrics(row(1),time);check(llamaVisualPhase==='Processing'&&sequence===seq1+1,'fresh processing missing');
time+=4600;expireLlamaVisual(time);check(llamaVisualPhase==='Unavailable'&&targetEnergy===0&&trackSignals.length===0&&!llamaVisualSnapshot,'stale metrics retained pulse');
check(!projectLlamaMetrics(null,time)&&el('llamaRequests').textContent==='—','unknown gauge');
time+=100;projectLlamaMetrics(row(1),time);setRenderVisibility(false);check(llamaVisualPhase==='Paused'&&trackSignals.length===0&&!llamaVisualSnapshot&&visualSource==='llamacpp','hidden external mode not paused');
setRenderVisibility(true);check(llamaVisualPhase==='Unavailable'&&sequence===seq1+2,'resume invented old progress');
time+=100;projectLlamaMetrics(row(1),time);
el('fullscreenToggle').listeners.click();check(!el('brainSourceBadge').hidden&&visualSource==='llamacpp','immersive lost source identity');
const historySize=activityHistory.size;setVisualSource('ollama');
check(visualSource==='ollama'&&el('brainSourceBadge').hidden&&targetEnergy===0&&trackSignals.length===0&&activityHistory.size===historySize,'switch cleared Ollama accounting or retained server glow');
time+=250;fixture.active[0].fragments+=2;fixture.fragments+=2;const seqReturn=sequence;render(fixture);check(sequence===seqReturn+1,'return source lost Ollama activity');
setVisualSource('llamacpp');stopLlamaMetrics();check(visualSource==='ollama'&&!llamaTracking&&el('llamaMetrics').hidden&&el('brainSourceBadge').hidden,'stop retained server source');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: explicit separate visual source; fresh processing, queue, idle, stale/unknown, hide/resume, immersive, source/stop transitions and independent Ollama counters/history.")
