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
// Independent O(V²) reference solver validates the optimized heap routing.
function reference(g,from,to){
 const n=g.points.length,d=new Float64Array(n).fill(Infinity),done=new Uint8Array(n);d[from]=0;
 for(let step=0;step<n;step++){let v=-1,best=Infinity;for(let i=0;i<n;i++)if(!done[i]&&d[i]<best){best=d[i];v=i;}
 if(v<0||v===to)break;done[v]=1;for(const h of g.routing.adj[v])d[h.to]=Math.min(d[h.to],best+h.edge.arcLength);}
 return d[to];
}
for(const mode of ['jarvis','ultron']){
 setMode(mode,false);const g=geom,rnd=random(1938),times=[],lengths=[];
 for(let i=0;i<50;i++){const path=chooseRoute(g,rnd,i%3===0);if(!path.length)continue;
 const a=path[0].from,b=path[path.length-1].to;
 check(new Set(path.map(h=>h.from)).size===path.length&&path.every((h,j)=>g.routing.adj[h.from].includes(h)&&(!j||path[j-1].to===h.from)),'invalid path');
 const cost=path.reduce((sum,h)=>sum+h.edge.arcLength,0);
 check(Math.abs(cost-reference(g,a,b))<1e-8,'not shortest');lengths.push(path.length);
 check(JSON.stringify(routeShortest(g,a,b).map(h=>h.to))===JSON.stringify(routeShortest(g,a,b).map(h=>h.to)),'nondeterministic ties');
 }
 check(lengths.length>=40&&Math.max(...lengths)>=10,'not enough varied routes');
 check(!routeShortest(g,0,0).length,'same vertex emitted path');
 let disconnected=g.routing.groups[1];if(disconnected)check(!routeShortest(g,g.routing.groups[0].nodes[0],disconnected.nodes[0]).length,'crossed disconnected components');
}
const p=[{x:0,y:0,z:0},{x:1,y:0,z:0},{x:0,y:1,z:0},{x:1,y:1,z:0},{x:9,y:9,z:9}],es=[[0,1],[0,2],[1,3],[2,3]].map(([i,j])=>({i,j,visualAllowed:true}));
const g={points:p,edges:es,links:p.map((q,i)=>es.filter(e=>e.i===i||e.j===i).map(e=>({edge:e,from:i,to:e.i===i?e.j:e.i})))};g.routing=buildRouting(g);
check(routeShortest(g,0,3).length===2&&routeShortest(g,0,3).reduce((a,h)=>a+h.edge.arcLength,0)===2,'tie route failed');check(!routeShortest(g,0,4).length,'invented link to disconnected vertex');
""")
if let f=failure {print("FAIL: "+f);exit(1)}
print("PASS: 100 sampled shortest paths; independent reference, adjacency, repeated routes, symmetric tie, disconnected/identical vertices.")
