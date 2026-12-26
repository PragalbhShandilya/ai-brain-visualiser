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
var metrics=[];
function clipFraction(a,b,w,h){
 let low=0,high=1,dx=b.x-a.x,dy=b.y-a.y;
 for(const [p,q] of [[-dx,a.x],[dx,w-a.x],[-dy,a.y],[dy,h-a.y]]){
  if(Math.abs(p)<1e-9){if(q<0)return 0;continue;}
  const t=q/p;if(p<0)low=Math.max(low,t);else high=Math.min(high,t);if(low>high)return 0;
 }return Math.max(0,high-low);
}
function median(a){a.sort((a,b)=>a-b);return a[Math.floor(a.length/2)]}
const poses=[[.3,1,.2,0],[1,.2,.4,.8],[.3,.8,.5,2.1],[.5,-.4,1,3.7]];
for(const mode of ['jarvis','ultron']){
 setMode(mode,false);const g=geom,rnd=random(1937),routes=[],coverage=new Map(),pairs=new Set();
 for(let i=0;i<200;i++){motionClock=i*117;const path=chooseRoute(g,rnd,i%2===0);if(!path.length)continue;routes.push({path,clock:motionClock});
  pairs.add(path[0].from+':'+path[path.length-1].to);for(const h of path)coverage.set(h.edge,(coverage.get(h.edge)||0)+1);
 }
 metrics.push({mode,activeRoutes:routes.length,uniquePairs:pairs.size,uniqueEdgeCoverage:coverage.size/g.edges.length,topEdgeShare:Math.max(...coverage.values())/routes.length,medianHops:median(routes.map(r=>r.path.length))});
 // Test real ambient selection while simulating confirmed fresh idle snapshots.
 const state={connected:true,model_ready:true,identity_verified:true,loaded_available:true,active:[],recent:[],loaded:[],runner:{available:true,found:false,cpu:null,active:false}};
 resetActivity();ambientRandom=random(1937);let events=[],attempts=0;
 for(let clock=0;clock<=240000;clock+=50){motionClock=clock;confirmAmbient(state,clock);if(clock>=ambientNext)attempts++;
  ambientFlash(clock);if(ambientSignal&&ambientSignal.start===clock)events.push({hops:ambientSignal.path.length,clock});
 }
 metrics.push({mode,ambientAttempts:attempts,ambientEvents:events.length,ambientMedianHops:median(events.map(e=>e.hops)),ambientShort:events.filter(e=>e.hops<10).length,ambientMaxGap:Math.max(...events.slice(1).map((e,i)=>e.clock-events[i].clock))});
 for(const [w,h] of [[430,320],[560,420],[1200,850],[1710,1000]])for(const zoom of [1,1.5,2.5]){
  const values=[],lumas=[];let hidden=0,veryLow=0;
  for(let j=0;j<routes.length;j+=4){
   const {path,clock}=routes[j];motionClock=clock;const pose=poses[(j/4)%poses.length|0];orientation=qAxis(pose.slice(0,3),pose[3]);
   if(mode==='jarvis'){refreshJarvisBridges(g,clock);layerPoses=g.localLayerPoses.map(q=>qMul(orientation,q));}
   const fit=brainFit(w,h),coords=g.points.map((q,i)=>projectPoint(q,i,fit.cx,fit.cy,fit.scale*zoom,clock));
   let sum=0,visible=0,lum=0;
   for(const hop of path){const a=coords[hop.from],b=coords[hop.to],len=Math.hypot(a.x-b.x,a.y-b.y),f=clipFraction(a,b,w,h);sum+=len;visible+=len*f;lum+=len*f*opticalTransmission(clamp((a.z+b.z+2.1)/4.2,0,1),1);}
   const visibleRatio=visible/Math.max(.001,sum),light=lum/Math.max(.001,visible);values.push(visibleRatio);lumas.push(light);if(visibleRatio===0)hidden++;if(visibleRatio<.1)veryLow++;
  }
  metrics.push({mode,w,h,zoom,n:values.length,medianVisible:median(values),hidden,veryLow,medianTransmission:median(lumas)});
 }
}
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print(c.evaluateScript("JSON.stringify(metrics)")!.toString()!)
