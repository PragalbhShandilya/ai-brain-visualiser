import AppKit
import WebKit
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let config=WKWebViewConfiguration();config.websiteDataStore = .nonPersistent()
let view=WKWebView(frame:NSRect(x:0,y:0,width:1340,height:900),configuration:config)
final class Benchmark:NSObject,WKNavigationDelegate {
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
  webView.evaluateJavaScript("""
  (() => {
   const samples=[];const timer=performance.now.bind(performance);let clock=timer();performance.now=()=>clock;
   for(const mode of ['jarvis','ultron']) for(const state of ['idle','active','pressure']){
    const active=state!=='idle';
    setMode(mode,false);resetActivity();resetView();targetEnergy=visualEnergy=active?.8:0;
    lastFrame=0;renderCost=0;refreshBackoff=0;heavyFrames=0;nativeRefresh=60;
    if(typeof updateRenderPressure==="function")updateRenderPressure({active:active?[{}]:[],resources:{cpu_percent:state==="pressure"?80:25,age:1}});
    const times=[],pulseTimes=[];let drawn=0,work=0;
    for(let i=0;i<90;i++){
     clock+=17;
     if(active&&i%10===0){const begin=timer();addPulse(1.3);if(i>=10)pulseTimes.push(timer()-begin);}
     const start=timer();frame(clock);
     if(lastFrame===clock){ctx.getImageData(0,0,1,1);if(i>=10){const cost=timer()-start;times.push(cost);work+=cost;drawn++;}}
    }
    times.sort((a,b)=>a-b);pulseTimes.sort((a,b)=>a-b);
    const mean=times.reduce((a,b)=>a+b,0)/times.length,p95=times[Math.floor((times.length-1)*.95)];
    const pulse95=pulseTimes.length?pulseTimes[Math.floor((pulseTimes.length-1)*.95)]:0;
    samples.push({mode,state,canvas:[canvas.width,canvas.height],drawn,callbacks:80,mean:+mean.toFixed(2),p95,pulse95,workMs:work});
   }
   return JSON.stringify(samples);
  })()
  """){result,error in
   if let result=result as? String{print(result);exit(0)}else{print(String(describing:error));exit(1)}
  }
 }
}
let benchmark=Benchmark();view.navigationDelegate=benchmark
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
view.loadHTMLString(html.replacingOccurrences(of:"\ntick();",with:""),baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+30){exit(2)}
app.run()
