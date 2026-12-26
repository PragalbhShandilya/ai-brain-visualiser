"""Exercise the app-owned explicit llama.cpp metrics endpoint end-to-end, never inference."""
import http.client,importlib.util,json,threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
spec=importlib.util.spec_from_file_location('monitor','gemma-monitor.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
requests=[];SENTINEL='SYNTHETIC_PRIVATE_FIELD'
class Fixture(BaseHTTPRequestHandler):
    body=(b'llamacpp:prompt_tokens_total 120\nllamacpp:tokens_predicted_total 30\n'
          b'llamacpp:requests_processing 1\nllamacpp:requests_deferred 0\nllamacpp:predicted_tokens_seconds 15.5\n'
          b'# arbitrary comment SYNTHETIC_PRIVATE_FIELD\nunknown_metric{id="SYNTHETIC_PRIVATE_FIELD"} 123\n')
    def log_message(self,*args):pass
    def do_GET(self):
        requests.append(('GET',self.path));assert self.path=='/metrics'
        self.send_response(200);self.send_header('Content-Length',str(len(self.body)));self.end_headers();self.wfile.write(self.body)
    def do_POST(self):
        requests.append(('POST',self.path));raise AssertionError('No inference allowed')
def start(server):threading.Thread(target=server.serve_forever,daemon=True).start()
with ThreadingHTTPServer(('127.0.0.1',0),Fixture) as fixture,m.Server(0,65534,health=False,instance_id='owned') as monitor:
    start(fixture);start(monitor);origin=f'http://127.0.0.1:{monitor.server_port}';target=f'http://127.0.0.1:{fixture.server_port}'
    query={'kind':'llamacpp','origin':target};headers={'Origin':origin,'X-Observatory-Instance':'owned','Content-Type':'application/json'}
    def post(payload,extra=headers):
        c=http.client.HTTPConnection('127.0.0.1',monitor.server_port,timeout=3)
        try:
            c.request('POST','/monitor/experimental-inventory',json.dumps(payload),headers=extra)
            r=c.getresponse();return r.status,json.loads(r.read())
        finally:c.close()
    assert requests==[]
    assert post(query,{})[0]==403
    assert post(query,{**headers,'X-Observatory-Instance':'wrong'})[0]==403
    assert post(query,{**headers,'Origin':'http://example.invalid'})[0]==403
    for url in (origin,'http://127.0.0.1:65534','https://127.0.0.1:1234','http://example.invalid:1234'):
        assert post({'kind':'llamacpp','origin':url})[0]==400
    assert requests==[]
    status,state=post(query);assert status==200 and state['metrics_available'] is True and state['metrics']['processed_input']==120 and state['metrics']['active_requests']==1
    assert state['capabilities']=={'server_metrics':True,'exact_usage':False,'routing':False} and SENTINEL not in json.dumps(state)
    Fixture.body=b'llamacpp:prompt_tokens_total 120\n';status,state=post(query)
    assert status==200 and state['metrics_available'] is False and state['metrics'] is None
    assert requests==[('GET','/metrics'),('GET','/metrics')]
    s=monitor.monitor.state();assert s['requests']==s['total_input']==s['total_output']==0 and not s['installed_models'] and not s['active'] and SENTINEL not in json.dumps(s)
    monitor.shutdown();fixture.shutdown()
print('PASS: explicit owned-origin llama.cpp metrics GET only, blocked remote/self/upstream, malformed unavailable, no Ollama attribution or fixture text retained')
