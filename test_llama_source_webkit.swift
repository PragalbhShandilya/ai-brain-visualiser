import AppKit
import WebKit

let app=NSApplication.shared
let view=WKWebView(frame:NSRect(x:0,y:0,width:560,height:620))
final class Gate:NSObject,WKNavigationDelegate {
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
  webView.callAsyncJavaScript("""
    const wait=ms=>new Promise(r=>setTimeout(r,ms));
    const check=(v,msg)=>{if(!v)throw Error(msg);};
    const state={instance_id:'fixture',selection_epoch:1,activity_revision:0,model:'ollama-fixture',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[],recent:[],requests:0,finished:0,failed:0,fragments:0,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:false,active:false,cpu:null,samples:0,observed_seconds:0}};
    let calls=[],pending=[],aborts=0;
    window.fetch=(url,opts)=>new Promise((resolve,reject)=>{
      if(url==='/monitor/state'){resolve({ok:true,json:async()=>state});return;}
      const body=JSON.parse(opts.body);calls.push({url,method:opts.method,body,signal:opts.signal});
      const row={resolve,reject,signal:opts.signal};
      opts.signal?.addEventListener('abort',()=>{aborts++;reject(new DOMException('aborted','AbortError'));});
      pending.push(row);
    });
    const answer=async(payload,ok=true)=>{
      let next;while(pending.length&&!next){const p=pending.shift();if(!p.signal?.aborted)next=p;}
      check(next,'missing mock metrics request');next.resolve({ok,json:async()=>payload});await wait(25);
    };
    const metric=(i,o,a,q,s)=>({metrics_available:true,metrics:{processed_input:i,processed_output:o,active_requests:a,queued_requests:q,output_tokens_per_second:s}});
    const restartPoll=()=>{clearTimeout(llamaTimer);llamaTimer=null;pollLlamaMetrics(llamaOrigin,otherDiscoveryEpoch);};
    render(state);
    check(ownInstance==='fixture'&&el('llamaMetrics').hidden,'not off by default');
    check(calls.length===0,'unexpected default metrics poll');
    const oldSeq=sequence,oldHistory=el('history').textContent,oldOut=el('totalOut').textContent;
    el('inventoryKind').value='llamacpp';el('inventoryKind').dispatchEvent(new Event('change'));
    el('inventoryOrigin').value='http://127.0.0.1:9001';el('inventoryOrigin').dispatchEvent(new Event('input'));
    el('inventoryQuery').click();
    check(calls.length===1&&calls[0].url==='/monitor/experimental-inventory'&&calls[0].body.kind==='llamacpp'&&calls[0].body.origin==='http://127.0.0.1:9001','wrong opt-in request');
    check(!el('llamaMetrics').hidden&&el('inventoryQuery').textContent==='Stop metrics','start controls');
    await answer(metric(1200,800,0,0));
    check(el('llamaIn').textContent==='—'&&el('llamaOut').textContent==='—'&&el('llamaRequests').textContent==='0 / 0','initial historical counters not baselined');
    restartPoll();await answer(metric(1200,800,0,2));
    check(el('llamaRequests').textContent==='0 / 2'&&sequence===oldSeq,'queued work fabricated firing');
    restartPoll();await answer(metric(1212,807,2,1,14.5));
    check(el('llamaIn').textContent==='12'&&el('llamaOut').textContent==='7'&&el('llamaRequests').textContent==='2 / 1'&&el('llamaSpeed').textContent==='14.5','aggregate delta');
    check(sequence===oldSeq&&targetEnergy===0&&el('history').textContent===oldHistory&&el('totalOut').textContent===oldOut,'external metrics changed Ollama animation/history');
    el('llamaVisualSource').click();const serverSeq=sequence;
    check(visualSource==='llamacpp'&&serverSeq===oldSeq+1&&targetEnergy>0&&el('brainSourceBadge').textContent.includes('Processing'),'fresh server source did not fire');
    check(!el('brainSourceBadge').hidden&&el('usageSourceHeading').textContent==='Ollama usage'&&el('statusText').textContent.startsWith('Ollama ·'),'source identity not visible');
    el('fullscreenToggle').click();await wait(35);
    check(!el('brainSourceBadge').hidden&&getComputedStyle(el('brainSourceBadge')).display!=='none','fullscreen hides source identity');
    const sourceRect=el('brainSourceBadge').getBoundingClientRect(),controlRect=el('fullscreenToggle').parentElement.getBoundingClientRect();
    check(sourceRect.right<=controlRect.left+1||sourceRect.bottom<=controlRect.top+1||controlRect.bottom<=sourceRect.top+1,'compact badge overlaps optical controls');
    el('fullscreenToggle').click();await wait(20);
    restartPoll();await answer(metric(1212,807,0,3));
    check(llamaVisualPhase==='Queued'&&targetEnergy===0&&trackSignals.length===0&&sequence===serverSeq,'queue fabricated processing');
    restartPoll();await answer(metric(1212,807,0,0));
    check(llamaVisualPhase==='Idle'&&Number.isFinite(ambientNext)&&sequence===serverSeq,'confirmed source idle invalid');
    const baseSeq=sequence;
    state.active=[{id:3,model_match:true,endpoint:'/v1/responses',client:'fixture',elapsed:3,first:1,fragments:3,live_packets:2,live_tokens:2,progress_age:.1}];state.fragments=3;state.requests=1;render(state);
    check(sequence===baseSeq&&targetEnergy===0&&el('active').textContent==='1','Ollama pulse leaked into server source or history lost');
    state.active=[];state.recent=[];render(state);
    restartPoll();await answer(metric(1212,807,1,0));
    check(sequence===baseSeq+1&&llamaVisualPhase==='Processing','new reported processing not displayed');
    expireLlamaVisual(performance.now()+5000);
    check(llamaVisualPhase==='Unavailable'&&targetEnergy===0&&trackSignals.length===0,'expired processing remained visible');
    restartPoll();await answer({metrics_available:false,metrics:null});
    for(const id of ['llamaIn','llamaOut','llamaRequests','llamaSpeed'])check(el(id).textContent==='—','unknown metric displayed as zero');
    restartPoll();await answer(metric(100,50,1,0));
    check(el('llamaIn').textContent==='—'&&el('llamaOut').textContent==='—','new baseline on reconnect');
    restartPoll();await answer(metric(3,2,0,0));
    check(el('llamaIn').textContent==='—'&&el('llamaOut').textContent==='—','counter rollback fabricated delta');
    // One delayed old response cannot update after stop.
    restartPoll();el('inventoryQuery').click();await wait(25);
    check(!llamaTracking&&visualSource==='ollama'&&el('brainSourceBadge').hidden&&el('llamaMetrics').hidden&&llamaTimer===null&&llamaController===null&&aborts>0,'stop failed to abort/clear');
    el('inventoryQuery').click();await answer(metric(11,9,1,0));el('llamaVisualSource').click();
    restartPoll();const beforeHide=calls.length;setRenderVisibility(false);await wait(25);
    check(!renderVisible&&llamaTracking&&visualSource==='llamacpp'&&llamaVisualPhase==='Paused'&&llamaTimer===null&&llamaController===null&&calls.length===beforeHide,'hiding incorrectly continued or stopped opt-in state');
    check(el('llamaRequests').textContent==='—','hidden stale gauge');
    setRenderVisibility(true);await wait(25);check(calls.length===beforeHide+1,'resume did not schedule exactly one metrics refresh');
    await answer(metric(90,60,0,0));check(el('llamaOut').textContent==='—'&&llamaVisualPhase==='Idle','resume replayed count increments');
    restartPoll();el('inventoryOrigin').value='http://127.0.0.1:9002';el('inventoryOrigin').dispatchEvent(new Event('input'));await wait(25);
    check(!llamaTracking&&visualSource==='ollama'&&llamaTimer===null&&llamaController===null&&el('llamaMetrics').hidden,'origin change did not stop');
    // An unrelated actual synthetic Ollama route still has its own exact state.
    const returnSeq=sequence;state.active=[{id:4,model_match:true,endpoint:'/v1/responses',client:'fixture',elapsed:3,first:1,fragments:3,live_packets:2,live_tokens:2,progress_age:.1}];state.fragments=6;state.requests=2;render(state);
    check(sequence>returnSeq&&targetEnergy>0&&el('active').textContent==='1','Ollama activity suppressed by external panel');
    check(el('llamaMetrics').hidden,'unasked external poll resumed');
    return {calls:calls.length,aborts,sequence,externalPanel:el('llamaMetrics').hidden};
  """,arguments:[:],in:nil,in:.page){ result in
    switch result {
      case .success(let value):print("PASS llama actual WebKit source toggle, compact immersive, processing/queue/idle/stale, hide/resume/stop and independent Ollama "+String(describing:value));exit(0)
      case .failure(let error):print("FAIL "+String(describing:error));exit(1)
    }
  }
 }
}
let gate=Gate();view.navigationDelegate=gate
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
view.loadHTMLString(html.replacingOccurrences(of:"\ntick();",with:""),baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+45){exit(2)}
app.run()
