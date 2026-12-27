"""Synthetic small-boundary buffered reply relay, no live runtime or sensors."""
import http.client
import importlib.util
import json
import threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py");m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
# Exercise a boundary that is just over a 64 KiB relay chunk, without a
# large allocation. The production limit is larger but the same code runs.
m.BUFFERED_REPLY_LIMIT=65568
MODEL="fixture:1"
tags={"models":[{"name":MODEL,"size":5,"digest":"a"*64}]}
running={"models":[{"name":MODEL,"size":5,"digest":"a"*64}]}
def reply(text):
 return json.dumps({"response":text,"done":True,"prompt_eval_count":3,"prompt_eval_duration":200000000,"eval_count":5,"eval_duration":1000000000},separators=(",",":")).encode()
small=reply("SYNTHETIC")
exact=reply("X"*(m.BUFFERED_REPLY_LIMIT-len(reply(""))))
large=reply("Y"*(m.BUFFERED_REPLY_LIMIT-len(reply(""))+37))
assert len(exact)==m.BUFFERED_REPLY_LIMIT and len(large)==len(exact)+37
cases={"small":(small,0,True),"exact":(exact,0,True),"large":(large,0,False),"short":(small,10,False)}
current="small"
class Fixture(BaseHTTPRequestHandler):
 def log_message(self,*a):pass
 def send(self,raw,extra=0):
  self.send_response(200);self.send_header("Content-Type","application/json")
  self.send_header("Content-Length",str(len(raw)+extra));self.end_headers();self.wfile.write(raw);self.wfile.flush()
 def do_GET(self):
  if self.path=="/api/tags":raw=json.dumps(tags).encode()
  elif self.path=="/api/ps":raw=json.dumps(running).encode()
  elif self.path=="/v1/models":raw=large
  else:raw=b"{}"
  self.send(raw)
 def do_POST(self):
  assert self.path=="/api/generate"
  self.rfile.read(int(self.headers["Content-Length"]))
  raw,extra,_=cases[current];self.send(raw,extra)
def run(server):threading.Thread(target=server.serve_forever,daemon=True).start()
with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as fixture,m.Server(0,fixture.server_port,health=False) as proxy:
 run(fixture);run(proxy)
 inst,loaded,excluded=m.discover_local_models(tags,running)
 proxy.monitor.set_health(True,loaded,installed=inst,excluded=excluded,running_complete=True)
 assert proxy.monitor.model_ready()
 successes=failures=0
 for current,(expected,_,valid) in cases.items():
  c=http.client.HTTPConnection("127.0.0.1",proxy.server_port,timeout=5)
  c.request("POST","/api/generate",json.dumps({"model":MODEL,"stream":False,"prompt":"SYNTHETIC"}),headers={"Content-Type":"application/json"})
  r=c.getresponse();assert r.status==200 and r.read()==expected,current;c.close()
  st=proxy.monitor.state()
  if valid:successes+=1
  else:failures+=1
  assert st["finished"]==successes and st["failed"]==failures,current
  assert st["total_input"]==3*successes and st["total_output"]==5*successes,current
  assert st["recent"][0]["input"]==(3 if valid else None),current
  row=st["recent"][0];assert tuple(row[k] for k in ("prompt_eval","prompt_rate","eval","rate"))==((.2,15,1,5) if valid else (None,None,None,None)),current
 # Non-inference/status responses still relay all bytes, with no accounting.
 c=http.client.HTTPConnection("127.0.0.1",proxy.server_port,timeout=5)
 c.request("GET","/v1/models")
 r=c.getresponse();assert r.status==200 and r.read()==large;c.close()
 assert proxy.monitor.state()["requests"]==len(cases)
 proxy.shutdown();fixture.shutdown()
print("PASS exact-bound buffer accounted; oversized/short replies unchanged with no exact counts; status reply unaffected")
