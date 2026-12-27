"""Gemma Observatory, passive local API monitor. Python 3 standard library only."""
import argparse
from collections import deque
import http.client
import importlib.util
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
import re
import plistlib
import os
import select
import socket
import statistics
import sys
import shlex
import subprocess
import threading
import time
import uuid
from urllib.parse import urlsplit
from pathlib import Path

PAGE=Path(__file__).with_name("index.html")
# Isolated Python excludes the script directory. Load this bundle-owned sibling
# explicitly rather than enabling any user-configured Python import location.
_inventory_spec=importlib.util.spec_from_file_location("local_inventory",Path(__file__).with_name("local_inventory.py"))
_inventory=importlib.util.module_from_spec(_inventory_spec)
_inventory_spec.loader.exec_module(_inventory)
_routed_spec=importlib.util.spec_from_file_location("routed_usage",Path(__file__).with_name("routed_usage.py"))
_routed=importlib.util.module_from_spec(_routed_spec);_routed_spec.loader.exec_module(_routed)
_resources_spec=importlib.util.spec_from_file_location("device_resources",Path(__file__).with_name("device_resources.py"))
_resources=importlib.util.module_from_spec(_resources_spec);_resources_spec.loader.exec_module(_resources)

ALLOWED_GET={"/","/api/tags","/api/ps","/api/version","/v1/models"}
ALLOWED_POST={"/api/show","/api/chat","/api/generate","/v1/chat/completions","/v1/completions","/v1/responses"}
INFERENCE=ALLOWED_POST-{"/api/show"}
MAX_REQUEST=64*1024*1024
CLIENT_READ_TIMEOUT=10.0
CLIENT_BODY_DEADLINE=30.0
CLIENT_WRITE_TIMEOUT=30.0
POWER_INTERVAL=3.0
POWER_STALE=9.0
HEALTH_STALE=9.0
INVENTORY_LIMIT=2*1024*1024
STREAM_EVENT_LIMIT=8*1024*1024
BUFFERED_REPLY_LIMIT=8*1024*1024
BASELINE_SAMPLES=6
BASELINE_MAX_AGE=180.0
ACTIVE_POWER_SAMPLES=3
BACKGROUND_CPU_LIMIT=60.0
BACKGROUND_CPU_SHIFT=10.0

def reported_client(path, user_agent, source):
    """Fixed labels from request metadata, never authenticated caller identity."""
    # Match a leading self-reported product rather than an arbitrary substring.
    # Raw User-Agent and source header are never retained.
    ua=user_agent.lower()
    if re.match(r"^codex(?:[_-][a-z0-9_-]+)?(?:/[^\s]+)?(?:\s|$)",ua):return "Codex"
    if path=="/v1/responses":return "Responses API"
    if source=="app-proxy":return "Ollama app route"
    if source=="default-api":return "Default API"
    if "ollama" in ua:return "Ollama CLI"
    return "Local client"

def cancel_if_downstream_closes(client,upstream,finished):
    """Release the upstream local request even if it is waiting for its next stream chunk."""
    while not finished.wait(.25):
        try:
            ready,_,_=select.select([client],[],[],0)
            if not ready:continue
            if client.recv(1,socket.MSG_PEEK):continue
        except OSError:
            pass
        try:upstream.shutdown(socket.SHUT_RDWR)
        except OSError:pass
        return


def number(x):
    return x if isinstance(x,(int,float)) and not isinstance(x,bool) and 0<=x<=1e18 and math.isfinite(x) else None
def strict_json(raw):
    def reject_constant(value):raise ValueError("non-finite JSON")
    def finite_float(value):
        result=float(value)
        if not math.isfinite(result):raise ValueError("non-finite JSON")
        return result
    return json.loads(raw.decode("utf-8"),object_pairs_hook=_inventory.unique_object,parse_constant=reject_constant,parse_float=finite_float)
def token_count(x):
    return x if isinstance(x,int) and not isinstance(x,bool) and 0<=x<=10**12 else None
def seconds(value):
    n=number(value)
    return None if n is None else n/1e9
def native_phase_duration(value):
    # Ollama documents integer nanoseconds; zero or malformed values
    # cannot establish a usable measured phase duration.
    return value/1e9 if isinstance(value,int) and not isinstance(value,bool) and 0<value<=10**18 else None
def native_phase_rate(count,duration):
    n=token_count(count)
    if n is None or duration is None:return None
    result=n/duration
    return result if math.isfinite(result) else None

class IncrementalPower:
    """Conservative whole-device uplift during confirmed routed inference.
    This is NOT measured model/chip power. Even low unrelated CPU cannot
    exclude every GPU, display or accessory workload; show caveats explicitly.
    """
    def __init__(self):
        self.source=None;self.idle=deque(maxlen=12);self.active=deque(maxlen=5)
        self.active_model=None;self.updated=None;self.result={"watts":None,"reason":"waiting for a verified idle baseline","baseline_samples":0,"active_samples":0}
    def unavailable(self,reason,clear_active=True):
        if clear_active:self.active.clear();self.active_model=None
        self.result=dict(watts=None,reason=reason,baseline_samples=len(self.idle),active_samples=len(self.active))
    def invalidate_history(self,reason):
        self.idle.clear();self.unavailable(reason)
    def stable_baseline(self,now):
        if len(self.idle)<BASELINE_SAMPLES or self.idle[-1][0]-self.idle[0][0]<15 or now-self.idle[-1][0]>BASELINE_MAX_AGE:return None
        values=[row[1] for row in self.idle];cpu=[row[2] for row in self.idle]
        median=statistics.median(values)
        if max(values)-min(values)>max(.8,median*.12) or max(cpu)-min(cpu)>BACKGROUND_CPU_SHIFT:return None
        return median,statistics.median(cpu)
    def observe(self,sample,now,quiet,active_model,background):
        # A suspended or stalled sampler cannot bridge an unobserved interval.
        # Clear BOTH the idle baseline and active median before using new data.
        if self.updated is not None and not 0<=now-self.updated<=POWER_STALE:
            self.invalidate_history("power sampling gap; collecting a new idle baseline")
        self.updated=now;source=sample.get("source");watts=sample.get("watts")
        if source not in ("adapter_input","battery_draw") or not isinstance(watts,(int,float)) or isinstance(watts,bool) or not math.isfinite(watts) or watts<=0 or sample.get("charging"):
            self.source=None;self.idle.clear();self.unavailable("power sensor unavailable or battery charging");return
        if self.source is not None and self.source!=source:
            self.source=source;self.idle.clear();self.unavailable("power source changed; collecting a new idle baseline");return
        self.source=source
        if not isinstance(background,dict) or background.get("other_runtime") or not isinstance(background.get("cpu"),(int,float)) or not math.isfinite(background["cpu"]) or not 0<=background["cpu"]<=BACKGROUND_CPU_LIMIT:
            if quiet:self.idle.clear()
            self.unavailable("unrelated workload cannot be excluded");return
        cpu=background["cpu"]
        if quiet:
            self.active.clear();self.active_model=None;self.idle.append((now,watts,cpu))
            base=self.stable_baseline(now)
            self.unavailable("stable idle baseline ready; waiting for routed local inference" if base else "collecting a stable idle baseline (%d/%d minimum)"%(len(self.idle),BASELINE_SAMPLES))
            return
        if not active_model:
            self.unavailable("no isolated, confirmed routed inference");return
        base=self.stable_baseline(now)
        if not base:
            self.unavailable("stable same-source idle baseline unavailable");return
        idle,cpu_idle=base
        if abs(cpu-cpu_idle)>BACKGROUND_CPU_SHIFT:
            self.unavailable("background CPU workload changed");return
        if self.active_model!=active_model:self.active.clear();self.active_model=active_model
        self.active.append((now,watts))
        if len(self.active)<ACTIVE_POWER_SAMPLES or self.active[-1][0]-self.active[0][0]<6:
            self.unavailable("collecting active power samples (%d/%d minimum)"%(len(self.active),ACTIVE_POWER_SAMPLES),False);return
        delta=statistics.median(row[1] for row in self.active)-idle
        if delta<=.3:
            self.unavailable("no measurable positive uplift above idle",False);return
        self.result=dict(watts=round(delta,2),reason="estimated incremental device draw; other workloads may contribute",source=source,baseline_watts=round(idle,2),baseline_samples=len(self.idle),active_samples=len(self.active))
    def snapshot(self,now,active_model):
        if self.updated is None or not 0<=now-self.updated<=POWER_STALE:
            return dict(watts=None,reason="waiting for a fresh power sample",baseline_samples=0,active_samples=0)
        result=dict(self.result)
        if result.get("watts") is not None and (not active_model or active_model!=self.active_model):
            result.update(watts=None,reason="no isolated, confirmed routed inference",active_samples=0)
        return result

