import AppKit
import WebKit

// Exercise the app's actual canvas renderer without Ollama or live telemetry.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let configuration=WKWebViewConfiguration();configuration.websiteDataStore = .nonPersistent()
let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1340, height: 900), configuration:configuration)
final class Benchmark: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript("""
        (() => {
          const images = [];
          let clock = 12000; performance.now = () => clock;
          const base={model:'fixture',model_ready:true,active:[],recent:[],runner:{available:false,active:false},fragments:0,total_input:0,total_output:0,requests:0,finished:0,failed:0,connected:true,bridge:true,loaded:[]};
          for (const mode of ['jarvis','ultron']) {
            setMode(mode,false);resetView();monitorDisconnected();render(base);
            const req={id:1,model_match:true,endpoint:'/v1/responses',fragments:0,live_tokens:0,live_packets:0,elapsed:.2,first:null};
            function capture(stage,steps){for(let j=0;j<steps;j++){clock+=34;frame(clock);}images.push([mode+'-'+stage,canvas.toDataURL('image/png').split(',')[1]]);}
            capture('idle',14);render({...base,active:[req],requests:1});capture('waiting',10);
            if(trackSignals.length)throw Error('Wait emitted synthetic flash');
            for(let j=1;j<=3;j++){req.fragments+=12;req.live_packets=j;req.progress_age=0;render({...base,active:[req],requests:1,fragments:req.fragments});clock+=48;frame(clock);}
            capture('burst',1);
            if(!trackSignals.length||trackSignals.some(s=>s.path.some((h,i)=>!geom.links[h.from].some(k=>k.to===h.to&&k.edge===h.edge)||i&&h.from!==s.path[i-1].to)))throw Error('Detached path');
            const territory=new Set(trackSignals.flatMap(s=>s.path.map(h=>h.edge)));
            if(shockwaves.some(w=>!w.edges.every(e=>territory.has(e))))throw Error('Field escaped recruited wires');
            render({...base,requests:1,fragments:req.fragments,recent:[{...req,status:'complete',output:14,input:32}],finished:1});
            capture('completed',44);if(trackSignals.length||lightning.length||shockwaves.length)throw Error('Did not settle');
            monitorDisconnected();capture('degraded',5);if(targetEnergy||activityHistory.size)throw Error('Offline leaked activity');
          }
          return images;
        })()
        """) { result, error in
            if let output = result as? [[String]] { do {for pair in output {try Data(base64Encoded:pair[1])!.write(to:URL(fileURLWithPath:pair[0]+".png"))};print("PASS: 10 actual Canvas PNG snapshots; waiting, firing, completion, disconnect and connected-path checks");exit(0)} catch {print(error);exit(1)} }
            print(String(describing: error))
            exit(1)
        }
    }
}
let benchmark = Benchmark()
view.navigationDelegate = benchmark
let html = try String(contentsOfFile: "index.html", encoding: .utf8)
view.loadHTMLString(html.replacingOccurrences(of: "\ntick();", with: ""), baseURL: nil)
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(2) }
app.run()
