import AppKit
import WebKit
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let source=try String(contentsOfFile:"index.html",encoding:.utf8)
    .replacingOccurrences(of:"\"use strict\";",with:"\"use strict\"; window.fetch=()=>new Promise(()=>{});")
    .replacingOccurrences(of:"\ntick();",with:"")
let platforms=["linux","windows"]
let views=platforms.map{_ -> WKWebView in
    let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent()
    return WKWebView(frame:NSRect(x:0,y:0,width:560,height:620),configuration:c)
}
final class Gate:NSObject,WKNavigationDelegate {
    var ready=0
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        ready+=1;if ready==views.count{run(0)}
    }
    func run(_ i:Int){
        if i>=views.count {print("PASS actual offscreen WebKit portable preview: platform labels, unknown power/runner/Windows network, partial Linux RAM, scoped pause/visibility, no native controls or auto-selection");exit(0)}
        views[i].callAsyncJavaScript("""
        const check=(v,m)=>{if(!v)throw Error(m)};
        const win=portableHost==='windows';
        check(portableUI&&el('portableNotice').hidden===false&&el('portablePause').hidden===false,'preview controls missing');
        window.fetch=()=>new Promise(()=>{}); // no provider/network calls
        Object.defineProperty(document,'hidden',{configurable:true,value:false});document.dispatchEvent(new Event('visibilitychange'));
        const resource={age:1,cpu_percent:25,memory_total_bytes:8*1073741824,memory_used_bytes:win?3*1073741824:null,network_rx_bytes_s:win?null:1000,network_tx_bytes_s:win?null:2000};
        const fixture={ui_mode:'portable',host_platform:portableHost,version:'gemma-native-1',instance_id:'owned-fixture',provider:'ollama',selection_epoch:1,activity_revision:0,model:'demo:7b',model_ready:true,identity_verified:true,health_age:1,connected:true,bridge:false,loaded_available:true,discovery_available:true,installed_models:[{name:'demo:7b',loaded:false},{name:'other:7b',loaded:false}],loaded:[],active:[],recent:[],requests:0,finished:0,failed:0,fragments:0,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:false,found:false,active:false,cpu:null,samples:0,observed_seconds:0,rss_bytes:null},resources:resource,power:{watts:10,source:'adapter_input',age:1},ai_power:{watts:5}};
        savedLocalModel='other:7b';preferredApplied=false;render(fixture);
        check(el('setupActions').hidden&&!preferredApplied,'native action or saved model auto-configuration');
        check(el('resourceDetailsTitle').textContent===(win?'Windows resources':'Linux resources'),'wrong platform label');
        check(el('deviceCPU').textContent.includes('25')&&el('deviceRAM').textContent.includes(win?'3.0':'— / 8.0'),'partial RAM/CPU projection');
        check(win?el('deviceRX').textContent==='—':el('deviceRX').textContent.includes('1.0 KB/s'),'network scope/unknown');
        check(el('powerWatts').textContent==='—'&&el('aiPowerWatts').textContent==='—'&&el('runnerCPU').textContent==='—'&&el('runnerRSS').textContent==='—','unsupported attribution fabricated');
        check(exportSessionSummary('owned-fixture')===null,'native-only export leaked');
        check(win?el('ollamaCmd').textContent.startsWith('$env:OLLAMA_HOST='):el('ollamaCmd').textContent.startsWith('OLLAMA_HOST='),'wrong shell hint');
        el('portablePause').click();check(visualPaused&&el('portablePause').getAttribute('aria-pressed')==='true','pause action failed');
        Object.defineProperty(document,'hidden',{configurable:true,value:true});document.dispatchEvent(new Event('visibilitychange'));check(!renderVisible&&frameHandle===null&&visualPaused,'hidden browser kept renderer running');
        Object.defineProperty(document,'hidden',{configurable:true,value:false});document.dispatchEvent(new Event('visibilitychange'));check(renderVisible&&visualPaused,'visibility resumed explicit pause');
        el('portablePause').click();check(!visualPaused,'explicit resume failed');
        return true;
        """,arguments:[:],in:nil,in:.page){result in
            switch result{case .success:self.run(i+1);case .failure(let e):print("FAIL \(platforms[i]): \(e)");exit(1)}
        }
    }
}
let gate=Gate()
for (i,view) in views.enumerated() {
    view.navigationDelegate=gate
    let html=source.replacingOccurrences(of:"<html lang=\"en\" data-theme=\"jarvis\">",with:"<html lang=\"en\" data-theme=\"jarvis\" data-ui-mode=\"portable\" data-host-platform=\"\(platforms[i])\">")
    view.loadHTMLString(html,baseURL:URL(string:"http://127.0.0.1:11435/observatory"))
}
DispatchQueue.main.asyncAfter(deadline:.now()+30){exit(2)}
app.run()