class Monitor:
    def __init__(self,model=None,instance_id="",display_name="AI Brain Visualiser",portable=False):
        self.model=model;self.lock=threading.RLock()
        self.instance_id=instance_id;self.display_name=display_name;self.portable=portable or sys.platform!="darwin"
        self.host_platform="windows" if sys.platform=="win32" else "linux" if sys.platform.startswith("linux") else "macos" if sys.platform=="darwin" else "unknown"
        self.connected=False;self.health_sampled_at=None;self.bridge=False;self.provider="ollama";self.installed=[];self.loaded=[];self.all_loaded=[]
        self.discovery_available=False;self.loaded_available=False;self.running_inventory_complete=False;self.excluded_models=0;self.sessions={};self.selection_epoch=0
        self.model_digest=None;self.model_identity=("ollama:"+model+"@unverified-0") if model else None
        self.device_resources=None;self.external_active=0;self.power_acquisition_revision=0
        self.power=dict(watts=None,source="unavailable",charging=False);self.power_sampled=None;self.ai_power=IncrementalPower()
        self.reset_model_telemetry()
    def reset_model_telemetry(self):
        self.counter=0;self.active={};self.recent=deque(maxlen=30)
        self.total_input=0;self.total_output=0;self.counts_missing=0;self.finished=0;self.failed=0;self.fragments=0;self.activity_revision=0
        self.input_reports=0;self.output_reports=0;self.cached_reports=0;self.total_cached=0;self.started=time.monotonic()
        self.runner_sampled_at=None
        self.runner=dict(available=False,found=False,cpu=None,rss_bytes=None,active=False,samples=0,observed_seconds=0.0)
        self.response_usage=dict(input=0,output=0,input_reports=0,output_reports=0,completed=0,failed=0,partial=False)
    def selected_entry(self):
        return next((row for row in self.installed if row["name"]==self.model),None)
    def health_fresh(self):
        return self.health_sampled_at is not None and 0<=time.monotonic()-self.health_sampled_at<=HEALTH_STALE
    def model_ready(self):
        entry=self.selected_entry()
        return bool(self.health_fresh() and self.connected and self.discovery_available and self.loaded_available and entry and entry.get("digest")==self.model_digest)
    def select_model(self,name):
        with self.lock:
            if not self.health_fresh() or not self.connected or not self.discovery_available or not self.loaded_available:
                return 503,"Local installed/loaded inventory unavailable. Open Ollama and try again."
            entry=next((row for row in self.installed if row["name"]==name),None) if isinstance(name,str) else None
            if not entry:return 400,"Select a confirmed installed local model. Cloud or unverified models are not routed."
            digest=entry.get("digest")
            if name==self.model and digest==self.model_digest:return 200,"Selected model unchanged."
            if self.active:return 409,"Wait for routed requests to finish before switching models."
            if self.model and (self.counter or self.runner["samples"]):
                prior=self.state()
                # Snapshot only metadata, keyed by model identity, never raw content.
                self.sessions[self.model_identity]={k:prior[k] for k in ("model","model_identity","model_digest","finished","failed","fragments","total_input","total_output","counts_missing","input_reports","output_reports","cached_reports","total_cached","requests","recent","response_usage","uptime","runner")}
                self.sessions[self.model_identity]["active"]=[]
            self.power_acquisition_revision+=1
            self.ai_power.unavailable("selected model identity changed; collecting fresh active samples")
            self.model=name;self.model_digest=digest;self.selection_epoch+=1
            self.model_identity="ollama:"+name+"@"+(digest if digest else "unverified-"+str(self.selection_epoch))
            self.reset_model_telemetry()
            prior=self.sessions.get(self.model_identity)
            if digest and prior:self.restore_metadata(prior)
            self.loaded=[row for row in self.all_loaded if row["name"]==name]
            return 200,"Selected local model; session counters are tracked separately."
    def begin_selected(self,model,path,client,expect_live=False,digest=None):
        with self.lock:
            if model!=self.model or not self.model_ready() or digest!=self.model_digest:return None
            return self.begin(model,path,client,expect_live)
    def record_responses(self,r):
        if r.get("endpoint")!="/v1/responses":return
        u=self.response_usage
        if r.get("status")=="complete":
            u["completed"]+=1
            for k in ("input","output"):
                if r.get(k) is not None:u[k]+=r[k];u[k+"_reports"]+=1
        else:u["failed"]+=1
    def restore_metadata(self,snapshot):
        # Explicit one-time upgrade handoff: no prompt / response content and no disk history.
        if not isinstance(snapshot,dict) or snapshot.get("model")!=self.model or snapshot.get("active"):return
        fields=["finished","failed","fragments","total_input","total_output","counts_missing","input_reports","output_reports","cached_reports","total_cached"]
        row_fields=("id","model","endpoint","client","first","fragments","live_tokens","live_packets","expect_live","input","output","cached","rate","eval","prompt_rate","prompt_eval","load","model_match","elapsed","status")
        with self.lock:
            for key in fields:
                val=number(snapshot.get(key))
                if val is not None:setattr(self,key,val)
            self.counter=int(number(snapshot.get("requests")) or 0)
            self.recent=deque(({k:row.get(k) for k in row_fields} for row in snapshot.get("recent",[])[:30] if isinstance(row,dict)),maxlen=30)
            prior=snapshot.get("response_usage")
            if isinstance(prior,dict):
                for k in ("input","output","input_reports","output_reports","completed","failed"):
                    value=number(prior.get(k))
                    if value is not None:self.response_usage[k]=value
                self.response_usage["partial"]=bool(prior.get("partial"))
            else:
                self.response_usage["partial"]=self.finished+self.failed>len(self.recent)
                for row in self.recent:self.record_responses(row)
            self.started=time.monotonic()-min(number(snapshot.get("uptime")) or 0,604800)
            old=snapshot.get("runner",{})
            if isinstance(old,dict):
                self.runner["samples"]=number(old.get("samples")) or 0
                self.runner["observed_seconds"]=number(old.get("observed_seconds")) or 0
    def begin(self,model,path,client,expect_live=False):
        with self.lock:
            # Any request transition (including an overlap shorter than the
            # sensor interval) invalidates the active median, not the quiet baseline.
            self.power_acquisition_revision+=1
            self.ai_power.unavailable("request changed; collecting fresh active power samples")
            self.counter+=1; rid=self.counter
            self.active[rid]={"id":rid,"model":model,"endpoint":path,"client":client,"started":time.monotonic(),
                              "first":None,"last_progress":None,"fragments":0,"live_tokens":0,"live_packets":0,"expect_live":expect_live,"input":None,"output":None,"cached":None,"rate":None,"eval":None,"prompt_rate":None,"prompt_eval":None,"load":None,"model_match":True}
            return rid
    def inspect(self,rid,payload,final=False):
        if not isinstance(payload,dict): return
        with self.lock:
            r=self.active.get(rid)
            if not r:return
            # A stream may send an error followed by [DONE] under HTTP 200.
            # Keep only a failure flag, never the upstream error text.
            nested_response=payload.get("response")
            if (payload.get("error") or payload.get("type") in ("error","response.failed","response.incomplete")
                    or payload.get("status") in ("failed","incomplete","cancelled")
                    or (isinstance(nested_response,dict) and nested_response.get("status") in ("failed","incomplete","cancelled"))):
                r["api_error"]=True
            reported=payload.get("model")
            if not reported and isinstance(payload.get("response"),dict):reported=payload["response"].get("model")
            if isinstance(reported,str) and reported and reported!=r["model"]:
                if r["model_match"]:
                    # Earlier model-less chunks were provisionally observed on
                    # this routed model. Retract them once an explicit mismatch
                    # is known, and invalidate UI activity baselines separately
                    # from exact session counters and model identity epochs.
                    self.fragments=max(0,self.fragments-r["fragments"])
                    self.activity_revision+=1
                r["model_match"]=False
                r["input"]=r["output"]=r["cached"]=r["rate"]=r["eval"]=r["prompt_rate"]=r["prompt_eval"]=r["load"]=None
                r["fragments"]=r["live_tokens"]=r["live_packets"]=0
                r["first"]=r["last_progress"]=None;r["expect_live"]=False
                r.pop("_final_usage",None)
                return
            if not r["model_match"]:return
            # Track only the presence of payloads; never retain content, thought text or tool arguments.
            msg=payload.get("message") if isinstance(payload.get("message"),dict) else {}
            fragment=bool((payload.get("response") if isinstance(payload.get("response"),str) else "") or payload.get("thinking") or msg.get("content") or msg.get("thinking") or msg.get("tool_calls"))
            typ=payload.get("type","")
            if isinstance(typ,str) and ("delta" in typ and typ.startswith("response.")):
                fragment=bool(payload.get("delta")) or fragment
            for ch in payload.get("choices") or []:
                if not isinstance(ch,dict):continue
                delta=ch.get("delta") if isinstance(ch.get("delta"),dict) else {}
                if delta.get("content") or delta.get("reasoning") or delta.get("reasoning_content") or delta.get("tool_calls") or (ch.get("text") and ch.get("finish_reason") is None):
                    fragment=True
            # Token log-probability metadata enumerates generated tokens, including hidden/think
            # tokens which may not produce a text fragment. Retain only the number of entries.
            items=payload.get("logprobs")
            token_events=len(items) if isinstance(items,list) else 0
            if not token_events:
                for ch in payload.get("choices") or []:
                    if not isinstance(ch,dict):continue
                    lp=ch.get("logprobs")
                    if isinstance(lp,dict) and isinstance(lp.get("content"),list):token_events+=len(lp["content"])
            if token_events and payload.get("done") is not True and typ!="response.completed":
                r["live_tokens"]+=token_events;r["live_packets"]+=1;r["last_progress"]=time.monotonic()
                if r["first"] is None:r["first"]=time.monotonic()-r["started"]
            # A buffered/non-streaming final native response is a response, not a streamed fragment.
            if fragment and payload.get("done") is not True:
                if r["first"] is None:r["first"]=time.monotonic()-r["started"]
                r["fragments"]+=1;self.fragments+=1;r["last_progress"]=time.monotonic()
            nested=payload.get("response") if isinstance(payload.get("response"),dict) else {}
            usage=payload.get("usage") or nested.get("usage") or {}
            if not isinstance(usage,dict):usage={}
            # Only protocol-authoritative final usage is a count. Intermediate
            # response.created/delta objects may contain provisional zeros.
            # For compatible streams, the usage trailer is accepted only when
            # the route subsequently verifies a terminal marker.
            endpoint=r["endpoint"]
            if endpoint in ("/api/chat","/api/generate"):
                authoritative=payload.get("done") is True
            elif endpoint=="/v1/responses":
                authoritative=typ=="response.completed" or (final and not typ and payload.get("status") in (None,"completed") and nested.get("status") in (None,"completed"))
            else:
                choices=payload.get("choices")
                finished_choice=isinstance(choices,list) and any(isinstance(ch,dict) and ch.get("finish_reason") is not None for ch in choices)
                authoritative=final or (isinstance(payload.get("usage"),dict) and (choices==[] or finished_choice))
            if not authoritative:
                # A provisional compatible usage object before subsequent
                # stream content is not a final trailer.
                if endpoint in ("/v1/chat/completions","/v1/completions"):
                    r.pop("_final_usage",None)
                return
            inp=token_count(payload.get("prompt_eval_count"))
            out=token_count(payload.get("eval_count"))
            if inp is None:inp=token_count(usage.get("input_tokens",usage.get("prompt_tokens")))
            if out is None:out=token_count(usage.get("output_tokens",usage.get("completion_tokens")))
            cache=token_count(payload.get("prompt_eval_cached_count"))
            detail=usage.get("input_tokens_details",usage.get("prompt_tokens_details",{}))
            if cache is None and isinstance(detail,dict):cache=token_count(detail.get("cached_tokens"))
            # Missing final usage must remain missing, even after provisional usage.
            # Native timing belongs only to the two Ollama native endpoints
            # and raw native counts. A compatible usage field cannot establish
            # a phase rate even if an implementation returns extra timings.
            native=endpoint in ("/api/chat","/api/generate")
            duration=native_phase_duration(payload.get("eval_duration")) if native else None
            prompt_duration=native_phase_duration(payload.get("prompt_eval_duration")) if native else None
            load=seconds(payload.get("load_duration")) if native else None
            # Keep candidate metadata private until successful delivery and
            # terminal stream validation. Do not expose it as exact mid-request.
            r["_final_usage"]=dict(input=inp,output=out,cached=cache,eval=duration,load=load,prompt_eval=prompt_duration,
                                   rate=native_phase_rate(payload.get("eval_count"),duration),
                                   prompt_rate=native_phase_rate(payload.get("prompt_eval_count"),prompt_duration))
    def end(self,rid,ok):
        with self.lock:
            r=self.active.pop(rid,None)
            if r is None:return
            self.power_acquisition_revision+=1
            self.ai_power.unavailable("request ended; waiting for fresh isolated inference")
            r["elapsed"]=time.monotonic()-r.pop("started")
            if r.pop("api_error",False):ok=False
            if not r["model_match"]:
                ok=False; r["input"]=r["output"]=r["cached"]=r["rate"]=r["eval"]=r["prompt_rate"]=r["prompt_eval"]=r["load"]=None
                r["status"]="model mismatch"
            else:r["status"]="complete" if ok else "error / disconnected"
            candidate=r.pop("_final_usage",None)
            if ok and candidate:r.update(candidate)
            if not ok:r["input"]=r["output"]=r["cached"]=r["rate"]=r["eval"]=r["prompt_rate"]=r["prompt_eval"]=r["load"]=None
            # Only aggregate final available counts on successfully delivered requests.
            if ok:
                self.finished+=1
                if r["input"] is None or r["output"] is None:self.counts_missing+=1
                if r["input"] is not None:self.total_input+=r["input"];self.input_reports+=1
                if r["output"] is not None:self.total_output+=r["output"];self.output_reports+=1
                if r["cached"] is not None:self.total_cached+=r["cached"];self.cached_reports+=1
            else:self.failed+=1
            self.record_responses(r);r.pop("last_progress",None);self.recent.appendleft(r)
    def set_health(self,connected,models,bridge=False,installed=None,excluded=0,loaded_known=True,running_complete=False):
        with self.lock:
            before=self._power_eligibility(time.monotonic())
            self.health_sampled_at=time.monotonic();self.connected=connected;self.bridge=bridge
            self.discovery_available=bool(connected and installed is not None)
            self.loaded_available=bool(connected and loaded_known)
            self.running_inventory_complete=bool(connected and self.discovery_available and self.loaded_available and running_complete)
            # A filtered/unknown running row could be a second workload.
            # Never let a later fresh snapshot revive an estimate across that uncertainty.
            if not self.running_inventory_complete:
                self.ai_power.invalidate_history("running model inventory incomplete; isolation unavailable")
            self.installed=installed if self.discovery_available else []
            self.excluded_models=excluded if self.discovery_available else 0
            self.all_loaded=models if connected else []
            if self.loaded_available and self.model is None and self.installed:
                candidate=next((row["name"] for row in self.installed if row["loaded"]),self.installed[0]["name"])
                self.select_model(candidate)
            elif self.loaded_available and not self.active and self.selected_entry() and self.selected_entry().get("digest")!=self.model_digest:
                # A digest replacement (or loss of identity) starts a separate
                # session epoch instead of merging different weights.
                self.select_model(self.model)
            self.loaded=[row for row in self.all_loaded if row["name"]==self.model]
            if self.ai_power.active and (not self.model_ready() or len(self.all_loaded)!=1 or self.all_loaded[0]["name"]!=self.model):
                self.ai_power.unavailable("model isolation changed; collecting fresh active power samples")
            if not self.model_ready():
                # Keep observed history but never attribute a fresh runner to
                # an unavailable or changed local model identity.
                self.runner.update(available=False,found=False,cpu=None,rss_bytes=None,active=False)
                self.runner_sampled_at=None
            if before!=self._power_eligibility(time.monotonic()):
                self.power_acquisition_revision+=1
    def runner_sample(self,found,cpu,interval,available=True,model=None,rss_bytes=None,selection_epoch=None):
        with self.lock:
            if model is not None and model!=self.model:return
            if selection_epoch is not None and (selection_epoch!=self.selection_epoch or (model is not None and not self.model_ready())):return
            r=self.runner;self.runner_sampled_at=time.monotonic()
            # This is the model's own CPU activity, not a token count or proof of generation.
            active=available and found and cpu is not None and cpu>=3.0
            if r["active"]!=active:self.power_acquisition_revision+=1
            r.update(available=available,found=found,cpu=cpu,rss_bytes=rss_bytes if available and found else None,active=active)
            if active:
                r["samples"]+=1
                r["observed_seconds"]+=interval
    def usage_rollups(self):
        rows=[]
        for identity,prior in self.sessions.items():
            if identity==self.model_identity:continue
            name=prior["model"]
            rows.append(dict(model_id="ollama:"+name,model_identity=identity,model=name,identity_verified=bool(prior["model_digest"]),input=prior["total_input"] if prior["input_reports"] else None,output=prior["total_output"] if prior["output_reports"] else None,completed=prior["finished"],missing=prior["counts_missing"]))
        if self.model:
            rows.append(dict(model_id="ollama:"+self.model,model_identity=self.model_identity,model=self.model,identity_verified=bool(self.model_digest),input=self.total_input if self.input_reports else None,output=self.total_output if self.output_reports else None,completed=self.finished,missing=self.counts_missing))
        return sorted(rows,key=lambda row:row["model"])
    def isolated_active_model(self,now):
        # A request must actually be making recent observed token/stream progress,
        # not merely queued; no other loaded model or concurrent route is allowed.
        if self.external_active or not self.model_ready() or not self.running_inventory_complete or not self.model_digest or len(self.all_loaded)!=1 or self.all_loaded[0]["name"]!=self.model or len(self.active)!=1:return None
        row=next(iter(self.active.values()));progress=row.get("last_progress")
        if not row.get("model_match") or progress is None or not 0<=now-progress<=5:return None
        # Internal sampling key binds active history to weights, selection and
        # the exact isolated routed request, not a reusable display tag.
        return (self.model_identity,self.selection_epoch,row["id"])
    def _power_eligibility(self,now):
        quiet=not self.external_active and self.model_ready() and self.running_inventory_complete and not self.all_loaded and not self.active and not self.runner["active"]
        return (quiet,self.isolated_active_model(now))
    def power_acquisition_context(self):
        # Capture the attribution boundary before either potentially slow sensor.
        with self.lock:
            now=time.monotonic()
            return (now,self.power_acquisition_revision,*self._power_eligibility(now))
    def power_sample(self,sample,background=None,*,acquisition=None):
        with self.lock:
            now=time.monotonic()
            captured=now if acquisition is None else acquisition[0]
            self.power=dict(sample)
            self.power_sampled=captured
            quiet,active_model=self._power_eligibility(now)
            if not self.health_fresh() or not self.running_inventory_complete:
                self.ai_power.invalidate_history("running model inventory incomplete or stale; isolation unavailable")
            if not 0<=now-captured<=POWER_STALE:
                if captured>now:
                    self.power_sampled=None;self.power.update(watts=None,source="unavailable")
                self.ai_power.invalidate_history("power acquisition is stale; collecting a new idle baseline")
                return
            if acquisition is not None and acquisition[1:]!=(self.power_acquisition_revision,quiet,active_model):
                # Do not add watts measured before a request, runtime, or
                # eligibility transition to the later request or idle baseline.
                # Whole-device watts remain useful, aged from acquisition start.
                self.ai_power.unavailable("power acquisition crossed a workload transition")
                return
            self.ai_power.observe(sample,captured,quiet,active_model,background)
    def state(self):
        with self.lock:
            now=time.monotonic()
            active=[{**r,"elapsed":now-r["started"]} for r in self.active.values()]
            for row in active:
                row.pop("started",None);row.pop("_final_usage",None)
                progress=row.pop("last_progress",None)
                row["progress_age"]=None if progress is None else max(0,now-progress)
            age=None if self.power_sampled is None else max(0,now-self.power_sampled)
            power={**self.power,"age":age}
            if age is None or age>POWER_STALE:
                power.update(watts=None,source="unavailable")
            health_fresh=self.health_fresh()
            health_age=None if self.health_sampled_at is None else max(0,now-self.health_sampled_at)
            runner=dict(self.runner)
            if (self.health_sampled_at is not None and not health_fresh) or self.runner_sampled_at is None or not 0<=now-self.runner_sampled_at<=5:runner.update(available=False,found=False,cpu=None,rss_bytes=None,active=False)
            return dict(health_age=health_age,activity_revision=self.activity_revision,resources=self.device_resources.snapshot() if self.device_resources is not None else None,version="gemma-native-1",instance_id=self.instance_id,product_name=self.display_name,ui_mode="portable" if self.portable else "native",host_platform=self.host_platform,provider=self.provider,power=power,ai_power=self.ai_power.snapshot(now,self.isolated_active_model(now)),model=self.model,model_id="ollama:"+self.model if self.model else None,model_identity=self.model_identity,model_digest=self.model_digest,identity_verified=bool(self.model_digest),session_rollups=self.usage_rollups(),model_ready=self.model_ready(),selection_epoch=self.selection_epoch,installed_models=list(self.installed) if health_fresh else [],discovery_available=health_fresh and self.discovery_available,loaded_available=health_fresh and self.loaded_available,excluded_models=self.excluded_models if health_fresh else 0,connected=health_fresh and self.connected,loaded=self.loaded if health_fresh else [],bridge=health_fresh and self.bridge,active=active,
                        recent=list(self.recent),response_usage=dict(self.response_usage),requests=self.counter,finished=self.finished,failed=self.failed,runner=runner,
                        fragments=self.fragments,total_input=self.total_input,total_output=self.total_output,
                        counts_missing=self.counts_missing,input_reports=self.input_reports,output_reports=self.output_reports,cached_reports=self.cached_reports,total_cached=self.total_cached,uptime=now-self.started)


