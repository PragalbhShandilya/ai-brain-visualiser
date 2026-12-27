import AppKit
import WebKit
let app=NSApplication.shared
let source=try String(contentsOfFile:"index.html",encoding:.utf8).replacingOccurrences(of:"\ntick();",with:"")
let views=(0..<3).map{i -> WKWebView in let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent();let view=WKWebView(frame:NSRect(x:0,y:0,width:i==1 ? 960 : 480,height:i==1 ? 1120 : 560),configuration:c);if i==1{view.pageZoom=2.0};return view}
final class Gate:NSObject,WKNavigationDelegate{
 var ready=0
 func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){ready+=1;if ready==views.count{run()}}
 func step(_ view:WKWebView,_ code:String,_ name:String,_ done:@escaping ()->Void){
  view.callAsyncJavaScript(code,arguments:[:],in:nil,in:.page){result in switch result{case .success:done();case .failure(let e):print("FAIL "+name+" "+String(describing:e));exit(1)}}
 }
 func run(){
 let setup="""
 window.check=(condition,message)=>{if(!condition)throw Error(message)};
 window.calls=[];window.fetch=async(url,opts)=>{calls.push([url,opts?.method||'GET']);return {ok:true,json:async()=>({discovery_available:true,models:[{id:'advertised-fixture'}],excluded_models:0})}};
 window.state={version:'gemma-native-1',provider:'ollama',instance_id:'fixture',selection_epoch:1,activity_revision:0,model:'fixture',model_ready:false,identity_verified:false,health_age:null,connected:false,bridge:true,discovery_available:false,loaded_available:false,installed_models:[],loaded:[],active:[],recent:[],requests:0,finished:0,failed:0,fragments:0,total_input:0,total_output:0,input_reports:0,output_reports:0,cached_reports:0,counts_missing:0,runner:{available:true,found:false,active:false,cpu:0,samples:0,observed_seconds:0}};
 window.storageKeys=()=>{try{return Object.keys(localStorage).sort().join('|')}catch{return "unavailable"}};window.localKeys=storageKeys();
 render(state);check(el('guidedSetup').hidden&&calls.length===0,'initial unknown auto-opened or probed');
 return true;
 """
 step(views[0],setup,"offline initial"){
 self.step(views[1],setup,"ready initial"){
 self.step(views[2],setup,"secondary initial"){
 self.step(views[0],"""
  state.health_age=0;render(state);check(!el('guidedSetup').hidden&&el('guidedSetupToggle').getAttribute('aria-expanded')==='true','offline guide not offered');
  check(el('guidedRuntimeState').textContent.includes('No response')&&!el('guidedRuntimeState').textContent.includes('not installed'),'offline assumed install');
  setNativeRuntimePresence({ollama:{installed:true,running:true},lmstudio:{installed:false,running:null}});check(el('guidedPresenceNote').textContent.includes('Ollama app running')&&!el('guidedPresenceNote').textContent.includes('LM Studio')&&calls.length===0,'native presence fabricated absence or probe');
  const guide=el('guidedSetup');await new Promise(r=>setTimeout(r,20));
  check(guide.scrollWidth<=guide.clientWidth+2,'compact guide overflow');
  el('guidedOtherRuntime').click();check(document.activeElement===el('inventoryKind'),'CTA did not focus existing runtime');
  check(calls.length===0,'CTA queried runtime');
  el('inventoryOrigin').value='http://127.0.0.1:1234';el('inventoryKind').value='mlx-lm';el('inventoryKind').dispatchEvent(new Event('change'));
  check(el('inventoryOrigin').value==='http://127.0.0.1:1234'&&el('inventoryOrigin').placeholder.includes('8080'),'changed user-entered origin or missing hint');
  check(calls.length===0,'provider selection queried runtime');
  el('inventoryQuery').click();await new Promise(r=>setTimeout(r,40));
  check(calls.length===1&&calls[0][0]==='/monitor/experimental-inventory'&&calls[0][1]==='POST','explicit discovery not one existing request');
  check(el('inventoryStatus').textContent.includes('advertised')&&!el('guidedUsageState').textContent.includes('received'),'advertisement treated as usage');
  el('guidedSetupToggle').click();check(guide.hidden,'dismiss failed');render(state);check(guide.hidden,'dismissed reopened');
  check(storageKeys()===localKeys,'setup persisted preference');
  return true;
 ""","offline guide and one explicit discovery"){
 self.step(views[1],"""
  Object.assign(state,{health_age:0,connected:true,discovery_available:true,loaded_available:true,model_ready:true,identity_verified:true,installed_models:[{name:'fixture',loaded:false}]});
  render(state);check(el('guidedSetup').hidden&&calls.length===0,'ready auto-opened or queried');
  el('guidedSetupToggle').focus();check(document.activeElement===el('guidedSetupToggle'),'setup button not focusable');
  el('guidedSetupToggle').click();check(!el('guidedSetup').hidden&&!el('guidedOllamaSteps').hidden,'explicit ready guide');
  check(el('guidedModelState').textContent.includes('Confirmed local')&&el('guidedUsageState').textContent.includes('optional'),'ready history misrepresented');
  el('guidedOllamaSteps').click();check(document.activeElement===el('connectDetailsTitle')&&calls.length===0,'connection steps altered route');
  state.input_reports=1;render(state);check(el('guidedUsageState').textContent.includes('Reported token totals'),'reported usage state missing');
  state.connected=false;state.model_ready=false;render(state);check(el('guidedRuntimeState').textContent.includes('No response'),'disconnect stale');
  monitorDisconnected();check(el('guidedRuntimeState').textContent.includes('unavailable'),'monitor disconnect not distinguished');
  check(calls.length===0&&storageKeys()===localKeys,'guide wrote or probed');
  Object.assign(state,{health_age:0,connected:true,discovery_available:true,loaded_available:true,model_ready:true,identity_verified:true,installed_models:[{name:'fixture',loaded:false}]});render(state);
  el('tourHelp').click();el('guidedSetupToggle').click();check(el('modelSelect').getAttribute('data-tour-target')==='yes','ready model picker not highlighted');
  check(innerWidth>=470&&innerWidth<=490,'200% zoom CSS width unexpected: '+innerWidth);
  const coach=el('quickTour').getBoundingClientRect(),model=el('modelSelect').getBoundingClientRect();
  check(coach.left>=0&&coach.right<=innerWidth+1&&coach.top>=0&&coach.bottom<=innerHeight+1&&coach.right<model.left,'200% coachmark viewport or target overlap');

  el('tourNext').click();check(!el('copyOllamaCmd').disabled&&!el('copyCodexCmd').disabled,'ready commands unavailable');
  const copied=[];Object.defineProperty(navigator,'clipboard',{configurable:true,value:{writeText:async text=>{copied.push(text)}}});
  check(copied.length===0&&calls.length===0,'guide copied or queried automatically');
  const command=el('ollamaCmd').textContent;el('copyOllamaCmd').click();await new Promise(r=>setTimeout(r,25));
  check(copied.length===1&&copied[0]===command&&command.includes('ollama run fixture')&&el('commandCopyStatus').textContent.includes('Copied'),'user Copy did not copy exact shown command');
  check(calls.length===0,'Copy sent a request');el('tourSkip').click();check(el('quickTour').hidden&&!document.querySelector('[data-tour-target]'),'tutorial did not clear highlights');
  const ownNative={id:1,endpoint:'/api/chat',model:'fixture',model_match:true,status:'complete',input:12,output:4,prompt_eval:2,prompt_rate:6,eval:1,rate:4,elapsed:3};
  Object.assign(state,{finished:1,requests:1,input_reports:1,output_reports:1,total_input:12,total_output:4,recent:[ownNative]});render(state);
  check(el('guidedUsageState').textContent.includes('usage verified')&&el('promptRate').textContent==='6.0'&&el('generationRate').textContent==='4.0','native completed report confirmation missing');
  state.recent=[{...ownNative,endpoint:'/v1/chat/completions',prompt_eval:null,prompt_rate:null,eval:null,rate:null}];render(state);
  check(el('guidedUsageState').textContent.includes('usage verified')&&el('promptRate').textContent==='—'&&el('generationRate').textContent==='—','compatible count verification falsely filled native timing');
  Object.assign(state,{finished:0,input_reports:0,output_reports:0,total_input:0,total_output:0,recent:[],runner:{...state.runner,active:true}});render(state);
  check(el('guidedUsageState').textContent.includes('Activity observed')&&!el('guidedUsageState').textContent.includes('verified'),'runner activity mistaken for completed token report');


  return true;
 ""","ready optional guide and connection shortcut"){
 self.step(views[2],"""
  state.health_age=0;render(state);check(secondaryWindow&&el('guidedSetupToggle').hidden&&el('guidedSetup').hidden&&el('tourHelp').hidden&&el('tourOffer').hidden&&calls.length===0,'secondary onboarding leaked');
  return true;
 ""","secondary hidden"){
  print("PASS actual 480×560 offscreen WebKit: first definitive no-runtime offer, ready optional guide, accessible navigation, compact width, no calls until one explicit existing discovery, no route/start/download/persist, truthful status, independent secondary view.");exit(0)
 }}}}}}
 }
}
let gate=Gate()
for (i,view) in views.enumerated(){view.navigationDelegate=gate;let html=i<2 ? source : source.replacingOccurrences(of:"const secondaryWindow=/(?:^|[?&])view=secondary(?:&|$)/.test(String(location.search||\"\"));",with:"const secondaryWindow=true;");view.loadHTMLString(html,baseURL:nil)}
DispatchQueue.main.asyncAfter(deadline:.now()+45){exit(2)}
app.run()
