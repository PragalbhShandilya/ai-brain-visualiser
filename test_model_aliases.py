"""Conflicting Ollama aliases fail closed in discovery and immediately before routing."""
import http.client
import importlib.util
import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
A="fixture:1";B="other:1";digest="a"*64
row={"name":A,"size":5,"digest":digest}
empty={"models":[]}
assert m.model_tag(row)==A
assert m.model_tag({"model":A,"size":5})==A
assert m.model_tag({**row,"model":A})==A
for conflicting in ({"model":"remote:cloud"},{"model":B},{"model":None},{"model":17},{"model":"bad tag"}):
    bad={**row,**conflicting}
    assert m.model_tag(bad) is None
    assert m.local_model_name(bad) is None
    assert m.discover_local_models({"models":[row,bad]},empty)==([],[],2)
    found,loaded,excluded=m.discover_local_models({"models":[row]},{"models":[bad]})
    assert found==[] and loaded==[] and excluded==1
    assert not m.running_inventory_complete({"models":[bad]},found,loaded)
other={"model":B,"size":8,"digest":"b"*64}
assert m.discover_local_models({"models":[row,other,{**row,"model":B}]},empty)==([],[],3)
found,loaded,excluded=m.discover_local_models({"models":[{**row,"model":A}]},{"models":[{"model":A,"size":5,"digest":"sha256:"+digest}]})
assert found[0]["name"]==A and loaded[0]["name"]==A and excluded==0
assert m.running_inventory_complete({"models":[row]},found,loaded)

calls=[]
state={"ps":{"models":[{**row,"model":"remote:cloud"}]}}
class Fixture(BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def do_GET(self):
        calls.append(("GET",self.path))
        data={"models":[row]} if self.path=="/api/tags" else state["ps"] if self.path=="/api/ps" else {"version":"fixture"}
        raw=json.dumps(data).encode();self.send_response(200);self.send_header("Content-Length",str(len(raw)));self.end_headers();self.wfile.write(raw)
    def do_POST(self):
        calls.append(("POST",self.path));self.send_error(500)
with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as fixture,m.Server(0,65534,model=A,health=False,instance_id="owned") as monitor:
    monitor.upstream=fixture.server_port;monitor.provider=m.OllamaProvider(fixture.server_port)
    for srv in (fixture,monitor):threading.Thread(target=srv.serve_forever,daemon=True).start()
    installed,loaded,exc=m.discover_local_models({"models":[row]},empty)
    monitor.monitor.set_health(True,loaded,installed=installed,excluded=exc,running_complete=True)
    assert monitor.monitor.state()["model_ready"]
    conn=http.client.HTTPConnection("127.0.0.1",monitor.server_port,timeout=3)
    try:
        conn.request("POST","/api/generate",json.dumps({"model":A,"prompt":"SYNTHETIC_NOT_FORWARDED","stream":False}),headers={"Content-Type":"application/json"})
        response=conn.getresponse();assert response.status==400,response.status;response.read()
    finally:conn.close()
    result=monitor.monitor.state()
    assert result["requests"]==0 and result["total_output"]==0 and result["active"]==[]
    assert calls==[("GET","/api/tags"),("GET","/api/ps")],calls
    monitor.shutdown();fixture.shutdown()
print("PASS conflicting name/model aliases block both valid aliases and duplicates across tags/ps; equal and single-field fallback preserved; immediate routing recheck blocks all POSTs and usage, power isolation remains incomplete.")
