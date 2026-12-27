"""The default monitor startup must ignore arbitrary ambient restore metadata."""
import json,os,socket,subprocess,sys,threading,time,urllib.request
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
NAME='demo:7b';SENTINEL='SYNTHETIC_UNTRUSTED_HANDOFF'
class Mock(BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def do_POST(self):raise AssertionError('No inference allowed')
    def do_GET(self):
        value={'version':'0.20.0'} if self.path=='/api/version' else {'models':[{'name':NAME,'size':1024,'digest':'a'*64}]} if self.path=='/api/tags' else {'models':[]}
        data=json.dumps(value).encode();self.send_response(200);self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
class FixtureServer(ThreadingHTTPServer):
    # server_close joins request workers; stop the serving thread before closing.
    daemon_threads=False
with FixtureServer(('127.0.0.1',0),Mock) as fixture:
    fixture_thread=threading.Thread(target=fixture.serve_forever)
    fixture_thread.start()
    app=None
    try:
        with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
        fake={'model':NAME,'active':[],'total_input':999,'input_reports':1,'finished':1,'requests':1,'recent':[{'model':NAME,'client':SENTINEL,'input':999,'status':'complete'}]}
        env=dict(os.environ,OBSERVATORY_RESTORE_STATE=json.dumps(fake))
        app=subprocess.Popen([sys.executable,'-I','-B',str(Path(__file__).with_name('gemma-monitor.py')),'--port',str(port),'--upstream-port',str(fixture.server_port),'--model',NAME,'--instance-id','restore-test'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        for _ in range(50):
            try:
                with urllib.request.urlopen(f'http://127.0.0.1:{port}/monitor/state',timeout=.5) as response:s=json.load(response)
                if s['instance_id']=='restore-test' and s['model_ready']:break
            except OSError:pass
            time.sleep(.1)
        else:raise AssertionError('Fixture health unavailable')
        assert s['requests']==s['finished']==s['total_input']==s['input_reports']==0 and not s['recent']
        assert SENTINEL not in json.dumps(s)
    finally:
        try:
            if app is not None:
                if app.poll() is None:app.terminate()
                app.wait(timeout=5)
        finally:
            fixture.shutdown()
            fixture_thread.join(timeout=5)
            assert not fixture_thread.is_alive(), 'Fixture server did not stop'
print('PASS: startup ignores ambient historical metadata and starts an empty session; no inference')
