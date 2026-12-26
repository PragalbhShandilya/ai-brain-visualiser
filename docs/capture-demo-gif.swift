import AppKit
import WebKit
import ImageIO
import UniformTypeIdentifiers
import Foundation

// Actual app HTML/canvas in an offscreen, isolated WebKit context. No model calls,
// prompt, clipboard, desktop recording, or user window. Synthetic examples only.
guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: capture index.html output.gif [jarvis|ultron] [8|10]\n",stderr)
    exit(2)
}
let source = URL(fileURLWithPath:CommandLine.arguments[1])
let output = URL(fileURLWithPath:CommandLine.arguments[2])
let mode = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "jarvis"
let fps = CommandLine.arguments.count > 4 ? Int(CommandLine.arguments[4]) ?? 10 : 10
guard ["jarvis","ultron"].contains(mode), [8,10].contains(fps) else {exit(2)}
let count = fps * 6
let width = 768
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let config = WKWebViewConfiguration()
config.websiteDataStore = .nonPersistent()
let window = NSWindow(contentRect:NSRect(x:0,y:0,width:1340,height:900),styleMask:[.titled],backing:.buffered,defer:false)
let view = WKWebView(frame:window.contentView!.bounds,configuration:config)
window.contentView=view

final class Capture:NSObject,WKNavigationDelegate {
    var index=0
    var destination:CGImageDestination!
    func fail(_ text:String) -> Never {fputs("DEMO FAIL: \(text)\n",stderr);exit(1)}
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){fail(error.localizedDescription)}
    func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
        // loadHTMLString uses about:blank. Only that initial synthetic document is allowed.
        let scheme=navigationAction.request.url?.scheme ?? ""
        decisionHandler(scheme=="about" ? .allow : .cancel)
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
        guard let d=CGImageDestinationCreateWithURL(output as CFURL,UTType.gif.identifier as CFString,count,nil) else{fail("GIF destination")}
        destination=d
        CGImageDestinationSetProperties(d,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        let setup="""
        (() => {
          let clock=12000;
          performance.now=()=>clock;
          setMode('\(mode)',false);setFullScreen(false,false);resetView();
          monitorDisconnected();
          setRenderForeground(true);
          const req={id:4,model:'qwen2.5:7b',model_match:true,endpoint:'/api/chat',client:'Local client',fragments:0,live_tokens:0,live_packets:0,elapsed:0,first:null,progress_age:0};
          const base={version:'gemma-native-1',instance_id:'demo-fixture',product_name:'AI Brain Visualiser',provider:'ollama',
           model:'qwen2.5:7b',model_ready:true,identity_verified:true,selection_epoch:1,
           installed_models:[{name:'qwen2.5:7b',loaded:true}],discovery_available:true,loaded_available:true,excluded_models:0,
           active:[],recent:[{id:3,model:'qwen2.5:7b',model_match:true,status:'complete',endpoint:'/api/chat',client:'Local client',input:354,output:92,rate:19.4,elapsed:5.5,fragments:9}],
           runner:{available:true,found:true,active:false,cpu:0,samples:2,observed_seconds:0,rss_bytes:5*1073741824},
           fragments:34,total_input:1248,total_output:486,total_cached:128,input_reports:3,output_reports:3,cached_reports:2,
           counts_missing:0,requests:3,finished:3,failed:0,connected:true,bridge:false,
           loaded:[{name:'qwen2.5:7b',vram:4000000000,size:4500000000,context:8192}],
           session_rollups:[{model:'qwen2.5:7b',input:1248,output:486,completed:3,missing:0}],
           response_usage:{input:350,output:78,input_reports:1,output_reports:1,completed:1,partial:false},
           power:{watts:21.3,source:'adapter_input',charging:false,age:0.1},
           resources:{cpu_percent:32.1,memory_used_bytes:11.3*1073741824,memory_total_bytes:16*1073741824,network_rx_bytes_s:1100,network_tx_bytes_s:600,age:.1},
           ai_power:null};
          const step=1000/(\(fps)*3);
          render(base);
          for(let j=0;j<12;j++){clock+=step;frame(clock);}
          window.demoStep=(i)=>{
            const seconds=i/\(fps);
            // Render current synthetic observations at roughly 3 samples/second,
            // rather than inventing one event per drawn frame.
            if(i%3===0 || i===0 || i===\(fps*2) || i===\(Int(Double(fps)*4.5))){
              if(seconds<1){render(base);}
              else if(seconds<2){req.elapsed=seconds-1;render({...base,active:[req],requests:4});}
              else if(seconds<4.5){
                req.elapsed=seconds-1;req.first=.6;req.fragments+=12;req.live_tokens+=10;req.live_packets++;req.progress_age=.02;
                render({...base,active:[req],requests:4,fragments:34+req.fragments,
                  runner:{...base.runner,active:true,cpu:87.4,observed_seconds:req.elapsed},
                  ai_power:{watts:7.4,baseline_samples:8,active_samples:3}});
              }else{
                const complete={...req,status:'complete',input:128,output:80,rate:19.4};
                render({...base,active:[],recent:[complete,...base.recent],requests:4,finished:4,
                  total_input:1376,total_output:566,input_reports:4,output_reports:4,fragments:34+req.fragments,
                  session_rollups:[{model:'qwen2.5:7b',input:1376,output:566,completed:4,missing:0}]});
              }
            }
            for(let j=0;j<3;j++){clock+=step;frame(clock);}
            set('statusText','DEMO · SAMPLE METRICS');
            el('statusText').style.fontSize='14px';
            return JSON.stringify({index:i,mode:visualMode,caption:el('statusText').textContent,canvasWidth:viewW,canvasHeight:viewH,network:window.demoNetworkAttempts||0});
          };
          return 'ready';
        })()
        """
        view.evaluateJavaScript(setup){[weak self] result,error in
            guard let self else{return}
            guard error==nil,result as? String=="ready" else{self.fail(String(describing:error))}
            self.next()
        }
    }
    func next(){
        if index>=count {
            guard CGImageDestinationFinalize(destination) else{fail("GIF finalization")}
            print("PASS: \(count) actual renderer frames, \(fps) fps, 6.0s, \(width) px, synthetic only.")
            exit(0)
        }
        view.evaluateJavaScript("demoStep(\(index))"){[weak self] result,error in
            guard let self else{return}
            guard error==nil,let json=result as? String,let data=json.data(using:.utf8),
                  let m=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
                  m["index"] as? Int==self.index,m["mode"] as? String==mode,
                  m["caption"] as? String=="DEMO · SAMPLE METRICS",m["network"] as? Int==0,
                  (m["canvasWidth"] as? Double ?? 0)>100,(m["canvasHeight"] as? Double ?? 0)>100 else{self.fail("invalid frame \(self.index): \(String(describing:result)) \(String(describing:error))")}
            let shot=WKSnapshotConfiguration()
            shot.rect=CGRect(x:0,y:0,width:1340,height:900)
            shot.snapshotWidth=NSNumber(value:width)
            view.takeSnapshot(with:shot){image,error in
                guard error==nil,let image,let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) else{self.fail("snapshot \(self.index): \(String(describing:error))")}
                let height=Int((Double(cg.height)*Double(width)/Double(cg.width)).rounded())
                guard cg.width>=width, height>0,
                      let rgb=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {self.fail("snapshot scale")}
                rgb.interpolationQuality = .high
                rgb.draw(cg,in:CGRect(x:0,y:0,width:width,height:height))
                guard let scaled=rgb.makeImage() else {self.fail("snapshot scaling failed")}
                let props=[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:1.0/Double(fps),kCGImagePropertyGIFUnclampedDelayTime:1.0/Double(fps)]]
                CGImageDestinationAddImage(self.destination,scaled,props as CFDictionary)
                self.index+=1
                self.next()
            }
        }
    }
}
let reader=Capture()
view.navigationDelegate=reader
var html=try String(contentsOf:source,encoding:.utf8)
guard html.contains("\ntick();"),html.contains("<script>") else {reader.fail("Unrecognized source fixture")}
html=html.replacingOccurrences(of:"\ntick();",with:"")
// Disable independent RAF scheduling and all network APIs before app code; the
// fixture calls the real frame() at deterministic clock ticks instead.
let restrictions="""
<script>
window.demoNetworkAttempts=0;
window.fetch=function(){window.demoNetworkAttempts++;return Promise.reject(Error('Network prohibited in demo'));};
window.XMLHttpRequest=function(){window.demoNetworkAttempts++;throw Error('Network prohibited in demo');};
window.WebSocket=function(){window.demoNetworkAttempts++;throw Error('Network prohibited in demo');};
window.requestAnimationFrame=function(){return 1;};
window.cancelAnimationFrame=function(){};
</script><script>
"""
html=html.replacingOccurrences(of:"<script>",with:restrictions)
view.loadHTMLString(html,baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+120){reader.fail("capture timed out")}
app.run()
