"""Synthetic loopback-only external text route; never a real model request."""
import http.client
import importlib.util
import json
import threading
import socket
import time
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer

spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
r=m._routed
MODEL="fixture-local"
def packet(choice=None,usage=None,model=MODEL):
    d=dict(id="synthetic-reply",model=model,choices=[] if choice is None else [choice])
    if usage is not None:d["usage"]=usage
    return d
finish={"index":0,"finish_reason":"stop","delta":{}}
buffered={"index":0,"finish_reason":"stop","message":{"content":"SYNTHETIC_OUTPUT_SECRET"}}
interim={"index":0,"finish_reason":None,"delta":{"content":"SYNTHETIC_OUTPUT_SECRET"}}
usage={"prompt_tokens":0,"completion_tokens":7,"total_tokens":7}
def raw(value):return json.dumps(value).encode()
def sse(*values):return b"".join(b"data: "+(v if isinstance(v,bytes) else raw(v))+b"\n\n" for v in values)

def observed(stream,items,delivered=True):
    o=r.CompatibleCompletion(MODEL,stream)
    for item in items:o.packet(item if isinstance(item,bytes) else raw(item))
    return o.final(delivered)
assert observed(False,[packet(buffered,usage)])==(True,0,7)
assert observed(False,[packet(buffered)])==(True,None,None)
assert observed(True,[packet(interim,usage),packet(finish),b"[DONE]"])==(True,None,None)
assert observed(True,[packet(interim),packet(finish),packet(None,usage),b"[DONE]"])==(True,0,7)
for items in [
    [packet(interim),packet(None,usage),b"[DONE]"],
    [packet(finish),packet(None,usage)],
    [packet(finish),packet(None,usage),b"[DONE]",packet(interim)],
    [packet(finish),packet(None,usage),b"[DONE]",b"[DONE]"],
    [packet(finish,usage,model="mismatch"),b"[DONE]"],
    [packet(finish,{"prompt_tokens":True,"completion_tokens":7}),b"[DONE]"],
    [packet(finish,{"prompt_tokens":0,"completion_tokens":7,"total_tokens":8}),b"[DONE]"],
    [packet(finish),{"error":"SYNTHETIC_ERROR_SECRET"},b"[DONE]"]
]:
    assert observed(True,items)==(False,None,None),items
assert observed(True,[packet(finish),packet(None,usage),b"[DONE]"],False)==(False,None,None)

entered=threading.Event();released=threading.Event()
calls=[];mode="buffered";loaded=True;remote=False;native_key="local/model";native_format="gguf"
class Fixture(BaseHTTPRequestHandler):
    def log_message(self,*a):pass
    def send(self,body,ctype="application/json",status=200,claimed_length=None):
        self.send_response(status);self.send_header("Content-Type",ctype)
        self.send_header("Content-Length",str(len(body) if claimed_length is None else claimed_length))
        self.end_headers();self.wfile.write(body);self.wfile.flush()
    def do_GET(self):
        calls.append(("GET",self.path))
        if self.path=="/api/v1/models":
            instance={"id":MODEL,"config":{"context_length":4096}}
            if remote:instance["remote_host"]="https://fixture.invalid"
            self.send(raw({"models":[{"key":native_key,"type":"llm","format":native_format,"loaded_instances":[instance] if loaded else []}]}))
        elif self.path=="/v1/models":self.send(raw({"data":[{"id":MODEL}]}))
        else:self.send(b'{}',status=404)
    def do_POST(self):
        body=self.rfile.read(int(self.headers["Content-Length"]));calls.append(("POST",self.path,body))
        assert self.headers.get("Authorization") is None
        assert self.path=="/v1/chat/completions"
        if mode=="buffered":self.send(raw(packet(buffered,usage)))
        elif mode=="missing":self.send(raw(packet(buffered)))
        elif mode=="stream":self.send(sse(packet(interim),packet(finish),packet(None,usage),b"[DONE]"),"text/event-stream")
        elif mode=="truncated":self.send(sse(packet(finish),packet(None,usage)),"text/event-stream")
        elif mode=="sse-error":self.send(b"event: error\n"+sse(packet(finish),packet(None,usage),b"[DONE]"),"text/event-stream")
        elif mode=="late":self.send(sse(packet(finish),packet(None,usage),b"[DONE]",packet(interim)),"text/event-stream")
        elif mode=="short-body":
            data=raw(packet(buffered,usage));self.send(data,claimed_length=len(data)+10)
        elif mode=="blocked":
            entered.set();self.connection.settimeout(3)
            try:
                if self.connection.recv(1)==b"":released.set()
            except OSError:pass
        elif mode=="redirect":
            self.send_response(302);self.send_header("Location","http://127.0.0.1:1/remote");self.send_header("Content-Length","0");self.end_headers()

