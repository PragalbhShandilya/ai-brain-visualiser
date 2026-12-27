"""Synthetic loopback faults; no real Ollama, no model inference."""
import importlib.util,threading,time,socket,json,http.client,urllib.request,urllib.parse,urllib.error,select,gzip
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
name="demo:7b";digest="a"*64;posted=[];cancel_seen=threading.Event();cancel_started=threading.Event();mode={"inventory":"normal"};redirect_hits=[]
class Target(BaseHTTPRequestHandler):
 def log_message(self,*args):pass
 def do_GET(self):redirect_hits.append(self.path);self.send_response(200);self.end_headers()
class Fixture(BaseHTTPRequestHandler):
 def log_message(self,*args):pass
 def do_GET(self):
    inventory_mode=mode["inventory"]
    if self.path=="/api/version":
      if inventory_mode=="redirect":
        self.send_response(302);self.send_header("Location",f"http://127.0.0.1:{target.server_port}/not-allowed");self.send_header("Content-Length","0");self.end_headers();return
      payload={"version":"fixture"}
    elif self.path=="/api/tags":
      payload={"models":[{"name":name,"size":1000,"digest":digest}]}
      if inventory_mode=="bad":payload={"not_models":True}
    elif self.path=="/api/ps":payload={"models":[{"name":name,"size":1000,"digest":digest}]}
    else:payload={}
    data=json.dumps(payload).encode()
    if inventory_mode=="nonfinite" and self.path=="/api/tags":data=b'{"models":[],"invalid":1e999}'
    self.send_response(200);self.send_header("Content-Type","application/json");self.send_header("Content-Length",str(len(data)));self.end_headers()
    try:
      if inventory_mode=="drip" and self.path=="/api/tags":
        step=(len(data)+5)//6
        for i in range(0,len(data),step):
          self.wfile.write(data[i:i+step]);self.wfile.flush();time.sleep(.08)
      elif inventory_mode=="stall" and self.path=="/api/tags":
        time.sleep(.5);self.wfile.write(data)
      else:self.wfile.write(data)
    except (BrokenPipeError,ConnectionResetError,ConnectionAbortedError):pass
 def do_POST(self):
    raw=self.rfile.read(int(self.headers.get("Content-Length","0")));del raw
    fault=urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query).get("fault",["valid"])[0]
    posted.append(fault)
    try:
      if fault=="cancel":
        self.send_response(200);self.send_header("Content-Type","application/x-ndjson");self.end_headers()
        self.wfile.write(b'{"model":"demo:7b","response":"SYNTHETIC","done":false}\n');self.wfile.flush();cancel_started.set()
        ready,_,_=select.select([self.connection],[],[],3)
        if ready and not self.connection.recv(1):cancel_seen.set()
        return
      if fault=="native-truncated":
        payload=b'{"model":"demo:7b","response":"SYNTHETIC","done":false}\n{"done":true,"eval_count":'
        ctype="application/x-ndjson"
      elif fault=="native-trailing":
        payload=b'{"model":"demo:7b","done":true,"prompt_eval_count":8,"eval_count":7}\n{"response":"SYNTHETIC","done":false}\n'
        ctype="application/x-ndjson"
      elif fault=="responses-truncated":
        payload=b'data: {"type":"response.output_text.delta","delta":"SYNTHETIC"}\n\n'
        ctype="text/event-stream"
      elif fault=="responses-trailing":
        payload=b'data: {"type":"response.completed","response":{"usage":{"input_tokens":8,"output_tokens":7}}}\n\ndata: {"type":"response.output_text.delta","delta":"SYNTHETIC"}\n\n'
        ctype="text/event-stream"
      elif fault=="responses-multiline":
        payload=b'event: response.output_text.delta\ndata: {"type":"response.output_text.delta",\ndata: "delta":"SYNTHETIC"}\n\nevent: response.completed\ndata: {"type":"response.completed",\ndata: "response":{"usage":{"input_tokens":4,"output_tokens":6}}}\n\ndata: [DONE]\n\n'
        ctype="text/event-stream"
      elif fault=="native-duplicate-final":
        payload=b'{"done":true,"prompt_eval_count":1,"eval_count":3,"eval_count":99}\n'
        ctype="application/x-ndjson"
      elif fault=="native-nonfinite":
        payload=b'{"done":true,"prompt_eval_count":1,"eval_count":3,"invalid":1e999}\n'
        ctype="application/x-ndjson"
      elif fault=="compatible-duplicate-done":
        payload=b'data: {"choices":[],"usage":{"prompt_tokens":2,"completion_tokens":3}}\n\ndata: [DONE]\n\ndata: [DONE]\n\n'
        ctype="text/event-stream"
      elif fault=="encoded-buffered":
        payload=gzip.compress(b'{"model":"demo:7b","done":true,"prompt_eval_count":2,"eval_count":3}')
        self.send_response(200);self.send_header("Content-Type","application/json");self.send_header("Content-Encoding","gzip")
        self.send_header("Content-Length",str(len(payload)));self.end_headers();self.wfile.write(payload);return
      elif fault=="buffered-malformed":
        payload=b'{"model":"demo:7b","done":true,"eval_count":'
        ctype="application/json"
      elif fault=="buffered-partial-http":
        payload=b'{"model":"demo:7b","done":true,'
        self.send_response(200);self.send_header("Content-Type","application/json");self.send_header("Content-Length",str(len(payload)+50));self.end_headers()
        self.wfile.write(payload);return
      else:
        payload=b'{"model":"demo:7b","done":true,"prompt_eval_count":2,"eval_count":3}\n'
        ctype="application/x-ndjson"
      self.send_response(200);self.send_header("Content-Type",ctype);self.end_headers();self.wfile.write(payload);self.wfile.flush()
    except (BrokenPipeError,ConnectionResetError,ConnectionAbortedError):pass
