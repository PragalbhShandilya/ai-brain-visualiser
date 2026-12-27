import AppKit
import Foundation
import WebKit

final class Check: NSObject, WKNavigationDelegate {
    let page: URL, fixture: String
    var web: WKWebView!
    var window: NSWindow!
    init(page:URL,fixture:String){self.page=page;self.fixture=fixture;super.init()}
    func start(){
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:700),styleMask:[.titled],backing:.buffered,defer:false)
        let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent()
        web=WKWebView(frame:window.contentView!.bounds,configuration:c)
        window.contentView=web;web.navigationDelegate=self;web.load(URLRequest(url:page))
    }
    func fail(_ reason:String){fputs("Discovery UI failed: \(reason)\n",stderr);exit(1)}
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        DispatchQueue.main.asyncAfter(deadline:.now()+1) {
            Task { @MainActor in do {
            let value = try await self.web.callAsyncJavaScript("""
              if(document.querySelector('.brand svg') || el('otherDiscovery').tagName!=='SECTION' || el('inventoryOrigin').getClientRects().length===0 || el('inventoryOrigin').value || !ownInstance || el('inventoryResults').children.length)throw Error('unexpected initial state');
              el('inventoryKind').value='openai-compatible';
              el('inventoryOrigin').value=fixture;
              await discoverOtherModels();
              if(el('inventoryResults').children.length!==1 || !el('inventoryResults').textContent.includes('advertised/model') || !el('inventoryResults').textContent.includes('load unknown') || !el('inventoryStatus').textContent.includes('execution and activity unverified'))throw Error('unexpected explicit results: '+el('inventoryStatus').textContent);
              if(el('modelSelect').value)throw Error('experimental model leaked to Ollama selection');
              el('inventoryKind').value='mlx-lm';el('inventoryKind').dispatchEvent(new Event('change'));
              if(el('inventoryResults').children.length)throw Error('stale generic inventory survived source change');
              await discoverOtherModels();
              let mlx=el('inventoryResults').textContent;
              if(el('inventoryResults').children.length!==1 || !mlx.includes('advertised/model') || !mlx.includes('load unknown') || !mlx.includes('activity unknown') || mlx.includes('loaded (reported)') || el('modelSelect').value)throw Error('MLX-LM overclaimed metadata');
              el('inventoryKind').value='lmstudio';el('inventoryKind').dispatchEvent(new Event('change'));
              await discoverOtherModels();
              let lm=el('inventoryResults').textContent;let digits=lm.split(',').join('').split(String.fromCharCode(160)).join('').split(String.fromCharCode(8239)).join('');
              if(el('inventoryResults').children.length!==1 || !lm.includes('local/model') || !lm.includes('loaded (reported)') || !lm.includes('3 loaded instances') || !lm.includes('MLX') || !lm.includes('7.71 GB reported model size') || !digits.includes('max context 131072') || !digits.includes('configured context 4096–8192 (2/3 reported)') || !lm.includes('activity unknown') || lm.includes('private-instance') || lm.includes('SYNTHETIC_SECRET') || el('modelSelect').value)throw Error('LM Studio metadata inaccurate: '+lm);
              el('inventoryOrigin').dispatchEvent(new Event('input'));
              if(el('inventoryResults').children.length!==0)throw Error('stale result not cleared');
              return 'PASS: native explicit generic and MLX-LM discovery, LM Studio reported metadata/context coverage, no activity or usage inference, stale clearing and separate Ollama scope';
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
