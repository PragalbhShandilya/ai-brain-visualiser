"""Actual isolated foreground source preview lifecycle on preinstalled Python.
Synthetic read-only provider fixtures only. Never starts a model or browser.
"""
import http.client
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler,HTTPServer
from pathlib import Path

ROOT=Path(__file__).resolve().parent
CMD=ROOT/"Start Visualiser.cmd"
LAUNCH=[sys.executable,"-I","-B",str(ROOT/"portable_app.py")]
GETS=[];POSTS=[]
class Fixture(BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def do_GET(self):
        GETS.append(self.path)
        if self.path=="/api/version":row={"version":"fixture"}
        elif self.path=="/api/tags":row={"models":[]}
        elif self.path=="/api/ps":row={"models":[]}
        elif self.path=="/api/v1/models":row={"models":[]}
        elif self.path=="/v1/models":row={"data":[{"id":"synthetic-advertised"}]}
        elif self.path=="/observatory-bridge/status":row={}
        else:self.send_error(404);return
        data=json.dumps(row).encode();self.send_response(200);self.send_header("Content-Length",str(len(data)));self.end_headers();self.wfile.write(data)
    def do_POST(self):
        POSTS.append(self.path);self.send_error(403)
def free_port():
    with socket.socket() as sock:sock.bind(("127.0.0.1",0));return sock.getsockname()[1]
def serve(server):
    threading.Thread(target=server.serve_forever,daemon=True).start()
def request(port,path,method="GET",body=None,headers=None):
    conn=http.client.HTTPConnection("127.0.0.1",port,timeout=2)
    try:
        conn.request(method,path,body=body,headers=headers or {})
        response=conn.getresponse()
        return response.status,dict(response.getheaders()),response.read()
    finally:conn.close()
def state(port):
    code,_,body=request(port,"/monitor/state");assert code==200
    return json.loads(body)
def stop_owned(proc):
    # Send only to the child/process group we created. Windows CI may not
    # have a controlling console to receive CTRL_BREAK_EVENT.
    if proc.poll() is not None:return
    graceful=False
    try:
        proc.send_signal(signal.CTRL_BREAK_EVENT if sys.platform=="win32" else signal.SIGINT)
        proc.wait(timeout=5);graceful=proc.returncode==0
    except (OSError,subprocess.TimeoutExpired):pass
    finally:
        if proc.poll() is None:proc.terminate()
        try:proc.wait(timeout=5)
        except subprocess.TimeoutExpired:proc.kill();proc.wait(timeout=5)
    if sys.platform!="win32":assert graceful,"Foreground SIGINT did not end owned monitor cleanly"
    else:print("Windows CTRL_BREAK_EVENT verified" if graceful else "Windows console signal unverified in this runner; owned child terminated for fixture cleanup")
def spawn(port,upstream):
    kwargs={"creationflags":subprocess.CREATE_NEW_PROCESS_GROUP} if sys.platform=="win32" else {}
    return subprocess.Popen(LAUNCH+["--port",str(port),"--upstream-port",str(upstream)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,**kwargs)
def await_ready(proc,port):
    end=time.monotonic()+10
    while time.monotonic()<end:
        assert proc.poll() is None,"Portable process exited early"
        try:
            result=state(port)
            if result.get("instance_id") and result.get("discovery_available") is True and result.get("resources",{}).get("age") is not None:return result
        except (OSError,http.client.HTTPException):pass
        time.sleep(.15)
    raise AssertionError("Owned portable monitor did not become ready")
def check_wrapper():
    if os.name=="nt":
        text=CMD.read_text()
        assert 'set "PYTHON_MANAGER_AUTOMATIC_INSTALL=false"' in text and 'set "PYLAUNCHER_ALLOW_INSTALL="' in text and 'set "PYLAUNCHER_ALWAYS_INSTALL="' in text
        assert "py -0p" in text and "py -3" not in text
        # Exercise the actual CMD with the runner's known existing Python;
        # no manager can select or download anything. Test missing explicit
        # input fails closed even if py exists.
        shell='cmd.exe /d /s /c ""Start Visualiser.cmd" --help"'
        result=subprocess.run(shell,cwd=ROOT,env={**os.environ,"AI_BRAIN_PYTHON":sys.executable},capture_output=True,timeout=10)
        assert result.returncode==0 and b"--upstream-port" in result.stdout,result
        missing=subprocess.run(shell,cwd=ROOT,env={**os.environ,"AI_BRAIN_PYTHON":r"C:\synthetic-missing\python.exe"},capture_output=True,timeout=10)
        assert missing.returncode!=0 and b"Nothing was downloaded" in missing.stdout,missing
        # Verify the ordinary read-only default path when the hosted
        # Windows environment actually advertises an installed 3.9+ exe.
        env={**os.environ,"PYTHON_MANAGER_AUTOMATIC_INSTALL":"false"}
        for key in ("AI_BRAIN_PYTHON","PYLAUNCHER_ALLOW_INSTALL","PYLAUNCHER_ALWAYS_INSTALL","PYLAUNCHER_DRYRUN"):env.pop(key,None)
        if shutil.which("py.exe"):
            listing=subprocess.run(["py","-0p"],env=env,capture_output=True,text=True,timeout=10)
            candidates=[]
            for line in listing.stdout.splitlines():
                match=re.search(r"([A-Za-z]:\\.*\.exe)\s*$",line)
                if not match or "windowsapps" in match.group(1).lower() or not Path(match.group(1)).is_file():continue
                version=subprocess.run([match.group(1),"-I","-B","-c","import sys;sys.exit(0 if sys.version_info>=(3,9) else 1)"],env=env,capture_output=True,timeout=5)
                if version.returncode==0:candidates.append(match.group(1))
            if candidates:
                default=subprocess.run(shell,cwd=ROOT,env=env,capture_output=True,timeout=10)
                assert default.returncode==0 and b"--upstream-port" in default.stdout,default
                print("Windows default wrapper via installed-runtime listing verified")
            else:print("Windows runtime launcher lists no usable 3.9+ non-alias executable; default route unavailable, explicit path verified")
        else:print("Windows py.exe absent; default enumeration unavailable, explicit path verified")
    else:
        result=subprocess.run(["sh",str(ROOT/"start-visualiser.sh"),"--help"],cwd=ROOT,capture_output=True,timeout=10)
        assert result.returncode==0 and b"--upstream-port" in result.stdout,result
check_wrapper()
# Invalid CLI values must fail before creating/starting a server.
for args in (["--port","0"],["--port","65536"],["--port","11434"]):
    result=subprocess.run(LAUNCH+args,cwd=ROOT,capture_output=True,timeout=5)
    assert result.returncode!=0 and b"http://127.0.0.1:" not in result.stdout,result
with HTTPServer(("127.0.0.1",0),Fixture) as upstream,HTTPServer(("127.0.0.1",0),Fixture) as inventory:
    serve(upstream);serve(inventory)
    viewer=free_port();assert viewer not in {11435,11434,upstream.server_port,inventory.server_port}
    proc=spawn(viewer,upstream.server_port)
    try:
        s=await_ready(proc,viewer)
        assert s["ui_mode"]=="portable" and re.fullmatch(r"[0-9a-f]{32}",s["instance_id"])
        expected="windows" if sys.platform=="win32" else "linux" if sys.platform.startswith("linux") else "macos" if sys.platform=="darwin" else "unknown"
        assert s["host_platform"]==expected and s["requests"]==0 and s["total_input"]==s["total_output"]==0
        resources=s["resources"];assert resources["platform"]==expected and "memory_convention" in resources and "network_scope" in resources
        if expected in ("windows","linux"):
            assert s["runner"]["available"] is False and s["runner"]["cpu"] is None and s["runner"]["rss_bytes"] is None
            assert s["power"]["watts"] is None and s["ai_power"]["watts"] is None
            assert resources["memory_total_bytes"] is not None and resources["memory_total_bytes"]>0,resources
        if expected=="windows":assert resources["network_rx_bytes_s"] is None and resources["network_tx_bytes_s"] is None
        # Hosted Windows/Linux run the actual platform adapter, not only mocks.
        # Wait for one adjacent low-rate sample; no artificial workload.
        if expected in ("linux","windows"):
            if expected=="linux":
                from linux_resources import LinuxResources
                adapter=LinuxResources()
            else:
                from windows_resources import WindowsResources
                adapter=WindowsResources()
            cpu_supported=adapter.cpu() is not None
            net_supported=bool(adapter.network())
            deadline=time.monotonic()+7
            while time.monotonic()<deadline:
                resources=state(viewer)["resources"]
                if (not cpu_supported or resources["cpu_percent"] is not None) and (not net_supported or resources["network_rx_bytes_s"] is not None and resources["network_tx_bytes_s"] is not None):break
                time.sleep(.25)
            if cpu_supported:assert 0<=resources["cpu_percent"]<=100,resources
            else:assert resources["cpu_percent"] is None,resources
            if net_supported:assert resources["network_rx_bytes_s"]>=0 and resources["network_tx_bytes_s"]>=0,resources
            print("Native hosted resource adapter:",expected,"CPU reported",cpu_supported,"network reported",net_supported,"no model inference")
        code,headers,page=request(viewer,"/observatory");assert code==200 and b'data-ui-mode="portable"' in page
        assert b'data-host-platform="'+expected.encode()+b'"' in page
        assert b"observatory-action://open-ollama" not in page and b"https://ollama.com/download/mac" not in page
        assert headers["Cache-Control"]=="no-store" and "connect-src 'self'" in headers["Content-Security-Policy"] and headers["X-Frame-Options"]=="DENY"
        assert request(viewer,"/observatory",headers={"Host":f"localhost:{viewer}"})[0]==400
        canonical=f"http://127.0.0.1:{viewer}";query=json.dumps({"kind":"mlx-lm","origin":f"http://127.0.0.1:{inventory.server_port}"})
        def control(origin,instance):
            return request(viewer,"/monitor/experimental-inventory","POST",query,{"Content-Type":"application/json","Origin":origin,"X-Observatory-Instance":instance})
        assert control("https://foreign.invalid",s["instance_id"])[0]==403
        assert control("null",s["instance_id"])[0]==403
        assert control(canonical,"other-instance")[0]==403
        assert control(f"http://localhost:{viewer}",s["instance_id"])[0]==403
        assert request(viewer,"/monitor/state","OPTIONS",headers={"Origin":"https://foreign.invalid"})[0]==403
        n=GETS.count("/v1/models")
        code,_,body=control(canonical,s["instance_id"]);assert code==200 and json.loads(body)["models"][0]["name"]=="synthetic-advertised"
        assert GETS.count("/v1/models")==n+1
        # Existing listener remains owned by first exact instance, not adopted.
        occupied=spawn(viewer,upstream.server_port)
        try:
            out,err=occupied.communicate(timeout=10);assert occupied.returncode!=0 and b"Could not exclusively bind" in err and not out
            assert state(viewer)["instance_id"]==s["instance_id"]
        finally:stop_owned(occupied)
        assert set(GETS)<={"/api/version","/api/tags","/api/ps","/v1/models","/observatory-bridge/status"} and not POSTS,GETS
        print("PASS actual portable owned launcher, canonical UI and CSP, wrong-origin/instance denial, explicit discovery only; device scope and unavailable metrics, occupied port refusal without adopting")
    finally:
        stop_owned(proc)
        out,err=proc.communicate(timeout=5)
        assert f"http://127.0.0.1:{viewer}/observatory".encode() in out and b"Open this URL in your existing browser" in out
        upstream.shutdown();inventory.shutdown()
print("PASS portable source lifecycle, no real provider requests, no browser launch")
