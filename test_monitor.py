import json,importlib.util,threading,time,urllib.request,urllib.error
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py"); m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
native=b'{"response":"PRIVATE TEXT","done":false}\n{"done":true,"prompt_eval_count":9,"prompt_eval_duration":2000000000,"eval_count":3,"eval_duration":1000000000,"load_duration":200000000}\n'
sse=b'event: response.created\ndata: {"type":"response.created","response":{"id":"example"}}\n\nevent: response.output_text.delta\ndata: {"type":"response.output_text.delta","delta":"PRIVATE TEXT"}\n\nevent: response.completed\ndata: {"type":"response.completed","response":{"usage":{"input_tokens":12,"output_tokens":5}}}\n\n'
failed_stream=b'data: {"error":{"message":"PRIVATE FAILURE"}}\n\ndata: [DONE]\n\n'
failed_json=b'{"status":"failed","error":{"message":"PRIVATE FAILURE"},"usage":{"output_tokens":42}}'
fixture_requests=[]
class Mock(BaseHTTPRequestHandler):
 def log_message(self,*args):pass
 def do_GET(self):
  if self.path=="/api/version":payload=b'{"version":"0.20.0"}'
  elif self.path=="/api/tags":payload=b'{"models":[{"name":"gemma4:12b","size":8000000000,"digest":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},{"name":"qwen:7b","size":4000000000,"digest":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"},{"name":"remote:cloud","size":0,"remote_host":"https://example.invalid"}]}'
  elif self.path=="/api/ps":payload=b'{"models":[{"name":"gemma4:12b","size":8000000000,"digest":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","size_vram":7000000000,"context_length":4096}]}'
  else:payload=b'{"models":[]}'
  self.send_response(200);self.send_header("Content-Type","application/json");self.end_headers();self.wfile.write(payload)
 def do_POST(self):
  fixture_requests.append(self.rfile.read(int(self.headers.get("Content-Length",0))))
  self.send_response(200)
  if self.path=="/v1/completions":
   self.send_header("Content-Type","text/event-stream");self.end_headers();self.wfile.write(failed_stream)
  elif self.path=="/v1/responses?failed":
   self.send_header("Content-Type","application/json");self.end_headers();self.wfile.write(failed_json)
  elif self.path=="/v1/responses":
   self.send_header("Content-Type","text/event-stream");self.end_headers()
   for line in sse.splitlines(keepends=True):self.wfile.write(line);self.wfile.flush()
  elif self.path=="/api/generate":
   self.send_header("Content-Type","application/x-ndjson");self.end_headers()
   for line in native.splitlines(keepends=True):self.wfile.write(line);self.wfile.flush();time.sleep(.15)
  elif self.path=="/api/chat":
   self.send_header("Content-Type","application/x-ndjson");self.end_headers();self.wfile.write(b'{"message":{"content":"x"},"done":false}\n')
  else:
   self.send_header("Content-Type","application/json");self.end_headers();self.wfile.write(b'{"choices":[{"message":{"content":"private"}}],"usage":{"prompt_tokens":7,"completion_tokens":2}}')
