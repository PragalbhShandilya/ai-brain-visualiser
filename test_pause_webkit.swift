import AppKit
import WebKit
let app=NSApplication.shared
let source=try String(contentsOfFile:"index.html",encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
let firstConfig=WKWebViewConfiguration();firstConfig.websiteDataStore = .nonPersistent()
let secondConfig=WKWebViewConfiguration();secondConfig.websiteDataStore = .nonPersistent()
let views=[WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:firstConfig),WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:secondConfig)]
final class Gate:NSObject,WKNavigationDelegate {
 var ready=0
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){ready+=1;if ready==2{run()}}
 func step(_ view:WKWebView,_ code:String,_ name:String,_ done:@escaping ()->Void){
  view.callAsyncJavaScript(code,arguments:[:],in:nil,in:.page){result in
   switch result {case .success:done();case .failure(let e):print("FAIL "+name+" "+String(describing:e));exit(1)}
  }
 }
 func run(){
  let initState="""
    window.check=(condition,message)=>{if(!condition)throw Error(message)};
    // Control only the display link in this offscreen fixture; the actual
    // production draw calls, DOM, telemetry projection and canvas are used.
    if(frameHandle!==null)cancelAnimationFrame(frameHandle);frameHandle=null;
    window.pending=new Map();window.rafCount=0;
    window.requestAnimationFrame=fn=>{pending.set(++rafCount,fn);return rafCount};
    window.cancelAnimationFrame=id=>pending.delete(id);
    window.drawAt=t=>{if(!pending.size)return;check(pending.size===1,'multiple frames queued');const [id,cb]=[...pending][0];pending.delete(id);cb(t)};
    window.clock=performance.now()+1000;
    window.state={instance_id:'fixture',selection_epoch:1,activity_revision:0,model:'fixture',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[{id:1,model_match:true,endpoint:'/v1/responses',client:'A',elapsed:4,first:1,fragments:3,live_tokens:2,live_packets:2,progress_age:.1}],recent:[],requests:1,finished:0,failed:0,fragments:3,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:true,active:false,cpu:0,samples:0,observed_seconds:0}};
    window.fetch=async()=>({ok:true,json:async()=>state});
    render(state);scheduleFrame();drawAt(clock);clock+=34;drawAt(clock);check(!visualPaused&&pending.size===1,'default active frame missing');
    return true;
  """
  step(views[0],initState,"first setup"){
   self.step(views[1],initState,"second setup"){
    self.step(views[0],"""
      window.frozen=motionClock;window.seq=sequence;window.cameraBefore=orientation.slice();
      setRenderPaused(true);drawAt(clock);check(visualPaused&&pending.size===0&&motionClock===frozen&&trackSignals.length===0,'pause retained frame or glow');
      check(canvas.getAttribute('aria-label').includes('paused'),'accessible state missing');
      state.active[0].fragments+=5;state.fragments+=5;render(state);
      check(el('fragments').textContent==='8'&&sequence===seq&&pending.size===0,'paused telemetry not independent');
      el('zoomIn').click();clock+=34;drawAt(clock);check(zoomLevel>1&&pending.size===0&&motionClock===frozen,'pause zoom not static');
      canvas.dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',bubbles:true,cancelable:true}));clock+=34;drawAt(clock);
      check(orientation.some((x,i)=>Math.abs(x-cameraBefore[i])>.001)&&pending.size===0&&motionClock===frozen,'manual key orbit failed while paused');
      el('ultronMode').click();clock+=34;drawAt(clock);check(visualMode==='ultron'&&visualPaused&&pending.size===0,'mode change resumed');
      el('fullscreenToggle').click();clock+=34;drawAt(clock);check(fullScreen&&visualPaused&&pending.size===0,'fullscreen resumed paused view');
      setRenderVisibility(false);check(pending.size===0&&visualPaused,'hidden lost paused state');
      setRenderVisibility(true);clock+=10000;drawAt(clock);check(visualPaused&&motionClock===frozen&&pending.size===0,'shown paused view did not stay static');
      return true;
    ""","first paused telemetry/manual/fullscreen"){
     self.step(views[1],"""
      const before=motionClock;
      for(let i=0;i<5;i++){clock+=34;drawAt(clock)}
      check(!visualPaused&&motionClock>before&&pending.size===1,'other window paused unexpectedly');
      return true;
     ""","second independent"){
      self.step(views[0],"""
       setRenderPaused(false);clock+=34;drawAt(clock);
       check(!visualPaused&&motionClock===frozen&&pending.size===1&&!canvas.getAttribute('aria-label').includes('paused')&&trackSignals.length===0,'resume stale pulse or clock jump');
       clock+=34;drawAt(clock);check(motionClock>frozen,'resume did not move');
       return true;
      ""","first resume"){
       print("PASS two independent actual offscreen WebKit views: default active, explicit pause, no continuous RAF, telemetry and manual static zoom/orbit, immersive/hidden, fresh resume, other window independent.");exit(0)
      }
     }
    }
   }
  }
 }
}
let gate=Gate()
for view in views{view.navigationDelegate=gate;view.loadHTMLString(source,baseURL:nil)}
DispatchQueue.main.asyncAfter(deadline:.now()+45){exit(2)}
app.run()
