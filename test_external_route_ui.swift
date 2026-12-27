import AppKit
import Foundation
import WebKit

final class Check: NSObject, WKNavigationDelegate {
    let page: URL, fixture: String
    var web: WKWebView!
    var window: NSWindow!
    init(page:URL,fixture:String){self.page=page;self.fixture=fixture;super.init()}
    func start(){
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:560,height:620),styleMask:[.titled],backing:.buffered,defer:false)
        let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent()
        web=WKWebView(frame:window.contentView!.bounds,configuration:c)
        window.contentView=web;web.navigationDelegate=self;web.load(URLRequest(url:page))
    }
    func fail(_ reason:String){fputs("External route UI failed: \(reason)\n",stderr);exit(1)}
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        DispatchQueue.main.asyncAfter(deadline:.now()+1) {
            Task { @MainActor in do {
                let value = try await self.web.callAsyncJavaScript("""
                const check=(x,m)=>{if(!x)throw Error(m)};
                const wait=ms=>new Promise(r=>setTimeout(r,ms));
                const state=()=>fetch('/monitor/state').then(r=>r.json());
                check(ownInstance&&!secondaryWindow,'missing owner');
                check(!(await state()).external_route.enabled&&el('externalIn').textContent==='—','initial route not disabled or unknown');
                el('inventoryKind').value='lmstudio';el('externalOrigin').value=fixture;el('externalModel').value='private-instance-a';
                await configureExternalRoute(true);
                check(!(await state()).external_route.enabled,'missing opt-in accepted');
                el('externalLocalOnly').checked=true;
                await configureExternalRoute(true);
                await wait(800);
                const enabled=await state();
                check(enabled.external_route.enabled&&enabled.external_route.usage.started===0&&enabled.requests===0,'control not enabled in separate scope');
                check(el('externalOrigin').disabled&&el('externalModel').disabled&&el('externalOrigin').value===fixture&&el('externalModel').value==='private-instance-a'&&el('externalStart').disabled&&!el('externalStop').disabled&&el('externalBase').textContent===location.origin+'/lmstudio/v1','route controls/base incorrect');
                check(el('externalIn').textContent==='—'&&el('externalOut').textContent==='—'&&el('externalCoverage').textContent.includes('0/0 input reports'),'unknown or coverage incorrect');
                check(!el('externalLocalOnly').checked&&visualSource==='ollama'&&!el('modelSelect').value,'opt-in or scope leaked');
                monitorDisconnected();
                check(el('externalStart').disabled&&el('externalStop').disabled&&el('externalOrigin').disabled&&el('externalBase').textContent.includes('unavailable')&&el('externalActive').textContent==='—','stale route display after disconnect');
                render(enabled);
                check(el('externalStatus').textContent.includes('Enabled')&&el('externalBase').textContent===location.origin+'/lmstudio/v1'&&!el('externalStop').disabled,'fresh status did not recover');
                await configureExternalRoute(false);
                await wait(800);
                check(!(await state()).external_route.enabled&&el('externalStop').disabled&&!el('externalStart').disabled,'stop failed');
                return 'PASS: actual compact native WebKit explicit local confirmation, loaded-instance enable/disable, fixed separate route, unknown counters, no prompt/inference';
                """,arguments:["fixture":self.fixture],in:nil,contentWorld:.page)
                print(value ?? "PASS");exit(0)
            } catch {self.fail(String(describing:error))} }
        }
    }
}
guard CommandLine.arguments.count==3,let page=URL(string:CommandLine.arguments[1]),page.host=="127.0.0.1" else{exit(2)}
let application=NSApplication.shared
application.setActivationPolicy(.prohibited)
let check=Check(page:page,fixture:CommandLine.arguments[2]);check.start()
DispatchQueue.main.asyncAfter(deadline:.now()+15){check.fail("timeout")}
application.run()
