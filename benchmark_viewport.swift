import AppKit
import WebKit
let app=NSApplication.shared
let config=WKWebViewConfiguration()
config.websiteDataStore = .nonPersistent()
let view=WKWebView(frame:NSRect(x:0,y:0,width:1340,height:900),configuration:config)
let filename=CommandLine.arguments.count>1 ? CommandLine.arguments[1] : "index.html"
let src=try String(contentsOfFile:filename,encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
final class Gate:NSObject,WKNavigationDelegate{
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
  view.callAsyncJavaScript("""
   const samples=[],timer=performance.now.bind(performance);let clock=10000;performance.now=()=>clock;
   if(frameHandle!==null)cancelAnimationFrame(frameHandle);frameHandle=null;
   window.requestAnimationFrame=()=>0;window.cancelAnimationFrame=()=>{};
   const dpr=window.devicePixelRatio||1;canvas.style.width=(1340/dpr)+'px';canvas.style.height=(900/dpr)+'px';adjust();
   if(canvas.width!==1340||canvas.height!==900)throw Error('wrong backing');
   function hashPixels(){
    const data=ctx.getImageData(0,0,canvas.width,canvas.height).data;
    let h=2166136261;for(let i=0;i<data.length;i++)h=Math.imul(h^data[i],16777619);
    return (h>>>0).toString(16);
   }
   for(const mode of ['jarvis','ultron']){
    for(const [zoom,active] of [[1,false],[1.6,false],[2.5,false],[2.5,true],[1,true]]){
     let seed=1368;Math.random=()=>((seed=Math.imul(seed,1664525)+1013904223|0)>>>0)/4294967296;
     setMode(mode,false);resetActivity();resetView();orientation=qNorm(qMul(qAxis([0,1,0],.6),qAxis([1,0,0],-.25)));
     angularVelocity=[0,0,0];lastOrbitInput=clock+1e5;zoomLevel=zoomTarget=zoom;motionClock=3200;
     lastFrame=0;refreshBackoff=0;renderCost=0;targetEnergy=visualEnergy=active?.8:0;
     const strokes=[],fills=[],submit=[],full=[];
     for(let i=0;i<60;i++){
      clock+=active?17:34;frameHandle=null;
      const start=timer();
      if(active&&i%18===0)addPulse(1.18);
      if(i===0){
       let s=0,f=0;const oldStroke=ctx.stroke,oldFill=ctx.fill;
       ctx.stroke=function(...args){s++;return oldStroke.apply(this,args)};ctx.fill=function(...args){f++;return oldFill.apply(this,args)};
       frame(clock);ctx.stroke=oldStroke;ctx.fill=oldFill;strokes.push(s);fills.push(f);
      }else {
       frame(clock);if(lastFrame!==clock)continue;
       const elapsed=timer()-start;ctx.getImageData(0,0,1,1);
       if(i>=10){submit.push(elapsed);full.push(timer()-start)}
      }
     }
     const sum=x=>x.reduce((a,b)=>a+b,0),p95=x=>x.slice().sort((a,b)=>a-b)[Math.ceil(.95*x.length)-1];
     samples.push({mode,zoom,active,backing:[canvas.width,canvas.height],n:submit.length,stroke:strokes[0],fill:fills[0],meanSubmit:sum(submit)/submit.length,p95Submit:p95(submit),meanFull:sum(full)/full.length,p95Full:p95(full),hash:hashPixels()});
    }
   }
   return JSON.stringify(samples);
  """,arguments:[:],in:nil,in:.page){result in
   switch result{case .success(let value):print(value);exit(0);case .failure(let error):print("FAIL: "+String(describing:error));exit(1)}
  }
 }
}
let gate=Gate();view.navigationDelegate=gate;view.loadHTMLString(src,baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+75){exit(2)}
app.run()
