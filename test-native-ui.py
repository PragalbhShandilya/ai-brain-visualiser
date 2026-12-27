#!/usr/bin/env python3
"""Run invisible native WebKit resize/full-screen and opt-in discovery tests.

No actual Ollama or other local service is used. The fixture serves only a
small advertised model inventory; all POSTs to it are forbidden.
"""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import socket
import subprocess
import sys
import threading
import time
import urllib.request

ROOT=Path(__file__).resolve().parent

def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1",0))
        return sock.getsockname()[1]

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--layout-only",action="store_true")
    args=parser.parse_args()
    calls=[];route_test=False
    class OtherRuntime(BaseHTTPRequestHandler):
        def log_message(self,*args):pass
        def do_GET(self):
            calls.append(("GET",self.path))
            if self.path=="/v1/models":
                data={"data":[{"id":"private-instance-a"}]} if route_test else {"data":[{"id":"advertised/model","loaded":True,"active":True,"usage":99},{"id":"/private/path"}]}
            elif self.path=="/api/v1/models":
                data={"models":[{"key":"local/model","type":"llm","format":"mlx","size_bytes":7714091504,"max_context_length":131072,
                                  "loaded_instances":[{"id":"private-instance-a","config":{"context_length":4096}},
                                                      {"id":"private-instance-b","config":{"context_length":8192}},
                                                      {"id":"private-instance-c","config":{}}],"description":"SYNTHETIC_SECRET"}]}
            else:self.send_error(404);return
            raw=json.dumps(data).encode()
            self.send_response(200);self.send_header("Content-Length",str(len(raw)));self.end_headers();self.wfile.write(raw)
        def do_POST(self):
            calls.append(("POST",self.path));self.send_error(403)
    class OfflineOllama(BaseHTTPRequestHandler):
        def log_message(self,*args):pass
        def do_GET(self):self.send_error(503)
        def do_POST(self):raise AssertionError("Native UI fixtures must not infer")
    with ThreadingHTTPServer(("127.0.0.1",0),OtherRuntime) as fixture, ThreadingHTTPServer(("127.0.0.1",0),OfflineOllama) as ollama:
        for server in (fixture,ollama):threading.Thread(target=server.serve_forever,daemon=True).start()
        monitor_port=port()
        assert monitor_port not in (11434,11435,fixture.server_port,ollama.server_port)
        monitor_origin=f"http://127.0.0.1:{monitor_port}"
        proc=subprocess.Popen([sys.executable,"-I","-B",str(ROOT/"gemma-monitor.py"),"--port",str(monitor_port),
                               "--upstream-port",str(ollama.server_port),"--instance-id","native-ui-fixture"],
                              cwd=ROOT,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        try:
            for _ in range(30):
                try:
                    with urllib.request.urlopen(monitor_origin+"/monitor/state",timeout=.5) as response:
                        assert json.load(response)["instance_id"]=="native-ui-fixture"
                    break
                except OSError:time.sleep(.2)
            else:raise RuntimeError("Own fixture monitor unavailable.")
            subprocess.run(["swift","test_layout.swift",monitor_origin+"/observatory"],cwd=ROOT,check=True,timeout=35)
            assert calls==[],calls
            if not args.layout_only:
                subprocess.run(["swift","test_discovery_ui.swift",monitor_origin+"/observatory",f"http://127.0.0.1:{fixture.server_port}"],cwd=ROOT,check=True,timeout=25)
                assert calls==[("GET","/v1/models"),("GET","/v1/models"),("GET","/api/v1/models")],calls
                route_test=True
                subprocess.run(["swift","test_external_route_ui.swift",monitor_origin+"/observatory",f"http://127.0.0.1:{fixture.server_port}"],cwd=ROOT,check=True,timeout=25)
                assert calls[-2:]==[("GET","/api/v1/models"),("GET","/v1/models")] and len(calls)==5,calls
            print("PASS: native layout and explicit discovery fixtures; zero automatic discovery or inference.")
        finally:
            proc.terminate();proc.wait(timeout=5)
            fixture.shutdown();ollama.shutdown()
if __name__=="__main__":main()
