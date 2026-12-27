"""Synthetic loopback framing regressions; no Ollama, sensors or model inference."""
import http.client
import importlib.util
import json
import threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer

spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py"); m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
MODEL="fixture:1"
tags={"models":[{"name":MODEL,"size":5,"digest":"a"*64}]}
running={"models":[{"name":MODEL,"size":5,"digest":"a"*64}]}
native=b'{"done":true,"prompt_eval_count":3,"prompt_eval_duration":200000000,"eval_count":5,"eval_duration":1000000000}\n'
chat=b'data: {"choices":[{"index":0,"finish_reason":"stop","delta":{}}],"usage":{"prompt_tokens":2,"completion_tokens":7},"prompt_eval_duration":200000000,"eval_duration":1000000000}\n\ndata: [DONE]\n\n'
responses=b'event: response.completed\ndata: {"type":"response.completed","response":{"usage":{"input_tokens":4,"output_tokens":6}}}\n\n'
cases={
 "native-good":("/api/chat","application/x-ndjson",native,0,True),
 "native-short":("/api/chat","application/x-ndjson",native,10,False),
 "chat-good":("/v1/chat/completions","text/event-stream",chat,0,True),
 "chat-short":("/v1/chat/completions","text/event-stream",chat,10,False),
 "chat-error":("/v1/chat/completions","text/event-stream",b"event: error\n"+chat,0,False),
 "chat-empty-error":("/v1/chat/completions","text/event-stream",b"event: error\n\n"+chat,0,False),
 "responses-good":("/v1/responses","text/event-stream",responses,0,True),
 "responses-short":("/v1/responses","text/event-stream",responses,10,False),
 "responses-error":("/v1/responses","text/event-stream",responses.replace(b"event: response.completed",b"event: response.failed"),0,False),
 "responses-mismatch":("/v1/responses","text/event-stream",responses.replace(b"event: response.completed",b"event: response.output_text.delta"),0,False),
}
current="native-good"
class Fixture(BaseHTTPRequestHandler):
 def log_message(self,*a):pass
 def do_GET(self):
  data=tags if self.path=="/api/tags" else running if self.path=="/api/ps" else {}
  raw=json.dumps(data).encode();self.send_response(200);self.send_header("Content-Type","application/json")
  self.send_header("Content-Length",str(len(raw)));self.end_headers();self.wfile.write(raw)
 def do_POST(self):
  self.rfile.read(int(self.headers["Content-Length"]))
  path,ctype,raw,extra,_=cases[current]
  assert self.path==path
  self.send_response(200);self.send_header("Content-Type",ctype);self.send_header("Content-Length",str(len(raw)+extra));self.end_headers()
  self.wfile.write(raw);self.wfile.flush()
def run(server):threading.Thread(target=server.serve_forever,daemon=True).start()
with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as fixture,m.Server(0,fixture.server_port,health=False) as proxy:
 run(fixture);run(proxy)
 inst,loaded,excluded=m.discover_local_models(tags,running)
 proxy.monitor.set_health(True,loaded,installed=inst,excluded=excluded,running_complete=True)
 assert proxy.monitor.model_ready()
 successes=failures=input_total=output_total=0
 for current,(path,_,expected,extra,valid) in cases.items():
  c=http.client.HTTPConnection("127.0.0.1",proxy.server_port,timeout=5)
  c.request("POST",path,json.dumps({"model":MODEL,"stream":True,"prompt":"SYNTHETIC"}),headers={"Content-Type":"application/json"})
  r=c.getresponse();assert r.status==200 and r.read()==expected,current;c.close()
  st=proxy.monitor.state()
  if valid:
   successes+=1
   a,b=(3,5) if path=="/api/chat" else (2,7) if path=="/v1/chat/completions" else (4,6)
   input_total+=a;output_total+=b
  else:failures+=1
  assert st["finished"]==successes and st["failed"]==failures,current
  assert st["total_input"]==input_total and st["total_output"]==output_total,current
  assert st["recent"][0]["status"]==("complete" if valid else "error / disconnected"),current
  row=st["recent"][0];timings=tuple(row[k] for k in ("prompt_eval","prompt_rate","eval","rate"))
  assert timings==((.2,15,1,5) if valid and path=="/api/chat" else (None,None,None,None)),(current,timings)
 proxy.shutdown();fixture.shutdown()
print("PASS complete native/compatible/Responses streams; short declared lengths and named SSE errors/mismatches excluded while original bytes forwarded")
