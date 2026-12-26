import AppKit
import WebKit

// Exercise the app's actual canvas renderer without Ollama or live telemetry.
let app = NSApplication.shared
let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1340, height: 900))
final class Benchmark: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript("""
        (() => {
          const images=[],stats=[];let clock=15000;performance.now=()=>clock;
          const state={connected:true,model_ready:true,identity_verified:true,loaded_available:true,active:[],recent:[],loaded:[],runner:{available:true,found:false,cpu:null,active:false}};
          for(const mode of ['jarvis','ultron']){
            setMode(mode,false);resetView();resetActivity();motionClock=900;ambientRandom=random(6103);
            const rnd=random(9102);let fixed=[];
            for(let i=0;i<150&&!fixed.length;i++){const candidate=chooseRoute(geom,rnd,false);if(candidate.length>=18&&candidate.length<=64)fixed=candidate;}
            if(!fixed.length)throw Error('no fixture route '+mode);
            confirmAmbient(state,clock);ambientNext=clock;const original=chooseRoute;chooseRoute=()=>fixed;ambientFlash(clock);chooseRoute=original;
            const signal=ambientSignal;if(!signal)throw Error('ambient missing');
            clock=signal.start+100;modeSince=clock-1000;confirmAmbient(state,clock);
            function draw(){lastFrame=0;frame(clock);return ctx.getImageData(0,0,canvas.width,canvas.height).data;}
            function save(label){const out=document.createElement('canvas');out.width=canvas.width;out.height=canvas.height;const c=out.getContext('2d');c.fillStyle='#050a10';c.fillRect(0,0,out.width,out.height);c.drawImage(canvas,0,0);images.push([mode+'-'+label,out.toDataURL('image/png').split(',')[1]]);}
            ambientSignal=null;const idle=draw();save('idle');
            ambientSignal=signal;const flash=draw();save('ambient');
            ambientSignal=null;clearAmbient();trackSignals=[];scheduleTrack(fixed,clock-18,random(81),true);const live=draw();save('active');
            const fit=brainFit(viewW,viewH),r=fit.scale*canvasScale,x0=fit.cx*canvasScale,y0=fit.cy*canvasScale,w=canvas.width;
            let count=0,baseSum=0,peak=0,lit=0,litSum=0,liveLit=0,liveSum=0;
            function lum(data,i){const alpha=data[i+3]/255;return (.2126*data[i]+.7152*data[i+1]+.0722*data[i+2])*alpha+8*(1-alpha);}
            for(let i=0;i<idle.length;i+=4){const x=i/4%w,y=Math.floor(i/4/w);if(Math.hypot(x-x0,y-y0)>r)continue;
              count++;const base=lum(idle,i),delta=lum(flash,i)-base,dLive=lum(live,i)-base;baseSum+=base;peak=Math.max(peak,delta);
              if(delta>8){lit++;litSum+=delta;}if(dLive>8){liveLit++;liveSum+=dLive;}
            }
            stats.push([mode,'hops',fixed.length,'idle mean luma',(baseSum/count).toFixed(2),'ambient bright px',lit,'ambient mean lift',(litSum/Math.max(1,lit)).toFixed(1),'ambient max lift',peak.toFixed(1),'active bright px',liveLit,'active mean lift',(liveSum/Math.max(1,liveLit)).toFixed(1)].join(' '));
          }
          return [stats.join(' | '),images];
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