def cpu_seconds(value):
    return sum(float(part)*60**index for index,part in enumerate(reversed(value.split(":"))))

def parse_runner_rows(rows,model):
    result={}
    for line in rows.splitlines():
        try:
            pid,elapsed,command=line.strip().split(None,2)
            args=shlex.split(command)
            if len(args)<4 or Path(args[0]).name!="ollama" or args[1]!="runner":continue
            # Only match explicitly named selected-model runners. Never infer a model from unrelated processes.
            i=args.index("--model")
            if args[i+1]!=model:continue
            result[int(pid)]=cpu_seconds(elapsed)
        except (ValueError,IndexError):continue
    return result

def parse_runner_resources_rows(text,model):
    """Exact --model tag matches only. RSS is ps KiB; aggregate may double-count shared pages."""
    result={}
    for line in text.splitlines():
        try:
            pid,elapsed,rss,command=line.strip().split(None,3)
            matched=parse_runner_rows(f"{pid} {elapsed} {command}",model)
            if not matched:continue
            key=int(pid);rss_bytes=int(rss)*1024 if rss.isdecimal() and int(rss)<2**50 else None
            result[key]=(matched[key],rss_bytes)
        except (ValueError,IndexError):continue
    return result

def runner_snapshot(model):
    if sys.platform!="darwin":return None
    try:
        p=subprocess.run(["/usr/bin/pgrep","-x","ollama"],capture_output=True,text=True,timeout=2)
        if p.returncode==1:return {}
        if p.returncode!=0:return None
        pids=[pid for pid in p.stdout.split() if pid.isdecimal()]
        if not pids:return {}
        p=subprocess.run(["/bin/ps","-p",",".join(pids),"-o","pid=,time=,rss=,command="],capture_output=True,text=True,timeout=2)
        if p.returncode and not p.stdout:return None
        return parse_runner_resources_rows(p.stdout,model)
    except (OSError,subprocess.SubprocessError):return None