def serve(s):threading.Thread(target=s.serve_forever,daemon=True).start()
with ThreadingHTTPServer(("127.0.0.1",0),Mock) as upstream:
 serve(upstream)
 with m.Server(0,upstream.server_port,"gemma4:12b",health=True) as proxy:
  serve(proxy); base=f"http://127.0.0.1:{proxy.server_port}"
  op=urllib.request.build_opener(urllib.request.ProxyHandler({}))
  def get(p):return op.open(base+p).read()
  def req(path,model="gemma4:12b",origin=None):
   h={"Content-Type":"application/json","User-Agent":"codex/test"}
   if origin:h["Origin"]=origin
   return op.open(urllib.request.Request(base+path,data=json.dumps({"model":model,"prompt":"not logged","stream":True}).encode(),headers=h))
  assert b"AI Brain Visualiser" in get("/observatory")
  for _ in range(30):
   if json.loads(get("/monitor/state"))["model_ready"]:break
   time.sleep(.1)
  state=json.loads(get("/monitor/state"));assert state["model_ready"] and state["excluded_models"]==1
  assert b"models" in get("/api/tags")
  try:req("/api/generate",origin="https://bad.example")
  except urllib.error.HTTPError as e:assert e.code==403
  else:raise AssertionError("origin restriction")
  try:req("/api/generate",model="other")
  except urllib.error.HTTPError as e:assert e.code==400
  else:raise AssertionError("model restriction")
  with req("/api/generate") as response:
   first=response.readline(); assert first==native.splitlines(keepends=True)[0]
   state=json.loads(get("/monitor/state"));assert len(state["active"])==1 and state["fragments"]==1
   assert first+response.read()==native
  with req("/v1/responses") as response: assert response.read()==sse
  with req("/v1/chat/completions") as response: assert b"private" in response.read()
  with req("/api/chat") as response:assert response.read()
  state=json.loads(get("/monitor/state"))
  assert state["finished"]==3 and state["failed"]==1, state
  assert state["total_input"]==28 and state["total_output"]==10,state
  assert state["fragments"]==3,state
  assert state["recent"][2]["rate"] is None or state["recent"][2]["rate"]==3
  r=next(x for x in state["recent"] if x["endpoint"]=="/api/generate");assert r["rate"]==3 and r["load"]==.2 and r["prompt_eval"]==2 and r["prompt_rate"]==4.5
  assert "PRIVATE TEXT" not in json.dumps(state) and "not logged" not in json.dumps(state)
  assert state["connected"] and state["loaded"][0]["vram"]==7000000000
  with req("/v1/completions") as response:assert response.read()==failed_stream
  with req("/v1/responses?failed") as response:assert response.read()==failed_json
  state=json.loads(get("/monitor/state"))
  assert state["finished"]==3 and state["failed"]==3 and state["total_output"]==10,state
  assert state["response_usage"]["failed"]==1 and "PRIVATE FAILURE" not in json.dumps(state)
  assert all("logprobs" not in json.loads(body) and "stream_options" not in json.loads(body) for body in fixture_requests), "default proxy changed request metadata"
  def select_model(name,origin=None):
   headers={"Content-Type":"application/json"}
   if origin:headers["Origin"]=origin
   req=urllib.request.Request(base+"/monitor/select",data=json.dumps({"model":name}).encode(),headers=headers)
   try:return op.open(req).status
   except urllib.error.HTTPError as e:return e.code
  assert select_model("remote:cloud")==400 and select_model("qwen:7b","https://external.example")==403
  assert select_model("qwen:7b")==200
  state=json.loads(get("/monitor/state"));assert state["model_id"]=="ollama:qwen:7b" and state["total_output"]==0
  assert any(r["model"]=="gemma4:12b" and r["output"]==10 for r in state["session_rollups"])
  try:req("/api/generate")
  except urllib.error.HTTPError as e:assert e.code==400
  else:raise AssertionError("old model forwarded")
  with req("/api/generate","qwen:7b") as response:assert response.read()==native
  for _ in range(30):
   if not json.loads(get("/monitor/state"))["active"]:break
   time.sleep(.1)
  assert select_model("gemma4:12b")==200
  assert json.loads(get("/monitor/state"))["total_output"]==10
  proxy.shutdown()
 upstream.shutdown()
print("PASS: native NDJSON, Responses SSE, buffered JSON, incomplete stream, active telemetry, restrictions, no content logged, status polling.")

assert m.parse_runner_rows("123  1:02.20 /Applications/Ollama.app/Contents/Resources/ollama runner --model gemma4:12b --port 4444\n456  0:01.22 /usr/bin/ollama runner --model other:7b --port 5555\n789 0:33.00 /usr/bin/ollama serve", "gemma4:12b")=={123:62.2}
assert m.parse_runner_resources_rows("123 1:02.20 512 /Applications/Ollama.app/Contents/Resources/ollama runner --model gemma4:12b --port 4444\n456 0:01.22 123 /usr/bin/ollama runner --model /private/model", "gemma4:12b")=={123:(62.2,512*1024)}