def serve(server):
    t=threading.Thread(target=server.serve_forever,daemon=True);t.start();return t
failures=[]
with ThreadingHTTPServer(("127.0.0.1",0),Target) as target,ThreadingHTTPServer(("127.0.0.1",0),Fixture) as upstream:
    target_thread=serve(target);upstream_thread=serve(upstream)
    with m.Server(0,upstream.server_port,name,health=False) as proxy:
        proxy_thread=serve(proxy);base=f"http://127.0.0.1:{proxy.server_port}"
        inv=[{"name":name,"digest":"sha256:"+digest,"size":1000}]
        proxy.monitor.set_health(True,inv,installed=inv)
        op=urllib.request.build_opener(urllib.request.ProxyHandler({}))
        def poll():
          return json.loads(op.open(base+"/monitor/state",timeout=1).read())
        def wait_done(deadline=4):
          end=time.monotonic()+deadline
          while time.monotonic()<end:
            state=poll()
            if not state["active"]:return state
            time.sleep(.03)
          raise AssertionError("request still active after deadline")
        def post(fault,endpoint="/api/generate"):
          req=urllib.request.Request(base+endpoint+"?fault="+fault,data=json.dumps({"model":name,"prompt":"SYNTHETIC REQUEST"}).encode(),headers={"Content-Type":"application/json"})
          try:
            with op.open(req,timeout=3) as r:r.read()
          except (OSError,http.client.HTTPException):pass
          return wait_done()
        baseline_threads=len(threading.enumerate())
        body=json.dumps({"model":name,"prompt":"SYNTHETIC REQUEST"}).encode()
        sock=socket.create_connection(("127.0.0.1",proxy.server_port),timeout=2)
        try:
          req=b"POST /api/generate?fault=cancel HTTP/1.0\r\nHost: 127.0.0.1:"+str(proxy.server_port).encode()+b"\r\nContent-Type: application/json\r\nContent-Length: "+str(len(body)).encode()+b"\r\n\r\n"+body
          sock.sendall(req);response=b""
          while b"done" not in response:response+=sock.recv(4096)
          assert cancel_started.wait(1)
          assert len(poll()["active"])==1
          sock.shutdown(socket.SHUT_RDWR)
        finally:sock.close()
        assert cancel_seen.wait(2),"upstream did not observe canceled connection"
        state=wait_done();assert state["failed"]==1 and state["total_output"]==0
        print("PASS: downstream cancel releases blocked upstream and clears active request")
        for fault,endpoint in [("native-truncated","/api/generate"),("responses-truncated","/v1/responses"),("buffered-partial-http","/api/generate")]:
          old=poll()["failed"];state=post(fault,endpoint)
          assert state["failed"]==old+1 and state["total_output"]==0,(fault,state)
        print("PASS: truncated native/Responses streams and incomplete HTTP body fail without exact totals")
        for fault,endpoint in (("buffered-malformed","/api/generate"),("native-trailing","/api/generate"),("responses-trailing","/v1/responses"),("native-duplicate-final","/api/generate"),("native-nonfinite","/api/generate"),("compatible-duplicate-done","/v1/chat/completions"),("encoded-buffered","/api/generate")):
          old=poll();state=post(fault,endpoint)
          if state["failed"]!=old["failed"]+1 or state["total_output"]!=old["total_output"]:
            failures.append((fault,"accepted as complete",state["recent"][0]["status"],state["total_output"]-old["total_output"]))
        old=poll();state=post("responses-multiline","/v1/responses")
        assert state["finished"]==old["finished"]+1 and state["total_input"]==old["total_input"]+4 and state["total_output"]==old["total_output"]+6
        print("PASS: valid multiline SSE events and optional post-completed [DONE] preserved with exact usage")
        old=poll();state=post("valid")
        assert state["finished"]==old["finished"]+1 and state["total_output"]==old["total_output"]+3 and not state["active"]
        assert "SYNTHETIC" not in json.dumps(state)
        print("PASS: valid request after faults recovers exact totals, no fixture text retained")
        mode["inventory"]="redirect";assert proxy.provider.get("/api/version",timeout=.2) is None and not redirect_hits
        print("PASS: Ollama local inventory never follows redirect")
        mode["inventory"]="stall";start=time.monotonic();assert proxy.provider.get("/api/tags",timeout=.12) is None
        assert time.monotonic()-start<.4
        mode["inventory"]="drip";start=time.monotonic();result=proxy.provider.get("/api/tags",timeout=.15);elapsed=time.monotonic()-start
        if result is not None or elapsed>.30:failures.append(("inventory-drip","per-recv timeout permits prolonged inventory",round(elapsed,3),result is not None))
        mode["inventory"]="nonfinite";assert proxy.provider.get("/api/tags",timeout=.2) is None
        mode["inventory"]="bad";connected,installed,loaded,bridge,excluded,known,complete=proxy.provider.snapshot();proxy.monitor.set_health(connected,loaded,bridge,installed,excluded,known,complete)
        assert not proxy.monitor.state()["model_ready"]
        mode["inventory"]="normal";connected,installed,loaded,bridge,excluded,known,complete=proxy.provider.snapshot();proxy.monitor.set_health(connected,loaded,bridge,installed,excluded,known,complete)
        assert proxy.monitor.state()["model_ready"]
        print("PASS: inventory stall/invalid degrades, fresh inventory restores selected model")
        proxy.monitor.health_sampled_at-=10
        stale=proxy.monitor.state()
        assert not stale["model_ready"] and not stale["connected"] and not stale["installed_models"] and not stale["loaded_available"]
        assert proxy.monitor.begin_selected(name,"/api/chat","fixture",digest="sha256:"+digest) is None
        assert proxy.monitor.select_model(name)[0]==503
        proxy.monitor.set_health(connected,loaded,bridge,installed,excluded,known,complete)
        assert proxy.monitor.state()["model_ready"]
        print("PASS: stale health snapshot is unknown/nonroutable; fresh health restores selection")
        time.sleep(.65)
        assert not proxy.monitor.state()["active"]
        assert len(threading.enumerate())<=baseline_threads+2,(baseline_threads,len(threading.enumerate()))
        print("PASS: no accumulating active requests or handler threads after cancellation/faults")
        proxy.shutdown();proxy_thread.join(timeout=2)
    upstream.shutdown();target.shutdown()
    upstream_thread.join(timeout=2);target_thread.join(timeout=2)
for f in failures:print("REPRODUCIBLE GAP",f)
print("RESULT",len(failures),"correctness gaps")
assert not failures,failures
