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
          const images=[],timings=[];
          const timer=performance.now.bind(performance);let clock=12000;performance.now=()=>clock;
          const state={connected:true,model_ready:true,identity_verified:true,loaded_available:true,active:[],recent:[],loaded:[],runner:{available:true,found:false,cpu:null,active:false}};
          for(const mode of ['jarvis','ultron']){
            setMode(mode,false);resetActivity();resetView();ambientRandom=random(8282);let seen=false;
            confirmAmbient(state,clock);
            for(let i=0;i<4000;i++){clock+=34;confirmAmbient(state,clock);
              const start=timer();frame(clock);timings.push(timer()-start);
              if(ambientSignal&&clock-ambientSignal.start>=34&&clock-ambientSignal.start<=68){
                images.push([mode+'-idle-glow',canvas.toDataURL('image/png').split(',')[1]]);seen=true;break;
              }
            }
            if(!seen)throw Error('no ambient snapshot');
            for(let j=0;j<30;j++){clock+=34;confirmAmbient(state,clock);frame(clock);}
            images.push([mode+'-idle-settled',canvas.toDataURL('image/png').split(',')[1]]);
            if(ambientSignal||sequence||activityHistory.size)throw Error('ambient did not settle or changed stats');
          }
          timings.sort((a,b)=>a-b);return images;
        })()
        """) { result, error in
            if let output = result as? [[String]] { do {for pair in output {try Data(base64Encoded:pair[1])!.write(to:URL(fileURLWithPath:pair[0]+".png"))};print("PASS: 4 actual WebKit ambient PNG snapshots; both glows and settled idle views");exit(0)} catch {print(error);exit(1)} }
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