mon=m.Monitor("gemma4:12b")
mon.runner_sample(True,20.0,.5,rss_bytes=1024);assert mon.state()["runner"]["rss_bytes"]==1024
state=mon.state();assert state["runner"]["active"] and state["runner"]["samples"]==1 and state["runner"]["observed_seconds"]==.5
assert state["total_input"]==state["total_output"]==state["requests"]==0
mon.runner_sample(True,.1,.5);assert not mon.state()["runner"]["active"]
mon.runner_sample(True,10,.5,rss_bytes=4096);mon.runner_sampled_at-=7;assert mon.state()["runner"]["rss_bytes"] is None and not mon.state()["runner"]["active"]
mon.runner_sample(False,None,0,False);assert not mon.state()["runner"]["available"] and mon.state()["runner"]["rss_bytes"] is None
print("PASS: exact-model runner matching and independent CPU activity without invented token totals.")

live=m.Monitor("gemma4:12b")
rid=live.begin("gemma4:12b","/api/chat","test",expect_live=True)
live.inspect(rid,{"message":{"thinking":""},"done":False,"logprobs":[{"token":"PRIVATE TOKEN","logprob":-1.0},{"token":"PRIVATE OTHER","logprob":-.2}]})
row=live.state()["active"][0]
assert row["live_tokens"]==2 and row["fragments"]==0 and row["input"] is None and row["output"] is None
assert "PRIVATE TOKEN" not in json.dumps(live.state())
live.inspect(rid,{"done":False,"message":{"content":"private"},"logprobs":[{"token":"private"}]})
assert live.state()["active"][0]["live_tokens"]==3
live.inspect(rid,{"done":True,"prompt_eval_count":9,"eval_count":4})
live.end(rid,True);snapshot=live.state()
assert snapshot["total_input"]==9 and snapshot["total_output"]==4 and snapshot["recent"][0]["live_tokens"]==3
handoff=m.Monitor("gemma4:12b");handoff.restore_metadata(snapshot);assert handoff.state()["total_output"]==4 and handoff.state()["finished"]==1
print("PASS: live token metadata counts hidden token events without content; final exact totals reconciled and preserved.")

# Responses API can omit live logprob data; count stream events but not fake tokens.
codex=m.Monitor("gemma4:12b");a=codex.begin("gemma4:12b","/v1/responses","Responses API")
codex.inspect(a,{"type":"response.output_text.delta","delta":"PRIVATE","logprobs":[]})
s=codex.state();assert s["active"][0]["fragments"]==1 and s["active"][0]["live_tokens"]==0 and s["active"][0]["progress_age"] is not None
codex.inspect(a,{"type":"response.completed","response":{"model":"gemma4:12b","usage":{"input_tokens":11977,"output_tokens":165}}})
codex.end(a,True);s=codex.state();assert s["response_usage"]["input"]==11977 and s["response_usage"]["output"]==165 and s["response_usage"]["completed"]==1
assert "PRIVATE" not in json.dumps(s)
h=m.Monitor("gemma4:12b");h.restore_metadata(s);assert h.state()["response_usage"]==s["response_usage"]
old=dict(s);old.pop("response_usage");h=m.Monitor("gemma4:12b");h.restore_metadata(old);assert h.state()["response_usage"]==s["response_usage"]
print("PASS: Responses streams vs exact final counters, independent Responses totals and session handoff.")

# Real electrical sensor readings, unit sanity checks, signed battery current,
# explicit unavailable fallback, and no stale or model-specific watts.
adapter=[dict(ExternalConnected=True,IsCharging=False,PowerTelemetryData=dict(SystemVoltageIn=20000,SystemCurrentIn=900,SystemPowerIn=18000))]
assert m.parse_power_snapshot(adapter)==dict(watts=18.0,source="adapter_input",charging=False)
adapter[0]["IsCharging"]=True
assert m.parse_power_snapshot(adapter)["charging"] is True
adapter[0]["PowerTelemetryData"]["SystemPowerIn"]=100000
assert m.parse_power_snapshot(adapter)["watts"] is None
adapter[0]["PowerTelemetryData"].pop("SystemPowerIn")
assert m.parse_power_snapshot(adapter)["watts"] is None
battery=[dict(ExternalConnected=False,IsCharging=False,Voltage=12000,InstantAmperage=-1000)]
assert m.parse_power_snapshot(battery)==dict(watts=12.0,source="battery_draw",charging=False)
battery[0]["InstantAmperage"]=2**64-1000
assert m.parse_power_snapshot(battery)["watts"]==12.0
battery[0]["InstantAmperage"]=2**32-1000
assert m.parse_power_snapshot(battery)["watts"]==12.0
battery[0].pop("InstantAmperage");battery[0]["Amperage"]=-500
assert m.parse_power_snapshot(battery)["watts"]==6.0
battery[0]["Amperage"]=0
assert m.parse_power_snapshot(battery)["watts"] is None
assert all(m.parse_power_snapshot(x)["watts"] is None for x in ([],{},None,[{}]))
power=m.Monitor("gemma4:12b")
assert power.state()["power"]["watts"] is None
power.power_sample(dict(watts=12.0,source="battery_draw",charging=False))
assert power.state()["power"]["watts"]==12.0 and power.state()["power"]["age"]<1
assert power.state()["total_output"]==0 and power.state()["runner"]["cpu"] is None
power.power_sampled=time.monotonic()-10
assert power.state()["power"]["watts"] is None
print("PASS: validated adapter input and signed battery draw; unavailable/stale readings never invent model power.")

