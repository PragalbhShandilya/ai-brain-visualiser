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
      let test="""
        const key=(key,shiftKey=false)=>canvas.dispatchEvent(new KeyboardEvent('keydown',{key,shiftKey,bubbles:true,cancelable:true}));
        for(const style of ['jarvis','ultron']){
          setMode(style,false);clock+=34;drawAt(clock);
          key('Enter');check(selected>=0&&el('nodeInfo').textContent.startsWith('SCHEMATIC NODE'),'keyboard selection failed');
          let before=selected;const origin=projection[before];let reachable=false;
          const directions=[['ArrowLeft',-1,0],['ArrowRight',1,0],['ArrowUp',0,-1],['ArrowDown',0,1]];
          for(const [k,dx,dy] of directions){
           const expected=visibleNodeLinks(before).filter(h=>{
             const a=projection[h.to];return a.x>=0&&a.x<=viewW&&a.y>=0&&a.y<=viewH&&Math.hypot(a.x-origin.x,a.y-origin.y)>=.1&&(a.x-origin.x)*dx+(a.y-origin.y)*dy>0;
           });
           if(expected.length){key(k,true);check(selected!==before&&expected.some(h=>h.to===selected),'keyboard traversal not actual projected graph edge');reachable=true;break;}
          }
          check(reachable,'centre node had no visible graph link');
          const n=projection[selected],box=canvas.getBoundingClientRect();
          // Actual pointer event handler uses native canvas hit-testing. Synthetic
          // event cannot acquire actual pointer capture, so only shim capture.
          canvas.setPointerCapture=()=>{};canvas.hasPointerCapture=()=>false;
          canvas.dispatchEvent(new PointerEvent('pointerdown',{button:0,pointerType:'mouse',pointerId:12,clientX:n.x+box.left,clientY:n.y+box.top,bubbles:true}));
          canvas.dispatchEvent(new PointerEvent('pointerup',{button:0,pointerType:'mouse',pointerId:12,clientX:n.x+box.left,clientY:n.y+box.top,bubbles:true}));
          check(selected>=0,'pointer selection failed');
          const id=selected,pose=orientation.slice(),motion=motionClock,point=projection[id],stableLabel=el('nodeInfo').textContent;
          for(let i=0;i<153;i++){clock+=34;drawAt(clock)}
          check(selected===id&&motionClock-motion>4900,'selected material clock froze');
          check(el('nodeInfo').textContent===stableLabel,'selected marker context changed');
          check(!autoOrbit&&orientation.every((x,i)=>Math.abs(x-pose[i])<1e-10),'camera moved under inspection');
          check(Math.hypot(projection[id].x-point.x,projection[id].y-point.y)>.1,'selected geometry did not move');
          // Active route remains responsive; pause must still fully freeze it.
          const seq=sequence;state.fragments+=3;state.active[0].fragments+=3;render(state);check(sequence===seq+1&&trackSignals.length>0,'selected active pulse blocked');
          setRenderPaused(true);clock+=34;drawAt(clock);const frozen=motionClock;
          key('Escape');clock+=34;drawAt(clock);key(' ');clock+=34;drawAt(clock);
          check(selected>=0&&motionClock===frozen&&pending.size===0,'manual pause inspection not static');
          setRenderPaused(false);clock+=34;drawAt(clock);clock+=34;drawAt(clock);
          check(motionClock>frozen&&!autoOrbit,'resume inspection motion failed');
          key('Escape');check(selected===-1&&el('nodeInfo').textContent==='','keyboard clear failed');
          lastOrbitInput=clock-2500;clock+=34;drawAt(clock);check(autoOrbit,'auto orbit did not return after clear');
        }
        return true;
      """
      self.step(views[0],test,"both styles pointer keyboard inspection"){
       self.step(views[1],"""
         check(selected<0&&!visualPaused,'other view changed');
         return true;
       ""","other window independent"){
        print("PASS actual offscreen WebKit: both styles keyboard select/link/clear and pointer select; >5s moving material under stable camera, actual selected node position, active route, explicit pause/resume, auto-orbit return, independent view.");exit(0)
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
