"""Synthetic loopback metrics tests; no server/model startup or inference."""
import local_inventory as m
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import threading,time
BASE=b"""# HELP llamacpp:prompt_tokens_total Number of prompt tokens processed
llamacpp:prompt_tokens_total 120
llamacpp:tokens_predicted_total 30
llamacpp:requests_processing 1
llamacpp:requests_deferred 0
llamacpp:predicted_tokens_seconds 15.5
other_metric{secret="fixture-only"} 1
"""
assert m.parse_metrics(BASE)==dict(processed_input=120,processed_output=30,active_requests=1,queued_requests=0,output_tokens_per_second=15.5)
for raw in (BASE+b"llamacpp:prompt_tokens_total 2\n",BASE.replace(b"120",b"1.1"),BASE.replace(b"120",b"1e999"),BASE.replace(b"120",b"0"*65),BASE.replace(b"120",b"NaN"),BASE.replace(b"120",b"-1"),BASE.replace(b"120",b"9007199254740992"),BASE.replace(b"prompt_tokens_total 120",b'prompt_tokens_total{model="fixture"} 120'),BASE.replace(b"llamacpp:requests_deferred 0\n",b"")):
    try:m.parse_metrics(raw);raise AssertionError("accepted unsafe metrics")
    except ValueError:pass
calls=[]
class Fixture(BaseHTTPRequestHandler):
    def log_message(self,*a):pass
    def do_GET(self):
        calls.append(self.path)
        if self.server.mode=="redirect":
            self.send_response(302);self.send_header("Location","/never");self.end_headers();return
        if self.server.mode=="oversize":
            self.send_response(200);self.send_header("Content-Length",str(m.LIMIT+1));self.end_headers();return
        self.send_response(200);self.send_header("Content-Length",str(len(BASE)));self.end_headers()
        try:
            if self.server.mode=="truncated":self.wfile.write(BASE[:20])
            elif self.server.mode=="drip":
                for byte in BASE:self.wfile.write(bytes([byte]));self.wfile.flush();time.sleep(.05)
            else:self.wfile.write(BASE)
        except OSError:pass
with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as server:
    server.mode="good";threading.Thread(target=server.serve_forever,daemon=True).start()
    adapter=m.Inventory("llamacpp",f"http://127.0.0.1:{server.server_port}",timeout=.4)
    assert not calls
    result=adapter.snapshot();assert result["metrics_available"] and "fixture-only" not in repr(result)
    for mode in ("redirect","oversize","truncated","drip"):
        server.mode=mode;start=time.monotonic();result=adapter.snapshot()
        assert not result["metrics_available"] and result["metrics"] is None
        assert time.monotonic()-start<1.2
    assert set(calls)=={"/metrics"}
    server.shutdown()
for url in ("http://example.invalid:1234","http://127.0.0.1:1234/slots","http://127.0.0.1:1234?model=x","http://127.0.0.1:1234@external.invalid"):
    try:m.Inventory("llamacpp",url);raise AssertionError("accepted remote")
    except ValueError:pass
print("PASS strict server metrics, no arbitrary fields, bounded transport, no redirects, loopback only")
