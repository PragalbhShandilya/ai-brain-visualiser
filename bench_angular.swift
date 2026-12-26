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
          for(const mode of ['jarvis','ultron']){
            setMode(mode,false);resetView();resetActivity();const rnd=random(8412),times=[],hops=[],lengths=[],turns=[],turnAngle=[],bursts=[];
            for(let i=0;i<150;i++){
              const start=timer(),path=chooseRoute(geom,rnd,i%2===0);times.push(timer()-start);if(!path.length)continue;
              hops.push(path.length);lengths.push(path.reduce((a,h)=>a+h.edge.arcLength,0));
              let bend=0,total=0;for(let j=1;j<path.length;j++){
                const a=routePosition(geom,path[j-1].from),b=routePosition(geom,path[j].from),c=routePosition(geom,path[j].to),u=[b.x-a.x,b.y-a.y,b.z-a.z],v=[c.x-b.x,c.y-b.y,c.z-b.z];
                const angle=Math.acos(clamp(u.reduce((sum,x,k)=>sum+x*v[k],0)/(Math.hypot(...u)*Math.hypot(...v)),-1,1))*180/Math.PI;total+=angle;if(angle>20)bend++;
              }turns.push(bend);turnAngle.push(total);
            }
            for(let i=0;i<30;i++){clock+=250;const start=timer();addPulse(1.4);bursts.push(timer()-start);}
            times.sort((a,b)=>a-b);bursts.sort((a,b)=>a-b);
            samples.push([mode,'edges',geom.edges.length,'routes',hops.length,'median hops',m(hops),'median arclength',m(lengths).toFixed(3),'median turns>20°',m(turns),'median accumulated bend degrees',m(turnAngle).toFixed(0),'route p95 ms',times[142],'burst p95 ms',bursts[28]].join(' '));
            resetActivity();motionClock=900;clock+=1000;addPulse(1.2);clock+=115;lastFrame=0;frame(clock);images.push([mode+'-network',canvas.toDataURL('image/png').split(',')[1]]);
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
