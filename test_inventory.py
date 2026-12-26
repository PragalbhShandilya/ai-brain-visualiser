import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import unittest
from unittest.mock import patch
from local_inventory import Inventory, LIMIT

LM, API = "lmstudio", "openai-compatible"
BASE = "http://localhost:1234"


class Discovery(unittest.TestCase):
    def fetch(self, payload, kind=LM, status=200, origin=BASE):
        with patch("local_inventory.http.client.HTTPConnection") as make:
            conn = make.return_value
            response = conn.getresponse.return_value
            response.status, response.length = status, 0
            response.read.return_value = payload if isinstance(payload, bytes) else json.dumps(payload).encode()
            result = Inventory(kind, origin).snapshot()
            conn.request.assert_called_once_with("GET", "/api/v1/models" if kind == LM else "/v1/models",
                                                 headers={"Accept": "application/json"})
            conn.close.assert_called_once()
            make.assert_called_once_with("::1" if "[::1]" in origin else "127.0.0.1",
                                         int(origin.rstrip("/").split(":")[-1]), timeout=1.5)
            return result

    def test_origins(self):
        for address in ["localhost.evil:80","127.1:80","127.0.0.2:80","[::ffff:127.0.0.1]:80",
                        "localhost:1/path","a:b@localhost:1234","localhost:1#","localhost:1?",
                        "localhost:0","localhost:65536","localhost","localhost:80\n","example.org:1234"]:
            with self.assertRaises(ValueError):
                Inventory(API, "http://" + address)
        self.fetch({"data":[]}, API, origin="http://[::1]:8000/")
        self.fetch({"data":[]}, API, origin="http://127.0.0.1:8000")

    def test_states(self):
        rows = self.fetch({"models":[{"key":"a"},{"key":"b","loaded_instances":[]},
                                     {"key":"c","loaded_instances":[{"id":"instance"}]}]})["models"]
        self.assertEqual([x["loaded"] for x in rows], [None,False,True])
        self.assertEqual([x["loaded_instances"] for x in rows], [None,0,1])
        self.assertTrue(all(x["installed"] is x["active"] is x["usage"] is None for x in rows))

    def test_documented_nullable_format(self):
        payload={"models":[
            {"key":"local/model","type":"llm","format":None,
             "loaded_instances":[{"id":"local/model","config":{"context_length":4096}}],
             "description":"FIXTURE_PRIVATE_TEXT"},
            {"key":"remote-model","format":None,"remote_host":"https://example.invalid"},
            {"key":"wrong-type","type":None,"format":None},
            {"key":"wrong-format","format":False}]}
        state=self.fetch(payload)
        self.assertEqual(state["excluded_models"],3)
        row=state["models"][0]
        self.assertEqual(row["name"],"local/model")
        self.assertIs(row["loaded"],True)
        self.assertIsNone(row["usage"])
        self.assertIsNone(row["active"])
        self.assertFalse(row["identity_verified"])
        self.assertFalse(row["routable"])
        self.assertEqual(row["locality"],"unverified")
        self.assertNotIn("FIXTURE_PRIVATE_TEXT",json.dumps(state))
        self.assertEqual(self.fetch({"data":[{"id":"unknown","format":None}]},API)["models"],[])

    def test_namespaces(self):
        data = {"data":[{"id":"a","loaded":True,"active":True,"usage":42}]}
        item = self.fetch(data, API)["models"][0]
        self.assertIsNone(item["loaded"])
        self.assertIsNone(item["active"])
        self.assertIsNone(item["usage"])
        self.assertFalse(item["routable"])
        others = [self.fetch({"models":[{"key":"a"}]})["models"][0],
                  self.fetch(data,API,origin="http://localhost:5678")["models"][0]]
        self.assertEqual(len({r["model_id"] for r in [item]+others}),3)

    def test_ambiguity(self):
        state = self.fetch({"models":[{"key":"a"},{"key":"a","loaded_instances":None},
            {"key":"b","metadata":{"remote_host":"PRIVATE"}},{"key":"c:cloud"},
            {"key":"d","loaded_instances":[{}]},{"key":"e","local":False},
            {"key":"f","cloud":True},{"key":"g","config":{"prompt":"PRIVATE"}}]})
        self.assertEqual(state["excluded_models"],7)
        self.assertEqual(state["status"],"degraded")
        self.assertNotIn("PRIVATE",json.dumps(state))

    def test_generic_uncertain_origin(self):
        result = self.fetch({"data":[{"id":"foo","source":"ambiguous"},
                                    {"id":"bar","isCloud":True}]}, API)
        self.assertEqual(result["models"], [])
        self.assertEqual(result["excluded_models"], 2)

    def test_redirect_and_auth(self):
        for code in (301,302,307,308,401,403,500):
            result = self.fetch({},status=code)
            self.assertEqual(result["reason"],"http_"+str(code))
            self.assertIsNone(result["models"])

    def test_invalid(self):
        for bad in (b'not JSON',b'{"models":[],"models":[]}',{},[],{"models":None},b"x"*(LIMIT+1)):
            self.assertFalse(self.fetch(bad)["discovery_available"])
        self.assertEqual(self.fetch({"models":[]})["models"],[])

    def test_safe_display_ids(self):
        result=self.fetch({"data":[{"id":"ok/model"},{"id":"users/private"},{"id":"a/b/c"},
                    {"id":"C:/private"},{"id":"foo@private"},{"id":"a/../b"},{"id":"/secret"},{"id":"sk-"+"x"*20},{"id":"ghp_"+"x"*20}]},API)
        self.assertEqual([m["name"] for m in result["models"]],["ok/model"])
        self.assertNotIn("ok/model",result["models"][0]["model_id"])
        self.assertEqual(result["excluded_models"],8)

    def test_total_deadline(self):
        class Trickling(BaseHTTPRequestHandler):
            def log_message(self,*args):pass
            def do_GET(self):
                self.send_response(200);self.send_header("Content-Type","application/json");self.end_headers()
                try:
                    for b in b'{"data":[]}':
                        self.wfile.write(bytes([b]));self.wfile.flush();time.sleep(.08)
                except (BrokenPipeError,ConnectionResetError):pass
        with ThreadingHTTPServer(("127.0.0.1",0),Trickling) as server:
            t=threading.Thread(target=server.serve_forever,daemon=True);t.start()
            started=time.monotonic()
            result=Inventory(API,"http://127.0.0.1:"+str(server.server_port),timeout=.25).snapshot()
            elapsed=time.monotonic()-started
            self.assertFalse(result["discovery_available"])
            self.assertEqual(result["reason"],"timeout")
            self.assertLess(elapsed,.65)
            server.shutdown()
    def test_offline(self):
        for error in (TimeoutError,ConnectionRefusedError):
            with patch("local_inventory.http.client.HTTPConnection") as make:
                make.return_value.request.side_effect = error("PRIVATE")
                result = Inventory(API,BASE).snapshot()
                self.assertEqual(result["status"],"unavailable")
                self.assertIsNone(result["models"])
                self.assertNotIn("PRIVATE",str(result))
                make.return_value.close.assert_called_once()


if __name__ == "__main__":
    unittest.main()
