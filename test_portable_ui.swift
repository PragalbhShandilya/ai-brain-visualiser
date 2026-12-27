import AppKit
import WebKit
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let source=try String(contentsOfFile:"index.html",encoding:.utf8)
    .replacingOccurrences(of:"\"use strict\";",with:"\"use strict\"; window.fetch=()=>new Promise(()=>{});")
    .replacingOccurrences(of:"\ntick();",with:"")
let platforms=["linux","windows","macos"]
let views=platforms.map{platform -> WKWebView in
    let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent()
    return WKWebView(frame:NSRect(x:0,y:0,width:platform=="windows" ? 320:platform=="linux" ? 480:560,height:620),configuration:c)
}
final class Gate:NSObject,WKNavigationDelegate {
    var ready=0
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        ready+=1;if ready==views.count{run(0)}
    }
    func run(_ i:Int){
        if i>=views.count {print("PASS offscreen portable WebKit Mac/Windows/Linux: native scope, compact reported/unknown metrics, stale states, no canvas work, restore prior pause, and no routing changes");exit(0)}
        views[i].callAsyncJavaScript("""
        const check=(v,m)=>{if(!v)throw Error(m)};
        const win=portableHost==='windows',mac=portableHost==='macos';
        check(portableUI&&el('portableNotice').hidden===false&&el('portablePause').hidden===false,'preview controls missing');
        check(!el('portableHelp').hidden&&el('setupActions').hidden&&!document.querySelector('a[href*="download"]'),'Help missing or native links visible before provider state');
        const highlighted=(id)=>el(id).getAttribute('data-tour-spotlight')==='yes';
        check(mac?el('portableTutorial').hidden:!el('portableTutorial').hidden,'first-run tutorial or direct compact opt-out');
        if(!mac){
         check(tutorialIndex===0&&highlighted('guidedSetupToggle')&&document.activeElement===el('tutorialTitle'),'tutorial initial target/focus');
         el('tutorialDone').click();check(el('portableTutorial').hidden&&localStorage.getItem(tutorialPreferenceKey)==='yes','dismiss preference not saved');
        }
        if(mac){check(new URLSearchParams(location.search).get('view')==='compact'&&compactMode&&visualPaused&&frameHandle===null,'direct compact URL failed');}
        else setCompact(true,false);
        el('portableHelp').click();check(!el('portableTutorial').hidden&&!compactMode&&highlighted('guidedSetupToggle'),'Help replay from compact failed');
        window.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));
        check(el('portableTutorial').hidden&&compactMode&&!highlighted('guidedSetupToggle'),'Escape exited compact unexpectedly');
        setCompact(false,false);
        let tutorialCalls=0;window.fetch=()=>{tutorialCalls++;return new Promise(()=>{});};
        el('portableHelp').click();
        check(el('modelSelect').disabled,'cold start should not invent models');
        el('guidedSetupToggle').click();
        check(tutorialIndex===1&&highlighted('modelSelect')&&!el('guidedSetup').hidden,'actual Setup click did not progress');
        el('tutorialOther').click();check(highlighted('inventoryKind')&&document.activeElement===el('inventoryKind')&&tutorialCalls===0,'other runtime action auto-probed');
        el('tutorialNext').click();check(tutorialIndex===2&&highlighted('inventoryOrigin')&&highlighted('inventoryQuery')&&!highlighted('ollamaCmd')&&tutorialCalls===0,'Other runtime walkthrough triggered or misdirected');
        el('tutorialBack').click();
        el('tutorialBack').click();check(tutorialIndex===0&&highlighted('guidedSetupToggle')&&!highlighted('inventoryKind'),'Back did not clear previous highlight');
        el('tutorialNext').click();check(tutorialIndex===1&&highlighted('modelSelect'),'Next failed');
        Object.defineProperty(document,'hidden',{configurable:true,value:false});document.dispatchEvent(new Event('visibilitychange'));
        const resource={age:1,cpu_percent:25,memory_total_bytes:8*1073741824,memory_used_bytes:win?3*1073741824:null,network_rx_bytes_s:win?null:1000,network_tx_bytes_s:win?null:2000};
        const fixture={ui_mode:'portable',host_platform:portableHost,version:'gemma-native-1',instance_id:'owned-fixture',provider:'ollama',selection_epoch:1,activity_revision:0,model:'demo:7b',model_ready:true,identity_verified:true,health_age:1,connected:true,bridge:false,loaded_available:true,discovery_available:true,installed_models:[{name:'demo:7b',loaded:false},{name:'other:7b',loaded:false}],loaded:[],active:[],recent:[],requests:0,finished:0,failed:0,fragments:0,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:false,found:false,active:false,cpu:null,samples:0,observed_seconds:0,rss_bytes:null},resources:resource,power:{watts:10,source:'adapter_input',age:1},ai_power:{watts:5}};
        savedLocalModel='other:7b';preferredApplied=false;render(fixture);
        check(el('setupActions').hidden&&!preferredApplied,'native action or saved model auto-configuration');
        check(el('resourceDetailsTitle').textContent===(win?'Windows resources':mac?'Mac resources':'Linux resources'),'wrong platform label');
        check(el('deviceCPU').textContent.includes('25')&&el('deviceRAM').textContent.includes(win?'3.0':'— / 8.0'),'partial RAM/CPU projection');
        check(win?el('deviceRX').textContent==='—':el('deviceRX').textContent.includes('1.0 KB/s'),'network scope/unknown');
        check((mac?el('powerWatts').textContent==='10.0 W'&&el('aiPowerWatts').textContent==='≈ 5.0 W':el('powerWatts').textContent==='—'&&el('aiPowerWatts').textContent==='—')&&el('runnerCPU').textContent==='—'&&el('runnerRSS').textContent==='—','unsupported attribution fabricated');
        check(exportSessionSummary('owned-fixture')===null,'native-only export leaked');
        check(win?el('ollamaCmd').textContent.startsWith('$env:OLLAMA_HOST='):el('ollamaCmd').textContent.startsWith('OLLAMA_HOST='),'wrong shell hint');
        check(el('tutorialStatus').textContent.includes('Confirmed local model selected.'),'known model status not projected');
        el('tutorialNext').click();check(tutorialIndex===2&&highlighted('ollamaCmd')&&highlighted('codexCmd')&&el('tutorialStatus').textContent.includes('Use only the command')&&tutorialCalls===0,'actual client instructions changed settings');
        el('tutorialNext').click();check(tutorialIndex===3&&el('totalIn').closest('.metric').getAttribute('data-tour-spotlight')==='yes'&&el('tutorialStatus').textContent.includes('No reported counts')&&el('tutorialCopy').textContent.includes('Live events are not tokens'),'usage step absent or invented data');
        render({...fixture,active:[{id:4,model_match:true,fragments:3,live_packets:3,live_tokens:8,elapsed:2,first:1,progress_age:.1}]});check(el('tutorialStatus').textContent.includes('Live routed progress observed'),'actual fresh stream status not shown');
        render({...fixture,active:[{id:4,model_match:false,fragments:3,progress_age:.1}]});check(!el('tutorialStatus').textContent.includes('Live routed progress observed'),'mismatch counted by tutorial');
        render({...fixture,finished:1,requests:1,total_input:8,total_output:4,input_reports:1,output_reports:1});check(el('tutorialStatus').textContent.includes('Reported counts confirmed'),'final report status not shown');
        render({...fixture,runner:{...fixture.runner,active:true}});check(el('tutorialStatus').textContent.includes('Runner activity only')&&el('guidedUsageState').textContent.includes('Runner activity only'),'runner activity falsely confirmed counts');
        render({...fixture,finished:1,requests:1,total_input:8,total_output:4,input_reports:1,output_reports:1,recent:[{model_match:true,status:'complete',endpoint:'/v1/chat/completions',input:8,output:4,elapsed:2}]});check(el('tutorialStatus').textContent.includes('Reported counts confirmed')&&el('guidedUsageState').textContent.includes('Reported token counts received')&&el('promptNativeRate').textContent==='—'&&el('outputNativeRate').textContent==='—','compatible counts or unknown speeds mislabeled');
        check(el('tutorialTitle').getAttribute('aria-describedby')==='tutorialStep tutorialCopy'&&el('portableTutorial').scrollWidth<=el('portableTutorial').clientWidth+1,'tour width or step accessibility');
        monitorDisconnected();check(el('tutorialStatus').textContent.includes('Usage unavailable'),'stale tutorial status retained');
        render(fixture);
        el('tutorialNext').click();check(tutorialIndex===4&&highlighted('portableCompactToggle')&&el('tutorialCopy').textContent.includes('not neural activations'),'view step absent');
        el('portableCompactToggle').click();check(compactMode&&visualPaused&&el('tutorialStatus').textContent.includes('Compact view open.'),'actual compact click failed during tour');
        el('tutorialNext').click();check(el('portableTutorial').hidden&&compactMode&&!highlighted('portableCompactToggle')&&localStorage.getItem(tutorialPreferenceKey)==='yes'&&tutorialCalls===0,'Done did not preserve actual view or caused requests');
        setCompact(false,false);check(!visualPaused,'compact tour altered pause preference');
        initPortableTutorial();check(el('portableTutorial').hidden,'dismissal reset');
        check(el('guidedSetupToggle').getClientRects().length>0&&el('portableTutorial').getClientRects().length===0,'hidden guide occupied layout');

        el('portablePause').click();check(visualPaused&&el('portablePause').getAttribute('aria-pressed')==='true','pause action failed');
        Object.defineProperty(document,'hidden',{configurable:true,value:true});document.dispatchEvent(new Event('visibilitychange'));check(!renderVisible&&frameHandle===null&&visualPaused,'hidden browser kept renderer running');
        Object.defineProperty(document,'hidden',{configurable:true,value:false});document.dispatchEvent(new Event('visibilitychange'));check(renderVisible&&visualPaused,'visibility resumed explicit pause');
        el('portablePause').click();check(!visualPaused,'explicit resume failed');
        check(!el('portableCompactToggle').hidden&&el('compactDashboard').hidden,'compact control missing or default changed');
        const sample={...fixture,finished:3,requests:3,total_input:1248,total_output:486,input_reports:3,output_reports:3,recent:[{model_match:true,status:'complete',endpoint:'/api/chat',input:354,output:92,prompt_eval:2,prompt_rate:177,eval:4,rate:23,elapsed:6.5}]};
        render(sample);
        el('portableCompactToggle').click();
        check(compactMode&&visualPaused&&!el('compactDashboard').hidden&&frameHandle===null,'compact did not suspend canvas');
        check(el('compactIn').textContent==='1,248'&&el('compactOut').textContent==='486'&&el('compactRate').textContent==='23.0 tokens/s'&&el('compactObservedRate').hidden&&el('compactPromptNative').textContent==='177.0 tokens/s'&&el('compactOutputNative').textContent==='23.0 tokens/s'&&el('promptNativeRate').textContent==='177.0 tok/s'&&el('outputNativeRate').textContent==='23.0 tok/s'&&el('compactCoverage').textContent==='3/3 routed completions with both counts'&&!el('compactSplit').hidden,'reported totals/rate/coverage lost');
        render({...sample,input_reports:2,output_reports:1,counts_missing:2});check(el('compactCoverage').textContent==='1/3 both counts · in 2/3 · out 1/3'&&el('compactSplit').hidden,'partial reports coverage false');
        render({...sample,active:[{id:4,model_match:true,fragments:5,live_packets:4,live_tokens:60,elapsed:4,first:1,progress_age:.1}]});
        check(el('compactRate').textContent==='20.0 events/s'&&el('compactStatus').textContent==='Observed routed stream','live events mislabeled');
        check(mac?el('compactAI').textContent==='5.0 W':el('compactAI').textContent==='—','power attribution wrong');
        check(!el('compactObservedRate').hidden&&el('compactPromptNative').textContent==='177.0 tokens/s'&&el('compactOutputNative').textContent==='23.0 tokens/s','live stream overwrote last native phases');
        render({...sample,active:[{id:4,model_match:true,fragments:0,live_packets:0,elapsed:2}]});
        check(!el('compactPhaseNote').hidden&&el('compactPhaseNote').textContent.includes('queue, load and prompt evaluation')&&el('rateNote').textContent.includes('queue, load and prompt evaluation'),'waiting mislabeled as measured prompt');
        render({...sample,recent:[{...sample.recent[0],endpoint:'/v1/chat/completions',elapsed:4,rate:999,prompt_rate:999}]});
        check(el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—'&&el('compactRate').textContent==='23.0 tokens/s'&&el('compactRateLabel').textContent==='Last wall avg.'&&!el('compactObservedRate').hidden,'compatible timing was fabricated');
        render({...sample,recent:[{...sample.recent[0],prompt_eval:0,eval:null}]});check(el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—','invalid phase shown');
        render({...sample,recent:[{...sample.recent[0],input:0,output:0,prompt_rate:0,rate:0}],total_input:0,total_output:0});check(el('compactPromptNative').textContent==='0.0 tokens/s'&&el('compactOutputNative').textContent==='0.0 tokens/s','genuine reported zero phase lost');
        render({...sample,recent:[{...sample.recent[0],input:null,output:null}]});check(el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—','missing count phase leaked');
        render({...sample,model_ready:undefined});check(el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—','unknown identity stale phase leaked');
        render({...sample,model_ready:false});check(el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—','unverified model stale phase leaked');
        render({...sample,active:[{id:44,model_match:false,fragments:5}]});check(el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—','mismatch phase leaked');

        render({...sample,total_input:0,total_output:0});check(el('compactIn').textContent==='0'&&el('compactOut').textContent==='0'&&el('compactSplit').hidden,'genuine zero split fabricated');
        render({...sample,total_input:Number.MAX_SAFE_INTEGER+1});check(el('compactIn').textContent==='—'&&el('compactSplit').hidden,'unsafe count fabricated');
        render(sample);
        check(el('compactCPU').textContent.includes('25')&&el('compactRAM').textContent.includes(win?'3.0':'—/8'),'host resource projection wrong');
        check(win?el('compactRX').textContent==='—'&&el('compactResourceScope').textContent.includes('Network and power unavailable'):el('compactRX').textContent==='1.0 KB/s','network fabricated');
        check(mac?el('compactResourceScope').textContent.includes('10.0 W'):el('compactResourceScope').textContent.toLowerCase().includes('power unavailable'),'power scope wrong');
        check(getComputedStyle(document.querySelector('.main')).display==='none','full renderer still visible');
        check(el('compactModel').textContent==='demo:7b'&&el('compactStatus').textContent==='Activity attribution unavailable','model/status incorrect');
        check(el('compactDashboard').scrollWidth<=el('compactDashboard').clientWidth+1,'compact view horizontal clipping');
        const beforeSequence=sequence;addPulse(1);adjust();scheduleFrame(true);check(frameHandle===null&&sequence===beforeSequence,'compact allocated canvas work');
        monitorDisconnected();check(el('compactStatus').textContent.includes('data not current')&&el('compactPromptNative').textContent==='—'&&el('compactOutputNative').textContent==='—'&&el('compactIn').textContent==='—'&&el('compactSplit').hidden&&el('compactCPU').textContent==='—','stale compact state');
        render(fixture);check(el('compactIn').textContent==='—'&&el('compactInNote').textContent==='Not reported','unknown fabricated as zero');
        window.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}));check(!compactMode&&!visualPaused&&el('compactDashboard').hidden,'Escape full dashboard resume failed');
        el('portablePause').click();setCompact(true,false);setCompact(false,false);check(visualPaused,'prior explicit pause lost');
        el('portablePause').click();check(!visualPaused,'resume after compact failed');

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
    view.loadHTMLString(html,baseURL:URL(string:"http://127.0.0.1:11435/observatory"+(platforms[i]=="macos" ? "?view=compact":"")))
}
DispatchQueue.main.asyncAfter(deadline:.now()+30){exit(2)}
app.run()
