import Foundation
import JavaScriptCore
let c=JSContext()!
var failure:String?=nil
c.exceptionHandler={_,e in failure=e?.toString() ?? "JS error"}
c.evaluateScript("""
var AbortController=class{abort(){}},clearTimeout=function(){};
var elements={}, time=1000;
function fakeNode(id){return {children:[],textContent:'',listeners:{},classList:{add(){},remove(){}},setAttribute(k,v){this[k]=v},addEventListener(k,f){this.listeners[k]=f},getBoundingClientRect(){return {width:900,height:650,left:0,top:0}},getContext(){return context},setPointerCapture(){},hasPointerCapture(){return true},releasePointerCapture(){},focus(){},get lastElementChild(){return {remove:()=>this.children.pop()}},replaceChildren(){this.children=[]},append(x){this.children.push(x)}}}
var context=new Proxy({createRadialGradient(){return {addColorStop(){}}}},{get(o,k){return o[k]||function(){}},set(o,k,v){o[k]=v;return true}})
var document={documentElement:{dataset:{}},getElementById(id){return elements[id]||(elements[id]=fakeNode(id))},createElement(tag){return fakeNode(tag)}}
var window={devicePixelRatio:1,innerWidth:1200},localStorage={getItem(){return null},setItem(){}},location={origin:'http://127.0.0.1:11435'},performance={now(){return time}},ResizeObserver=class{observe(){}},rafSerial=0,rafPending=new Map(),requestAnimationFrame=function(f){rafPending.set(++rafSerial,f);return rafSerial},cancelAnimationFrame=function(id){rafPending.delete(id)},setTimeout=function(){},fetch=function(){return new Promise(()=>{})}
function check(x,s){if(!x)throw Error(s)}
""")
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
c.evaluateScript(html.components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0])
if let f=failure {print(f);exit(1)}
c.evaluateScript("""
check(geometries.jarvis.points.length!==geometries.ultron.points.length,'different models');
for(const g of Object.values(geometries)){
 check(g.tracks.length>0&&g.tracks.every(t=>t.length>=3&&t.every((e,i)=>i===0||t[i-1].to===e.from)),'tract continuity');
}
check(firingDensity===2,'permanent high density');
check(panelOpen&&headerOpen&&el('fullscreenToggle')['aria-pressed']==='false','normal mode initially visible');
el('fullscreenToggle').listeners.click();
check(fullScreen&&!headerOpen&&!panelOpen&&el('appHeader').hidden&&el('telemetryPanel').hidden&&el('fullscreenToggle').textContent==='Exit Full Screen','full screen did not hide both panels');
window.innerWidth=480;adjust();check(fullScreen&&!panelOpen&&!headerOpen,'resize changed immersive mode');
let prevented=false;fullScreenEscape({key:'Escape',preventDefault(){prevented=true}});
check(prevented&&!fullScreen&&headerOpen&&panelOpen&&!el('appHeader').hidden&&!el('telemetryPanel').hidden,'Escape did not restore panels');
el('fullscreenToggle').listeners.click();window.innerWidth=1200;adjust();check(fullScreen&&!panelOpen&&!headerOpen,'wide resize lost immersive mode');
el('fullscreenToggle').listeners.click();check(!fullScreen&&headerOpen&&panelOpen,'button did not restore both panels');
check(!el('nodeInfo').textContent,'idle node instruction unnecessary');
const wideFit=brainFit(900,650),smallFit=brainFit(430,420);
check(wideFit.scale>smallFit.scale&&smallFit.scale>0&&smallFit.cy>0&&smallFit.cy<420,'responsive fit invalid');
renderPower({watts:18.1,source:'adapter_input',age:.2,charging:false});
check(el('powerWatts').textContent==='18.1 W'&&el('powerNote').textContent.includes('Whole-device'),'adapter metric mislabeled');
renderPower({watts:12,source:'battery_draw',age:1});
check(el('powerLabel').textContent==='Mac battery draw'&&el('powerWatts').textContent==='12.0 W','battery metric missing');
renderPower({watts:42,source:'adapter_input',age:10});
check(el('powerWatts').textContent==='—','stale power leaked');
renderPower({watts:20,source:'gemma',age:1});
check(el('powerWatts').textContent==='—','unsupported model power misattributed');
renderAIPower({watts:9.5,baseline_samples:6,active_samples:3,reason:'estimated incremental device draw'});
check(el('aiPowerWatts').textContent==='≈ 9.5 W'&&el('aiPowerNote').textContent.includes('other workloads')&&el('aiPowerMethod').textContent.includes('6 idle / 3 active'),'AI uplift not explicitly estimated or sample detail lost');
renderAIPower({watts:null,reason:'charging'});
check(el('aiPowerWatts').textContent==='—'&&el('aiPowerNote').textContent.includes('charging'),'unavailable AI estimate was fabricated');
renderResources({age:.4,cpu_percent:12.4,memory_used_bytes:8*1073741824,memory_total_bytes:16*1073741824,network_rx_bytes_s:2500,network_tx_bytes_s:1500000},{available:true,found:true,rss_bytes:1073741824});
check(el('deviceCPU').textContent==='12.4%'&&el('deviceRAM').textContent==='8.0 / 16.0 GiB'&&el('deviceRX').textContent==='2.5 KB/s'&&el('deviceTX').textContent==='1.5 MB/s'&&el('runnerRSS').textContent==='1.0 GiB','device resource metrics or RSS stale');
renderResources({age:10,cpu_percent:14,memory_used_bytes:1,memory_total_bytes:2,network_rx_bytes_s:1000},{available:true,found:false,rss_bytes:1073741824});
check(el('deviceCPU').textContent==='—'&&el('deviceRAM').textContent==='—'&&el('deviceRX').textContent==='—'&&el('runnerRSS').textContent==='—','stale/unknown resource metrics fabricated');
activityHistory.clear();recordActivity(1000,1);recordActivity(1100,2);recordActivity(1150,1);recordActivity(1300,1);
const bins=activityBuckets(1500);check(bins.length===32&&bins[29]===2&&bins[30]===1&&bins[31]===0,'activity stream priority or chronology incorrect');
check(activityBuckets(10000).every(v=>v===0)&&activityHistory.size===0,'expired activity persisted');
showActivity(10000);check(el('activityStrip').children.length===32,'activity timeline does not have 32 cells');
const ringTest=ringRuns([0,1,2,3,4,5,6,7],i=>i!==2&&i!==4,4);
check(JSON.stringify(ringTest)===JSON.stringify([[5,6,7,0,1,2]]),'ring run crossed a gap or missed wrap');
check(JSON.stringify(ringRuns([0,1,2,3,4],()=>true))===JSON.stringify([[0,1,2,3,4,0]]),'fully connected ring does not close');
check(ringRuns([0,1,2,3,4],()=>false).length===0,'disconnected ring invented a path');
const gimbalTracks=geometries.jarvis.tracks.filter(t=>t.every(h=>geometries.jarvis.points[h.from].layer===4));
check(gimbalTracks.length>=20&&gimbalTracks.every(t=>t.length>=4&&t.every(h=>h.edge.visualAllowed)),'gimbal tracks missing or invalid');
check(geometries.jarvis.edges.every(e=>e.visualAllowed),'JARVIS retained an unsupported structural chord');
check(geometries.jarvis.tracks.every(t=>t.every(h=>h.edge.visualAllowed)),'JARVIS registered an invalid ring track');
const u=geometries.ultron;
check(u.peripheralPaths.length===9&&u.peripheralPaths.every(ids=>ids.length>=27&&ids.every((id,i)=>i===0||u.links[ids[i-1]].some(h=>h.to===id&&h.edge.width<.7))),'peripheral axon branches missing, thick, or disconnected');
check(u.peripheralPaths.every(ids=>ids.slice(1,-1).some(id=>u.links[id].length>2)),'peripheral axon lacks connected side branch');
check(opticalTransmission(0,1)>.4&&opticalTransmission(1,1)===1&&opticalTransmission(.8,.7)>opticalTransmission(.2,.7),'depth falloff missing or far-side paths invisible');
check(opticalTransmission(.5,0)===0,'depth invented a discharge');
for(const p of Object.values(palettes)){
 const idle=flashColor(p.faint,p,0),residual=flashColor(p.faint,p,.14),peak=flashColor(p.faint,p,.95);
 check(JSON.stringify(idle)===JSON.stringify(p.faint),'wire idle hue changed');
 check(peak.every((x,i)=>x>=p.bright[i]||p.hot[i]===p.bright[i])&&peak.every((x,i)=>x>=residual[i]),'peak not hotter than residual');
 check(residual.some((x,i)=>x<p.bright[i])&&peak.every(x=>x<=255&&x>=0),'afterglow too hot or illegal color');
}
const strikes=[{at:0,power:1,decay:70},{at:150,power:.7,decay:60}];
check(dischargeEnvelope(18,550,strikes)>dischargeEnvelope(110,550,strikes),'electrical strike does not decay');
check(dischargeEnvelope(166,550,strikes)>dischargeEnvelope(132,550,strikes),'restrike did not flash');
check(dischargeEnvelope(550,550,strikes)===0,'discharge does not terminate');

frame(1000);
let before=orientation.slice();
canvas.listeners.pointerdown({button:0,pointerType:'mouse',pointerId:1,clientX:430,clientY:300});
time+=18;canvas.listeners.pointermove({pointerId:1,clientX:560,clientY:380});
time+=5;canvas.listeners.pointerup({pointerId:1,clientX:560,clientY:380});
check(Math.hypot(...angularVelocity)>.5,'flick momentum missing');
const released=orientation.slice();frame(1040);check(Math.hypot(...orientation.map((v,i)=>v-released[i]))>.001,'orientation did not coast');
const speed=Math.hypot(...angularVelocity);frame(1080);check(Math.hypot(...angularVelocity)<speed,'damping absent');
time+=20;canvas.listeners.pointerdown({button:0,pointerType:'mouse',pointerId:2,clientX:450,clientY:300});
check(Math.hypot(...angularVelocity)===0,'click did not stop momentum');
canvas.listeners.pointerup({pointerId:2,clientX:450,clientY:300});
resetView();check(Math.hypot(...angularVelocity)===0&&selected===-1,'reset failed');
let q=qAxis([1,0,0],2*Math.PI),point=qRotate(q,{x:0,y:1,z:0});check(Math.abs(point.y-1)<1e-8&&Math.abs(point.z)<1e-8,'full rotation fails');
const v=orientation.slice();canvas.listeners.wheel({deltaMode:0,deltaX:60,deltaY:70,preventDefault(){}});check(Math.hypot(...orientation.map((x,i)=>x-v[i]))>.001,'scroll did not rotate');
el('ultronMode').listeners.click();frame(1120);check(projection.length===geometries.ultron.points.length,'mode change broke orbit');
resetView();time=4500;let idleBefore=orientation.slice();frame(4500);frame(4540);
check(autoOrbit&&Math.hypot(...orientation.map((x,i)=>x-idleBefore[i]))>.001,'idle orbit absent');
selected=5;const inspectBefore=orientation.slice();frame(4580);check(!autoOrbit&&Math.hypot(...orientation.map((x,i)=>x-inspectBefore[i]))<1e-9,'inspection did not pause idle orbit');
selected=-1;time=4600;addPulse(1.3);
check(trackSignals.length>8&&trackSignals.every(s=>s.path.every((e,i)=>geom.links[e.from].some(x=>x.to===e.to)&&(i===0||s.path[i-1].to===e.from))),'pulse broken links');
check(trackSignals.some(e=>e.path.length>3),'no multi-hop propagation');
function verifyForks(signal){
 const used=new Set(signal.path.flatMap(h=>[h.from,h.to])),roots=new Set(signal.path.slice(1).map(h=>h.from));
 for(const fork of signal.forks||[]){
  check(fork.power>=.36&&fork.power<=.54&&fork.path.length<=4&&roots.has(fork.path[0].from),'fork too bright, long or unattached');
  for(let i=0;i<fork.path.length;i++){const h=fork.path[i];check(geom.links[h.from].some(x=>x===h)&&h.edge.visualAllowed!==false&&!used.has(h.to)&&(i===0||fork.path[i-1].to===h.from),'fork invented an edge, loop or chord');used.add(h.to);}
 }
}
check(trackSignals.some(s=>s.forks?.length),'no organic lightning forks');trackSignals.forEach(verifyForks);
let lit=collectPathFlashes(time+130);
check(lit.edgePower.size>0&&Array.from(lit.edgePower.keys()).every(e=>geom.edges.includes(e)),'flash outside existing geometry');
const residualEdge=[...edgeAfterglow.keys()][0];check(residualEdge!==undefined,'no material afterglow');
const savedSignals=trackSignals,savedBolts=lightning,savedWave=shockwaves;
trackSignals=[];lightning=[];shockwaves=[];
const residual=collectPathFlashes(time+250).edgePower.get(residualEdge)||0;
check(residual>0&&residual<.15,'afterglow is not subtle');
check((collectPathFlashes(time+1500).edgePower.get(residualEdge)||0)===0,'afterglow did not decay');
trackSignals=savedSignals;lightning=savedBolts;shockwaves=savedWave;

const curved=geom.edges.find(e=>e.curveBefore!=null);
check(curved&&curveControls(curved,projection).every(Number.isFinite),'smooth axon controls missing');
const controls=curveControls(curved,projection),ca=projection[curved.i],cb=projection[curved.j],maxBend=Math.hypot(cb.x-ca.x,cb.y-ca.y)*.42+1e-6;
check(Math.hypot(controls[0]-ca.x,controls[1]-ca.y)<=maxBend&&Math.hypot(controls[2]-cb.x,controls[3]-cb.y)<=maxBend,'curve overshoot');

const outer=geometries.jarvis.edges.filter((e,i)=>geometries.jarvis.edgeWeights[i]>2);
const inner=geometries.jarvis.edges.filter((e,i)=>geometries.jarvis.edgeWeights[i]<.2);
check(outer.length>0&&inner.length>0,'missing radius weighting');
check(geometries.jarvis.tracks.some(p=>p.length>=16&&p.every(e=>e.edge.visualAllowed)),'missing long curved surface track');
check(geometries.ultron.tracks.some(p=>p.length>=26),'missing connected multi-bend axons');
for(const g of Object.values(geometries))for(const path of g.tracks)check(path.every((h,i)=>i===0||path[i-1].to===h.from),'discontinuous track');

setMode('jarvis',false);time+=100;addPulse(1.4);let ringFlash=collectPathFlashes(time+200);
check(ringFlash.edgePower.size>0&&Array.from(ringFlash.edgePower.keys()).every(e=>e.visualAllowed),'JARVIS flash crossed unsupported chord');
trackSignals.forEach(verifyForks);
setMode('ultron',false);check(projection.length===0,'stale geometry retained across mode change');frame(4660);check(projection.length===geom.points.length,'new mode geometry not redrawn');time+=600;addPulse(1.3);


const path=trackSignals.find(x=>x.path.length>3),boundary=path.lengths[1];
const corner=pointOnTrack(path,boundary,projection),expected=projection[path.path[0].to];
check(Math.hypot(corner.x-expected.x,corner.y-expected.y)<1e-7,'head skips track corner');
const nearBefore=pointOnTrack(path,boundary-.000001,projection),nearAfter=pointOnTrack(path,boundary+.000001,projection);
check(Math.hypot(nearBefore.x-nearAfter.x,nearBefore.y-nearAfter.y)<.1,'head jumps across bend');
el('zoomIn').listeners.click();check(zoomTarget>1,'zoom in failed');el('zoomOut').listeners.click();check(Math.abs(zoomTarget-1)<1e-6,'zoom out failed');setZoom(100);check(zoomTarget===2.5,'zoom max failed');el('zoomReset').listeners.click();check(zoomTarget===1,'zoom reset failed');
check(lightning.length===1&&lightning[0].chain.every(e=>geom.links[e.from].some(x=>x.to===e.to)),'lightning not linked to nodes');
const v0={x:0,y:0},v1={x:60,y:0},boltPath=jaggedPath(v0,v1,1234,8);
check(boltPath[0][0]===0&&boltPath[boltPath.length-1][0]===60&&boltPath.some(v=>Math.abs(v[1])>.1),'jagged path not connected');
sparkLightning(time+100,1.5,random(41));check(lightning.length===1,'lightning rate limit failed');
frame(4700);check(shockwaves.length>0,'no activity shockwave');
frame(9000);check(trackSignals.length===0&&shockwaves.length===0&&lightning.length===0,'expired signals retained');
const exampleResponses={id:2,client:"Ollama app route",endpoint:"/v1/responses",elapsed:4,first:1,fragments:12,live_tokens:0,live_packets:0,progress_age:.2,input:null,output:null};
const queued={id:3,client:"Ollama app route",endpoint:"/v1/responses",elapsed:9,first:null,fragments:0,live_tokens:0,live_packets:0,progress_age:null,input:null,output:null};
render({model:"gemma4:12b",active:[exampleResponses,queued],recent:[],runner:{available:true,found:true,active:true,cpu:5,samples:1,observed_seconds:1},fragments:12,total_input:11977,total_output:165,input_reports:1,output_reports:1,cached_reports:0,counts_missing:0,finished:1,failed:0,requests:3,connected:true,bridge:true,loaded:[],response_usage:{input:11977,output:165,completed:1,partial:false}});
check(el("responsesSummary").textContent.includes("165 out"),"missing final Responses accuracy");
check(el("responsesLive").textContent.includes("12 live stream events"),"missing aggregate live events");
check(el("responsesLive").textContent.includes("1 awaiting"),"missing queued status");
check(el("outputLabel").textContent==="Live stream events"&&el("outputTokens").textContent==="12","selected queued request instead of streaming request");
check(el('liveSession').textContent.includes('12 stream events')&&!el('liveSession').textContent.includes('reported live token events'),'unknown events shown as measured tokens');
const wall=completedRate({status:'complete',output:120,elapsed:8,rate:null});
check(wall.value===15&&wall.label==='Wall avg tokens / s'&&wall.note.includes('queue'),'compatible endpoint fallback mislabeled');
check(completedRate({status:'complete',output:120,elapsed:8,rate:30}).value===30,'native eval rate replaced by wall rate');
check(completedRate({status:'error / disconnected',output:120,elapsed:8}).value===null&&completedRate({status:'complete',output:null,elapsed:8}).value===null&&completedRate({status:'complete',output:5,elapsed:0}).value===null,'invented completed throughput');
check(completedRate({status:'complete',output:0,elapsed:2}).value===0,'zero-output rate lost');
check(liveUsageLabel([{live_tokens:7,live_packets:2},{fragments:12}]).includes('+7 reported live token events · 12 stream events'),'mixed client live usage not separated');

setRenderVisibility(false);
check(!renderVisible&&frameHandle===null&&rafPending.size===0,'hidden canvas retained a pending animation callback');
const oldSeq=sequence;addPulse(1.2);frame(12000);
check(sequence===oldSeq&&trackSignals.length===0&&edgeAfterglow.size===0,'hidden canvas allocated discharges');
render({model:"gemma4:12b",active:[],recent:[],runner:{available:true,found:true,active:false,cpu:0,samples:2,observed_seconds:2},fragments:16,total_input:12000,total_output:170,input_reports:2,output_reports:2,cached_reports:0,counts_missing:0,finished:2,failed:0,requests:2,connected:true,bridge:true,loaded:[],response_usage:{input:12000,output:170,completed:2,partial:false}});
check(el('totalOut').textContent==='170'&&el('responsesSummary').textContent.includes('170 out')&&frameHandle===null,'hidden canvas stopped telemetry or restarted animation');
setRenderVisibility(true);setRenderVisibility(true);scheduleFrame();
check(renderVisible&&rafPending.size===1,'resume did not schedule exactly one callback');
setRenderVisibility(false);setRenderVisibility(true);
check(rafPending.size===1,'rapid visibility change duplicated frame scheduling');
setMode('ultron',false);time+=1000;addPulse(1.4);const forkSignal=trackSignals.find(s=>s.forks?.length);check(!!forkSignal,'missing branch fixture');
trackSignals=[forkSignal];lightning=[];shockwaves=[];edgeAfterglow.clear();
const peak=forkSignal.start+18,power=forkSignal.power*dischargeEnvelope(18,forkSignal.life,forkSignal.strikes),fired=collectPathFlashes(peak).edgePower;
check(forkSignal.path.every(h=>Math.abs(fired.get(h.edge)-power)<1e-9),'main path no longer flashes together');
check(forkSignal.forks.every(f=>f.path.every(h=>Math.abs(fired.get(h.edge)-power*f.power)<1e-9)),'fork not synchronized with main discharge');
activityHistory.clear();addPulse(1.4);check(activityHistory.size===0,'illustrative pulse fabricated telemetry');
const timelineFixture={model:"gemma4:12b",active:[exampleResponses],recent:[],runner:{available:true,found:true,active:true,cpu:5,samples:3,observed_seconds:3},fragments:17,total_input:12000,total_output:170,input_reports:2,output_reports:2,cached_reports:0,counts_missing:0,finished:2,failed:0,requests:3,connected:true,bridge:true,loaded:[],response_usage:{input:12000,output:170,completed:2,partial:false}};
render(timelineFixture);check(activityBuckets(time)[31]===2,'stream progress did not take priority over runner');
time+=260;timelineFixture.runner.samples=4;render(timelineFixture);check(activityBuckets(time)[31]===1,'runner-only fallback mislabeled');
knownFragments=null;knownRequests=null;knownRunnerSamples=null;liveTokenSnapshots.clear();activityHistory.clear();
const oldRequest={id:1,client:'Ollama CLI',endpoint:'/api/chat',elapsed:10,first:1,fragments:500,live_tokens:500,live_packets:500,progress_age:3};
const baselineFixture={...timelineFixture,active:[oldRequest],runner:{available:true,found:true,active:false,cpu:0,samples:0,observed_seconds:0},fragments:500,requests:20};
let seqBefore=sequence;render(baselineFixture);check(sequence===seqBefore&&activityHistory.size===0,'old accumulated tokens replayed on first observation');
time+=250;oldRequest.live_tokens=503;oldRequest.fragments=503;oldRequest.progress_age=.1;baselineFixture.fragments=503;render(baselineFixture);
check(sequence===seqBefore+1&&activityBuckets(time)[31]===2,'new real tokens did not animate after baseline');
time+=250;seqBefore=sequence;baselineFixture.requests=1;baselineFixture.fragments=99;oldRequest.fragments=99;oldRequest.live_tokens=99;oldRequest.progress_age=3;render(baselineFixture);
check(sequence===seqBefore&&trackSignals.length===0&&activityHistory.size===0,'restart replayed stale activity or retained old discharge');
time+=250;oldRequest.fragments=100;oldRequest.live_tokens=100;oldRequest.progress_age=.1;baselineFixture.fragments=100;render(baselineFixture);
check(sequence===seqBefore+1&&activityBuckets(time)[31]===2,'new activity after reset lost');
monitorDisconnected();
check(targetEnergy===0&&activityHistory.size===0&&el('active').textContent==='—','stale activity after disconnect');
check(el('ollamaCmd').textContent.includes('unavailable')&&el('codexCmd').textContent.includes('unavailable'),'disconnected routing instructions remained available');
seqBefore=sequence;oldRequest.progress_age=5;oldRequest.live_tokens=800;baselineFixture.fragments=800;render(baselineFixture);
check(sequence===seqBefore&&activityHistory.size===0,'replayed offline activity on reconnect');

// Inspect actual canvas geometry across idle, loaded and frozen frames.
function coreSample(draw,palette,load,clock){
 const points=[];
 const priorEnergy=visualEnergy,priorClock=motionClock;
 visualEnergy=load;motionClock=clock;
 context.moveTo=context.lineTo=(x,y)=>points.push(x,y);
 draw(320,240,200,palette);
 delete context.moveTo;delete context.lineTo;
 visualEnergy=priorEnergy;motionClock=priorClock;
 check(points.length>0&&points.every(Number.isFinite),'invalid core projection');
 return points;
}
const irisIdle=coreSample(drawIris,palettes.jarvis,0,0);
check(coreSample(drawIris,palettes.jarvis,1,0)[0]>irisIdle[0],'iris did not open under load');
const membraneAt=t=>JSON.stringify(coreSample(drawMembrane,palettes.ultron,.7,t));
check(membraneAt(1000)===membraneAt(1000)&&membraneAt(1000)!==membraneAt(1500),'membrane motion clock drift');

function pacedFrames(refresh,rate){
 lastFrame=0;
 let drawn=0;
 for(let i=0;i<refresh;i++){
  const now=1000+i*1000/refresh+(i%2?-.85:0);
  if(frameDue(now,1000/rate)){lastFrame=now;drawn++;}
 }
 return drawn;
}
for(const hz of [60,90,120]){
 check(pacedFrames(hz,60)===60,'active frame pacing at '+hz);
 check(pacedFrames(hz,30)===30,'idle frame pacing at '+hz);
}
check(frameDue(lastFrame+1,0),'interaction must bypass idle deadline');
check(frameDue(lastFrame+5000,1000/60),'resume after a long stall');

const historyBody=el('history');
render({...baselineFixture,active:[],recent:[]});
check(historyBody.children[0].children[0].colSpan===7,'empty request history');
render({...baselineFixture,recent:[{...oldRequest,id:9,status:'complete'}]});
const firstRow=historyBody.children[0];
check(historyBody.children.length===2&&firstRow.children.length===7,'request rows missing');
render({...baselineFixture,active:[{...oldRequest,id:42}]});
check(historyBody.children.length===1&&historyBody.children[0]===firstRow&&firstRow.children[0].textContent==='42','row reuse left stale data');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: full-circle quaternion, trackball drag, flick velocity, inertia, damping, click stop, reset, scroll, mode switch.")
