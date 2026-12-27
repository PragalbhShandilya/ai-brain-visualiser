"""Exercise explicit discovery end-to-end against local fixtures, never inference."""
import http.client
import importlib.util
import json
import threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer

spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
calls=[]
class Fixture(BaseHTTPRequestHandler):
    def log_message(self,*a):pass
    def do_GET(self):
        calls.append(("GET",self.path))
        body=json.dumps({"models":[{"key":"local/model","format":"gguf","size_bytes":123456789,"max_context_length":8192,"loaded_instances":[{"id":"private-instance","config":{"context_length":4096,"ignored":"SYNTHETIC_SECRET"}}]}]}) if self.path=="/api/v1/models" else '{"data":[{"id":"configured/model"},{"id":"/private/path"}]}'
        raw=body.encode();self.send_response(200);self.send_header("Content-Length",str(len(raw)));self.end_headers();self.wfile.write(raw)
    def do_POST(self):
        calls.append(("POST",self.path));self.send_error(403)
def run(s):threading.Thread(target=s.serve_forever,daemon=True).start()
with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as fixture,m.Server(0,65534,health=False,instance_id="owned") as monitor:
    run(fixture);run(monitor)
    origin=f"http://127.0.0.1:{monitor.server_port}"
    query={"kind":"lmstudio","origin":f"http://127.0.0.1:{fixture.server_port}"}
    def post(payload,headers=None):
        c=http.client.HTTPConnection("127.0.0.1",monitor.server_port)
        c.request("POST","/monitor/experimental-inventory",json.dumps(payload),
                  headers=headers if headers is not None else {"Origin":origin,"X-Observatory-Instance":"owned","Content-Type":"application/json"})
        r=c.getresponse();status=r.status;result=json.loads(r.read());c.close();return status,result
    assert calls==[]
    assert post(query,{})[0]==403
    assert post(query,{"Origin":"https://other.invalid","X-Observatory-Instance":"owned","Content-Type":"application/json"})[0]==403
    assert post({**query,"origin":origin})[0]==400
    assert post({**query,"origin":"http://example.invalid:1234"})[0]==400
    assert post({**query,"kind":[]})[0]==400
    assert post({**query,"origin":"http://127.0.0.1:65534"})[0]==400
    assert calls==[]
    code,result=post(query);assert code==200 and result["models"][0]["loaded"] is True
    assert result["models"][0]["active"] is None and not result["models"][0]["routable"]
    assert result["models"][0]["model_metadata"]["configured_context_min"]==4096
    assert "private-instance" not in json.dumps(result) and "SYNTHETIC_SECRET" not in json.dumps(result)
    code,result=post({**query,"kind":"openai-compatible"});assert code==200
    assert [r["name"] for r in result["models"]]==["configured/model"] and result["models"][0]["loaded"] is None
    assert "/private/path" not in json.dumps(result)
    code,result=post({**query,"kind":"mlx-lm"});assert code==200 and result["kind"]=="mlx-lm"
    assert result["models"][0]["loaded"] is None and result["models"][0]["active"] is None and result["models"][0]["model_metadata"] is None and not result["models"][0]["routable"]
    assert calls==[("GET","/api/v1/models"),("GET","/v1/models"),("GET","/v1/models")],calls
    s=monitor.monitor.state()
    assert not s["installed_models"] and not s["model_ready"] and s["requests"]==0
    print("PASS: explicit owned-origin discovery, no auto-probes, LM Studio, MLX-LM and compatible read-only GETs, blocked remote/self/upstream/malformed, sanitized metadata; Ollama routing unchanged")
    monitor.shutdown();fixture.shutdown()
