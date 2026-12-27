"""Synthetic native prompt/output timing metadata; no inference or real provider."""
import importlib.util
import json
from pathlib import Path
spec=importlib.util.spec_from_file_location("monitor",Path(__file__).with_name("gemma-monitor.py"))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
model="fixture:1"
mon=m.Monitor(model)
keys=("prompt_eval","prompt_rate","eval","rate")
def result(endpoint,payload,ok=True,intermediate=None):
    rid=mon.begin(model,endpoint,"fixture")
    if intermediate is not None:mon.inspect(rid,intermediate)
    mon.inspect(rid,payload,final=True)
    active=mon.state()["active"][0]
    assert all(active[k] is None for k in keys) and "_final_usage" not in active,active
    mon.end(rid,ok)
    row=mon.state()["recent"][0]
    assert "SYNTHETIC_SENTINEL" not in json.dumps(mon.state())
    return row
def phases(row):return tuple(row[k] for k in keys)
good={"model":model,"done":True,"prompt_eval_count":300,"prompt_eval_duration":2_000_000_000,"eval_count":40,"eval_duration":1_000_000_000,"response":"SYNTHETIC_SENTINEL"}
for endpoint in ("/api/chat","/api/generate"):
    row=result(endpoint,good);assert phases(row)==(2,150,1,40) and row["input"]==300 and row["output"]==40
    row=result(endpoint,{**good,"prompt_eval_count":0,"eval_count":0});assert phases(row)==(2,0,1,0)
    row=result(endpoint,{**good,"prompt_eval_duration":None});assert phases(row)==(None,None,1,40)
    row=result(endpoint,{**good,"prompt_eval_count":None,"usage":{"prompt_tokens":300}});assert phases(row)==(2,None,1,40) and row["input"]==300
    row=result(endpoint,{**good,"eval_count":None,"usage":{"completion_tokens":40}});assert phases(row)==(2,150,1,None) and row["output"]==40
    for malformed in (0,-1,True,1.0,"1",float("nan"),float("inf"),10**19):
        row=result(endpoint,{**good,"prompt_eval_duration":malformed,"eval_duration":malformed})
        assert phases(row)==(None,None,None,None),row
    row=result(endpoint,{"model":model,"done":True},intermediate={**good,"done":False})
    assert phases(row)==(None,None,None,None)
    assert phases(result(endpoint,good,ok=False))==(None,None,None,None)
    assert phases(result(endpoint,{**good,"model":"other:1"}))==(None,None,None,None)
    assert phases(result(endpoint,{**good,"error":"SYNTHETIC_SENTINEL"}))==(None,None,None,None)
# Nonstandard timing extensions on compatible routes are not authoritative native phases.
for endpoint in ("/v1/chat/completions","/v1/completions","/v1/responses"):
    payload={**good,"type":"response.completed"} if endpoint=="/v1/responses" else {**good,"choices":[]}
    row=result(endpoint,payload);assert row["input"]==300 and row["output"]==40 and phases(row)==(None,None,None,None)
# Per-model in-memory metadata handoff retains the phase numbers from a valid completion.
row=result("/api/chat",good);snapshot=mon.state()
restored=m.Monitor(model);restored.restore_metadata(snapshot)
assert phases(restored.state()["recent"][0])==(2,150,1,40)
print("PASS native final prompt/output durations and rates; active, malformed, partial, zero, compatible, mismatch, failed and isolated metadata restore.")
