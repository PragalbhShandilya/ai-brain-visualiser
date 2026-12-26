"""Bounded fake-session load; no network, inference, device, or user files."""
import gc,importlib.util,json,time,tracemalloc
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py");m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
SECRET="SYNTHETIC_CONTENT_NEVER_RETAIN"
models=[{"name":f"fixture:{i}","digest":"sha256:"+str(i+1)*64,"loaded":False} for i in range(2)]
mon=m.Monitor(instance_id="fixture-owner");mon.set_health(True,[],installed=models,running_complete=True)
keys=["requests","finished","failed","total_input","total_output","total_cached","input_reports","output_reports","cached_reports","counts_missing"]
rkeys=["input","output","input_reports","output_reports","completed","failed"]
expected={x["name"]:dict.fromkeys(keys,0) for x in models}
responses={x["name"]:dict.fromkeys(rkeys,0) for x in models}
def begin(i):
 endpoint=("/api/chat","/v1/responses","/v1/chat/completions")[i%3]
 name=mon.model;rid=mon.begin_selected(name,endpoint,"Codex" if i%2 else "Local client",digest=mon.model_digest)
 assert rid is not None
 x=expected[name];x["requests"]+=1
 inp=None if i%7==0 else i%19;out=None if i%11==0 else i%13;cache=None if i%5==0 or inp is None else inp//2
 failed=i%9==0 or i%17==0
 mon.inspect(rid,{"type":"response.output_text.delta","delta":SECRET,"message":{"content":SECRET,"thinking":SECRET},"logprobs":[{"token":SECRET}]})
 if i%17==0:mon.inspect(rid,{"model":"mismatch:1","message":{"content":SECRET}})
 usage={}
 if inp is not None:usage["input_tokens"]=inp
 if out is not None:usage["output_tokens"]=out
 if cache is not None:usage["input_tokens_details"]={"cached_tokens":cache}
 if endpoint=="/api/chat":
  payload={"model":name,"done":True}
  if inp is not None:payload["prompt_eval_count"]=inp
  if out is not None:payload["eval_count"]=out
  if cache is not None:payload["prompt_eval_cached_count"]=cache
 elif endpoint=="/v1/responses":payload={"type":"response.completed","response":{"model":name,"usage":usage,"output":[SECRET]}}
 else:payload={"model":name,"usage":usage,"choices":[]}
 mon.inspect(rid,payload,final=True)
 if failed and i%17!=0:
  mon.inspect(rid,{"error":{"message":SECRET}})
 return (rid,endpoint,name,inp,out,cache,failed)
def end(req):
 rid,endpoint,name,inp,out,cache,failed=req
 x=expected[name];r=responses[name]
 mon.end(rid,True)
 if failed:
  x["failed"]+=1
  if endpoint=="/v1/responses":r["failed"]+=1
  return
 x["finished"]+=1
 if inp is None or out is None:x["counts_missing"]+=1
 for key,report,val in (("total_input","input_reports",inp),("total_output","output_reports",out),("total_cached","cached_reports",cache)):
  if val is not None:x[key]+=val;x[report]+=1
 if endpoint=="/v1/responses":
  r["completed"]+=1
  for key,val in (("input",inp),("output",out)):
   if val is not None:r[key]+=val;r[key+"_reports"]+=1
def verify(active=0):
 s=mon.state();x=expected[mon.model];r=responses[mon.model]
 assert all(s[k]==v for k,v in x.items()),(s,x)
 assert all(s["response_usage"][k]==v for k,v in r.items())
 assert len(s["active"])==active and s["finished"]+s["failed"]+active==s["requests"]
 assert len(s["recent"])<=30 and SECRET not in json.dumps(s,allow_nan=False)
 for key in ("input","output","cached"):
  assert 0<=s[key+"_reports"]<=s["finished"]
 assert s["counts_missing"]>=max(s["finished"]-s["input_reports"],s["finished"]-s["output_reports"])
 assert s["counts_missing"]<=min(s["finished"],2*s["finished"]-s["input_reports"]-s["output_reports"])
 assert all("_final_usage" not in row for row in s["active"]+s["recent"])
 return len(json.dumps(s,allow_nan=False))
tracemalloc.start();t0=time.monotonic()
measure=[]
for block in range(10):
 name=models[block%2]["name"];mon.set_health(True,[],installed=models,running_complete=True);assert mon.select_model(name)[0]==200
 for j in range(100):
  batch=[begin(block*400+j*4+k) for k in range(4)]
  if j%25==0:verify(4)
  for req in reversed(batch):end(req)
  if j%25==0:verify()
 encoded=verify();gc.collect();current,peak=tracemalloc.get_traced_memory();measure.append((block,current,encoded))
assert len(mon.sessions)<=2
for row in mon.state()["session_rollups"]:
 x=expected[row["model"]]
 assert row["completed"]==x["finished"] and row["input"]==x["total_input"] and row["output"]==x["total_output"]
assert measure[-1][1]-measure[3][1]<300_000,measure
print("PASS requests",sum(x["requests"] for x in expected.values()),"completed",sum(x["finished"] for x in expected.values()),"failed",sum(x["failed"] for x in expected.values()),"retained_bytes",measure[-1][1],"growth_after_warmup",measure[-1][1]-measure[3][1],"state_bytes",measure[-1][2],"seconds",round(time.monotonic()-t0,2))