def watch_runner(server):
    previous={};then=time.monotonic();previous_identity=None
    while not server.stop_event.is_set():
        with server.monitor.lock:
            model=server.monitor.model if server.monitor.model_ready() else None
            epoch=server.monitor.selection_epoch
        identity=(model,epoch)
        if identity!=previous_identity:previous={};previous_identity=identity
        current=runner_snapshot(model) if model else None;now=time.monotonic();interval=now-then
        if current is None:
            server.monitor.runner_sample(False,None,0,False,model=model,selection_epoch=epoch);previous={}
        else:
            # Compare only a continuously observed PID for the same selected model.
            shared=set(current)&set(previous)
            cpu=sum(current[p][0]-previous[p][0] for p in shared)*100/interval if shared and set(current)==set(previous) and interval>0 and all(current[p][0]>=previous[p][0] for p in shared) else None
            rss=sum(item[1] for item in current.values()) if current and all(item[1] is not None for item in current.values()) else None
            server.monitor.runner_sample(bool(current),round(cpu,1) if cpu is not None else None,interval,model=model,rss_bytes=rss,selection_epoch=epoch)
            previous=current
        then=now
        # Half-rate on confirmed idle / unavailable runner samples; direct
        # activity is still detected on the next sample (at most 1 second plus
        # command latency), active routed streams remain fast. Freshness is
        # independently bounded to five seconds in state().
        with server.monitor.lock:
            busy=bool(server.monitor.active) or bool(server.monitor.runner.get("active"))
        server.stop_event.wait(.5 if busy else 1.0)

def power_sensor_number(value):
    return value if isinstance(value,(int,float)) and not isinstance(value,bool) and math.isfinite(value) else None

def signed_current(value):
    # IORegistry may encode a signed battery current as an unsigned integer.
    if isinstance(value,int) and not isinstance(value,bool):
        if 2**63<=value<2**64:value-=2**64
        elif 2**31<=value<2**32:value-=2**32
    return power_sensor_number(value)

def parse_power_snapshot(rows):
    """Approximate whole-device electrical input from available voltage/current
    readings. Never infer Gemma power from CPU percentage.
    Adapter input includes charging; it is not wall-socket power.
    Battery discharge is device-wide battery draw, not chip or model power.
    """
    unavailable=dict(watts=None,source="unavailable",charging=False)
    if not isinstance(rows,list):return unavailable
    for row in rows:
        if not isinstance(row,dict) or not isinstance(row.get("ExternalConnected"),bool):continue
        charging=row.get("IsCharging") is True
        if row["ExternalConnected"]:
            tele=row.get("PowerTelemetryData")
            if isinstance(tele,dict):
                voltage=power_sensor_number(tele.get("SystemVoltageIn"))
                current=power_sensor_number(tele.get("SystemCurrentIn"))
                # Validate mV*mA against the accompanying mW input sensor.
                # If the undocumented IORegistry fields disagree or are missing,
                # do not present a numeric estimate.
                reported=power_sensor_number(tele.get("SystemPowerIn"))
                if voltage is not None and current is not None and reported is not None and 3000<=voltage<=60000 and 0<current<=30000 and reported>0:
                    mw=voltage*current/1000
                    if abs(reported-mw)<=max(750,mw*.15):
                        return dict(watts=round(mw/1000,2),source="adapter_input",charging=charging)
        elif not charging:
            voltage=power_sensor_number(row.get("Voltage"))
            # Prefer instantaneous current; fall back to reported mean current.
            current=signed_current(row.get("InstantAmperage"))
            if current is None:current=signed_current(row.get("Amperage"))
            if voltage is not None and current is not None and 3000<=voltage<=30000 and -30000<=current<0:
                return dict(watts=round(voltage*-current/1000000,2),source="battery_draw",charging=False)
    return unavailable

