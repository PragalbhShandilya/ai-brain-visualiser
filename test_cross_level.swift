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
const g=geometries.jarvis;
check(g.transfers.length===25&&g.transfers.every(w=>w.ids.length===2&&w.edges.length===1&&g.points[w.from].layer!==g.points[w.to].layer)&&g.points.every(p=>!p.transfer),'missing cross-shell graph paths');
function reference(g,from,to){
 const n=g.points.length,d=new Float64Array(n).fill(Infinity),done=new Uint8Array(n);d[from]=0;
 for(let step=0;step<n;step++){let v=-1,best=Infinity;for(let i=0;i<n;i++)if(!done[i]&&d[i]<best){best=d[i];v=i;}
 if(v<0||v===to)break;done[v]=1;for(const h of g.routing.adj[v])d[h.to]=Math.min(d[h.to],best+h.edge.arcLength);}
 return d[to];
}
setMode('jarvis',false);
let cross=0,multi=0,total=0,maxHop=0;
for(const t of [0,1100,9800,41000,145000,900000]){
 motionClock=t;refreshJarvisBridges(g,t);
 for(const w of g.transfers){
  const a=routePosition(g,w.from),b=routePosition(g,w.to),start=transferPosition(a,b,0,w.phase),end=transferPosition(a,b,1,w.phase);
  check(Math.hypot(a.x-start.x,a.y-start.y,a.z-start.z)<1e-9&&Math.hypot(b.x-end.x,b.y-end.y,b.z-end.z)<1e-9,'wire detached');
  for(let i=1;i<w.ids.length;i++){const p=routePosition(g,w.ids[i-1]),q=routePosition(g,w.ids[i]),length=Math.hypot(p.x-q.x,p.y-q.y,p.z-q.z);maxHop=Math.max(maxHop,length);check(w.edges[i-1].crossLevel&&w.edges[i-1].visualAllowed&&Math.abs(length-w.edges[i-1].arcLength)<1e-9&&length<2.1,'bridge weight/geometry mismatch');}
 }
 const rng=random(4713+t);
 for(let i=0;i<25;i++){
  const path=chooseRoute(g,rng,i%2===0);if(!path.length)continue;total++;
  check(path.every((h,j)=>g.routing.adj[h.from].includes(h)&&(!j||path[j-1].to===h.from)),'detached graph route');
  const levels=new Set(path.flatMap(h=>[g.points[h.from].layer,g.points[h.to].layer]).filter(l=>l>=0));
  if(path.some(h=>h.edge.crossLevel))cross++;
  if(levels.size>=3)multi++;
  check(Math.abs(reference(g,path[0].from,path[path.length-1].to)-path.reduce((a,h)=>a+h.edge.arcLength,0))<1e-8,'not exact shortest at moving pose');
 }
}
check(total>120&&cross>35&&multi>15,'insufficient inter-level coverage '+[total,cross,multi,maxHop]);
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: 25 direct straight cross-layer contacts; six moving poses; actual length + endpoint attachment, independent shortest references and 3+ layer coverage.")
