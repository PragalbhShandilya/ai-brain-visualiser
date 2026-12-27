import Foundation
import JavaScriptCore
let source = try String(contentsOfFile:"index.html",encoding:.utf8)
let start=source.range(of:"let llamaTimer=")!.lowerBound
let end=source.range(of:"async function pollLlamaMetrics",range:start..<source.endIndex)!.lowerBound
let js=JSContext()!
js.exceptionHandler={_,e in print("FAIL",e?.toString() ?? "");exit(1)}
js.evaluateScript("""
const values={};function set(k,v){values[k]=v}
let otherDiscoveryEpoch=0,ownInstance='test',renderVisible=true,visualSource='ollama',llamaVisualSnapshot=null,llamaVisualPhase='Unavailable';
function el(k){return {value:'llamacpp',addEventListener(){}}}
function clearTimeout(t){};function pollLlamaMetrics(o,e){}
// This extracted unit isolates counter projection; full chart hooks tested
// independently in test_session_charts.swift and native WebKit.
let secondaryWindow=true,historyLlamaGap=false,historyPaintBucket=0,historyLlamaPaintBucket=0;
function historyObserveLlama(){};function historyResetLlama(){}
""")
js.evaluateScript(String(source[start..<end]))
js.evaluateScript("""
function assert(cond,msg){if(!cond)throw Error(msg)}
function r(i,o,a=1,q=0){return {processed_input:i,processed_output:o,active_requests:a,queued_requests:q}}
assert(projectLlamaMetrics(r(100,30),1000)&&values.llamaIn==='—'&&values.llamaOut==='—','baseline unknown');
assert(projectLlamaMetrics(r(100,30,0,0),1500)&&values.llamaIn==='0'&&values.llamaOut==='0','adjacent genuine idle zero');
assert(projectLlamaMetrics(r(110,32),2000)&&values.llamaIn==='10'&&values.llamaOut==='2','deltas');
assert(projectLlamaMetrics(r(110,32,0,0),3000)&&values.llamaRequests==='0 / 0','actual idle');
assert(projectLlamaMetrics(r(120,33),11000)&&values.llamaIn==='—','gap baseline unknown');
assert(projectLlamaMetrics(r(2,1),12000)&&values.llamaOut==='—','reset baseline unknown');
assert(!projectLlamaMetrics(r(2.5,2),13000)&&values.llamaIn==='—','malformed unknown');
assert(projectLlamaMetrics(r(500,100),14000)&&values.llamaOut==='—','recover baseline unknown');
llamaTracking=true;updateLlamaVisibility(false);
assert(values.llamaIn==='—'&&llamaBaseline===null,'hidden clears stale values');
""")
print("PASS llama UI counter baseline/delta/reset/gap/idle/unknown/hidden")