# Multi-model local discovery, no cloud-side inference, auto-select loaded model
# and keep per-model exact totals/session state separate.
tags={"models":[{"name":"llama3:8b","size":4,"digest":"a"*64},{"name":"deepseek-r1:7b","size":5,"digest":"b"*64},{"name":"some:cloud","size":9},{"name":"remote:1","size":8,"remote_model":"remote"},{"name":"unknown:1","size":0}]}
running={"models":[{"name":"deepseek-r1:7b","size":5,"digest":"b"*64,"size_vram":4}]}
models,loaded,excluded=m.discover_local_models(tags,running)
assert [r["name"] for r in models]==["deepseek-r1:7b","llama3:8b"] and excluded==3
auto=m.Monitor()
auto.set_health(True,loaded,installed=models,excluded=excluded)
assert auto.state()["model"]=="deepseek-r1:7b" and auto.state()["model_ready"]
rid=auto.begin_selected("deepseek-r1:7b","/api/chat","fixture",digest="sha256:"+"b"*64)
assert rid and auto.select_model("llama3:8b")[0]==409
auto.inspect(rid,{"done":True,"prompt_eval_count":4,"eval_count":3});auto.end(rid,True)
assert auto.select_model("llama3:8b")[0]==200 and auto.state()["total_output"]==0
assert auto.select_model("deepseek-r1:7b")[0]==200 and auto.state()["total_output"]==3
auto.set_health(False,[],installed=None)
assert not auto.state()["model_ready"] and auto.begin_selected("deepseek-r1:7b","/api/chat","no")==None
assert m.discover_local_models({},running)==(None,[],0)
no_models=m.Monitor();no_models.set_health(True,[],installed=[]);assert not no_models.state()["model_ready"] and no_models.state()["model"] is None
print("PASS: local-only multi-model auto discovery, active-switch protection, per-model rollups, unknown/cloud exclusions, inactive/unavailable refusal.")

def make_idle(source="adapter_input",value=12.0):
 est=m.IncrementalPower()
 sample=dict(watts=value,source=source,charging=False);background=dict(cpu=17.0,other_runtime=False)
 for t in range(0,18,3):est.observe(sample,t,True,None,background)
 assert est.stable_baseline(15)
 return est,background
