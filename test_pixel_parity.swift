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
   for(const mode of ['jarvis','ultron'])for(const zoom of [1,2,2.5])for(const angle of [0,.85,1.9])for(const active of [false,true]){
     let seed=1368;Math.random=()=>((seed=Math.imul(seed,1664525)+1013904223|0)>>>0)/4294967296;
     setMode(mode,false);resetActivity();resetView();orientation=qNorm(qMul(qAxis([0,1,0],angle),qAxis([1,0,0],angle*.75)));
     angularVelocity=[0,0,0];lastOrbitInput=clock+1e5;zoomLevel=zoomTarget=zoom;motionClock=3200;
     lastFrame=0;refreshBackoff=0;renderCost=0;targetEnergy=visualEnergy=active?.8:0;
     clock+=34;frameHandle=null;frame(clock);
     const fit=brainFit(viewW,viewH);
     selectNode(nearestNode(fit.cx,fit.cy,Infinity));
     if(active)addPulse(1.2);
     for(let i=0;i<8;i++){clock+=34;frameHandle=null;frame(clock);}
     samples.push({mode,zoom,angle,active,selection:selected,hash:hashPixels()});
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
