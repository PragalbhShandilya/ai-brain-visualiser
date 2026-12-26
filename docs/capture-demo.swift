import AppKit
import WebKit
import Foundation

let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let config=WKWebViewConfiguration();config.websiteDataStore = .nonPersistent()
let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1340,height:900),styleMask:[.titled],backing:.buffered,defer:false)
let view=WKWebView(frame:window.contentView!.bounds,configuration:config)
window.contentView=view
final class Capture:NSObject,WKNavigationDelegate{
    var n=0
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){next()}
    func next(){
        if n>=2{print("PASS: 2 synthetic app demo screenshots");exit(0)}
        let mode=n==0 ? "jarvis":"ultron"
        let name=n==0 ? "visualiser-demo.png":"visualiser-2-demo.png"
        let js="""
        (() => {
          let clock=12000;performance.now=()=>clock;
          setMode('\(mode)',false);setFullScreen(false,false);resetView();
          monitorDisconnected();
          const req={id:4,model:'qwen2.5:7b',model_match:true,endpoint:'/api/chat',client:'Local client',fragments:0,live_tokens:0,live_packets:0,elapsed:2.5,first:.6,progress_age:.01};
          const base={version:'gemma-native-1',instance_id:'demo-fixture',product_name:'AI Brain Visualiser',provider:'ollama',
           model:'qwen2.5:7b',model_ready:true,identity_verified:true,selection_epoch:1,
           installed_models:[{name:'qwen2.5:7b',loaded:true}],discovery_available:true,loaded_available:true,excluded_models:0,
           active:[],recent:[{id:3,model:'qwen2.5:7b',model_match:true,status:'complete',endpoint:'/api/chat',client:'Local client',input:354,output:92,rate:19.4,elapsed:5.5,fragments:9}],
           runner:{available:true,found:true,active:true,cpu:87.4,samples:2,observed_seconds:18.2,rss_bytes:5*1073741824},
           fragments:34,total_input:1248,total_output:486,total_cached:128,input_reports:3,output_reports:3,cached_reports:2,
           counts_missing:0,requests:4,finished:3,failed:0,connected:true,bridge:false,
           loaded:[{name:'qwen2.5:7b',vram:4000000000,size:4500000000,context:8192}],
           session_rollups:[{model:'qwen2.5:7b',input:1248,output:486,completed:3,missing:0}],
           response_usage:{input:350,output:78,input_reports:1,output_reports:1,completed:1,partial:false},
           power:{watts:21.3,source:'adapter_input',charging:false,age:0.1},
           resources:{cpu_percent:32.1,memory_used_bytes:11.3*1073741824,memory_total_bytes:16*1073741824,network_rx_bytes_s:1100,network_tx_bytes_s:600,age:.1},
           ai_power:{watts:7.4,baseline_samples:8,active_samples:3}};
          render(base);for(let j=0;j<12;j++){clock+=34;frame(clock);}
          render({...base,active:[req],fragments:34});
          for(let j=1;j<5;j++){req.fragments=j*9;req.live_tokens=j*10;req.live_packets=j;req.elapsed=2.5+j*.5;render({...base,active:[req],fragments:34+req.fragments});clock+=60;frame(clock);}
          set('statusText','DEMO · SAMPLE METRICS');
          if(document.querySelector('.footer')) document.querySelector('.footer').textContent='Illustrative activity · synthetic demonstration · no live data';
          frame(clock+40);
          return JSON.stringify({width:innerWidth,height:innerHeight,mode:visualMode,caption:el('statusText').textContent});
        })()
        """
        view.evaluateJavaScript(js){[weak self] result,error in
            guard let self else{return}
            guard error==nil else{print(String(describing:error));exit(1)}
            print("Synthetic fixture: \(result ?? "")")
            let snapshot=WKSnapshotConfiguration();snapshot.rect=CGRect(x:0,y:0,width:1340,height:900);snapshot.snapshotWidth=1340
            view.takeSnapshot(with:snapshot){image,error in
                guard let image, error==nil, let data=image.tiffRepresentation,
                      let rep=NSBitmapImageRep(data:data),let png=rep.representation(using:.png,properties:[:]) else{print(String(describing:error));exit(1)}
                do{try png.write(to:URL(fileURLWithPath:"docs/images/"+name))}
                catch{print(error);exit(1)}
                self.n+=1;self.next()
            }
        }
    }
}
let capture=Capture();view.navigationDelegate=capture
let html=try String(contentsOfFile:"index.html",encoding:.utf8)
view.loadHTMLString(html.replacingOccurrences(of:"\ntick();",with:""),baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+30){print("Screenshot timed out");exit(2)}
app.run()