est,bg=make_idle()
for t in (18,21):est.observe(dict(watts=22.,source="adapter_input",charging=False),t,False,"qwen:7b",bg)
assert est.snapshot(21,"qwen:7b")["watts"] is None
est.observe(dict(watts=22.,source="adapter_input",charging=False),24,False,"qwen:7b",bg)
assert est.snapshot(24,"qwen:7b")["watts"]==10.0
assert est.snapshot(24,None)["watts"] is None and est.snapshot(34,"qwen:7b")["watts"] is None
est.observe(dict(watts=22.,source="battery_draw",charging=False),27,False,"qwen:7b",bg)
assert est.snapshot(27,"qwen:7b")["watts"] is None and not est.idle
est,bg=make_idle()
est.observe(dict(watts=22.,source="adapter_input",charging=True),18,False,"qwen:7b",bg)
assert est.snapshot(18,"qwen:7b")["watts"] is None and not est.idle
est,bg=make_idle()
for t in (18,21,24):est.observe(dict(watts=10.,source="adapter_input",charging=False),t,False,"qwen:7b",bg)
assert est.snapshot(24,"qwen:7b")["watts"] is None and "positive uplift" in est.result["reason"]
est,bg=make_idle()
est.observe(dict(watts=22.,source="adapter_input",charging=False),18,False,"qwen:7b",dict(cpu=45,other_runtime=False))
assert est.snapshot(18,"qwen:7b")["watts"] is None
est.observe(dict(watts=22.,source="adapter_input",charging=False),21,False,"qwen:7b",dict(cpu=17,other_runtime=True))
assert est.snapshot(21,"qwen:7b")["watts"] is None
est=m.IncrementalPower()
for t in range(0,18,3):est.observe(dict(watts=10+(t%6)*3,source="adapter_input",charging=False),t,True,None,bg)
assert est.stable_baseline(15) is None
print("PASS: conservative AI-related uplift, stable idle/active median, no negative watts, no estimate under charging, transitions, staleness, missing isolation or background change.")

# Conflicting metadata across tags and ps (including loaded remote flags),
# same-tag replacement, duplicate identity and authoritative usage regression.
conflict_tags={"models":[{"name":"qwen:7b","size":5,"digest":"a"*64}]}
conflict_ps={"models":[{"name":"qwen:7b","size":5,"remote_host":"https://example.invalid","digest":"a"*64}]}
assert m.discover_local_models(conflict_tags,conflict_ps)==([],[],1)
assert m.discover_local_models(conflict_tags,{"models":[{"name":"qwen:7b","size":5,"digest":"b"*64}]})==([],[],1)
assert m.discover_local_models({"models":conflict_tags["models"]+[{"name":"qwen:7b","size":0}]},{"models":[]})==([],[],2)
model=m.Monitor()
first=[{"name":"qwen:7b","loaded":False,"digest":"sha256:"+"a"*64}]
second=[{"name":"qwen:7b","loaded":False,"digest":"sha256:"+"b"*64}]
model.set_health(True,[],installed=first)
a=model.begin_selected("qwen:7b","/api/chat","fixture",digest=first[0]["digest"]);assert a
model.inspect(a,{"done":True,"prompt_eval_count":8,"eval_count":4});model.end(a,True)
before=model.state();assert before["identity_verified"] and before["total_output"]==4
model.set_health(True,[],installed=second)
after=model.state();assert after["identity_verified"] and after["model_identity"]!=before["model_identity"] and after["total_output"]==0
assert any(x["model_identity"]==before["model_identity"] and x["output"]==4 for x in after["session_rollups"])
assert model.begin_selected("qwen:7b","/api/chat","stale",digest=first[0]["digest"]) is None
b=model.begin_selected("qwen:7b","/api/chat","fixture",digest=second[0]["digest"])
model.set_health(True,[],installed=first);assert not model.state()["model_ready"]
model.inspect(b,{"done":True,"prompt_eval_count":5,"eval_count":2});model.end(b,True)
model.set_health(True,[],installed=first)
assert model.state()["total_output"]==4 and model.state()["model_identity"]==before["model_identity"]
unknown=[{"name":"qwen:7b","loaded":False,"digest":None},{"name":"llama:1b","loaded":False,"digest":None}]
model.set_health(True,[],installed=unknown);assert not model.state()["identity_verified"]
u=model.begin_selected("qwen:7b","/api/chat","unknown");assert u
model.inspect(u,{"done":True,"prompt_eval_count":1,"eval_count":1});model.end(u,True)
old_unknown_id=model.state()["model_identity"]
model.select_model("llama:1b");model.select_model("qwen:7b")
assert model.state()["model_identity"]!=old_unknown_id and model.state()["total_output"]==0

