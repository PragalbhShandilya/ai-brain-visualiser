import AppKit
import WebKit
let app=NSApplication.shared
let source=try String(contentsOfFile:"index.html",encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
let secondarySource=source.replacingOccurrences(of:"const secondaryWindow=/(?:^|[?&])view=secondary(?:&|$)/.test(String(location.search||\"\"));",with:"const secondaryWindow=true;")
let c1=WKWebViewConfiguration();c1.websiteDataStore = .nonPersistent()
let c2=WKWebViewConfiguration();c2.websiteDataStore = .nonPersistent()
let p=WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:c1)
let s=WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:c2)
final class Fixture:NSObject,WKNavigationDelegate {
    var ready=0
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
        ready+=1;if ready==2{run()}
    }
    func eval(_ view:WKWebView,_ code:String,_ next:@escaping ()->Void){
        view.callAsyncJavaScript(code,arguments:[:],in:nil,in:.page){r in
            switch r{case .success:next();case .failure(let e):print("FAIL",e);exit(1)}
        }
    }
    func run(){
        let seed="""
        window.check=(v,m)=>{if(!v)throw Error(m)};
        window.fixture={version:'gemma-native-1',provider:'ollama',instance_id:'fixture-owner',selection_epoch:1,activity_revision:0,model:'SYNTHETIC_MODEL_TAG',model_digest:'SYNTHETIC_DIGEST',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[{id:321,model_match:true,endpoint:'/v1/responses',client:'SYNTHETIC_UA',first:1,elapsed:3,fragments:1,live_packets:1,progress_age:1,prompt:'SYNTHETIC_PROMPT'}],recent:[],requests:4,finished:2,failed:1,fragments:1,total_input:0,total_output:9,total_cached:0,input_reports:2,output_reports:1,cached_reports:0,counts_missing:1,runner:{available:true,found:true,active:true,cpu:2,samples:1,observed_seconds:2}};
        window.fetch=async()=>{throw Error('Unexpected network')};
        render(fixture);return true;
        """
        eval(p,seed){
            self.eval(s,seed){
                self.eval(p,"""
                check(!secondaryWindow,'fixture not primary');
                const raw=exportSessionSummary('fixture-owner');check(typeof raw==='string','no fresh aggregate');
                window.summary=JSON.parse(raw);check(summary.schema_version===1&&summary.ollama.input_tokens_reported===0&&summary.ollama.output_tokens_reported===9&&summary.ollama.cached_input_tokens_reported===null,'zero/coverage unknown');
                check(summary.ollama.requests_started===4&&summary.ollama.requests_completed===2&&summary.ollama.requests_failed===1&&summary.ollama.requests_active===1&&summary.ollama.completed_missing_counts===1,'aggregate count coverage');
                check(summary.llama_cpp===null&&!raw.includes('SYNTHETIC')&&!raw.includes('fixture-owner')&&!raw.includes('/v1/'),'raw values leaked');
                check(exportSessionSummary('wrong')===null,'wrong owner');
                fixture.connected=false;render(fixture);check(JSON.parse(exportSessionSummary('fixture-owner')).ollama.provider_connected===false,'offline historical count scope');
                selectionChanging=true;check(exportSessionSummary('fixture-owner')===null,'model transition');selectionChanging=false;
                fixture.connected=true;render(fixture);
                llamaTracking=true;llamaOrigin='http://127.0.0.1:9876';
                let now=performance.now();projectLlamaMetrics({processed_input:100,processed_output:20,active_requests:1,queued_requests:0},now);
                let first=JSON.parse(exportSessionSummary('fixture-owner')).llama_cpp;check(first.processed_input_excluding_cached===null&&first.processed_output===null&&first.active_requests===1,'baseline unknown');
                projectLlamaMetrics({processed_input:110,processed_output:20,active_requests:0,queued_requests:2},performance.now());
                let both=exportSessionSummary('fixture-owner');let server=JSON.parse(both).llama_cpp;check(server.processed_input_excluding_cached===10&&server.processed_output===0&&server.queued_requests===2&&JSON.parse(both).ollama.output_tokens_reported===9&&!both.includes('9876'),'source separation');
                llamaLast.time-=6000;llamaVisualSnapshot.time=llamaLast.time;check(JSON.parse(exportSessionSummary('fixture-owner')).llama_cpp===null,'stale server export');
                resetLlamaValues();llamaTracking=false;check(JSON.parse(exportSessionSummary('fixture-owner')).llama_cpp===null,'stopped server export');
                renderVisible=false;check(exportSessionSummary('fixture-owner')===null,'hidden export');renderVisible=true;
                sessionExportOwnedAt=-Infinity;check(exportSessionSummary('fixture-owner')===null,'stale monitor');
                render(fixture);monitorDisconnected();check(exportSessionSummary('fixture-owner')===null,'disconnect');
                return true;
                """){
                    self.eval(s,"""
                    check(secondaryWindow,'fixture not secondary');
                    check(exportSessionSummary('fixture-owner')===null,'secondary exported aggregate');
                    windowFocus=focusedRequestKey(fixture,fixture.active[0]);focusRevision++;render(fixture);
                    check(exportSessionSummary('fixture-owner')===null,'focused request export escaped scope');
                    return true;
                    """){print("PASS actual two offscreen WebKit views: owner/freshness/primary gate, zero versus unknown, separate llama baseline/delta, no raw IDs/model/endpoint/text, hidden/disconnect and secondary denial.");exit(0)}
                }
            }
        }
    }
}
let f=Fixture();p.navigationDelegate=f;s.navigationDelegate=f
p.loadHTMLString(source,baseURL:nil);s.loadHTMLString(secondarySource,baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+30){exit(2)}
app.run()
