#!/usr/bin/env python3
"""Exercise actual native export whitelist/atomic-save policy in disposable synthetic fixtures."""
import pathlib
import subprocess
import tempfile
source=pathlib.Path("Observatory.swift").read_text()
policy=source[source.index("enum SessionSummaryExport {"):source.index("// End session summary export policy.")]
tests=r'''
let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let outfile=directory.appendingPathComponent("fixture.json")
let unknown=NSNull()
let ollama:[String:Any]=[
    "scope":"selected_ollama_session","coverage":"successful_routed_final_reports_only","provider_connected":true,
    "requests_started":4,"requests_completed":2,"requests_failed":1,"requests_active":1,"completed_missing_counts":1,
    "input_reports":2,"output_reports":1,"cached_input_reports":0,"input_tokens_reported":0,"output_tokens_reported":9,"cached_input_tokens_reported":unknown
]
let llama:[String:Any]=["scope":"server_aggregate_since_fresh_baseline","processed_input_excluding_cached":11,"processed_output":7,"active_requests":0,"queued_requests":2]
let obj:[String:Any]=["schema_version":1,"ollama":ollama,"llama_cpp":llama]
func text(_ object:[String:Any])->String { String(data:try! JSONSerialization.data(withJSONObject:object),encoding:.utf8)! }
func verify(_ object:[String:Any])->Data? { SessionSummaryExport.sanitized(text(object)) }
func reject(_ object:[String:Any]) { precondition(verify(object)==nil) }
let data=verify(obj)!
let exported=try JSONSerialization.jsonObject(with:data) as! [String:Any]
let exportedOllama=exported["ollama"] as! [String:Any],exportedLlama=exported["llama_cpp"] as! [String:Any]
precondition(exportedOllama["input_tokens_reported"] as? Int==0 && exportedOllama["cached_input_tokens_reported"] is NSNull)
precondition(exportedLlama["processed_input_excluding_cached"] as? Int==11 && exportedLlama["active_requests"] as? Int==0)
precondition(Set(exportedOllama.keys)==Set(ollama.keys) && Set(exportedLlama.keys)==Set(llama.keys))
var bad=obj
for forbidden in ["model","digest","request_id","endpoint","prompt","response","reasoning","user_agent","path","credential","origin"] {
    bad=obj;bad[forbidden]="SYNTHETIC_SECRET";reject(bad)
    var nested=ollama;nested[forbidden]="SYNTHETIC_SECRET";bad=obj;bad["ollama"]=nested;reject(bad)
    var server=llama;server[forbidden]="SYNTHETIC_SECRET";bad=obj;bad["llama_cpp"]=server;reject(bad)
}
for value:Any in [-1,1.1,true,"1",9_007_199_254_740_992] {var nested=ollama;nested["input_tokens_reported"]=value;bad=obj;bad["ollama"]=nested;reject(bad)}
for pair:(String,Any) in [("input_reports",3),("requests_started",5),("completed_missing_counts",0),("cached_input_tokens_reported",0),("provider_connected",1),("output_tokens_reported",unknown),("scope","all_sessions")] {
    var nested=ollama;nested[pair.0]=pair.1;bad=obj;bad["ollama"]=nested;reject(bad)
}
bad=obj;bad["schema_version"]=true;reject(bad)
bad=obj;bad["schema_version"]=2;reject(bad)
bad=obj;bad["ollama"]=[];reject(bad)
bad=obj;bad["ollama"]=unknown;bad["llama_cpp"]=unknown;reject(bad)
bad=obj;bad["ollama"]=unknown;precondition(verify(bad) != nil)
bad=obj;bad["llama_cpp"]=unknown;precondition(verify(bad) != nil)
var baseline=llama;baseline["processed_input_excluding_cached"]=unknown;baseline["processed_output"]=unknown;bad=obj;bad["llama_cpp"]=baseline;precondition(verify(bad) != nil)
baseline["processed_output"]=0;bad["llama_cpp"]=baseline;reject(bad)
precondition(SessionSummaryExport.sanitized(String(repeating:"x",count:4097))==nil)
precondition(SessionSummaryExport.sanitized("{\"schema_version\":1,\"ollama\":NaN,\"llama_cpp\":null}")==nil)
let fm=FileManager.default
precondition(!(try! SessionSummaryExport.writeIfConfirmed(data,to:outfile,confirmed:false)))
precondition(!fm.fileExists(atPath:outfile.path))
precondition(!(try! SessionSummaryExport.writeIfConfirmed(data,to:directory.appendingPathComponent("fixture.txt"),confirmed:true)))
precondition(!(try! SessionSummaryExport.writeIfConfirmed(data,to:URL(string:"https://example.invalid/fixture.json"),confirmed:true)))
precondition(!(try! SessionSummaryExport.writeIfConfirmed(Data("not summary".utf8),to:outfile,confirmed:true)))
precondition(!fm.fileExists(atPath:outfile.path))
precondition(try! SessionSummaryExport.writeIfConfirmed(data,to:outfile,confirmed:true))
let first=try Data(contentsOf:outfile)
precondition(first==data)
precondition(!(try! SessionSummaryExport.writeIfConfirmed(data,to:outfile,confirmed:false)))
precondition(try! Data(contentsOf:outfile)==first)
print("PASS native exact allowlist, true zero/unknown, partial reports, separate source counts, invalid and secret fields rejected, cancel/no write, confirmed disposable JSON only.")
'''
with tempfile.TemporaryDirectory(prefix="ai-brain-export-fixture-") as temp:
    path=pathlib.Path(temp)/"main.swift"
    path.write_text("import Foundation\nimport CoreFoundation\n"+policy+"\n"+tests)
    subprocess.run(["/usr/bin/xcrun","swift",str(path),temp],check=True,timeout=45)
