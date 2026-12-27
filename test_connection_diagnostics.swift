import Foundation
import JavaScriptCore
let s=try String(contentsOfFile:"index.html",encoding:.utf8)
let a=s.range(of:"function ollamaConnectionDiagnostic(")!.lowerBound
let b=s.range(of:"async function pollLlamaMetrics",range:a..<s.endIndex)!.lowerBound
let js=JSContext()!
js.exceptionHandler={_,e in print("FAIL",e?.toString() ?? "");exit(1)}
js.evaluateScript(String(s[a..<b]))
js.evaluateScript("""
function check(v,m){if(!v)throw Error(m)}
const base={connected:true,discovery_available:true,installed_models:[{name:'fixture'}],loaded_available:true,model_ready:true,identity_verified:true,active:[],loaded:[],runner:{available:false,found:false,active:false}};
function o(extra,code,includes){const r=ollamaConnectionDiagnostic({...base,...extra});check(r.code===code&&(!includes||r.message.includes(includes)),JSON.stringify(r))}
o({connected:false},'offline');
o({connected:false,health_age:10},'stale');
o({discovery_available:false},'inventory_unknown');
o({installed_models:[],excluded_models:2},'no_confirmed_models','2 cloud/unknown excluded');
o({loaded_available:false},'load_unknown','routing disabled');
o({model_ready:false},'select_model');
o({loaded:[{}]},'loaded','activity unknown');
o({loaded:[{}],runner:{available:true,found:true,active:false}},'loaded','activity not observed');
o({},'not_loaded','not loaded (reported)');
o({runner:{active:true}},'runner_active','activity only');
o({active:[{model_match:false}]},'mismatch','counts excluded');
o({active:[{model_match:true,fragments:2,progress_age:4}]},'waiting');
o({active:[{model_match:true,fragments:2,progress_age:.1}]},'streaming');
o({identity_verified:false},'not_loaded','identity unverified');
check(ollamaConnectionDiagnostic(null).code==='unknown','missing monitor');
function r(response,result,kind,code,contains){const x=runtimeConnectionDiagnostic(response,result,kind);check(x.code===code&&(!contains||x.message.includes(contains)),JSON.stringify(x));check(!x.message.includes('SYNTHETIC_SECRET'),'raw error leak')}
const ok={ok:true,status:200};
r(null,null,'lmstudio','monitor_unknown');
r({ok:false,status:400},{error:'SYNTHETIC_SECRET'},'lmstudio','invalid_origin');
r({ok:false,status:403},{},'mlx-lm','control_denied');
r({ok:false,status:409},{},'llamacpp','busy');
r(ok,{reason:'http_401'},'lmstudio','auth_required');
r(ok,{reason:'http_403'},'mlx-lm','auth_required');
r(ok,{reason:'http_302'},'lmstudio','redirect');
r(ok,{reason:'http_404'},'llamacpp','endpoint_unsupported','/metrics');
r(ok,{reason:'http_400'},'llamacpp','provider_rejected','router');
r(ok,{reason:'timeout'},'lmstudio','timeout');
r(ok,{reason:'transport',connected:false},'lmstudio','transport','already running');
r(ok,{reason:'transport',connected:true},'lmstudio','transport','interrupted');
for(const reason of ['invalid_encoding','invalid_size','invalid_inventory'])r(ok,{reason},'lmstudio','invalid_response','unknown');
r(ok,{discovery_available:true,models:[],excluded_models:4},'lmstudio','empty','4 excluded');
r(ok,{discovery_available:true,models:[{}]},'mlx-lm','advertised','activity unverified');
r(ok,{metrics_available:true},'llamacpp','metrics','aggregate only');
r(ok,{metrics_available:false,reason:'SYNTHETIC_SECRET'},'llamacpp','unknown','unknown');
""")
print("PASS diagnostics classify stale/unknown/loaded-not-active, provider transport/auth/redirect/timeout/invalid/empty and known metrics without additional network or raw errors")
