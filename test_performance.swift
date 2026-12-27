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
var window={devicePixelRatio:1,innerWidth:1200},localStorage={getItem(){return null},setItem(){}},location={origin:'http://127.0.0.1:11435'},performance={now(){return time}},ResizeObserver=class{observe(){}},rafSerial=0,rafPending=new Map(),requestAnimationFrame=function(f){rafPending.set(++rafSerial,f);return rafSerial},cancelAnimationFrame=function(id){rafPending.delete(id)},setTimeout=function(){},pendingFetch=[],fetch=function(){return new Promise(resolve=>pendingFetch.push(resolve))}
function check(x,s){if(!x)throw Error(s)}
""")
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
c.evaluateScript(html.components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0])
if let f=failure {print(f);exit(1)}

c.evaluateScript("""
renderVisible=true;renderForeground=true;nativeRefresh=60;refreshBackoff=0;setMode('jarvis',false);
check(paceInterval(false,false)===0,'Jarvis foreground 60Hz unexpectedly capped');
check(Math.abs(paceInterval(true,false)-1000/30)<.01,'idle cadence');
setMode('ultron',false);check(paceInterval(false,false)===0,'Ultron native foreground lost');
nativeRefresh=120;check(paceInterval(false,false)===0,'120Hz native foreground lost');
nativeRefresh=60;updateRenderPressure({active:[{}],resources:{cpu_percent:80,age:1}});check(Math.abs(paceInterval(false,false)-1000/30)<.01,'pressure fallback');
updateRenderPressure({active:[{}],resources:{cpu_percent:65,age:1}});check(renderPressure,'pressure hysteresis');
updateRenderPressure({active:[{}],resources:{cpu_percent:65,age:10}});check(!renderPressure,'stale pressure');
check(paceInterval(false,true)===0,'interaction lost native responsiveness');
setRenderForeground(false);check(Math.abs(paceInterval(false,true)-1000/30)<.01,'background cap');
setRenderForeground(true);setMode('jarvis',false);renderCost=0;heavyFrames=0;
for(let i=0;i<40;i++)observeRenderCost(20);
check(refreshBackoff>0&&paceInterval(false,false)>0,'60Hz cost fallback missing');
check(telemetryDelay({connected:true,active:[],runner:{active:false}})===500,'visible idle poll');
check(telemetryDelay({connected:true,active:[{}]})===250,'active request latency');
check(telemetryDelay({connected:true,active:[],runner:{active:true}})===250,'active runner latency');
const priorGeneration=telemetryGeneration;setRenderVisibility(false);check(frameHandle===null&&telemetryDelay({connected:true,active:[{}]})===1250,'hidden not throttled');
check(telemetryInFlight===true&&telemetryWake===true,'refresh did not coalesce inflight request');
setRenderVisibility(true);check(telemetryWake===true&&telemetryGeneration===priorGeneration+2,'visibility failed to invalidate old response and schedule immediate refresh');
const organic=geometries.ultron,rnd=random(112358);
for(let i=0;i<160;i++){
 const long=i%2===0,path=chooseRoute(organic,rnd,long);if(!path.length)continue;
 const exact=routeShortest(organic,path[0].from,path[path.length-1].to);
 check(path.length===exact.length&&path.every((h,j)=>h.edge===exact[j].edge&&h.from===exact[j].from&&h.to===exact[j].to),'cached route no longer exact directed shortest');
}
check(organic.routePools.short.routes.length<=40&&organic.routePools.long.routes.length<=40,'unbounded cache');
check(organic.routePools.short.routes.length>=8&&organic.routePools.long.routes.length>=8,'cache failed to warm');
chooseRoute(geometries.jarvis,rnd,true);check(!geometries.jarvis.routePools,'dynamic amber cached');
""")
if let f=failure {print(f);exit(1)}
c.evaluateScript("""
let drawnSnapshots=0;render=function(){drawnSnapshots++};
check(pendingFetch.length===1,'multiple fetches in flight');
pendingFetch.shift()({ok:true,json:()=>Promise.resolve({connected:true,active:[]})});
""")
c.evaluateScript("""
check(drawnSnapshots===0&&!telemetryInFlight,'old visibility generation rendered or failed to complete');
tick();check(pendingFetch.length===1,'fresh poll did not start');
pendingFetch.shift()({ok:true,json:()=>Promise.resolve({connected:true,active:[]})});
""")
c.evaluateScript("check(drawnSnapshots===1&&!telemetryInFlight,'fresh visible snapshot missing')")
if let f=failure {print(f);exit(1)}
print("PASS: adaptive 60Hz/idle/background/interaction cadence, active/idle/hidden polling, wake coalescing and directed immutable exact-route cache")
