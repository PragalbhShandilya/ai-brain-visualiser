"""Synthetic inventory/power accuracy regressions; no real runtime or sensor."""
import importlib.util,time
spec=importlib.util.spec_from_file_location("monitor","gemma-monitor.py");m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
BG=dict(cpu=17.,other_runtime=False);IDLE=dict(watts=12.,source="adapter_input",charging=False);ACTIVE=dict(IDLE,watts=22.)
def calibrated(key="local:1"):
 p=m.IncrementalPower()
 for t in range(0,18,3):p.observe(IDLE,t,True,None,BG)
 for t in (18,21,24):p.observe(ACTIVE,t,False,key,BG)
 assert p.snapshot(24,key)["watts"]==10
 return p
p=calibrated();assert p.snapshot(34,"local:1")["baseline_samples"]==0
p.observe(ACTIVE,40,False,"local:1",BG)
assert p.snapshot(40,"local:1")["watts"] is None and not p.idle and not p.active
for t in (43,46,49):p.observe(ACTIVE,t,False,"local:1",BG)
assert p.snapshot(49,"local:1")["watts"] is None
for t in (52,55,58,61,64,67):p.observe(IDLE,t,True,None,BG)
for t in (70,73,76):p.observe(ACTIVE,t,False,"local:1",BG)
assert p.snapshot(76,"local:1")["watts"]==10
# A baseline is valid across fresh continuous samples, not nine seconds after
# idle necessarily; there is already a separate bounded idle baseline lifetime.
for t in (79,82,85,88):p.observe(ACTIVE,t,False,"local:1",BG)
assert p.snapshot(88,"local:1")["watts"]==10
p.observe(ACTIVE,80,False,"local:1",BG);assert not p.idle and p.snapshot(80,"local:1")["watts"] is None
# Gapped idle collection cannot construct six samples across unknown periods.
p=m.IncrementalPower()
for t in (0,3,6,20,23,26):p.observe(IDLE,t,True,None,BG)
assert p.stable_baseline(26) is None and len(p.idle)==3
TAGS={"models":[dict(name="local:1",size=5,digest="a"*64)]}
valid=TAGS["models"][0];invalid=[
    dict(name="other:1",size=5,digest="b"*64),
    dict(name="local:1",size=5,digest="b"*64),
    dict(name="remote:cloud",size=5,digest="b"*64),
    dict(name="local:1",size=5),None,{"name":"bad tag","size":8} ]
def inventory(rows):
 running={"models":rows};installed,loaded,excluded=m.discover_local_models(TAGS,running)
 return installed,loaded,excluded,m.running_inventory_complete(running,installed,loaded)
assert inventory([])[3] and inventory([valid])[3]
for row in invalid:
 assert not inventory([valid,row])[3],row
 assert not inventory([row])[3],row
assert not m.running_inventory_complete({},[],[])
installed,loaded,excluded,known=inventory([valid])
mon=m.Monitor();mon.set_health(True,loaded,installed=installed,excluded=excluded,running_complete=known)
rid=mon.begin_selected("local:1","/api/chat","fixture",digest="sha256:"+"a"*64)
mon.inspect(rid,{"message":{"content":"fixture"},"done":False})
key=mon.isolated_active_model(time.monotonic());assert key==(mon.model_identity,mon.selection_epoch,rid)
mon.ai_power=calibrated(key);mon.ai_power.updated=time.monotonic();assert mon.state()["ai_power"]["watts"]==10
installed,loaded,excluded,known=inventory([valid,invalid[0]])
mon.set_health(True,loaded,installed=installed,excluded=excluded,running_complete=known)
assert mon.state()["model_ready"] and mon.isolated_active_model(time.monotonic()) is None
mon.power_sample(ACTIVE,BG)
state=mon.state();assert state["power"]["watts"]==22 and state["ai_power"]["watts"] is None and not mon.ai_power.idle
installed,loaded,excluded,known=inventory([valid])
mon.set_health(True,loaded,installed=installed,excluded=excluded,running_complete=known)
assert mon.state()["ai_power"]["watts"] is None and not mon.ai_power.idle
print("PASS sensor gaps/backward clock clear idle+active; fresh continuous baseline retained; unknown raw running rows suppress AI uplift without hiding device watts or routing; recovery needs new idle calibration")

# New same-digest request, same-tag replacement and transient overlap must
# never display a prior active median, even between sensor poll cycles.
def active_request(mon):
 rid=mon.begin_selected("local:1","/api/chat","fixture",digest=mon.model_digest)
 assert rid is not None
 mon.inspect(rid,{"message":{"content":"fixture"},"done":False})
 return rid
