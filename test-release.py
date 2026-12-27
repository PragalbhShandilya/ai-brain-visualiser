#!/usr/bin/env python3
"""Relocate/unzip the candidate; smoke-test its actual native executable using
a nonexistent host Python PATH, isolated WebKit, and loopback fixtures.
No real inference or global configuration mutation.
"""
import argparse, hashlib, json, os, plistlib, re, socket, subprocess, tempfile, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

def open_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1",0));return sock.getsockname()[1]
def make_provider(tags,loaded,inventory_ok=True):
    calls={"GET":0,"POST":0}
    class Provider(BaseHTTPRequestHandler):
        def log_message(self,*args):pass
        def do_GET(self):
            calls["GET"]+=1
            if self.path=="/api/version":payload={"version":"fixture"}
            elif self.path=="/api/tags":
                if not inventory_ok:self.send_error(503);return
                payload={"models":tags}
            elif self.path=="/api/ps":payload={"models":loaded}
            elif self.path=="/monitor/state":payload={"version":"gemma-native-1","instance_id":"unrelated-fixture"}
            else:self.send_error(404);return
            data=json.dumps(payload).encode();self.send_response(200)
            self.send_header("Content-Type","application/json");self.send_header("Content-Length",str(len(data)));self.end_headers();self.wfile.write(data)
        def do_POST(self):
            calls["POST"]+=1;self.send_error(403,"Smoke tests must never infer")
    server=ThreadingHTTPServer(("127.0.0.1",0),Provider)
    thread=threading.Thread(target=server.serve_forever,daemon=True);thread.start()
    return server,calls
def run_smoke(app,upstream,root,expect_ok=True,port=None):
    if port is None:
        port=open_port()
        while port==upstream or port==11435:port=open_port()
    env={"HOME":str(root),"TMPDIR":str(root),"PATH":"/no-host-python-or-xcode",
         "PYTHONHOME":"/deliberately-invalid-host-python","PYTHONPATH":"/deliberately-invalid-user-site","VIRTUAL_ENV":"/invalid"}
    result=subprocess.run([str(app/"Contents/MacOS/Observatory"),"--smoke-test",str(port),str(upstream)],
                          env=env,capture_output=True,text=True,timeout=25)
    if not expect_ok:
        assert result.returncode!=0 and "SMOKE FAIL:" in result.stderr,(result.returncode,result.stdout,result.stderr[-500:])
        return None
    assert result.returncode==0,(result.returncode,result.stdout,result.stderr[-500:])
    line=next((line for line in result.stdout.splitlines() if line.startswith("SMOKE PASS ")),None)
    assert line,result.stdout
    return json.loads(line.removeprefix("SMOKE PASS "))
def run_multi_window_smoke(app,upstream,root,windowless=False):
    port=open_port()
    while port==upstream or port==11435:port=open_port()
    env={"HOME":str(root),"TMPDIR":str(root),"PATH":"/no-host-python-or-xcode","PYTHONHOME":"/deliberately-invalid-host-python"}
    result=subprocess.run([str(app/"Contents/MacOS/Observatory"),("--windowless-monitor-smoke-test" if windowless else "--multi-window-smoke-test"),str(port),str(upstream)],env=env,capture_output=True,text=True,timeout=30)
    assert result.returncode==0 and ("WINDOWLESS PASS:" if windowless else "MULTI WINDOW PASS:") in result.stdout, (result.returncode,result.stdout,result.stderr[-500:])
    print(result.stdout.strip())
