"""Low-rate, nonprivileged platform resource metadata (not per-model metrics).

CPU: interval delta of aggregate Mach host CPU tick counters.
RAM: estimate active + wired + physical compressor pages; excludes inactive
and speculative/reclaimable page categories. Not exact Activity Monitor memory.
Network: RX/TX deltas of link rows for en* interfaces, excludes loopback,
bridges, AWDL, tunnels, and other interface prefixes; an en* adapter may still
be virtual or bridged. Counts include all traffic, not individual applications.
No interface/address, command-line, packet or prompt data is retained.
"""
import ctypes
import importlib.util
from pathlib import Path
import math
import re
import subprocess
import sys
import threading
import time

INTERVAL=3.0
STALE=9.0
MAX_DELTA_INTERVAL=12.0
NETWORK_SCOPE="en interfaces only (whole device; no loopback/tunnels)"
MEMORY_CONVENTION="Active + wired + physical compressor pages; approximate resident memory"

def nonnegative_integer(value):
    return isinstance(value,int) and not isinstance(value,bool) and 0<=value<2**64

def parse_vm_stat(text,total):
    if not isinstance(text,str) or not nonnegative_integer(total) or total==0:return None
    match=re.search(r'page size of (\d+) bytes',text)
    if not match:return None
    page=int(match.group(1))
    if page not in (4096,8192,16384,32768,65536):return None
    fields={}
    for name in ("Pages active","Pages wired down","Pages occupied by compressor"):
        rows=re.findall(r'^'+re.escape(name)+r':\s*(\d+)\.?\s*$',text,re.M)
        if len(rows)!=1:return None
        fields[name]=int(rows[0])
    used=sum(fields.values())*page
    if used<0 or used>total:return None
    return {"used_bytes":used,"total_bytes":total}

def parse_network_counters(text):
    """Return only counters keyed by en-interface for internal delta math."""
    if not isinstance(text,str):return None
    lines=text.splitlines()
    header=next((line.split() for line in lines if line.strip().startswith("Name ")),None)
    if not header or any(key not in header for key in ("Name","Network","Ibytes","Obytes")):return None
    i_name,i_network,i_rx,i_tx=(header.index(key) for key in ("Name","Network","Ibytes","Obytes"))
    records={}
    for line in lines:
        parts=line.split()
        if len(parts)<=max(i_name,i_network):continue
        name=parts[i_name].removesuffix("*")
        if not re.fullmatch(r"en\d+",name) or not re.fullmatch(r"<Link#\d+>",parts[i_network]):continue
        if len(parts)<=max(i_rx,i_tx) or name in records:return None
        try:rx,tx=int(parts[i_rx]),int(parts[i_tx])
        except ValueError:return None
        if not nonnegative_integer(rx) or not nonnegative_integer(tx):return None
        records[name]=(rx,tx)
    return records or None

def cpu_percent(previous,current,dt):
    if previous is None or current is None or not math.isfinite(dt) or not 0<dt<=MAX_DELTA_INTERVAL:return None
    if len(previous)!=4 or len(current)!=4:return None
    if not all(nonnegative_integer(x) for x in (*previous,*current)):return None
    if any(b<a for a,b in zip(previous,current)):return None
    # Mach CPU_STATE_USER, SYSTEM, IDLE, NICE.
    delta=[b-a for a,b in zip(previous,current)]
    total=sum(delta)
    if not total:return None
    return round(100*(delta[0]+delta[1]+delta[3])/total,1)

def network_rates(previous,current,dt):
    if not previous or not current or not math.isfinite(dt) or not 0<dt<=MAX_DELTA_INTERVAL:return None
    if set(previous)!=set(current):return None
    rx=tx=0
    for name in previous:
        old,new=previous[name],current[name]
        if len(old)!=2 or len(new)!=2 or not all(nonnegative_integer(x) for x in (*old,*new)):return None
        if any(b<a for a,b in zip(old,new)):return None
        rx+=new[0]-old[0];tx+=new[1]-old[1]
    # Drop absurd/corrupt rate samples (> 100 GB/s); no guessed wrap math.
    rx/=dt;tx/=dt
    if not all(math.isfinite(x) and 0<=x<=100_000_000_000 for x in (rx,tx)):return None
    return {"rx_bytes_s":round(rx,1),"tx_bytes_s":round(tx,1)}

class MachResources:
    def __init__(self):
        self.lib=None;self.host=None
        if sys.platform!="darwin":return
        try:
            lib=ctypes.CDLL("/usr/lib/libSystem.B.dylib")
            lib.mach_host_self.argtypes=[];lib.mach_host_self.restype=ctypes.c_uint32
            lib.host_statistics.argtypes=[ctypes.c_uint32,ctypes.c_int,ctypes.POINTER(ctypes.c_int32),ctypes.POINTER(ctypes.c_uint32)]
            lib.host_statistics.restype=ctypes.c_int
            lib.sysctlbyname.argtypes=[ctypes.c_char_p,ctypes.c_void_p,ctypes.POINTER(ctypes.c_size_t),ctypes.c_void_p,ctypes.c_size_t]
            lib.sysctlbyname.restype=ctypes.c_int
            self.host=lib.mach_host_self();self.lib=lib
        except (OSError,AttributeError):pass
    def cpu(self):
        if not self.lib or not self.host:return None
        values=(ctypes.c_uint32*4)();count=ctypes.c_uint32(4)
        # Public Mach host_cpu_load_info / HOST_CPU_LOAD_INFO (3).
        result=self.lib.host_statistics(self.host,3,ctypes.cast(values,ctypes.POINTER(ctypes.c_int32)),ctypes.byref(count))
        return tuple(values) if result==0 and count.value==4 else None
    def memory_total(self):
        if not self.lib:return None
        value=ctypes.c_uint64();length=ctypes.c_size_t(ctypes.sizeof(value))
        result=self.lib.sysctlbyname(b"hw.memsize",ctypes.byref(value),ctypes.byref(length),None,0)
        return value.value if result==0 and length.value==ctypes.sizeof(value) and value.value>0 else None