authoritative=m.Monitor("qwen:7b")
r=authoritative.begin("qwen:7b","/v1/responses","fixture")
authoritative.inspect(r,{"type":"response.created","response":{"usage":{"input_tokens":0,"output_tokens":0}}})
authoritative.inspect(r,{"type":"response.output_text.delta","delta":"PRIVATE SENTINEL","usage":{"input_tokens":9,"output_tokens":5}})
authoritative.inspect(r,{"type":"response.completed","response":{"status":"completed"}})
authoritative.end(r,True);state=authoritative.state()
assert state["input_reports"]==state["output_reports"]==0 and state["counts_missing"]==1 and "PRIVATE SENTINEL" not in json.dumps(state)
r=authoritative.begin("qwen:7b","/api/chat","fixture")
authoritative.inspect(r,{"done":False,"prompt_eval_count":55,"eval_count":4})
authoritative.inspect(r,{"done":True});authoritative.end(r,True)
assert authoritative.state()["output_reports"]==0 and authoritative.state()["counts_missing"]==2
r=authoritative.begin("qwen:7b","/v1/chat/completions","fixture")
authoritative.inspect(r,{"choices":[{"delta":{"content":"x"}}],"usage":{"prompt_tokens":99,"completion_tokens":99}})
authoritative.inspect(r,{"choices":[],"usage":{"prompt_tokens":0,"completion_tokens":2}});authoritative.end(r,True)
assert authoritative.state()["total_output"]==2 and authoritative.state()["input_reports"]==1
r=authoritative.begin("qwen:7b","/v1/chat/completions","fixture")
authoritative.inspect(r,{"choices":[],"usage":{"prompt_tokens":4,"completion_tokens":9}});authoritative.end(r,False)
assert authoritative.state()["total_output"]==2 and authoritative.state()["recent"][0]["output"] is None
print("PASS: conflicting local/remote and digest metadata rejected; stable digest epochs and unknown identity; provisional usage excluded; terminal zero is reported, failed counts absent.")

r=authoritative.begin("qwen:7b","/v1/chat/completions","fixture")
authoritative.inspect(r,{"choices":[],"usage":{"prompt_tokens":0,"completion_tokens":0}})
assert authoritative.state()["active"][0]["output"] is None and "_final_usage" not in authoritative.state()["active"][0]
authoritative.inspect(r,{"choices":[{"delta":{"content":"later"}}]})
authoritative.end(r,True)
assert authoritative.state()["recent"][0]["output"] is None and authoritative.state()["total_output"]==2
print("PASS: compatible trailer candidates remain hidden until terminal delivery; later stream content invalidates stale provisional counts.")


# Native phase measurements are independent, completion-only and never inferred
# from compatible usage fallback. No ongoing exact phase is exposed.
phase=m.Monitor(model="fixture:1")
fields=("prompt_eval","prompt_rate","eval","rate","load")
def phase_case(endpoint,payload,ok=True):
 rid=phase.begin("fixture:1",endpoint,"fixture")
 phase.inspect(rid,payload,final=True)
 assert all(phase.state()["active"][0][key] is None for key in fields)
 phase.end(rid,ok)
 return phase.state()["recent"][0]
native={"done":True,"prompt_eval_count":300,"prompt_eval_duration":2_000_000_000,"eval_count":40,"eval_duration":1_000_000_000}
r=phase_case("/api/chat",native)
assert (r["prompt_eval"],r["prompt_rate"],r["eval"],r["rate"])==(2,150,1,40)
r=phase_case("/api/generate",{**native,"prompt_eval_count":0,"eval_count":0})
assert (r["prompt_rate"],r["rate"])==(0,0)
for bad in (True,0,-1,1.25,10**18+1,float("inf")):
 r=phase_case("/api/chat",{**native,"prompt_eval_duration":bad, "eval_duration":bad})
 assert all(r[k] is None for k in fields)
r=phase_case("/api/chat",{**native,"prompt_eval_count":None,"eval_count":None,"usage":{"prompt_tokens":300,"completion_tokens":40}})
assert r["input"]==300 and r["output"]==40 and r["prompt_eval"]==2 and r["eval"]==1 and r["prompt_rate"] is None and r["rate"] is None
for endpoint,payload,ok in [("/api/chat",native,False),("/api/chat",{**native,"model":"other"},True),("/api/chat",{**native,"done":False},True),("/v1/chat/completions",native,True)]:
 r=phase_case(endpoint,payload,ok)
 assert all(r[k] is None for k in fields)
print("PASS native prompt and output phase data: authoritative, independent, private until completion, zero, invalid, mismatch, failure and compatible cases.")