def power_snapshot():
    if sys.platform!="darwin":return dict(watts=None,source="unavailable",charging=False)
    try:
        result=subprocess.run(["/usr/sbin/ioreg","-r","-c","AppleSmartBattery","-a"],capture_output=True,timeout=2)
        if result.returncode==0:return parse_power_snapshot(plistlib.loads(result.stdout))
    except (OSError,ValueError,TypeError,plistlib.InvalidFileException,subprocess.SubprocessError):pass
    return dict(watts=None,source="unavailable",charging=False)

def background_snapshot():
    """Best-effort local CPU gate, no command arguments/content or process list
    returned to the user. Unknown GPU-only activity cannot be proven absent."""
    if sys.platform!="darwin":return None
    try:
        p=subprocess.run(["/bin/ps","-axo","pid=,ppid=,%cpu=,comm="],capture_output=True,text=True,timeout=2,env={**os.environ,"LC_ALL":"C"})
        if p.returncode:return None
        rows=[]
        for line in p.stdout.splitlines():
            try:
                pid,ppid,cpu,exe=line.strip().split(None,3)
                rows.append((int(pid),int(ppid),float(cpu),Path(exe).name.lower()))
            except (ValueError,IndexError):continue
        if not rows:return None
        ours={os.getpid(),os.getppid()}
        # Exclude this app's own monitor tree; unrelated Python processes count.
        while True:
            descendants={pid for pid,parent,_,_ in rows if parent in ours}
            if descendants<=ours:break
            ours|=descendants
        other=0.;other_runtime=False
        for pid,_,cpu,name in rows:
            if pid in ours or name in ("ollama","ollama runner","ps"):continue
            if any(marker in name for marker in ("lm studio","lmstudio","llama-server","koboldcpp","mlx_lm","vllm")):other_runtime=True
            if math.isfinite(cpu) and cpu>0:other+=cpu
        return dict(cpu=round(other,1),other_runtime=other_runtime)
    except (OSError,subprocess.SubprocessError):return None

def watch_power(server):
    while not server.stop_event.is_set():
        acquisition=server.monitor.power_acquisition_context()
        server.monitor.power_sample(power_snapshot(),background_snapshot(),acquisition=acquisition)
        server.stop_event.wait(POWER_INTERVAL)

def valid_model_tag(value):
    return isinstance(value,str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._:/-]{0,127}",value) is not None


def model_aliases(item):
    # Valid names are retained only for blocking ambiguous duplicate rows.
    if not isinstance(item,dict):return set()
    return {item[key] for key in ("name","model") if key in item and valid_model_tag(item[key])}


def model_tag(item):
    if not isinstance(item,dict):return None
    provided=[item[key] for key in ("name","model") if key in item]
    # Ollama's documented name/model aliases agree. A single present field
    # remains supported, but conflicting or malformed co-present aliases
    # cannot establish the identity of a local model.
    if not provided or not all(valid_model_tag(v) for v in provided) or len(set(provided))!=1:return None
    return provided[0]

def model_digest(item):
    if not isinstance(item,dict):return None
    digest=item.get("digest")
    if not isinstance(digest,str):return None
    normalized=digest.lower().removeprefix("sha256:")
    return "sha256:"+normalized if re.fullmatch(r"[a-f0-9]{64}",normalized) else None

def local_model_name(item):
    name=model_tag(item)
    if not name:return None
    # Positive installed bytes are required; zero/unknown or cloud/remote flags
    # are excluded. Do not assume every /api/tags entry is locally runnable.
    if not (number(item.get("size")) or 0)>0:return None
    details=item.get("details") if isinstance(item.get("details"),dict) else {}
    for field in ("remote_model","remote_host","remote_url","cloud","is_cloud"):
        if item.get(field) or details.get(field):return None
    if re.search(r"(?:^|[/:._-])cloud(?:$|[/:._-])",name,re.I):return None
    if str(details.get("format","")).lower() in ("cloud","remote"):return None
    return name

def discover_local_models(tags,running):
    """Provider-neutral confirmed-local inventory; conflicting same-tag
    metadata across installed/loaded sources is excluded, never preferred.
    """
    if not isinstance(tags,dict) or not isinstance(tags.get("models"),list):
        return None,[],0
    ps=running.get("models",[]) if isinstance(running,dict) else []
    if not isinstance(ps,list):ps=[]
    installed={};excluded=0;blocked=set();digests={}
    for item in tags["models"]+ps:
        name=model_tag(item)
        if not name:
            blocked.update(model_aliases(item))
            continue
        if not local_model_name(item):blocked.add(name)
        digest=model_digest(item)
        if digest:
            if name in digests and digests[name]!=digest:blocked.add(name)
            digests[name]=digest
    running_names={local_model_name(item) for item in ps}
    for item in tags["models"]:
        name=local_model_name(item)
        if not name or name in blocked:excluded+=1;continue
        details=item.get("details") if isinstance(item.get("details"),dict) else {}
        # Identity comes from the installed tag, not a possibly stale loaded copy.
        installed[name]=dict(model_id="ollama:"+name,name=name,digest=model_digest(item),size=number(item.get("size")),family=str(details.get("family") or "")[:80],loaded=name in running_names)
    ordered=sorted(installed.values(),key=lambda row:(not row["loaded"],row["name"].lower()))
    loaded=[dict(name=name,digest=model_digest(item),size=number(item.get("size")),vram=number(item.get("size_vram")),context=number(item.get("context_length"))) for item in ps if (name:=local_model_name(item)) in installed]
    return ordered,loaded,excluded

def running_inventory_complete(running,installed,loaded):
    """Only for power isolation; filtered inventory may still support routing.
    Every raw running row must be represented by a confirmed same-digest
    installed entry. Unknown running entries cannot establish idle/isolation.
    """
    if installed is None or not isinstance(running,dict) or not isinstance(running.get("models"),list):return False
    rows=running["models"]
    if len(rows)!=len(loaded):return False
    installed_digests={r["name"]:r.get("digest") for r in installed}
    return all(r.get("digest") and installed_digests.get(r["name"])==r["digest"] for r in loaded)

class OllamaProvider:
    """Local-provider adapter. Future runtimes can implement the inventory
    contract separately; only this Ollama adapter is currently instrumented."""
    name="ollama"
    def __init__(self,port):self.port=port
    def get(self,path,timeout=2):
        conn=None;timer=None;expired=threading.Event()
        deadline=time.monotonic()+timeout
        try:
            # Fixed loopback transport; never follow Location or use system proxy.
            conn=http.client.HTTPConnection("127.0.0.1",self.port,timeout=timeout)
            conn.connect();sock=conn.sock
            def expire():
                expired.set()
                if sock is not None:
                    try:sock.shutdown(socket.SHUT_RDWR)
                    except OSError:pass
            remaining=deadline-time.monotonic()
            if remaining<=0:return None
            timer=threading.Timer(remaining,expire);timer.daemon=True;timer.start()
            conn.request("GET",path)
            response=conn.getresponse()
            if response.status!=200 or (response.length is not None and response.length>INVENTORY_LIMIT):return None
            body=response.read(INVENTORY_LIMIT+1)
            if expired.is_set() or time.monotonic()>deadline or len(body)>INVENTORY_LIMIT or (response.length is not None and response.length>0):return None
            result=strict_json(body)
            return result if isinstance(result,dict) else None
        except (OSError,ValueError,http.client.HTTPException,RecursionError):return None
        finally:
            if timer:timer.cancel()
            if conn:conn.close()
    def snapshot(self):
        version=self.get("/api/version")
        if not version or not isinstance(version.get("version"),str):
            return False,None,[],False,0,False,False
        tags=self.get("/api/tags");running=self.get("/api/ps")
        installed,loaded,excluded=discover_local_models(tags,running)
        bridge=False
        if self.port==11434:
            found=self.get("/observatory-bridge/status",.6)
            bridge=bool(found and found.get("version")=="observatory-bridge-1")
        return True,installed,loaded,bridge,excluded,bool(isinstance(running,dict) and isinstance(running.get("models"),list)),running_inventory_complete(running,installed,loaded)

def check_health(server):
    while not server.stop_event.is_set():
        connected,installed,loaded,bridge,excluded,loaded_known,running_complete=server.provider.snapshot()
        server.monitor.set_health(connected,loaded,bridge,installed,excluded,loaded_known,running_complete)
        server.stop_event.wait(2)

