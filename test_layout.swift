// Invisible native WebKit window integration test. Run with a local monitor
// URL on an isolated port, as documented in README.
import AppKit
import Foundation
import WebKit

final class LayoutTest: NSObject, WKNavigationDelegate {
    var window:NSWindow!
    var view:WKWebView!
    var step=0
    let url:URL
    init(_ u:URL){url=u;super.init()}
    func start(){
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1200,height:850),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
        let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent()
        view=WKWebView(frame:window.contentView!.bounds,configuration:c)
        view.navigationDelegate=self;view.autoresizingMask=[.width,.height];window.contentView=view
        view.load(URLRequest(url:url))
    }
    func fail(_ message:String){fputs("FAIL: \(message)\n",stderr);exit(1)}
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){fail(error.localizedDescription)}
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){next()}
    func next(){
        let scenarios:[(NSSize,String)] = [
            (NSSize(width:1200,height:850),"""
             check(panelOpen&&headerOpen&&!el('telemetryPanel').hidden&&!el('appHeader').hidden,'normal panels visible');
             check(el('jarvisMode').textContent==='Visualiser 1'&&el('ultronMode').textContent==='Visualiser 2','public theme labels');
             check(!document.querySelector('.brand svg')&&el('productName').textContent==='AI Brain Visualiser','top-left icon or title mismatch');
             for(const id of ['otherDiscovery','usageDetails','connectDetails']){
               const section=el(id);check(section.tagName==='SECTION'&&!section.hidden&&!section.querySelector('summary'),'unexpected collapse control '+id);
               check(Array.from(section.children).every(child=>child.getClientRects().length>0||getComputedStyle(child).display==='none'),'expanded content inaccessible '+id);
             }
             check(el('windowFocusSection').hidden&&el('windowFocusSection').getClientRects().length===0,'primary window focus leaked into default view');
             check(el('inventoryOrigin').getClientRects().length>0&&el('history').getClientRects().length>0&&el('ollamaCmd').getClientRects().length>0,'expanded content missing');
             const uiFont=getComputedStyle(el('productName')).fontFamily;
             check(getComputedStyle(el('fullscreenToggle')).fontFamily===uiFont&&getComputedStyle(el('total')).fontFamily===uiFont,'inconsistent interface metric/control font');
             check(el('setupActions').querySelectorAll('a').length===1&&el('setupActions').querySelector('a').textContent==='Open Ollama','runtime install links should be absent');
             check(!el('tourOffer').hidden&&!el('tourHelp').hidden&&el('quickTour').hidden,'fresh profile tour offer missing or intrusive');
             el('tourStart').click();check(!el('quickTour').hidden&&el('tourProgress').textContent==='1 / 5'&&el('guidedSetupToggle').getAttribute('data-tour-target')==='yes','tutorial Setup spotlight');
             let targetRect=el('guidedSetupToggle').getBoundingClientRect();
             check(document.elementFromPoint(targetRect.x+targetRect.width/2,targetRect.y+targetRect.height/2)===el('guidedSetupToggle'),'coachmark blocks Setup');
             el('guidedSetupToggle').click();check(el('tourProgress').textContent==='2 / 5'&&!el('guidedSetup').hidden&&el('guidedOtherRuntime').getAttribute('data-tour-target')==='yes','actual setup click or no-model fallback');
             el('tourLocate').click();check(document.activeElement===el('guidedOtherRuntime'),'locate does not focus target');
             el('tourNext').click();check(el('tourProgress').textContent==='3 / 5'&&el('ollamaCmd').getAttribute('data-tour-target')==='yes'&&el('copyOllamaCmd').disabled&&el('copyCodexCmd').disabled,'no model must show unavailable commands');
             el('tourNext').click();check(el('promptRate').closest('.metric').getAttribute('data-tour-target')==='yes'&&el('tourBody').textContent.includes('generation')&&el('tourBody').textContent.includes('unavailable'),'tutorial metrics spotlight');
             el('tourBack').click();check(el('tourProgress').textContent==='3 / 5','tutorial back unavailable');
             el('tourNext').click();el('tourNext').click();check(el('visualControls').getAttribute('data-tour-target')==='yes'&&el('tourBody').textContent.includes('Show Menu Bar Monitor')&&el('tourBody').textContent.includes('source-only'),'tutorial visual/menu controls missing');
             el('tourSkip').click();check(el('quickTour').hidden&&el('tourOffer').hidden&&localStorage.getItem('observatoryTourDismissed.v1')==='yes'&&!document.querySelector('[data-tour-target]'),'tutorial skip must persist and clean highlights');
             el('tourHelp').click();check(!el('quickTour').hidden&&el('tourProgress').textContent==='1 / 5','tutorial replay unavailable');
             window.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));check(el('quickTour').hidden&&document.activeElement===el('tourHelp'),'tutorial Escape failed to restore focus');
             window.defaultWords=el('telemetryPanel').innerText.trim().split(/\\s+/).filter(Boolean).length;
             const a=el('aiPowerCard').getBoundingClientRect(),b=el('devicePowerCard').getBoundingClientRect();
             check(Math.abs(a.top-b.top)<=1&&Math.abs(a.width-b.width)<=1&&Math.abs(a.height-b.height)<=1,'wide power cards not aligned');
             const v1=el('totalIn').getBoundingClientRect(),v2=el('totalOut').getBoundingClientRect();
             check(Math.abs(v1.top-v2.top)<=1,'input/output metric baselines unaligned');
             check(el('telemetryPanel').scrollHeight>el('telemetryPanel').clientHeight&&getComputedStyle(el('telemetryPanel')).overflowY==='auto','expanded metrics should scroll within sidebar');
             check(el('resourceDetails').getClientRects().length>0&&el('deviceCPU').getClientRects().length>0&&el('runnerRSS').getClientRects().length>0,'resource controls lost');
             check(document.querySelectorAll('#fullscreenToggle').length===1&&!el('panelToggle')&&!el('headerToggle')&&!el('compactPanelToggle'),'one fullscreen control');
             const optics=Array.from(document.querySelectorAll('.opticControls button')).map(x=>x.getBoundingClientRect());
             check(optics.every(b=>Math.abs(b.top-optics[0].top)<=1&&b.left>=r.left&&b.right<=r.right+1),'wide optics should fit on one row');
             check(canvas.getAttribute('aria-label').includes('arrow keys')&&canvas.getAttribute('aria-label').includes('reset zoom'),'keyboard accessibility hint missing');
             resetView();setZoom(1);
             const oldOrientation=JSON.stringify(orientation);
             canvas.dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',bubbles:true,cancelable:true}));
             check(JSON.stringify(orientation)!==oldOrientation,'keyboard orbit did not move view');
             canvas.dispatchEvent(new KeyboardEvent('keydown',{key:'+',bubbles:true,cancelable:true}));
             check(Math.abs(zoomTarget-1.18)<.001,'keyboard zoom did not increase');
             canvas.dispatchEvent(new KeyboardEvent('keydown',{key:'0',bubbles:true,cancelable:true}));
             check(zoomTarget===1,'keyboard zoom did not reset');
             resetView();
             window.initialCore=canvas.getBoundingClientRect().width;
             window.initialFit=brainFit(viewW,viewH).scale;
             check(el('powerWatts').textContent==='—'||el('powerNote').textContent.includes('Whole-device'),'power attribution');
             el('fullscreenToggle').click();
             """),
            (NSSize(width:1200,height:850),"""
             check(fullScreen&&!panelOpen&&!headerOpen&&el('telemetryPanel').hidden&&el('appHeader').hidden,'immersive hides both panels');
             check(r.width>=innerWidth-3&&r.height>=innerHeight-3&&r.width>window.initialCore+100,'full screen did not expand');
             check(el('fullscreenToggle').textContent==='Exit Full Screen','restore missing');
             el('fullscreenToggle').click();setZoom(1.18);
             """),
            (NSSize(width:900,height:600),"""
             check(!fullScreen&&headerOpen&&panelOpen,'medium panels retained');
             check(brainFit(viewW,viewH).scale<window.initialFit,'brain not fitted on smaller native window');
             check(Math.abs(zoomTarget-1.18)<.001,'resize lost user zoom');
             setZoom(1);
             """),
            (NSSize(width:480,height:560),"""
             check(!fullScreen&&panelOpen&&headerOpen&&!el('telemetryPanel').hidden,'narrow normal mode both panels');
             check(r.width>150&&r.width<400,'narrow normal layout should fit stats and brain');
             const a=el('aiPowerCard').getBoundingClientRect(),b2=el('devicePowerCard').getBoundingClientRect();check(b2.top>=a.bottom&&Math.abs(a.width-b2.width)<=1,'compact power cards should stack');
             let b=el('fullscreenToggle').getBoundingClientRect();check(b.width>0&&b.right<=r.right+1&&b.left>=r.left-1,'compact button inaccessible');
             el('tourHelp').click();let coach=el('quickTour').getBoundingClientRect(),tap=el('guidedSetupToggle').getBoundingClientRect();check(coach.left>=0&&coach.right<=innerWidth+1&&coach.top>=0&&coach.bottom<=innerHeight+1,'compact coachmark outside window');check(coach.right<tap.left||coach.bottom<tap.top||coach.top>tap.bottom||coach.left>tap.right,'compact coachmark overlaps target');
             for(let i=0;i<5;i++)el('tourNext').click();check(el('quickTour').hidden&&!document.querySelector('[data-tour-target]'),'Done did not clean coachmark');

             el('fullscreenToggle').click();
             """),
            (NSSize(width:480,height:560),"""
             check(fullScreen&&!panelOpen&&!headerOpen&&r.width>=innerWidth-3&&r.height>=innerHeight-3,'compact full screen fit');
             setMode('ultron',false);setZoom(1.22);
             """),
            (NSSize(width:900,height:600),"""
             check(visualMode==='ultron'&&fullScreen&&!panelOpen&&!headerOpen,'Visualiser 2 immersive lost');
             check(Math.abs(zoomTarget-1.22)<.001,'manual zoom lost during resize');
             setZoom(1);
             """),
            (NSSize(width:1600,height:900),"""
             check(visualMode==='ultron'&&fullScreen&&r.width>=innerWidth-3&&r.height>=innerHeight-3,'large screen full fit');
             window.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));
             """),
            (NSSize(width:1600,height:900),"""
             check(!fullScreen&&headerOpen&&panelOpen&&el('fullscreenToggle').textContent==='Full Screen','Escape restores both');
             check(r.width>window.initialCore&&r.height>700,'expanded normal viewport did not grow stage');
             check(document.querySelector('.history').closest('#telemetryPanel')&&document.querySelector('.info').closest('#telemetryPanel'),'history or routing not retained');
             check(!document.querySelector('.coreBottom .hints')&&!document.querySelector('.coreBottom .disclaimer')&&!document.querySelector('footer.footer')&&!el('nodeInfo').textContent,'redundant bottom labels still visible');
             check(el('visualPrivacyNote').textContent.includes('Idle glows decorative')&&el('visualPrivacyNote').textContent.includes('not stored'),'important caveats lost');
             setMode('jarvis',false);el('fullscreenToggle').click();
             """),
            (NSSize(width:1600,height:900),"""
             check(visualMode==='jarvis'&&fullScreen&&r.width>=innerWidth-3&&r.height>=innerHeight-3,'Visualiser 1 large full fit');
             """),
            (NSSize(width:480,height:560),"""
             check(visualMode==='jarvis'&&fullScreen&&r.width>=innerWidth-3&&r.height>=innerHeight-3,'Visualiser 1 compact full fit');
             el('fullscreenToggle').click();
             """),
            (NSSize(width:480,height:560),"""
             check(!fullScreen&&headerOpen&&panelOpen&&!el('appHeader').hidden&&!el('telemetryPanel').hidden,'compact restore both');
             """),
            (NSSize(width:1600,height:900),"""
             check(!fullScreen&&panelOpen&&headerOpen,'large normal mode retained');
             """)
        ]
        if step==scenarios.count {print("PASS: 12 native window resize/immersive scenarios, both visualisers, no scroll, full window fit, Escape, zoom and retained telemetry.");exit(0)}
        let (size,script)=scenarios[step]
        window.setContentSize(size)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.65){[weak self] in
            guard let self=self else{return}
            let validation="""
            (() => {
             function check(ok,msg){if(!ok)throw Error(msg)}
             const r=canvas.getBoundingClientRect(),documentSize=document.documentElement;
             check(Math.abs(innerWidth-\(Int(size.width)))<=2 && Math.abs(innerHeight-\(Int(size.height)))<=2,'native viewport mismatch: '+innerWidth+'x'+innerHeight);
             check(r.width>100&&r.height>140&&r.top>=0&&r.bottom<=innerHeight+1,'canvas outside window: '+JSON.stringify(r.toJSON()));
             check(documentSize.scrollHeight<=innerHeight+2&&documentSize.scrollWidth<=innerWidth+2,'document scroll: '+documentSize.scrollWidth+'x'+documentSize.scrollHeight);
             const f=brainFit(r.width,r.height);
             check(f.scale>0&&f.cx-f.extentX*f.scale>=0&&f.cx+f.extentX*f.scale<=r.width&&f.cy-f.extentY*f.scale>=f.top-.01&&f.cy+f.extentY*f.scale<=r.height-f.bottom+.01,'100% brain fit outside stage');
             check(Math.min(r.width-2*f.extentX*f.scale,r.height-f.top-f.bottom-2*f.extentY*f.scale)<=2*f.margin+.01,'brain fit radius not maximized');
             \(script)
             const sidebarWords=el('telemetryPanel').hidden?0:el('telemetryPanel').innerText.trim().split(/\\s+/).filter(Boolean).length;
             return innerWidth+'x'+innerHeight+' stage '+Math.round(r.width)+'x'+Math.round(r.height)+' · sidebar '+sidebarWords+' words (default '+(window.defaultWords??'—')+') · power '+el('powerWatts').textContent;
            })()
            """
            self.view.evaluateJavaScript(validation){value,error in
                if let error=error {self.fail("scenario \(self.step+1): \((error as NSError).userInfo)")}
                print("Scenario \(self.step+1): \(value ?? "unknown")")
                self.step+=1;self.next()
            }
        }
    }
}
guard CommandLine.arguments.count==2, let url=URL(string:CommandLine.arguments[1]),url.scheme=="http",url.host=="127.0.0.1" else {fputs("Usage: swift test_layout.swift http://127.0.0.1:PORT/observatory\n",stderr);exit(2)}
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let test=LayoutTest(url);test.start()
DispatchQueue.main.asyncAfter(deadline:.now()+25){test.fail("timed out")}
app.run()
