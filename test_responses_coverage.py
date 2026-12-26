"""Caller labels are self-reported; Responses usage is endpoint-wide."""
import importlib.util,json
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py");m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
mon=m.Monitor("fixture:1")
for ua,expected,usage in [
    ("codex_cli_rs/1.0 (fixture OS)","Codex",dict(input_tokens=9,output_tokens=2)),
    ("generic-client/1.0","Responses API",dict(input_tokens=3,output_tokens=1)),
    ("not-codex/1.0","Responses API",dict(input_tokens=0,output_tokens=0)),
    ("","Responses API",{}),
]:
    client=m.reported_client("/v1/responses",ua,None);assert client==expected
    rid=mon.begin("fixture:1","/v1/responses",client)
    mon.inspect(rid,{"type":"response.completed","response":{"model":"fixture:1","usage":usage}})
    mon.end(rid,True)
r=mon.state();u=r["response_usage"]
assert (u["input"],u["output"],u["input_reports"],u["output_reports"],u["completed"])==(12,3,3,3,4)
assert [row["client"] for row in r["recent"]]==["Responses API","Responses API","Responses API","Codex"]
assert "fixture OS" not in json.dumps(r)
mon.runner_sample(True,20,.5)
assert mon.state()["response_usage"]==u
assert m.reported_client("/v1/chat/completions","codex_cli_rs/1.0",None)=="Codex"
print("PASS Responses counts include all compatible clients, zero and missing distinct, direct runner not tokens, no raw UA")