class Server(ThreadingHTTPServer):
    daemon_threads=True
    # Windows SO_REUSEADDR may allow overlapping binds. Ownership is
    # exclusive there; Unix/Mac retain normal TIME_WAIT reuse semantics.
    allow_reuse_address=sys.platform!="win32"
    def server_bind(self):
        if sys.platform=="win32":
            self.allow_reuse_address=False
            if not hasattr(socket,"SO_EXCLUSIVEADDRUSE"):
                raise OSError("Exclusive local socket ownership unavailable")
            self.socket.setsockopt(socket.SOL_SOCKET,socket.SO_EXCLUSIVEADDRUSE,1)
        super().server_bind()
    def __init__(self,port=11435,upstream=11434,model=None,health=True,instance_id="",display_name="AI Brain Visualiser",enrich_token_events=False,portable=False):
        if port==upstream:raise ValueError("Proxy and Ollama must use different ports")
        self.upstream=upstream;self.enrich_token_events=enrich_token_events;self.provider=OllamaProvider(upstream);self.monitor=Monitor(model,instance_id,display_name,portable);self.stop_event=threading.Event();self.inventory_lock=threading.Lock();self.external_lock=threading.RLock();self.external_probe_lock=threading.Lock();self.external_target=None;self.external_model=None;self.external_identity=None;self.external_usage=_routed.SessionUsage()
        super().__init__(("127.0.0.1",port),Handler)
        if health:
            self.monitor.device_resources=_resources.DeviceResources()
            threading.Thread(target=self.monitor.device_resources.watch,args=(self.stop_event,),daemon=True).start()
            threading.Thread(target=check_health,args=(self,),daemon=True).start()
            # Do not run Darwin process and electrical sensor commands on
            # other operating systems. Their metrics stay unavailable.
            if sys.platform=="darwin":
                threading.Thread(target=watch_power,args=(self,),daemon=True).start()
                if upstream==11434:threading.Thread(target=watch_runner,args=(self,),daemon=True).start()
    def server_close(self):
        self.stop_event.set();super().server_close()

