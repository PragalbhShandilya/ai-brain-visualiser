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
setMode('jarvis',false);const g=geom;
let lines=0,curves=0,segments=0;ctx.lineTo=()=>lines++;ctx.bezierCurveTo=()=>curves++;ctx.quadraticCurveTo=()=>curves++;ctx.stroke=()=>segments++;
for(const t of [0,1100,9800,41000,145000,900000]){
 motionClock=t;refreshJarvisBridges(g,t);const coords=g.points.map((p,i)=>routePosition(g,i));
 for(const e of g.edges){
  check(e.linear===true&&e.curveBefore==null&&e.curveAfter==null,'curved amber graph metadata');const a=coords[e.i],b=coords[e.j];
  check(Math.abs(Math.hypot(a.x-b.x,a.y-b.y,a.z-b.z)-e.arcLength)<1e-6,'not exact Euclidean edge length');
  traceGeometryEdge(e,coords);
 }
}
check(curves===0&&lines===segments&&lines===g.edges.length*6,'not one straight line per edge');
const rnd=random(7402),turns=[],hops=[];let cross=0;
for(let i=0;i<120;i++){
 const path=chooseRoute(g,rnd,i%2===0);if(!path.length)continue;hops.push(path.length);if(path.some(h=>h.edge.crossLevel))cross++;
 let count=0;
 for(let j=1;j<path.length;j++){
  const a=routePosition(g,path[j-1].from),b=routePosition(g,path[j].from),c=routePosition(g,path[j].to),u=[b.x-a.x,b.y-a.y,b.z-a.z],v=[c.x-b.x,c.y-b.y,c.z-b.z],cos=u.reduce((sum,x,k)=>sum+x*v[k],0)/(Math.hypot(...u)*Math.hypot(...v));
  if(Math.acos(clamp(cos,-1,1))>Math.PI/6)count++;
 }
 turns.push(count);
}
const median=a=>a.sort((x,y)=>x-y)[Math.floor(a.length/2)];
check(hops.length>=100&&median(hops)>=8&&cross>=55,'not varied true inter-level routes');
check(g.transfers.length===25&&g.transfers.every(w=>w.ids.length===2&&w.edges.length===1)&&g.points.every(p=>!p.transfer),'not direct straight cross-level contacts');
check(g.links.filter(l=>l.length>=3).length>=250,'insufficient actual graph junctions');
setMode('ultron',false);const blue=geom.edges.find(e=>e.curveBefore!=null);const shape=geom.points.map(p=>({x:p.x,y:p.y}));
traceGeometryEdge(blue,shape);check(curves===1,'organic smoothing lost');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: every amber edge exactly one straight stroke, Euclidean length across six poses, angular routes and organic curvature preserved.")
