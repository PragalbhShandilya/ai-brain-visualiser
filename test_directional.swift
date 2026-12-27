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
let lines=0,curves=0,strokes=0;ctx.lineTo=()=>lines++;ctx.bezierCurveTo=()=>curves++;ctx.quadraticCurveTo=()=>curves++;ctx.stroke=()=>strokes++;
setMode('jarvis',false);const amber=geom;
check(amber.transfers.length===25&&amber.points.every(p=>!p.transfer)&&amber.transfers.every(w=>w.ids.length===2&&w.edges.length===1&&w.edges[0].crossLevel),'cross-level contacts not direct');
for(const t of [0,1100,9800,41000,145000,900000]){
 motionClock=t;refreshJarvisBridges(amber,t);const coords=amber.points.map((p,i)=>routePosition(amber,i));
 for(const e of amber.edges){const a=coords[e.i],b=coords[e.j];check(e.linear===true&&e.curveBefore==null&&e.curveAfter==null,'curved amber graph');check(Math.abs(Math.hypot(a.x-b.x,a.y-b.y,a.z-b.z)-e.arcLength)<1e-6,'posed length not exact');traceGeometryEdge(e,coords);}
}
check(curves===0&&lines===strokes&&lines===amber.edges.length*6,'amber edge not one line');
function nextPath(mode){
 setMode(mode,false);const rnd=random(812340);let path=[];
 for(let i=0;i<50;i++){path=chooseRoute(geom,rnd,true);if(path.length>=12&&path.some(h=>mode==='jarvis'?h.edge.crossLevel:true))break;}
 check(path.length>=12,'no sufficiently varied route');return path;
}
function powersAt(track,age){
 const map=new Map();raiseDirectional(track,age,1,(e,p,w)=>map.set(e,{p,w}));return map;
}
for(const mode of ['jarvis','ultron']){
 const path=nextPath(mode);check(path.every((h,i)=>geom.routing.adj[h.from].includes(h)&&(!i||h.from===path[i-1].to)),'off-map path');
 let track=makeTrack(path);track.travel=800;track.tail=190;
 const ignition=new Map();for(let age=1;age<1000;age+=2){
  const lit=powersAt(track,age);
  for(let i=0;i<path.length;i++){
   const hop=path[i];if(!lit.has(hop.edge))continue;
   const enter=track.lengths[i]/track.total*track.travel;check(age>enter,'future edge lit');
   if(!ignition.has(hop.edge))ignition.set(hop.edge,age);
  }
 }
 check(ignition.size===path.length&&path.every((h,i)=>!i||ignition.get(h.edge)>=ignition.get(path[i-1].edge)),'not ordered source to destination');
 const early=powersAt(track,35),mid=powersAt(track,410),late=powersAt(track,820);
 check(early.has(path[0].edge)&&!early.has(path.at(-1).edge)&&!mid.has(path.at(-1).edge)&&late.has(path.at(-1).edge)&&!late.has(path[0].edge),'missing direction/afterglow');
 check(powersAt(track,1000).size===0,'tail unbounded');
 const backwards=routeShortest(geom,path.at(-1).to,path[0].from),reverse=makeTrack(backwards);reverse.travel=800;reverse.tail=190;
 check(powersAt(reverse,35).has(backwards[0].edge)&&!powersAt(reverse,35).has(backwards.at(-1).edge),'reverse direction wrong');
 // Every draw-rate history gives identical pure envelope at the same time.
 const direct=powersAt(track,625);
 for(const hz of [20,30,60,120]){
  for(let t=0;t<625;t+=1000/hz)powersAt(track,t);
  const at=powersAt(track,625);check(at.size===direct.size&&[...at].every(([e,v])=>Math.abs(v.p-direct.get(e).p)<1e-12),'frame-rate dependent trail');
 }
 time=2000;const rnd=random(7264);scheduleTrack(path,time,rnd,true);const signal=trackSignals.at(-1);
 check(signal.forks.every(f=>f.delay>=0&&f.path.every((h,i)=>geom.routing.adj[h.from].includes(h)&&(!i||h.from===f.path[i-1].to))),'branch outside graph');
 for(const f of signal.forks){check(powersAt(f,-1).size===0&&powersAt(f,35).size>0,'branch prelit or missing');const root=path.findIndex(h=>h.from===f.path[0].from);check(Math.abs(f.delay-signal.lengths[root]/signal.total*signal.travel)<1e-9,'fork timing not root arrival');}
 trackSignals=[{...track,start:time,life:track.travel+track.tail,power:1,forks:[]}];lightning=[];shockwaves=[];clearAmbient();
 const p0=collectPathFlashes(time+10);check(p0.edgePower.has(path[0].edge)&&!p0.nodePower.has(path.at(-1).to),'future destination node glow');
 const endTime=time+track.travel+track.tail+1;check(collectPathFlashes(endTime).edgePower.size===0,'residual after analytic expiry');
 // Secondary burst producer obeys identical directional timing.
 time+=2000;lastLightning=-1000;sparkLightning(time,1.2,rnd);const bolt=lightning.at(-1);
 check(bolt&&powersAt(bolt,20).has(bolt.path[0].edge)&&!powersAt(bolt,20).has(bolt.path.at(-1).edge),'bolt pre-lit destination');
 // Ambient follows same route timing, not an all-at-once decorative flash.
 clearAmbient();ambientSignal={...track,start:time,life:track.travel+track.tail,power:.55};ambientConfirmedAt=time;ambientNext=Infinity;targetEnergy=visualEnergy=pulse=0;lightning=[];
 const ambient=collectPathFlashes(time+35);check(ambient.edgePower.has(path[0].edge)&&!ambient.edgePower.has(path.at(-1).edge),'ambient pre-lit future edge');
 clearAmbient();
}
setMode('ultron',false);const blue=geom.edges.find(e=>e.curveBefore!=null);const shape=geom.points.map(p=>({x:p.x,y:p.y}));traceGeometryEdge(blue,shape);check(curves===1,'organic curvature lost');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS direct amber contacts, exact posed straight geometry, organic curves, deterministic distance-timed forward/reverse path, fork/bolt/idle direction, 20–120Hz analytic trailing and no future nodes.")
