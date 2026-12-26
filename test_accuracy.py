import importlib.util
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
name="demo:7b"
dig1="sha256:"+"1"*64;dig2="sha256:"+"2"*64
def inventory(digest):
    return [{"name":name,"digest":digest,"size":1234,"loaded":True}]
mon=m.Monitor(name)
mon.set_health(True,inventory(dig1),installed=inventory(dig1))
epoch=mon.selection_epoch
mon.runner_sample(True,22.0,.5,model=name,rss_bytes=1024,selection_epoch=epoch)
assert mon.state()["runner"]["active"] is True
mon.set_health(True,inventory(dig2),installed=inventory(dig2))
assert mon.selection_epoch!=epoch and mon.model_digest==dig2
mon.runner_sample(True,99.0,.5,model=name,rss_bytes=9999,selection_epoch=epoch)
assert mon.state()["runner"]["cpu"] is None and mon.state()["runner"]["rss_bytes"] is None
mon.runner_sample(True,18.0,.5,model=name,rss_bytes=2048,selection_epoch=mon.selection_epoch)
assert mon.state()["runner"]["rss_bytes"]==2048
mon.set_health(False,[],installed=None,loaded_known=False)
assert mon.state()["runner"]["active"] is False
mon.runner_sample(True,80.0,.5,model=name,rss_bytes=9999,selection_epoch=mon.selection_epoch)
assert mon.state()["runner"]["cpu"] is None
print("PASS: same-tag digest replacement rejects stale runner epoch; provider disconnect clears attribution")

# Reproduce a delayed explicit model mismatch with concurrent observed progress.
mon=m.Monitor(name)
mon.set_health(True,inventory(dig1),installed=inventory(dig1))
a=mon.begin(name,"/api/chat","Local client",True);b=mon.begin(name,"/api/chat","Ollama CLI")
mon.inspect(a,{"message":{"content":"synthetic"},"logprobs":[{"token":"synthetic"}]})
mon.inspect(b,{"model":name,"message":{"content":"synthetic"}})
assert mon.state()["fragments"]==2 and mon.state()["activity_revision"]==0
mon.inspect(a,{"model":"different:7b","done":True,"prompt_eval_count":99,"eval_count":88})
mon.inspect(b,{"model":name,"message":{"content":"synthetic"}})
state=mon.state()
assert state["fragments"]==2 and state["activity_revision"]==1, state
bad=next(r for r in state["active"] if r["id"]==a)
assert bad["model_match"] is False and bad["fragments"]==bad["live_tokens"]==bad["live_packets"]==0 and bad["progress_age"] is None
mon.inspect(a,{"model":"different:7b","done":True})
assert mon.state()["activity_revision"]==1 and mon.state()["fragments"]==2
mon.end(a,True)
mon.inspect(b,{"model":name,"done":True,"prompt_eval_count":3,"eval_count":5})
mon.end(b,True);state=mon.state()
assert (state["total_input"],state["total_output"],state["failed"],state["finished"])==(3,5,1,1)
assert "synthetic" not in str(state)
print("PASS: repeated mismatch retracts only rejected request progress and exact counts, preserves concurrent valid progress, no request text retained")

# Verify watchdog itself resets CPU baselines when the same tag switches digest
# during a command sample; not merely the final state's update guard.
now=[0.0]
class Stop:
    waits=[]
    def is_set(self):return len(self.waits)>=4
    def wait(self,delay):self.waits.append(delay);now[0]+=delay
class Server:
    monitor=m.Monitor(name)
    stop_event=Stop()
server=Server();server.monitor.set_health(True,inventory(dig1),installed=inventory(dig1))
sample_calls=[];applied=[];original_sample=server.monitor.runner_sample
def sample(*args,**kwargs):
    original_sample(*args,**kwargs)
    applied.append((server.monitor.selection_epoch,server.monitor.state()["runner"]["cpu"]))
server.monitor.runner_sample=sample
def snapshot(model):
    sample_calls.append(model)
    if len(sample_calls)==2:
        server.monitor.set_health(True,inventory(dig2),installed=inventory(dig2))
    return {123:(float(len(sample_calls)),1024)}
oldclock=m.time.monotonic;oldsnapshot=m.runner_snapshot
try:
    m.time.monotonic=lambda:now[0];m.runner_snapshot=snapshot
    # Health and runner samples must share the same synthetic clock.
    server.monitor.set_health(True,inventory(dig1),installed=inventory(dig1))
    m.watch_runner(server)
finally:
    m.time.monotonic=oldclock;m.runner_snapshot=oldsnapshot
assert len(applied)==4 and applied[1][1] is None and applied[2][1] is None and applied[3][1]>0,applied
print("PASS: same-tag digest switch during watchdog sample resets baseline before new CPU attribution")
