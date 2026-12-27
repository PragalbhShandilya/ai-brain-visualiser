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
  let setup=initState.replacingOccurrences(of:"instance_id:'fixture'",with:"version:'gemma-native-1',provider:'ollama',instance_id:'fixture'")
  step(views[0],setup,"primary setup"){
   self.step(views[1],setup,"secondary setup"){
    self.step(views[0],"""
      const panel=el('sessionCharts'),toggle=el('usageChartsToggle');
      check(panel.hidden&&!toggle.hidden&&historyOllama.length===1,'default chart state');
      check(el('historyTokensLine').getAttribute('d')===null,'closed chart performed render work');
      performance.now=()=>clock;
      state.resources={age:0,memory_total_bytes:17179869184,memory_used_bytes:8589934592};
      state.recent=[{id:1,status:'complete',model_match:true,input:0,output:42,elapsed:6,rate:10}];
      state.active=[];state.finished=1;state.input_reports=1;state.output_reports=1;state.total_output=42;
      clock+=5000;render(state);toggle.click();
      check(!panel.hidden&&toggle.getAttribute('aria-expanded')==='true','toggle not visible');
      check(el('historyRAMValue').textContent==='8.0'&&el('historyTokensValue').textContent==='0 / 42','actual chart values');
      check(el('historyTokensAlt').getAttribute('d').includes('M')&&el('historyTokensPlot').getAttribute('aria-label').includes('42'),'chart inaccessible');
      check(el('historyEnergyValue').textContent==='—'&&el('historyCoverage').textContent.includes('unavailable'),'fabricated energy');
      for(const chart of panel.querySelectorAll('.sessionChart')){
        if(!chart.closest('#llamaSessionCharts'))check(chart.getBoundingClientRect().width<=panel.getBoundingClientRect().width+.1,'compact chart overflow');
      }
      llamaTracking=true;projectLlamaMetrics({processed_input:100,processed_output:50,active_requests:0,queued_requests:0},clock);
      clock+=2000;projectLlamaMetrics({processed_input:115,processed_output:57,active_requests:1,queued_requests:0,output_tokens_per_second:3.5},clock);
      historyPaint(clock,true);
      check(!el('llamaSessionCharts').hidden&&el('historyLlamaTokensValue').textContent==='15 / 7'&&el('historyTokensValue').textContent==='0 / 42','provider UI mixed');
      setRenderPaused(true);clock+=34;drawAt(clock);const count=historyOllama.length;
      clock+=5000;render(state);check(historyOllama.length>count&&pending.size===0,'paused telemetry/chart or canvas isolation');
      const chartD=el('historyTokensAlt').getAttribute('d');
      setFullScreen(true);clock+=5000;render(state);check(el('historyTokensAlt').getAttribute('d')===chartD,'full-screen chart drew');
      setFullScreen(false);setRenderVisibility(false);const hiddenCount=historyOllama.length;clock+=10000;render(state);check(historyOllama.length===hiddenCount,'hidden collection');
      setRenderVisibility(true);clock+=5000;render(state);check(historyOllama.at(-1).gap,'resume not gap');
      toggle.click();check(panel.hidden&&toggle.getAttribute('aria-expanded')==='false','toggle close');
      return true;
    ""","primary charts/layout/pause"){
     self.step(views[1],"""
      check(secondaryWindow&&el('usageChartsToggle').hidden&&el('sessionCharts').hidden&&historyOllama.length===0,'secondary charts duplicated');
      return true;
     ""","secondary scope"){
      print("PASS native offscreen 560px: optional charts keyboard buttons, zero/unknown data, separate llama charts, compact layout, no closed/full-screen paints, explicit visual pause continues charts, hidden gap and no duplicated secondary history.");exit(0)
     }
    }
   }
  }
 }
}
let gate=Gate()
for (i,view) in views.enumerated(){view.navigationDelegate=gate;let html=i==0 ? source : source.replacingOccurrences(of:"const secondaryWindow=/(?:^|[?&])view=secondary(?:&|$)/.test(String(location.search||\"\"));",with:"const secondaryWindow=true;");view.loadHTMLString(html,baseURL:nil)}
DispatchQueue.main.asyncAfter(deadline:.now()+45){exit(2)}
app.run()
