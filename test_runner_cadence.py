import importlib.util
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
now=[0.0]
class FakeStop:
    waits=[]
    def is_set(self):return len(self.waits)>=4
    def wait(self,delay):self.waits.append(delay);now[0]+=delay
class Server:
    monitor=m.Monitor("demo:7b")
    stop_event=FakeStop()
server=Server();server.monitor.model_ready=lambda:True
samples=iter([{123:(0,1024)},{123:(0,1024)},{123:(.1,1024)},{123:(.2,1024)}])
original_clock=m.time.monotonic;original_snapshot=m.runner_snapshot
try:
    m.time.monotonic=lambda:now[0]
    m.runner_snapshot=lambda model:next(samples)
    m.watch_runner(server)
    assert server.stop_event.waits==[1.,1.,.5,.5],server.stop_event.waits
    assert server.monitor.state()["runner"]["active"] is True
    now[0]+=6
    assert server.monitor.state()["runner"]["active"] is False
    assert server.monitor.state()["runner"]["cpu"] is None
    assert server.monitor.state()["runner"]["rss_bytes"] is None
finally:
    m.time.monotonic=original_clock;m.runner_snapshot=original_snapshot
print("PASS: 1s idle direct-runner detection transitions to .5s active, stale RSS/CPU unknown")