def run(server):threading.Thread(target=server.serve_forever,daemon=True).start()
with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as fixture,m.Server(0,65534,health=False,instance_id="owner") as monitor:
    run(fixture);run(monitor)
    origin=f"http://127.0.0.1:{monitor.server_port}"
    upstream=f"http://127.0.0.1:{fixture.server_port}"
    control_headers={"Origin":origin,"X-Observatory-Instance":"owner","Content-Type":"application/json"}
    def request(path,body=None,headers=None):
        c=http.client.HTTPConnection("127.0.0.1",monitor.server_port,timeout=5)
        c.request("GET" if body is None else "POST",path,body=body,headers=headers or {})
        response=c.getresponse();status=response.status;data=response.read();c.close();return status,data
    def control(obj,headers=control_headers):return request("/monitor/external-route",raw(obj),headers)
    def state():return json.loads(request("/monitor/state")[1])
    configure={"enabled":True,"origin":upstream,"model":MODEL,"local_only":True}
    data={"model":MODEL,"messages":[{"role":"user","content":"SYNTHETIC_PROMPT_SECRET"}]}
    def chat(obj=data,headers={"Content-Type":"application/json"}):return request("/lmstudio/v1/chat/completions",raw(obj),headers)
    assert chat()[0]==400 and calls==[]
    assert control(configure,{"Content-Type":"application/json"})[0]==403
    assert control({**configure,"local_only":False})[0]==400
    assert control({**configure,"origin":"http://example.invalid:1234"})[0]==400
    assert control({**configure,"origin":origin})[0]==400 and calls==[]
    assert control(configure)[0]==200
    assert [x[:2] for x in calls]==[("GET","/api/v1/models"),("GET","/v1/models")]
    assert chat({**data,"model":"other"})[0]==400
    assert chat({**data,"tools":[]})[0]==400
    assert chat({**data,"messages":[{"role":"user","content":[{"type":"image_url","image_url":{"url":"https://example.invalid"}}]}]})[0]==400
    assert chat(data,{"Content-Type":"application/json","Authorization":"Bearer SYNTHETIC_AUTH_SECRET"})[0]==400
    assert request("/lmstudio/v1/models",b'{}',{"Content-Type":"application/json"})[0]==404
    loaded=False;assert chat()[0]==400;loaded=True
    remote=True;assert chat()[0]==400;remote=False
    native_key="different/model";assert chat()[0]==400;native_key="local/model"
    native_format="mlx";assert chat()[0]==400;native_format="gguf"
    assert all(x[0]=="GET" for x in calls)
    assert chat()==(200,raw(packet(buffered,usage)))
    assert calls[-1]==("POST","/v1/chat/completions",raw(data))
    mode="missing";assert chat()[0]==200
    mode="stream";stream_data={**data,"stream":True,"stream_options":{"include_usage":True}}
    assert chat(stream_data)==(200,sse(packet(interim),packet(finish),packet(None,usage),b"[DONE]"))
    for failure in ("truncated","late","sse-error","short-body","redirect"):
        mode=failure
        code,_=chat(stream_data if failure in ("truncated","late","sse-error") else data)
        assert code==(302 if failure=="redirect" else 200)
    # Real downstream close while the upstream waits for a response: no
    # final usage may be committed; stop/change cannot race an active route.
    mode="blocked"
    client=http.client.HTTPConnection("127.0.0.1",monitor.server_port,timeout=5)
    client.request("POST","/lmstudio/v1/chat/completions",body=raw(data),headers={"Content-Type":"application/json"})
    assert entered.wait(2)
    assert state()["external_route"]["usage"]["active"]==1
    assert control({"enabled":False})[0]==409
    client.sock.shutdown(socket.SHUT_RDWR);client.close()
    assert released.wait(2),"blocked local upstream did not release on disconnect"
    deadline=time.monotonic()+2
    while state()["external_route"]["usage"]["active"] and time.monotonic()<deadline:time.sleep(.025)
    result=state()
    ext=result["external_route"]
    assert ext["enabled"] and ext["usage"]==dict(started=9,active=0,completed=3,failed=6,missing=1,input=0,output=14,input_reports=2,output_reports=2),ext
    assert result["requests"]==0 and result["total_input"]==result["total_output"]==0
    assert "SYNTHETIC_" not in json.dumps(result) and MODEL not in json.dumps(ext["usage"]) and upstream not in json.dumps(ext["usage"])
    assert ext["target"]=={"origin":upstream,"model":MODEL}
    assert control({"enabled":False})[0]==200 and chat()[0]==400
    assert state()["external_route"]["usage"]==ext["usage"]
    assert control(configure)[0]==200 and state()["external_route"]["usage"]["input"] is None
    monitor.shutdown();fixture.shutdown()
print("PASS: strict compatible final usage, explicit trusted LM route, fresh loaded identity, protected path, exact relay, zero/missing/error, malformed/cancel model mismatch, independent aggregates and no raw retention")
