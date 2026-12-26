from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
import threading,subprocess,sys
hits=[]
class Target(BaseHTTPRequestHandler):
 def log_message(self,*a):pass
 def do_GET(self):
  hits.append(True);self.send_response(200);self.end_headers()
class Redirect(BaseHTTPRequestHandler):
 def log_message(self,*a):pass
 def do_GET(self):
  self.send_response(302);self.send_header("Location",f"http://127.0.0.1:{target.server_port}/unexpected");self.send_header("Content-Length","0");self.end_headers()
with ThreadingHTTPServer(("127.0.0.1",0),Target) as target,ThreadingHTTPServer(("127.0.0.1",0),Redirect) as redirect:
 for s in (target,redirect):threading.Thread(target=s.serve_forever,daemon=True).start()
 subprocess.run([sys.argv[1] if len(sys.argv)>1 else "./test_redirect",f"http://127.0.0.1:{redirect.server_port}/monitor/state"],check=True,timeout=10)
 assert not hits,hits
print("PASS: redirect destination never contacted")
