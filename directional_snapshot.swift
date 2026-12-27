import AppKit
import WebKit
let app=NSApplication.shared
let config=WKWebViewConfiguration();config.websiteDataStore = .nonPersistent()
let view=WKWebView(frame:NSRect(x:0,y:0,width:1340,height:900),configuration:config)
let filename=CommandLine.arguments.count>1 ? CommandLine.arguments[1] : "index.html"
let prefix=CommandLine.arguments.count>2 ? CommandLine.arguments[2] : "candidate"
let html=try String(contentsOfFile:filename,encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
final class Gate:NSObject,WKNavigationDelegate{
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
  view.callAsyncJavaScript("""
   if(frameHandle!==null)cancelAnimationFrame(frameHandle);frameHandle=null;window.requestAnimationFrame=()=>0;window.cancelAnimationFrame=()=>{};
   const dpr=window.devicePixelRatio||1;canvas.style.width=(1340/dpr)+'px';canvas.style.height=(900/dpr)+'px';adjust();
   let clock=12000;performance.now=()=>clock;const output=[];
   function capture(mode,label,age,path,signal){
    lastFrame=0;modeSince=clock-500;lastOrbitInput=clock+1e6;frameHandle=null;
    const actual=collectPathFlashes(clock),edges=path.filter(h=>actual.edgePower.has(h.edge));
    if(signal&&signal.travel&&label!=='settled'){
     for(let i=0;i<path.length;i++)if(actual.edgePower.has(path[i].edge)&&age<signal.lengths[i]/signal.total*signal.travel)throw Error('early future edge '+i);
    }
    frame(clock);
    output.push({mode,label,age,edges:edges.length,total:path.length,first:edges.length?path.indexOf(edges[0]):-1,last:edges.length?path.indexOf(edges.at(-1)):-1,nodes:actual.nodePower.size,graphNodes:geom.points.length,graphEdges:geom.edges.length,cross:path.filter(h=>h.edge.crossLevel).length,png:canvas.toDataURL('image/png').split(',')[1]});
   }
   for(const mode of ['jarvis','ultron']){
    setMode(mode,false);resetActivity();resetView();orientation=qNorm(qMul(qAxis([0,1,0],.64),qAxis([1,0,0],-.30)));
    motionClock=4000;refreshJarvisBridges(geom,motionClock);targetEnergy=visualEnergy=0;angularVelocity=[0,0,0];clock+=2000;
    capture(mode,'idle',0,[],null);
    const rng=random(7423);let path=[];
    for(let i=0;i<40;i++){path=chooseRoute(geom,rng,true);if(path.length>=12&&(mode!=='jarvis'||path.some(h=>h.edge.crossLevel)))break;}
    if(path.length<12)throw Error('No path');
    const start=clock+200;scheduleTrack(path,start,rng,true);const signal=trackSignals.at(-1);signal.forks=[];
    const travel=signal.travel||signal.life*.7;
    for(const [label,age] of [['early',travel*.08],['mid',travel*.48],['late',travel*.92],['settled',signal.life+200]]){
     clock=start+age;capture(mode,label,age,path,signal);
    }
   }
   return output;
  """,arguments:[:],in:nil,in:.page){result in
   switch result{case .success(let value):
    do{guard let list=value as? [[String:Any]] else{throw NSError(domain:"fixture",code:1)};var rows=[[String:Any]]()
     for var row in list {let name="\(prefix)-\(row["mode"]!)-\(row["label"]!).png";try Data(base64Encoded:row.removeValue(forKey:"png") as! String)!.write(to:URL(fileURLWithPath:name));rows.append(row)}
     print(String(data:try JSONSerialization.data(withJSONObject:rows,options:[.prettyPrinted,.sortedKeys]),encoding:.utf8)!);exit(0)
    }catch{print(error);exit(1)}
   case .failure(let error):print("FAIL: "+String(describing:error));exit(1)}
  }
 }
}
let gate=Gate();view.navigationDelegate=gate;view.loadHTMLString(html,baseURL:nil)
DispatchQueue.main.asyncAfter(deadline:.now()+60){exit(2)}
app.run()