def main():
    p=argparse.ArgumentParser();p.add_argument("archive",type=Path);p.add_argument("--real-ollama",action="store_true",help="also read actual local inventory, never infer");args=p.parse_args()
    archive=args.archive.resolve();sidecar=archive.with_name(archive.name+".sha256")
    with archive.open("rb") as fp:digest=hashlib.file_digest(fp,"sha256").hexdigest()
    assert sidecar.read_text().split()[0]==digest,"ZIP checksum mismatch"
    with tempfile.TemporaryDirectory(prefix="relocated candidate ") as scratch:
        root=Path(scratch)
        subprocess.run(["/usr/bin/ditto","-x","-k",str(archive),str(root)],check=True)
        app=next(root.glob("*.app"))
        subprocess.run(["/usr/bin/codesign","--verify","--deep","--strict",str(app)],check=True)
        plist=plistlib.loads((app/"Contents/Info.plist").read_bytes())
        assert plist["ObservatoryBundledRuntime"] and plist["LSMinimumSystemVersion"]=="14.0"
        beta_match=re.search(r"beta\.(\d+)\.",archive.name) or re.search(r"beta\.(\d+)-",archive.name)
        beta=int(beta_match.group(1)) if beta_match else 0
        if archive.name.endswith("-3.0.0-macos-arm64-private-qa.zip"):
            assert plist["CFBundleShortVersionString"]=="3.0.0" and plist["CFBundleVersion"]=="30029"
            beta=29  # Feature gate for stable source version, monotonic build 30029.
        if archive.name.endswith("-3.0.1-macos-arm64-private-qa.zip"):
            assert plist["CFBundleShortVersionString"]=="3.0.1" and plist["CFBundleVersion"]=="30030"
            beta=30
        if archive.name.endswith("-3.0.2-macos-arm64-private-qa.zip"):
            assert plist["CFBundleShortVersionString"]=="3.0.2" and plist["CFBundleVersion"]=="30031"
            beta=31
        if beta: assert plist["CFBundleVersion"]==str(30000+beta)
        assert app.name=="AI Brain Visualiser.app" and plist["CFBundleDisplayName"]=="AI Brain Visualiser" and plist["CFBundleIdentifier"]=="local.ai.brainvisualiser.beta"
        assert (app/"Contents/Resources/runtime/python/bin/python3").exists()
        assert not (app/"Contents/Resources/python-path.txt").exists()
        assert len(list((app/"Contents/Resources/ThirdPartyNotices").glob("LICENSE.*.txt")))>=20
        res=app/"Contents/Resources"
        assert not (res/"routing-control.py").exists() and not (res/"ollama-bridge.py").exists()
        expected={"gemma-monitor.py","index.html","AppIcon.icns","AppIcon.png","runtime","ThirdPartyNotices","ReleaseManifest.json","PrivateBetaReadme.txt","LICENSE"}
        if beta>=4:expected.add("local_inventory.py")
        if beta>=9:expected.add("device_resources.py")
        if beta>=28:expected.add("routed_usage.py")
        assert {x.name for x in res.iterdir()}==expected
        manifest=json.loads((res/"ReleaseManifest.json").read_text());assert not manifest["working_tree_dirty"]
        if beta>=2: assert "MenuBarMonitor.swift" in manifest["source_files_sha256"]
        for name in ("gemma-monitor.py","index.html","AppIcon.icns","AppIcon.png","LICENSE")+(("local_inventory.py",) if beta>=4 else ())+(("device_resources.py",) if beta>=9 else ())+(("routed_usage.py",) if beta>=28 else ()):
            assert hashlib.sha256((res/name).read_bytes()).hexdigest()==manifest["source_files_sha256"][name],name
        assert b"Copyright (c) 2026 Pragalbh Shandilya" in (res/"LICENSE").read_bytes()
        print("PASS: exact bundled source hashes and clean source commit",manifest["source_commit"])
        assert open_port()!=11435
        offline=run_smoke(app,open_port(),root)
        assert offline["title"].startswith("AI Brain Visualiser") and offline["visualisers"]==["Visualiser 1","Visualiser 2"],offline
        if beta>=9: assert len(offline["deviceResources"])==4 and all(isinstance(v,str) for v in offline["deviceResources"]),offline
        if beta>=29: assert offline["guidedSetupAvailable"] is True,offline
        assert "unavailable" in offline["note"].lower() and not offline["choices"] and not offline["model"],offline
        print("PASS: relocated app, no host Python/Xcode PATH, Ollama absent; setup shown, no prompts.")
        cases=[
            ([],[],True,[],"","No confirmed local models"),
            ([{"name":"llama3:8b","size":4000000000},{"name":"qwen:7b","size":3500000000},
              {"name":"gemini:cloud","size":1,"remote_model":"remote"},{"name":"unknown:1","size":0}],
             [{"name":"qwen:7b","size":3500000000,"size_vram":2500000000}],True,["qwen:7b","llama3:8b"],"qwen:7b","Loaded (reported)" if beta>=29 else "Loaded · idle"),
            ([{"name":"remote:cloud","size":0,"remote_host":"https://example.invalid"}],[],True,[],"","No confirmed local models"),
            ([],[],False,[],"","inventory unavailable" if beta>=29 else "inventory is unavailable")]
        for tags,loaded,inventory_ok,choices,selected,note in cases:
            server,calls=make_provider(tags,loaded,inventory_ok)
            try:
                actual=run_smoke(app,server.server_port,root)
                assert actual["choices"]==choices and actual["model"]==selected and note.lower() in actual["note"].lower(),actual
                assert calls["GET"]>0 and calls["POST"]==0,calls
                print("PASS: setup fixture",note,"choices",len(choices),"selected",selected or "none","POSTs",calls["POST"])
            finally:server.shutdown();server.server_close()
        # Occupied port, even with a familiar version sentinel, must not be adopted.
        occupied,calls=make_provider([],[])
        try:run_smoke(app,open_port(),root,expect_ok=False,port=occupied.server_port)
        finally:occupied.shutdown();occupied.server_close()
        print("PASS: occupied monitor port refused rather than adopting an unrelated server.")
        if beta>=6:
            fixture,calls=make_provider([{"name":"qwen:7b","size":3500000000,"digest":"fixture-model"}],[])
            try:
                run_multi_window_smoke(app,fixture.server_port,root)
                if beta>=28:run_multi_window_smoke(app,fixture.server_port,root,windowless=True)
                assert calls["POST"]==0,calls
            finally:fixture.shutdown();fixture.server_close()
        if args.real_ollama:
            real=run_smoke(app,11434,root)
            print("PASS: actual local Ollama read-only discovery; candidates",len(real["choices"]),"selection available",bool(real["model"]))
    print("PASS: private zip checksum, relocated signed native launch, isolated bundled runtime and first-run cases.")
if __name__=="__main__":main()