def read_command(args):
    if sys.platform!="darwin":return None
    try:
        result=subprocess.run(args,capture_output=True,text=True,timeout=2,check=False)
        return result.stdout if result.returncode==0 and len(result.stdout)<=256*1024 else None
    except (OSError,subprocess.SubprocessError,UnicodeError):return None

class MacAdapter:
    memory_convention=MEMORY_CONVENTION
    network_scope=NETWORK_SCOPE
    memory_label="RAM est."
    network_label="Network"
    cpu_scope="All cores"
    def __init__(self,mach=None,command=read_command):
        self.mach=mach if mach is not None else MachResources()
        self.command=command
    def cpu(self):return self.mach.cpu()
    def memory(self):
        total=self.mach.memory_total()
        if not nonnegative_integer(total) or not total:return None
        result=parse_vm_stat(self.command(("/usr/bin/vm_stat",)),total)
        return result or {"used_bytes":None,"total_bytes":total}
    def network(self):return parse_network_counters(self.command(("/usr/sbin/netstat","-ibn")))

class UnknownAdapter:
    memory_convention="Memory counters unavailable"
    network_scope="Network counters unavailable"
    memory_label="RAM"
    network_label="Network unavailable"
    cpu_scope="CPU counters unavailable"
    def cpu(self):return None
    def memory(self):return None
    def network(self):return None

def platform_name(value):
    return "macos" if value=="darwin" else "windows" if value=="win32" else "linux" if value.startswith("linux") else "unknown"

def platform_adapter(platform):
    if platform=="macos":return MacAdapter()
    options={"windows":("windows_resources","WindowsResources"),"linux":("linux_resources","LinuxResources")}
    if platform not in options:return UnknownAdapter()
    module,classname=options[platform]
    try:
        # Same bundle/source-owned path under isolated Python (-I).
        spec=importlib.util.spec_from_file_location(module,Path(__file__).with_name(module+".py"))
        adapter=importlib.util.module_from_spec(spec);spec.loader.exec_module(adapter)
        return getattr(adapter,classname)()
    except (OSError,ImportError,ValueError,TypeError,AttributeError):return UnknownAdapter()

class DeviceResources:
    def __init__(self,mach=None,command=read_command,clock=time.monotonic,*,adapter=None,platform=None):
        # Preserve the existing injected Mach testing contract on any OS.
        self.platform=platform_name(sys.platform if platform is None else platform)
        if mach is not None:self.platform="macos"
        self.adapter=adapter if adapter is not None else MacAdapter(mach,command) if mach is not None or self.platform=="macos" else platform_adapter(self.platform)
        self.clock=clock;self.lock=threading.Lock()
        self.old_cpu=None;self.old_cpu_at=None;self.old_net=None;self.old_net_at=None
        self.sampled_at=None;self.values=self.empty()
    def empty(self):
        return {"cpu_percent":None,"memory_used_bytes":None,"memory_total_bytes":None,"network_rx_bytes_s":None,"network_tx_bytes_s":None,
                "platform":self.platform,"memory_convention":self.adapter.memory_convention,"network_scope":self.adapter.network_scope,
                "memory_label":self.adapter.memory_label,"network_label":self.adapter.network_label,
                "cpu_scope":getattr(self.adapter,"cpu_scope",getattr(self.adapter,"cpu_convention","System CPU" if self.platform!="windows" else "Single processor group only; unavailable otherwise"))}
    def sample(self):
        # Age entire snapshot from earliest acquisition, not slow completion.
        cycle_at=self.clock()
        values=self.empty()
        ticks=self.adapter.cpu();cpu_at=self.clock()
        if ticks is not None and self.old_cpu_at is not None:
            values["cpu_percent"]=cpu_percent(self.old_cpu,ticks,cpu_at-self.old_cpu_at)
        self.old_cpu=ticks;self.old_cpu_at=cpu_at if ticks is not None else None
        memory=self.adapter.memory()
        if isinstance(memory,dict):
            total=memory.get("total_bytes");used=memory.get("used_bytes")
            if nonnegative_integer(total) and total>0:
                values["memory_total_bytes"]=total
                if nonnegative_integer(used) and used<=total:values["memory_used_bytes"]=used
        net=self.adapter.network();net_at=self.clock()
        if net and self.old_net_at is not None:
            rates=network_rates(self.old_net,net,net_at-self.old_net_at)
            if rates:
                values["network_rx_bytes_s"]=rates["rx_bytes_s"]
                values["network_tx_bytes_s"]=rates["tx_bytes_s"]
        self.old_net=net;self.old_net_at=net_at if net else None
        with self.lock:
            self.values=values;self.sampled_at=cycle_at
    def snapshot(self):
        with self.lock:
            age=None if self.sampled_at is None else self.clock()-self.sampled_at
            values=dict(self.values) if age is not None and 0<=age<=STALE else self.empty()
            return {**values,"age":age if age is not None and age>=0 and math.isfinite(age) else None}
    def watch(self,stop_event):
        while not stop_event.is_set():
            try:self.sample()
            except (OSError,ValueError,TypeError,OverflowError,AttributeError):
                # Do not let optional sensor failure kill the AI monitor.
                self.old_cpu=self.old_cpu_at=self.old_net=self.old_net_at=None
                with self.lock:self.values=self.empty();self.sampled_at=self.clock()
            stop_event.wait(INTERVAL)
