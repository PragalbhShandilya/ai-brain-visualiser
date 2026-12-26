import AppKit
import WebKit

let app=NSApplication.shared; app.setActivationPolicy(.prohibited)
let path=CommandLine.arguments.count>1 ? CommandLine.arguments[1] : "index.html"
let source=try String(contentsOfFile:path,encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
let sizes=[NSSize(width:480,height:560),NSSize(width:1200,height:850)]
let config=WKWebViewConfiguration(); config.websiteDataStore = .nonPersistent()
let view=WKWebView(frame:NSRect(origin:.zero,size:sizes[0]),configuration:config)
let window=NSWindow(contentRect:NSRect(origin:.zero,size:sizes[0]),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
window.contentView=view; view.autoresizingMask=[.width,.height]
final class Fixture:NSObject,WKNavigationDelegate{
 var step=0
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){ next() }
 func next(){
    if step==4{ print("PASS four native WebKit size/theme fixtures: complete exact reported counts, no clipping or page/sidebar horizontal overflow, preserved typography/label, known zero and unknown.");exit(0)}
    let s=sizes[step/2];let theme=step%2==0 ? "jarvis" : "ultron"
    window.setContentSize(s)
    DispatchQueue.main.asyncAfter(deadline:.now()+0.4){
      let js="""
      function check(ok,m){if(!ok)throw Error(m)}
      window.fetch=async()=>{throw Error('Unexpected network')};
      setMode('\(theme)',false);
      check(Math.abs(innerWidth-\(Int(s.width)))<2&&Math.abs(innerHeight-\(Int(s.height)))<2,'viewport size');
      const fixture={version:'gemma-native-1',provider:'ollama',instance_id:'fixture-owner',selection_epoch:1,activity_revision:0,model:'SYNTHETIC',model_digest:'SYNTHETIC',model_ready:true,identity_verified:true,connected:true,bridge:true,loaded_available:true,loaded:[],active:[],recent:[],requests:2,finished:2,failed:0,fragments:0,total_input:1234567,total_output:8765432,total_cached:1234567,input_reports:2,output_reports:2,cached_reports:2,counts_missing:0,runner:{available:true,found:true,active:false,cpu:2,samples:1,observed_seconds:2}};
      function inspect(id,expected,oneLine=false){
         const e=el(id),b=e.getBoundingClientRect(),card=e.parentElement.getBoundingClientRect(),cs=getComputedStyle(e);
         check(e.textContent===expected,'value '+id+' '+e.textContent+' expected '+expected);
         const range=document.createRange();range.selectNodeContents(e);const rs=Array.from(range.getClientRects());
         check(rs.length>0 && rs.every(x=>x.left>=b.left-1&&x.right<=b.right+1&&x.top>=b.top-1&&x.bottom<=b.bottom+1&&x.left>=card.left-1&&x.right<=card.right+1),'text not inside '+id+' '+JSON.stringify([b.toJSON(),...rs.map(x=>x.toJSON())]));
         check(!oneLine||rs.length===1,'million-count unexpectedly wraps '+id);
         check(e.scrollWidth<=e.clientWidth+1,'metric horizontal scroll '+id);
         check(cs.fontVariantNumeric.includes('tabular-nums'),'numeric style '+id);
         if(id==='totalIn'||id==='totalOut')check(cs.color===getComputedStyle(el('total')).color,'primary color changed '+id);
      }
      render(fixture);
      for(const [id,n] of [['totalIn',fixture.total_input],['totalOut',fixture.total_output],['totalCached',fixture.total_cached],['total',fixture.total_input+fixture.total_output]])inspect(id,count(n),true);
      fixture.total_input=123456789012;fixture.total_output=987654321098;fixture.total_cached=123456789;
      render(fixture);
      for(const [id,n] of [['totalIn',fixture.total_input],['totalOut',fixture.total_output],['totalCached',fixture.total_cached],['total',fixture.total_input+fixture.total_output]])inspect(id,count(n));
      fixture.total_output=0;fixture.input_reports=0;render(fixture);
      inspect('totalIn','—');inspect('totalOut',count(0),true);
      check(document.documentElement.scrollWidth<=innerWidth+1,'page horizontal overflow');
      const sidebar=el('telemetryPanel');check(sidebar.scrollWidth<=sidebar.clientWidth+1,'sidebar horizontal overflow '+sidebar.scrollWidth+'/'+sidebar.clientWidth);
      return true;
      """
      view.callAsyncJavaScript(js,arguments:[:],in:nil,in:.page){ result in
        switch result{
        case .failure(let error):print("FAIL",s,theme,error);exit(1)
        case .success:print("PASS",s,theme);self.step+=1;self.next()
        }
      }
    }
 }
}
let fixture=Fixture();view.navigationDelegate=fixture;view.loadHTMLString(source,baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+30){print("FAIL timeout");exit(2)}
app.run()
