import AppKit
import WebKit
let app=NSApplication.shared
let source=try String(contentsOfFile:"index.html",encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
let config1=WKWebViewConfiguration();config1.websiteDataStore = .nonPersistent()
let config2=WKWebViewConfiguration();config2.websiteDataStore = .nonPersistent()
let primary=WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:config1)
let secondary=WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:config2)
final class Gate:NSObject,WKNavigationDelegate {
 var ready=0
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
  ready+=1;if ready==2{run()}
 }
 func step(_ view:WKWebView,_ code:String,_ name:String,_ done:@escaping ()->Void){
  view.callAsyncJavaScript(code,arguments:[:],in:nil,in:.page){ result in
   switch result{
   case .success:done()
   case .failure(let e):print("FAIL "+name+" "+String(describing:e));exit(1)
   }
  }
 }
 func run(){
 let initCode="""
 window.check=(v,msg)=>{if(!v)throw Error(msg)};
 window.wait=ms=>new Promise(r=>setTimeout(r,ms));
 window.shared={instance_id:'fixture',selection_epoch:1,activity_revision:0,model:'fixture',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[{id:1,model_match:true,endpoint:'/v1/responses',client:'A',elapsed:3,first:1,fragments:4,live_tokens:3,live_packets:2,progress_age:1},{id:2,model_match:true,endpoint:'/v1/responses',client:'B',elapsed:4,first:1,fragments:5,live_tokens:4,live_packets:2,progress_age:1}],recent:[],requests:2,finished:0,failed:0,fragments:9,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:true,active:true,cpu:2,samples:1,observed_seconds:2}};
 window.serverRow={processed_input:100,processed_output:50,active_requests:2,queued_requests:0};
 window.metricCalls=0;
 window.fetch=async(url,opts)=>{if(url==='/monitor/state')return {ok:true,json:async()=>shared};metricCalls++;return {ok:true,json:async()=>({metrics_available:true,metrics:serverRow})};};
 render(shared);return true;
 """
 step(primary,initCode,"primary init"){
 self.step(secondary,initCode,"secondary init"){
  self.step(primary,"""
    check(!secondaryWindow&&visualSource==='ollama','wrong primary default');
    el('inventoryKind').value='llamacpp';el('inventoryKind').dispatchEvent(new Event('change'));el('inventoryOrigin').value='http://127.0.0.1:9001';el('inventoryOrigin').dispatchEvent(new Event('input'));el('inventoryQuery').click();await wait(30);
    el('llamaVisualSource').click();check(visualSource==='llamacpp'&&llamaVisualPhase==='Processing'&&sequence>0,'primary no source processing');
    window.primarySeq=sequence;window.primaryEnergy=targetEnergy;
    check(el('usageSourceHeading').textContent==='Ollama usage'&&el('statusText').textContent.startsWith('Ollama ·'),'Ollama labels ambiguous');
    el('fullscreenToggle').click();await wait(25);check(!el('brainSourceBadge').hidden&&getComputedStyle(el('brainSourceBadge')).display!=='none','immersive primary lost badge');el('fullscreenToggle').click();
    return true;
  ""","primary source"){
   self.step(secondary,"""
    check(secondaryWindow&&el('otherDiscovery').hidden&&visualSource==='ollama','secondary exposed server controls');
    windowFocus=focusedRequestKey(shared,shared.active[1]);focusRevision++;resetActivity();render(shared);
    check(el('active').textContent==='1'&&el('scopeTotalLabel').textContent.includes('request'),'secondary focus not isolated');
    llamaTracking=true;setVisualSource('llamacpp');llamaTracking=false;check(visualSource==='ollama'&&el('brainSourceBadge').hidden!==false&&metricCalls===0,'secondary accepted server source');
    window.secondarySeq=sequence;el('fullscreenToggle').click();check(el('brainSourceBadge').hidden!==false,'secondary immersive gained badge');el('fullscreenToggle').click();
    return true;
   ""","secondary focus"){
    let progress="""
      shared.active[1].fragments+=5;shared.active[1].live_tokens+=5;shared.active[1].progress_age=.1;shared.fragments+=5;render(shared);
      return true;
    """
    self.step(primary,progress+"check(sequence===primarySeq&&targetEnergy===primaryEnergy,'Ollama progress leaked to server graph');","primary shared progress"){
    self.step(secondary,progress+"check(sequence===secondarySeq+1&&el('active').textContent==='1','focused Ollama progress missing');","secondary progress"){
      self.step(primary,"""
       serverRow={processed_input:110,processed_output:57,active_requests:0,queued_requests:2};clearTimeout(llamaTimer);llamaTimer=null;await pollLlamaMetrics(llamaOrigin,otherDiscoveryEpoch);
       check(llamaVisualPhase==='Queued'&&sequence===primarySeq&&targetEnergy===0&&trackSignals.length===0,'queue emitted firing');
       shared.active=[shared.active[0]];shared.recent=[{id:2,model_match:true,endpoint:'/v1/responses',client:'B',status:'complete',input:27,output:14,cached:3,elapsed:5}];shared.finished=1;shared.total_input=27;shared.total_output=14;shared.input_reports=1;shared.output_reports=1;render(shared);
       check(el('totalOut').textContent==='14'&&llamaVisualPhase==='Queued','Ollama completion changed server phase');
       setRenderVisibility(false);check(llamaVisualPhase==='Paused'&&frameHandle===null,'primary hide not paused');
       return true;
      ""","primary queue/hide"){
       self.step(secondary,"""
        shared.active=[shared.active[0]];shared.recent=[{id:2,model_match:true,endpoint:'/v1/responses',client:'B',status:'complete',input:27,output:14,cached:3,elapsed:5}];shared.finished=1;shared.total_input=27;shared.total_output=14;shared.input_reports=1;shared.output_reports=1;render(shared);
        check(el('active').textContent==='0'&&el('totalOut').textContent==='14'&&targetEnergy===0&&visualSource==='ollama'&&renderVisible,'secondary completion contaminated by primary state');
        return true;
       ""","secondary completion"){
        self.step(primary,"""
         setRenderVisibility(true);await wait(50);check(visualSource==='llamacpp'&&llamaVisualPhase==='Queued','resume old or missing source phase');
         el('llamaVisualSource').click();await wait(20);
         check(visualSource==='ollama'&&el('brainSourceBadge').hidden&&el('totalOut').textContent==='14','source return damaged accounted usage');
         el('inventoryQuery').click();check(!llamaTracking&&el('llamaMetrics').hidden,'stop leaked');
         return true;
        ""","primary resume/switch"){
         self.step(secondary,"check(visualSource==='ollama'&&el('totalOut').textContent==='14'&&metricCalls===0&&el('scopeTotalLabel').textContent.includes('request'),'final secondary isolation');return true;","secondary final"){
          print("PASS two independent offscreen native WebKit views: explicit primary server source, secondary scoped Ollama, separate progress/queued/completion, immersive identity, hide/resume/return isolation.");exit(0)
         }
        }
       }
      }
    }}
   }
  }
 }}
 }
}
let gate=Gate();primary.navigationDelegate=gate;secondary.navigationDelegate=gate
primary.loadHTMLString(source,baseURL:nil)
// The fixture supplies the same native URL-derived secondary flag without a
// real network load; all other production renderer code is identical.
let secondarySource=source.replacingOccurrences(of:"const secondaryWindow=/(?:^|[?&])view=secondary(?:&|$)/.test(String(location.search||\"\"));",with:"const secondaryWindow=true;")
secondary.loadHTMLString(secondarySource,baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+60){exit(2)}
app.run()
