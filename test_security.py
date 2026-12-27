from contextlib import contextmanager
import importlib.util,threading,time,socket,json,urllib.request,urllib.error
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
name="demo:7b";digest="a"*64;posted=[]
class Mock(BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def do_GET(self):
        result={"models":[{"name":name,"size":1000,"digest":digest}]}
        if self.path=="/api/version":result={"version":"0.20.0"}
        self.send_response(200);self.send_header("Content-Type","application/json");self.end_headers()
        self.wfile.write(json.dumps(result).encode())
    def do_POST(self):
        posted.append(self.rfile.read(int(self.headers.get("Content-Length",0))))
        data=b'{"done":true,"prompt_eval_count":2,"eval_count":3}'
        self.send_response(200);self.send_header("Content-Type","application/json")
        self.send_header("Content-Length",str(len(data)));self.end_headers();self.wfile.write(data)
@contextmanager
def serve(server):
    thread=threading.Thread(target=server.serve_forever)
    thread.start()
    try:
        yield server
    finally:
        server.shutdown()
        thread.join(timeout=5)
        assert not thread.is_alive(), 'Fixture server did not stop'
with ThreadingHTTPServer(("127.0.0.1",0),Mock) as upstream, serve(upstream):
    with m.Server(0,upstream.server_port,name,health=False) as proxy, serve(proxy):
        inventory=[{"name":name,"digest":"sha256:"+digest,"size":1000}]
        proxy.monitor.set_health(True,[],installed=inventory)
        base=f"http://127.0.0.1:{proxy.server_port}"
        op=urllib.request.build_opener(urllib.request.ProxyHandler({}))
        def post(body,path="/api/generate"):
            req=urllib.request.Request(base+path,data=body,headers={"Content-Type":"application/json"})
            try:return op.open(req,timeout=2).status
            except urllib.error.HTTPError as e:return e.code
        for payload in [
            b'{"model":"demo:7b","model":"remote:cloud"}',
            b'{"model":"remote:cloud","model":"demo:7b"}',
            b'{"model":"demo:7b","options":{"temperature":1,"temperature":2}}',
            b'{"model":"demo:7b","options":{"temperature":NaN}}',
            b'{"model":"demo:7b","options":{"temperature":1e999}}',
            b'{"model":"demo:7b","prompt":"\xff"}',
            b'["demo:7b"]',
        ]:assert post(payload)==400,payload
        assert not posted and proxy.monitor.state()["requests"]==0
        assert post(b'{"model":"demo:7b","model":"other"}',"/monitor/select")==400
        payload=b'{ "model" : "demo:7b", "prompt" : "SYNTHETIC FIXTURE" }'
        assert post(payload)==200 and posted==[payload]
        assert "SYNTHETIC FIXTURE" not in json.dumps(proxy.monitor.state())
        with op.open(base+"/observatory") as r:
            assert "connect-src 'self'" in r.headers["Content-Security-Policy"]
            assert r.headers["X-Frame-Options"]=="DENY"
        def raw_request(headers,body=b"",duration=0):
            sock=socket.create_connection(("127.0.0.1",proxy.server_port),timeout=1)
            try:
                sock.sendall(headers+body)
                if duration:time.sleep(duration)
                result=sock.recv(4096)
                return result
            except (ConnectionResetError,BrokenPipeError,ConnectionAbortedError):return b""
            finally:sock.close()
        good=b'POST /api/generate HTTP/1.0\r\nHost: 127.0.0.1:'+str(proxy.server_port).encode()+b'\r\nContent-Type: application/json\r\n'
        response=raw_request(good+b'Content-Length: 10\r\nContent-Length: 10\r\n\r\n1234567890')
        assert b"400" in response,response
        response=raw_request(good+b'Transfer-Encoding: \r\nContent-Length: 10\r\n\r\n1234567890')
        assert b"411" in response,response
        response=raw_request(good+b'Content-Type: text/plain\r\nContent-Length: 10\r\n\r\n1234567890')
        assert b"400" in response,response
        # Reduce only fixture limits. No model request or real service touched.
        m.CLIENT_READ_TIMEOUT=.12;m.CLIENT_BODY_DEADLINE=.20
        response=raw_request(b"GET /monitor/state HTTP/1.0\r\nHost:",duration=.30)
        assert not response,response
        response=raw_request(good+b'Content-Length: 60\r\n\r\n',b'{"model":"demo:7b"}',duration=.30)
        assert not response or b"400" in response,response
        assert len(posted)==1 and proxy.monitor.state()["requests"]==1
        assert json.loads(op.open(base+"/monitor/state",timeout=1).read())["finished"]==1
        print("PASS: duplicate keys/length, nonfinite/invalid UTF-8 JSON, slow header/body blocked before routing; valid bytes unchanged, state responsive, CSP present")
