import Foundation
import JavaScriptCore
let source=try String(contentsOfFile:"index.html",encoding:.utf8)
let start=source.range(of:"function requestCount(")!.lowerBound
let end=source.range(of:"function projectWindowFocus",range:start..<source.endIndex)!.lowerBound
let js=JSContext()!
js.exceptionHandler={_,error in print("FAIL",error?.toString() ?? "");exit(1)}
js.evaluateScript(String(source[start..<end]))
js.evaluateScript("""
function assert(v,n){if(!v)throw Error(n)}
const row=(input,output,status="complete",model_match=true,client="Responses API",endpoint="/v1/responses")=>({input,output,status,model_match,client,endpoint});
let r=responsesUsageForView({recent:[row(0,null),row(null,0),row(7,8,"error / disconnected"),row(10,10,"complete",false),row(5,5,"complete",true,"Codex","/api/chat")]});
assert(r.input===0&&r.output===0&&r.input_reports===1&&r.output_reports===1&&r.completed===2&&r.partial,"zero is report; failed/mismatch excluded");
r=responsesUsageForView({recent:[row(null,null)]});
assert(r.input_reports===0&&r.output_reports===0,"missing is not reported zero");
const aggregate={input:12,output:3,input_reports:3,output_reports:3,partial:false};
assert(responsesUsageForView({response_usage:aggregate})===aggregate,"aggregate authoritative");
assert(responseCoverageSuffix(r)===" · reports 0/1 in, 0/1 out","no reported fields coverage");
assert(responseCoverageSuffix({completed:3,input_reports:2,output_reports:1})===" · reports 2/3 in, 1/3 out","partial coverage");
assert(responseCoverageSuffix({completed:3,input_reports:3,output_reports:3})===""&&responseCoverageSuffix(aggregate)===""&&responseCoverageSuffix({completed:1,input_reports:2,output_reports:1})==="","full, unknown, invalid coverage not repeated");
assert(clientName(row(0,0))==="Responses API"&&clientName(row(0,0,"complete",true,"Codex"))==="Codex (reported)","client not inferred from endpoint");
assert(clientName({endpoint:"/v1/responses"})==="—","unknown caller not Codex");
""")
print("PASS Responses aggregate and distinct caller labels, true zero vs unknown, filtered partial history")