def attach_digest(mon,char):
 row={"name":"local:1","digest":"sha256:"+char*64,"loaded":True}
 mon.set_health(True,[row],installed=[row],running_complete=True)
def active_calibration(mon,rid):
 key=mon.isolated_active_model(time.monotonic())
 assert key==(mon.model_identity,mon.selection_epoch,rid)
 mon.ai_power=calibrated(key);mon.ai_power.updated=time.monotonic()
 assert mon.state()["ai_power"]["watts"]==10
 return key
mon=m.Monitor();attach_digest(mon,"a");a=active_request(mon);key_a=active_calibration(mon,a)
# End and restart same exact selected weights without any new power sample.
mon.end(a,True);b=active_request(mon)
assert mon.isolated_active_model(time.monotonic())!=key_a and mon.state()["ai_power"]["watts"] is None and not mon.ai_power.active
assert mon.ai_power.idle  # quiet calibration survives normal request transition
key_b=active_calibration(mon,b)
# Intervening overlapping request starts AND finishes between power samples.
c=active_request(mon);assert mon.state()["ai_power"]["watts"] is None and not mon.ai_power.active
mon.end(c,True);assert mon.isolated_active_model(time.monotonic())==key_b and mon.state()["ai_power"]["watts"] is None
assert mon.ai_power.idle
active_calibration(mon,b);mon.end(b,True)
attach_digest(mon,"b");d=active_request(mon)
assert mon.isolated_active_model(time.monotonic())[0]!=key_b[0] and mon.state()["ai_power"]["watts"] is None
# Same-tag digest changes while a request remains outstanding.
key_d=active_calibration(mon,d);attach_digest(mon,"c")
assert mon.isolated_active_model(time.monotonic()) is None and mon.state()["ai_power"]["watts"] is None and not mon.ai_power.active
# If the original identity reappears before the next sensor sample, do not
# resurrect stale power history even though the request key is again valid.
attach_digest(mon,"b");assert mon.isolated_active_model(time.monotonic())==key_d and mon.state()["ai_power"]["watts"] is None
print("PASS same-digest new request, same-tag digest replacement and between-sample transient overlap cannot revive old active median; idle baseline retained")

# An acquisition spans two potentially blocking subprocesses. A route
# transition between those probes must not give the later request old watts.
mon=m.Monitor();attach_digest(mon,"a");a=active_request(mon)
key_a=active_calibration(mon,a);before_idle=list(mon.ai_power.idle)
acquisition=mon.power_acquisition_context()
mon.end(a,True);b=active_request(mon)
mon.power_sample(ACTIVE,BG,acquisition=acquisition)
assert mon.state()["power"]["watts"]==22 and mon.power_sampled==acquisition[0]
assert not mon.ai_power.active and mon.ai_power.result["watts"] is None and list(mon.ai_power.idle)==before_idle
assert "transition" in mon.ai_power.result["reason"]
# A transient overlap can return to the same isolated request key before
# sampling commits; the revision still detects the crossed boundary.
acquisition=mon.power_acquisition_context();c=active_request(mon);mon.end(c,True)
assert acquisition[3]==mon.isolated_active_model(time.monotonic())
mon.power_sample(ACTIVE,BG,acquisition=acquisition)
assert not mon.ai_power.active and "transition" in mon.ai_power.result["reason"]
# A reading obtained during active inference must not become an idle baseline
# sample merely because the loaded inventory emptied before commit.
acquisition=mon.power_acquisition_context();mon.end(b,True)
row={"name":"local:1","digest":"sha256:"+"a"*64,"loaded":False}
mon.set_health(True,[],installed=[row],running_complete=True)
before_idle=list(mon.ai_power.idle)
mon.power_sample(ACTIVE,BG,acquisition=acquisition)
assert list(mon.ai_power.idle)==before_idle and mon.state()["power"]["watts"]==22
# A steady synthetic idle acquisition does count and its freshness begins at
# the first sensor, not at the end of the second probe.
mon=m.Monitor();mon.set_health(True,[],installed=[row],running_complete=True)
acquisition=mon.power_acquisition_context()
mon.power_sample(IDLE,BG,acquisition=acquisition)
assert len(mon.ai_power.idle)==1 and mon.ai_power.idle[-1][0]==acquisition[0]
assert mon.power_sampled==acquisition[0]
print("PASS power acquisition rejects route transitions, transient overlap and active-to-idle crossings; stable sample timestamp starts before probes")