class Handler(BaseHTTPRequestHandler):
    protocol_version="HTTP/1.0"
    def setup(self):
        # Set an inactivity bound before BaseHTTPRequestHandler reads any
        # request headers, not only after route selection.
        self.request.settimeout(CLIENT_READ_TIMEOUT)
        super().setup()
    def read_json_body(self,limit,*,timeout=None,deadline=None):
        lengths=self.headers.get_all("Content-Length",[])
        if len(lengths)!=1 or not re.fullmatch(r"[0-9]{1,10}",lengths[0]) or self.headers.get_all("Transfer-Encoding",[]):
            raise ValueError("invalid body framing")
        size=int(lengths[0])
        if not 0<size<=limit:raise ValueError("invalid body size")
        self.connection.settimeout(CLIENT_READ_TIMEOUT if timeout is None else timeout)
        expired=threading.Event()
        def abort_slow_body():
            expired.set()
            try:self.connection.shutdown(socket.SHUT_RDWR)
            except OSError:pass
        timer=threading.Timer(CLIENT_BODY_DEADLINE if deadline is None else deadline,abort_slow_body)
        timer.daemon=True;timer.start()
        try:body=self.rfile.read(size)
        finally:timer.cancel()
        if expired.is_set() or len(body)!=size:raise ValueError("incomplete body")
        self.connection.settimeout(CLIENT_WRITE_TIMEOUT)
        def invalid_constant(value):raise ValueError("non-finite JSON")
        def finite_float(value):
            result=float(value)
            if not math.isfinite(result):raise ValueError("non-finite JSON")
            return result
        # Reject ambiguous duplicates rather than validating one model field
        # and forwarding a payload another parser can interpret differently.
        value=json.loads(body.decode("utf-8"),object_pairs_hook=_inventory.unique_object,parse_constant=invalid_constant,parse_float=finite_float)
        if not isinstance(value,dict):raise ValueError("expected JSON object")
        return body,value
    def log_message(self,*args):pass
    def send_bytes(self,status,data,ctype="application/json; charset=utf-8"):
        self.send_response(status);self.send_header("Content-Type",ctype)
        self.send_header("Content-Length",str(len(data)));self.send_header("Cache-Control","no-store")
        self.send_header("X-Content-Type-Options","nosniff")
        self.send_header("Referrer-Policy","no-referrer")
        if ctype.startswith("text/html"):
            self.send_header("Content-Security-Policy","default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'; form-action 'none'; object-src 'none'")
            self.send_header("X-Frame-Options","DENY")
        self.end_headers()
        if self.command!="HEAD":self.wfile.write(data)
    def error(self,status,message):
        self.send_bytes(status,json.dumps({"error":message}).encode())
    def safe(self):
        port=self.server.server_port; hosts={f"127.0.0.1:{port}",f"localhost:{port}"}
        if len(self.headers.get_all("Host",[]))!=1 or self.headers.get("Host") not in hosts:return False
        # No CORS. Only command-line clients or our own origin may access the proxy.
        if len(self.headers.get_all("Origin",[]))>1:return False
        origin=self.headers.get("Origin")
        return origin is None or origin in {"http://"+h for h in hosts}
    def do_OPTIONS(self):self.error(403,"Cross-origin access not supported")
    def do_HEAD(self):self.route()
    def do_GET(self):self.route()
    def do_POST(self):self.route()
    def route(self):
        if not self.safe():self.error(403,"Local monitor only");return
        p=urlsplit(self.path)
        if p.scheme or p.netloc or p.fragment or not p.path.startswith("/"):
            self.error(400,"Invalid request target");return
        path=p.path
        if self.command not in ("GET","HEAD","POST"):self.error(405,"Unsupported method");return
        if self.command=="GET" and path=="/observatory":
            page=PAGE.read_bytes()
            if self.server.monitor.portable:
                # Browser controls require the exact app-owned canonical
                # origin; no native-only custom protocol/download links.
                if self.headers.get("Host")!=f"127.0.0.1:{self.server.server_port}" or p.query:
                    self.error(400,"Use the printed canonical local visualiser URL.");return
                platform=self.server.monitor.host_platform.encode("ascii")
                page=page.replace(b'<html lang="en" data-theme="jarvis">',b'<html lang="en" data-theme="jarvis" data-ui-mode="portable" data-host-platform="'+platform+b'">',1)
                page=page.replace(b'<div class="setupActions" id="setupActions"><a href="observatory-action://open-ollama">Open Ollama</a><a href="https://ollama.com/download/mac">Get Ollama for Mac</a></div>',b'<div class="setupActions" id="setupActions" hidden></div>',1)
                if b'data-ui-mode="portable"' not in page or b'observatory-action://' in page or b'ollama.com/download/mac' in page:
                    self.error(500,"Portable preview template does not satisfy local browser guardrails.");return
            self.send_bytes(200,page,"text/html; charset=utf-8");return
        if self.command=="GET" and path=="/monitor/state":
            state=self.server.monitor.state()
            with self.server.external_lock:
                target=self.server.external_target
                state["external_route"]={"enabled":target is not None,"provider":"lmstudio","usage":self.server.external_usage.state(),
                    "target":None if target is None else {"origin":"http://"+("[::1]" if target.host=="::1" else target.host)+":"+str(target.port),"model":self.server.external_model}}
            self.send_bytes(200,json.dumps(state).encode());return
        if self.command=="POST" and path=="/monitor/external-route":
            self.configure_external_route(p);return
        if path.startswith("/lmstudio/"):
            if self.command!="POST" or path!="/lmstudio/v1/chat/completions" or p.query:
                self.error(404,"Only the explicit local text-chat route is supported.");return
            self.external_chat();return
        if self.command=="POST" and path=="/monitor/experimental-inventory":
            # A deliberate UI query, not a routable provider or an automatic scan.
            port=self.server.server_port
            if not self.server.monitor.instance_id or self.headers.get("Origin")!=f"http://127.0.0.1:{port}" or self.headers.get("X-Observatory-Instance")!=self.server.monitor.instance_id:
                self.error(403,"Use the app's explicit local discovery control.");return
            try:
                if p.query or self.headers.get_all("Transfer-Encoding",[]) or len(self.headers.get_all("Content-Type",[]))!=1 or self.headers.get("Content-Type","").split(";")[0].strip()!="application/json":raise ValueError()
                _,query=self.read_json_body(512,timeout=2,deadline=2)
                if not isinstance(query,dict) or set(query)!={"kind","origin"} or not isinstance(query["kind"],str):raise ValueError()
                adapter=_inventory.Inventory(query["kind"],query["origin"])
                if adapter.port in {self.server.server_port,self.server.upstream}:raise ValueError()
            except (ValueError,TypeError,OSError,RecursionError):
                self.error(400,"Enter a supported provider and another explicit HTTP loopback origin with port.");return
            if not self.server.inventory_lock.acquire(blocking=False):
                self.error(409,"Another local discovery query is in progress.");return
            try:result=adapter.snapshot()
            finally:self.server.inventory_lock.release()
            self.send_bytes(200,json.dumps(result).encode());return
        if self.command=="POST" and path=="/monitor/select":
            try:
                if self.headers.get_all("Transfer-Encoding",[]) or len(self.headers.get_all("Content-Type",[]))!=1 or self.headers.get("Content-Type","").split(";")[0].strip()!="application/json":raise ValueError()
                _,selection=self.read_json_body(2048,timeout=3,deadline=5)
                if not isinstance(selection,dict) or set(selection)!={"model"}:raise ValueError()
            except (ValueError,TypeError,OSError,RecursionError):
                self.error(400,"Expected a local model selection JSON.");return
            code,message=self.server.monitor.select_model(selection["model"])
            self.send_bytes(code,json.dumps({"message":message}).encode());return
        get_ok=path in ALLOWED_GET or (path.startswith("/v1/models/") and ".." not in path)
        if not ((self.command in ("GET","HEAD") and get_ok) or (self.command=="POST" and path in ALLOWED_POST)):
            self.error(404,"Not a supported inference or model-status route. Manage model downloads in Ollama directly.")
            return
        body=None;rid=None;strip_logprobs=False
        if self.command=="POST":
            if self.headers.get_all("Transfer-Encoding",[]):
                self.error(411,"Use a Content-Length JSON request");return
            try:
                if len(self.headers.get_all("Content-Type",[]))>1:raise ValueError()
                body,data=self.read_json_body(MAX_REQUEST)
            except (ValueError,TypeError,OSError,RecursionError):
                self.error(400,"Expected JSON request body");return
            if path in INFERENCE:
                model=data.get("model")
                # Only the confirmed selected installed local model may be routed.
                # Never forward an unverified model or launch a cloud inference.
                client=reported_client(path,self.headers.get("User-Agent",""),self.headers.get("X-Observatory-Source"))
                native_stream=path in {"/api/chat","/api/generate"} and data.get("stream",True) is not False
                # Opt in to native per-token metadata for the selected local streaming API.
                # The client sees its original response shape: added token metadata is stripped.
                if self.server.enrich_token_events and native_stream and data.get("logprobs") is not True:
                    strip_logprobs=True
                    data["logprobs"]=True
                    data.setdefault("top_logprobs",0)
                    body=json.dumps(data).encode("utf-8")
                # Re-check local inventory immediately before forwarding. A tag
                # removed/replaced or a service that stopped between status polls
                # must not silently receive this request.
                fresh_tags=self.server.provider.get("/api/tags");fresh_ps=self.server.provider.get("/api/ps")
                fresh,_,_=discover_local_models(fresh_tags,fresh_ps)
                fresh_entry=next((row for row in (fresh or []) if row["name"]==model),None)
                if not isinstance(fresh_ps,dict) or not isinstance(fresh_ps.get("models"),list) or not fresh_entry:
                    self.error(400,"The requested tag is no longer confirmed as an installed local model.");return
                rid=self.server.monitor.begin_selected(model,path,client,expect_live=(self.server.enrich_token_events and native_stream) or data.get("logprobs") is True,digest=fresh_entry["digest"])
                if rid is None:
                    self.error(400,"Select an installed local model in Observatory, then route that exact model tag.");return
                if self.server.enrich_token_events and path=="/v1/chat/completions" and data.get("stream") is True:
                    options=data.get("stream_options")
                    if options is None:
                        data["stream_options"]={"include_usage":True};body=json.dumps(data).encode("utf-8")
                    elif isinstance(options,dict) and "include_usage" not in options:
                        options["include_usage"]=True;body=json.dumps(data).encode("utf-8")
            del data
        self.connection.settimeout(CLIENT_WRITE_TIMEOUT)
        sent=False;ok=False;conn=None;finished=threading.Event()
        try:
            conn=http.client.HTTPConnection("127.0.0.1",self.server.upstream,timeout=300)
            headers={"Accept-Encoding":"identity","X-Observatory-Upstream":"1"}
            if body is not None:headers["Content-Type"]=self.headers.get("Content-Type","application/json")
            accept=self.headers.get("Accept")
            if accept:headers["Accept"]=accept
            conn.connect()
            if rid and conn.sock:
                threading.Thread(target=cancel_if_downstream_closes,args=(self.connection,conn.sock,finished),daemon=True).start()
            conn.request(self.command,self.path,body=body,headers=headers)
            upstream=conn.getresponse()
            ctype=upstream.getheader("Content-Type","application/octet-stream")
            self.send_response(upstream.status)
            self.send_header("Content-Type",ctype)
            self.send_header("Cache-Control","no-store")
            self.send_header("Connection","close")
            encoding=upstream.getheader("Content-Encoding")
            if encoding:self.send_header("Content-Encoding",encoding)
            encoded=bool(encoding and encoding.strip().lower()!="identity")
            self.end_headers();sent=True; self.close_connection=True
            if self.command=="HEAD":ok=upstream.status<400;return
            is_sse="event-stream" in ctype.lower()
            is_stream=("ndjson" in ctype.lower() or is_sse)
            terminal=False;invalid=False;done_marker=False
            native=path in ("/api/chat","/api/generate")
            responses=path=="/v1/responses"
            def parse_packet(raw):
                value=strict_json(raw)
                if not isinstance(value,dict):raise ValueError("expected JSON object")
                return value
            def inspect_stream(raw,event_name=None):
                nonlocal terminal,invalid,done_marker
                clean=raw.strip()
                if not clean:return None
                if clean==b"[DONE]":
                    # Compatible streaming endpoints use [DONE]. Responses
                    # must report response.completed; an optional [DONE] after
                    # that event is harmless. Native NDJSON uses done:true.
                    if done_marker or native or (responses and not terminal) or event_name not in (None,b"",b"message"):invalid=True
                    elif not responses:terminal=True
                    done_marker=True
                    return None
                if terminal:
                    # Additional application data after a terminal marker is
                    # an invalid completion. Still forward original bytes.
                    invalid=True;return None
                try:
                    packet=parse_packet(clean)
                    # A named Responses event must agree with the JSON type.
                    # Compatible Chat/Completions only accept data or message.
                    if event_name not in (None,b"",b"message"):
                        packet_type=packet.get("type")
                        if not responses or not isinstance(packet_type,str) or packet_type.encode("utf-8")!=event_name:
                            invalid=True;return None
                    self.server.monitor.inspect(rid,packet)
                    if native and packet.get("done") is True:terminal=True
                    elif responses and packet.get("type")=="response.completed":terminal=True
                    return packet
                except (ValueError,TypeError,RecursionError):
                    invalid=True;return None
            if is_stream:
                sse_data=[];sse_size=0;sse_overflow=False;sse_name=None
                while True:
                    line=upstream.readline(STREAM_EVENT_LIMIT+1)
                    if not line:break
                    if rid and not encoded:
                        if len(line)>STREAM_EVENT_LIMIT:
                            # Keep forwarding a giant line in bounded chunks,
                            # but never treat its partial JSON as exact usage.
                            invalid=True;sse_overflow=True;sse_data=[];sse_size=0
                        elif is_sse:
                            raw=line.rstrip(b"\r\n")
                            if not raw:
                                if sse_data and not sse_overflow:inspect_stream(b"\n".join(sse_data),sse_name)
                                sse_data=[];sse_size=0;sse_overflow=False;sse_name=None
                            elif not sse_overflow:
                                field,_,value=raw.partition(b":")
                                if value.startswith(b" "):value=value[1:]
                                if field==b"event":
                                    if sse_name is not None or value in (b"error",b"response.failed",b"response.incomplete",b"response.cancelled",b"response.error"):
                                        invalid=True
                                    elif value not in (b"",b"message") and (not responses or not value.startswith(b"response.")):
                                        invalid=True
                                    sse_name=value
                                elif field==b"data":
                                    sse_size+=len(value)+1
                                    if sse_size>STREAM_EVENT_LIMIT:invalid=True;sse_overflow=True;sse_data=[];sse_size=0
                                    else:sse_data.append(value)
                                # id/retry/comment/unknown fields are not
                                # application payloads.
                        else:
                            packet=inspect_stream(line)
                            if packet is not None and strip_logprobs and "logprobs" in packet:
                                # Only explicit native enrichment modifies its
                                # own injected token metadata.
                                packet.pop("logprobs",None)
                                line=json.dumps(packet,separators=(",",":"),ensure_ascii=False).encode("utf-8")+b"\n"
                    self.wfile.write(line);self.wfile.flush()
                if rid and is_sse and sse_data:
                    # An unterminated SSE event is not delivered as complete.
                    invalid=True
            else:
                # Relay buffered responses unchanged in bounded chunks. Only
                # retain an ordinary-sized JSON body transiently for exact
                # accounting. Large replies still reach the client, but the
                # monitor cannot claim to verify their final usage.
                retained=bytearray()
                while True:
                    block=upstream.read(65536)
                    if not block:break
                    self.wfile.write(block);self.wfile.flush()
                    if rid and not encoded and not invalid:
                        if len(retained)+len(block)<=BUFFERED_REPLY_LIMIT:retained.extend(block)
                        else:invalid=True;retained.clear()
                if rid and not encoded and not invalid:
                    try:self.server.monitor.inspect(rid,parse_packet(retained),final=True)
                    except (ValueError,TypeError,RecursionError):invalid=True
                retained.clear()
            # HTTPResponse.readline() may return EOF on a short declared
            # Content-Length without raising IncompleteRead. A terminal
            # protocol marker is insufficient unless its transport completed.
            complete_body=upstream.length is None or upstream.length==0
            ok=200<=upstream.status<300 and complete_body and (not rid or (not encoded and not invalid and (not is_stream or terminal)))
        except (BrokenPipeError,ConnectionResetError):
            pass
        except (OSError,http.client.HTTPException):
            if not sent:
                try:self.error(502,"Local Ollama is not responding. Open Ollama first (port "+str(self.server.upstream)+").")
                except OSError:pass
        finally:
            finished.set()
            if conn:conn.close()
            if rid:self.server.monitor.end(rid,ok)

    def configure_external_route(self,p):
        server=self.server
        if not server.monitor.instance_id or self.headers.get("Origin")!=f"http://127.0.0.1:{server.server_port}" or self.headers.get("X-Observatory-Instance")!=server.monitor.instance_id:
            self.error(403,"Use the app's explicit routing control.");return
        try:
            if p.query or len(self.headers.get_all("Content-Type",[]))!=1 or self.headers.get("Content-Type","").split(";")[0].strip()!="application/json":raise ValueError()
            _,data=self.read_json_body(1024,timeout=2,deadline=2)
            stop=data=={"enabled":False} and data["enabled"] is False
            if not stop:
                if set(data)!={"enabled","origin","model","local_only"} or data["enabled"] is not True or data["local_only"] is not True or not _inventory.safe_name(data["model"]):raise ValueError()
                target=_inventory.Inventory("lmstudio",data["origin"])
                if target.port in (server.server_port,server.upstream):raise ValueError()
        except (ValueError,TypeError,OSError,RecursionError):
            self.error(400,"Enter the trusted local LM Studio origin, exact loaded instance identifier and local-only confirmation.");return
        # Network probes never hold the telemetry or session lock.
        if not server.external_probe_lock.acquire(blocking=False):
            self.error(409,"Another local verification is in progress.");return
        try:
            with server.external_lock:
                if server.external_usage.active:
                    self.error(409,"Wait for routed requests to finish.");return
                if stop:
                    server.external_target=None;server.external_model=None;server.external_identity=None
                    self.send_bytes(200,b'{"enabled":false}');return
            identity=_routed.confirm_loaded_instance(target,data["model"],_inventory)
            if not identity:
                self.error(400,"Exact loaded text model not confirmed in both local inventories.");return
            with server.external_lock:
                if server.external_usage.active:
                    self.error(409,"Wait for routed requests to finish.");return
                server.external_target=target;server.external_model=data["model"];server.external_identity=identity;server.external_usage.reset()
                self.send_bytes(200,b'{"enabled":true}')
        finally:server.external_probe_lock.release()
    def external_chat(self):
        server=self.server
        try:
            if len(self.headers.get_all("Content-Type",[]))!=1 or self.headers.get("Content-Type","").split(";")[0].strip()!="application/json":raise ValueError()
            # Do not accept or forward credentials in this experimental route.
            if self.headers.get_all("Authorization",[]) or self.headers.get_all("Proxy-Authorization",[]) or self.headers.get_all("Cookie",[]):raise ValueError()
            body,data=self.read_json_body(MAX_REQUEST)
        except (ValueError,TypeError,OSError,RecursionError):
            self.error(400,"Expected unauthenticated local text-chat JSON.");return
        if not server.external_probe_lock.acquire(blocking=False):
            self.error(409,"Another local verification is in progress.");return
        try:
            with server.external_lock:
                target,model,identity=server.external_target,server.external_model,server.external_identity
                if not target or not _routed.valid_text_request(data,model):
                    self.error(400,"Enable the explicit local route and use its exact loaded model and supported text-only chat fields.");return
                if server.external_usage.active>=4:
                    self.error(429,"Too many experimental routed requests.");return
            if _routed.confirm_loaded_instance(target,model,_inventory)!=identity:
                self.error(400,"Exact loaded model key or format changed or is unavailable; no request forwarded. Disable and re-enable to start a new session.");return
            with server.external_lock:
                server.external_usage.begin()
                with server.monitor.lock:
                    server.monitor.external_active+=1
                    server.monitor.power_acquisition_revision+=1
                    server.monitor.ai_power.invalidate_history("another routed runtime is active")
        finally:server.external_probe_lock.release()
        observer=_routed.CompatibleCompletion(model,data.get("stream") is True);del data
        conn=None;sent=False;delivered=False;finished=threading.Event()
        try:
            conn=http.client.HTTPConnection(target.host,target.port,timeout=300);conn.connect()
            threading.Thread(target=cancel_if_downstream_closes,args=(self.connection,conn.sock,finished),daemon=True).start()
            conn.request("POST","/v1/chat/completions",body=body,headers={"Content-Type":"application/json","Accept-Encoding":"identity"})
            del body
            response=conn.getresponse()
            ctype=response.getheader("Content-Type","application/octet-stream")
            encoding=response.getheader("Content-Encoding","identity")
            stream="event-stream" in ctype.lower()
            if encoding.strip().lower()!="identity" or stream!=observer.stream:observer.invalid=True
            self.send_response(response.status);self.send_header("Content-Type",ctype)
            if encoding.strip().lower()!="identity":self.send_header("Content-Encoding",encoding)
            self.send_header("Cache-Control","no-store");self.send_header("Connection","close");self.end_headers()
            self.close_connection=True;sent=True
            if stream:
                events=[];size=0
                while True:
                    line=response.readline(STREAM_EVENT_LIMIT+1)
                    if not line:break
                    if len(line)>STREAM_EVENT_LIMIT:observer.invalid=True
                    if not observer.invalid:
                        raw=line.rstrip(b"\r\n")
                        if not raw:
                            if events:observer.packet(b"\n".join(events))
                            events=[];size=0
                        else:
                            field,_,value=raw.partition(b":")
                            value=value[1:] if value.startswith(b" ") else value
                            if field==b"event" and value not in (b"",b"message"):
                                # Compatible chat is a data-only protocol. An
                                # error/failed or other named event is never
                                # an exact successful completion.
                                observer.invalid=True;events=[]
                            elif field==b"data":
                                size+=len(value)+1
                                if size>STREAM_EVENT_LIMIT:observer.invalid=True;events=[]
                                else:events.append(value)
                    self.wfile.write(line);self.wfile.flush()
                if events:observer.invalid=True
            else:
                # Relay buffered reply in bounded chunks; retain only enough
                # transient bytes to validate an ordinary completion.
                chunks=[];size=0
                while True:
                    block=response.read(65536)
                    if not block:break
                    self.wfile.write(block);self.wfile.flush();size+=len(block)
                    if not observer.invalid and size<=MAX_REQUEST:chunks.append(block)
                    else:observer.invalid=True;chunks=[]
                if not observer.invalid:observer.packet(b"".join(chunks))
            delivered=200<=response.status<300 and (response.length is None or response.length==0)
        except (OSError,http.client.HTTPException):
            if not sent:
                try:self.error(502,"Trusted local runtime unavailable.")
                except OSError:pass
        finally:
            finished.set()
            if conn:conn.close()
            valid,inp,out=observer.final(delivered)
            with server.external_lock:
                server.external_usage.end(valid,inp,out)
                with server.monitor.lock:
                    server.monitor.external_active-=1
                    server.monitor.power_acquisition_revision+=1
                    server.monitor.ai_power.invalidate_history("external route ended; fresh isolation required")


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--port",type=int,default=11435)
    ap.add_argument("--upstream-port",type=int,default=11434)
    ap.add_argument("--model",default=None,help="Installed local model tag; default auto-discovers local inventory")
    ap.add_argument("--instance-id",default="")
    ap.add_argument("--display-name",default="AI Brain Visualiser")
    ap.add_argument("--enrich-token-events",action="store_true",help="Developer-only opt-in to modify native Ollama requests for live token metadata")
    args=ap.parse_args()
    if args.model is not None and not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._:/-]{0,127}",args.model):
        ap.error("Invalid local model tag.")
    # App sessions start fresh. Do not import or pass on arbitrary ambient
    # environment metadata; the internal handoff helper is not a startup API.
    os.environ.pop("OBSERVATORY_RESTORE_STATE",None)
    with Server(args.port,args.upstream_port,args.model,instance_id=args.instance_id or (uuid.uuid4().hex if sys.platform!="darwin" else ""),display_name=args.display_name[:80],enrich_token_events=args.enrich_token_events) as server:
        print(f"AI Brain Visualiser: http://127.0.0.1:{server.server_port}/observatory",flush=True)
        print(f"Configured clients -> 127.0.0.1:{server.server_port} -> Ollama 127.0.0.1:{server.upstream}",flush=True)
        print("Keep Terminal open. No text is logged; Ctrl+C to stop.",flush=True)
        try:server.serve_forever()
        except KeyboardInterrupt:pass

if __name__=="__main__":main()
