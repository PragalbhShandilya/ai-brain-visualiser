import AppKit
import WebKit

// Exercise the app's actual canvas renderer without Ollama or live telemetry.
let app = NSApplication.shared
let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1340, height: 900))
final class Benchmark: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript("""
        (() => {
          const samples=[],images=[];
          const timer=performance.now.bind(performance);let clock=10000;performance.now=()=>clock;
          const m=a=>{a.sort((x,y)=>x-y);return a[Math.floor(a.length/2)];};
          for(const mode of ['jarvis']){
            setMode(mode,false);resetView();resetActivity();const rnd=random(8412),times=[],bursts=[];
            let cross=0,multi=0,total=0,maxHop=0;
            for(const pose of [0,1100,9800,41000,145000,900000]){
              motionClock=pose;
              for(let i=0;i<25;i++){const start=timer(),path=chooseRoute(geom,rnd,i%2===0);times.push(timer()-start);if(!path.length)continue;
               total++;const levels=new Set(path.flatMap(h=>[geom.points[h.from].layer,geom.points[h.to].layer]).filter(l=>l>=0));if(path.some(h=>h.edge.crossLevel))cross++;if(levels.size>=3)multi++;
               maxHop=Math.max(maxHop,...path.filter(h=>h.edge.crossLevel).map(h=>h.edge.arcLength));
              }
            }
            for(let i=0;i<30;i++){clock+=250;const start=timer();addPulse(1.4);bursts.push(timer()-start);}
            times.sort((a,b)=>a-b);bursts.sort((a,b)=>a-b);
            samples.push([mode,'routes',total,'cross-layer',cross,'3+ layers',multi,'max transfer hop',maxHop.toFixed(3),'route p95 ms',times[142],'burst p95 ms',bursts[28]].join(' '));
            for(const pose of [1100,9800,41000]){
              resetActivity();motionClock=pose;clock+=1000;addPulse(1.2);clock+=115;lastFrame=0;frame(clock);
              images.push([mode+'-levels-'+pose,canvas.toDataURL('image/png').split(',')[1]]);
            }
          }
          return [samples.join(' | '),images];
        })()
        """) { result, error in
            if let result = result as? [Any], let stats = result[0] as? String, let images=result[1] as? [[String]] { do {for pair in images {try Data(base64Encoded:pair[1])!.write(to:URL(fileURLWithPath:pair[0]+".png"))};print(stats);exit(0)} catch {print(error);exit(1)} }
            print(String(describing: error))
            exit(1)
        }
    }
}
let benchmark = Benchmark()
view.navigationDelegate = benchmark
let html = try String(contentsOfFile: CommandLine.arguments.count>1 ? CommandLine.arguments[1]:"index.html", encoding: .utf8)
view.loadHTMLString(html.replacingOccurrences(of: "\ntick();", with: ""), baseURL: nil)
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(2) }
app.run()
