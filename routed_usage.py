"""Opt-in external local compatible-chat accounting. No content retention.

This protocol observer never executes a request by itself. The owning monitor
must validate the explicit provider target, relay bytes and confirm complete
delivery before committing the observer's final aggregate metadata.
"""
import json
import math
import threading

MAX_TOKEN_COUNT=10**12
MAX_SAFE=2**53-1
FINISH={"stop","length"}
REQUEST_FIELDS={"model","messages","stream","stream_options","temperature","top_p","max_tokens",
                "max_completion_tokens","stop","seed","frequency_penalty","presence_penalty","n"}

def token(value):
    return value if type(value) is int and 0<=value<=MAX_TOKEN_COUNT else None

def strict_packet(raw):
    def unique(pairs):
        value=dict(pairs)
        if len(value)!=len(pairs):raise ValueError("ambiguous JSON")
        return value
    def nonfinite(_):raise ValueError("nonfinite JSON")
    def floating(raw):
        value=float(raw)
        if not math.isfinite(value):raise ValueError("nonfinite JSON")
        return value
    value=json.loads(raw.decode("utf-8"),object_pairs_hook=unique,parse_constant=nonfinite,parse_float=floating)
    if not isinstance(value,dict):raise ValueError("expected object")
    return value

def valid_text_request(data, model):
    # No remote tools, images/URLs as structured inputs, MCP, model adapters,
    # drafts, provider routing hints, stateful IDs or hidden request mutation.
    if not isinstance(data,dict) or set(data)-REQUEST_FIELDS or data.get("model")!=model:return False
    if "stream" in data and type(data["stream"]) is not bool:return False
    if "n" in data and (type(data["n"]) is not int or data["n"]!=1):return False
    if "stream_options" in data:
        options=data["stream_options"]
        if data.get("stream") is not True or not isinstance(options,dict) or set(options)!={"include_usage"} or type(options["include_usage"]) is not bool:return False
    for key in ("temperature","top_p","frequency_penalty","presence_penalty"):
        if key in data and (type(data[key]) not in (int,float) or not -100<=data[key]<=100):return False
    for key in ("max_tokens","max_completion_tokens"):
        if key in data and (type(data[key]) is not int or not 1<=data[key]<=MAX_TOKEN_COUNT):return False
    if "seed" in data and (type(data["seed"]) is not int or not -MAX_SAFE<=data["seed"]<=MAX_SAFE):return False
    if "stop" in data:
        stop=data["stop"]
        if not (isinstance(stop,str) or isinstance(stop,list) and 0<len(stop)<=16 and all(isinstance(v,str) for v in stop)):return False
    messages=data.get("messages")
    return isinstance(messages,list) and 0<len(messages)<=1024 and all(
        isinstance(item,dict) and set(item)=={"role","content"} and item["role"] in ("system","user","assistant")
        and isinstance(item["content"],str) for item in messages)

def reported_usage(payload):
    usage=payload.get("usage")
    if usage is None:return None,None
    if not isinstance(usage,dict):raise ValueError("invalid usage")
    a,b=token(usage.get("prompt_tokens")),token(usage.get("completion_tokens"))
    for key,value in (("prompt_tokens",a),("completion_tokens",b)):
        if key in usage and usage[key] is not None and value is None:raise ValueError("invalid count")
    if "total_tokens" in usage and usage["total_tokens"] is not None:
        total=token(usage["total_tokens"])
        if total is None or (a is not None and b is not None and total!=a+b):raise ValueError("inconsistent total")
    return a,b

class CompatibleCompletion:
    """Single text choice, exact selected model, terminal [DONE] for SSE."""
    def __init__(self,model,stream):
        self.model=model;self.stream=stream;self.invalid=False;self.choice_done=False;self.done=False
        self.response_id=None;self.usage_seen=False;self.usage=(None,None)
    def packet(self,raw):
        if self.invalid:return
        try:
            clean=raw.strip()
            if not clean:return
            if self.done:raise ValueError("data after terminal")
            if clean==b"[DONE]":
                if not self.stream or not self.choice_done:raise ValueError("premature terminal")
                self.done=True;return
            value=strict_packet(clean)
            if value.get("error") is not None or value.get("model")!=self.model:raise ValueError("error or model mismatch")
            rid=value.get("id")
            if not isinstance(rid,str) or not rid or len(rid)>256:raise ValueError("missing reply identity")
            if self.response_id is not None and self.response_id!=rid:raise ValueError("reply identity changed")
            self.response_id=rid
            choices=value.get("choices")
            if not isinstance(choices,list) or len(choices)>1:raise ValueError("invalid choices")
            if not choices:
                if not self.stream or not self.choice_done or self.usage_seen or not isinstance(value.get("usage"),dict):raise ValueError("invalid usage trailer")
                self.usage=reported_usage(value);self.usage_seen=True;return
            if self.choice_done or self.usage_seen:raise ValueError("choice after completion")
            choice=choices[0]
            if not isinstance(choice,dict) or type(choice.get("index")) is not int or choice["index"]!=0:raise ValueError("invalid choice")
            reason=choice.get("finish_reason")
            if reason is not None and reason not in FINISH:raise ValueError("unsupported finish reason")
            fragment=choice.get("delta" if self.stream else "message")
            if not isinstance(fragment,dict) or fragment.get("tool_calls") or fragment.get("function_call"):raise ValueError("unsupported output")
            if reason is not None:
                self.choice_done=True
                # Only a terminal usage report, never a provisional estimate.
                if value.get("usage") is not None:self.usage=reported_usage(value);self.usage_seen=True
            elif value.get("usage") is not None:
                # A provisional object is ignored; it must never become final.
                if not self.stream:raise ValueError("no completion")
            if not self.stream:
                if not self.choice_done:raise ValueError("no completion")
                self.done=True
        except (ValueError,TypeError,RecursionError):self.invalid=True
    def final(self,delivered):
        if not delivered or self.invalid or not self.done or not self.choice_done:return False,None,None
        return True,*self.usage

class SessionUsage:
    """One bounded session per explicitly enabled target; no request rows."""
    def __init__(self):
        self.reset()
    def reset(self):
        self.started=self.active=self.completed=self.failed=self.missing=self.input_reports=self.output_reports=self.input=self.output=0
    def begin(self):
        self.started+=1;self.active+=1
    def end(self,valid,inp,out):
        self.active-=1
        if not valid:self.failed+=1;return
        self.completed+=1
        # Do not emit inexact JS integers after aggregate overflow.
        if inp is not None and self.input+inp<=MAX_SAFE:self.input+=inp;self.input_reports+=1
        else:inp=None
        if out is not None and self.output+out<=MAX_SAFE:self.output+=out;self.output_reports+=1
        else:out=None
        if inp is None or out is None:self.missing+=1
    def state(self):
        return dict(started=self.started,active=self.active,completed=self.completed,failed=self.failed,missing=self.missing,
                    input=self.input if self.input_reports else None,output=self.output if self.output_reports else None,
                    input_reports=self.input_reports,output_reports=self.output_reports)

def confirm_loaded_instance(adapter, model, inventory):
    """Check both documented LM Studio inventories, no request to load.
    User must independently disable JIT and LM Link; these GETs do not prove
    that the external process has no network access.
    """
    import http.client
    def get(path):
        conn=http.client.HTTPConnection(adapter.host,adapter.port,timeout=1.5)
        timer=None;expired=threading.Event()
        try:
            conn.connect();sock=conn.sock
            def expire():
                expired.set()
                try:sock.shutdown(2)
                except OSError:pass
            timer=threading.Timer(1.5,expire);timer.daemon=True;timer.start()
            conn.request("GET",path,headers={"Accept":"application/json","Accept-Encoding":"identity"})
            response=conn.getresponse()
            if response.status!=200 or response.getheader("Content-Encoding","identity").strip().lower()!="identity":return None
            if response.length is not None and response.length>inventory.LIMIT:return None
            raw=response.read(inventory.LIMIT+1)
            if expired.is_set() or len(raw)>inventory.LIMIT or (response.length is not None and response.length>0):return None
            return strict_packet(raw)
        except (OSError,ValueError,http.client.HTTPException,RecursionError):return None
        finally:
            if timer:timer.cancel()
            conn.close()
    try:
        if not inventory.safe_name(model):return False
        native=get("/api/v1/models");compatible=get("/v1/models")
        if native is None or compatible is None:return False
        rows,_=inventory.parse_rows(native,True,adapter.provider)
        aliases,_=inventory.parse_rows(compatible,False,adapter.provider)
        keys={r["name"]:r["model_metadata"]["format"] for r in rows if r["loaded"] is True and r["model_metadata"]["model_type"]=="llm"
              and r["model_metadata"]["format"] in ("gguf","mlx")}
        matches=[]
        for raw in native["models"]:
            if not isinstance(raw,dict):return False
            instances=raw.get("loaded_instances",[])
            if not isinstance(instances,list):return False
            for instance in instances:
                if not isinstance(instance,dict):return False
                if instance.get("id")==model:matches.append(raw.get("key") if raw.get("key") in keys else None)
        return (matches[0],keys[matches[0]]) if len(matches)==1 and matches[0] is not None and any(row["name"]==model for row in aliases) else None
    except (ValueError,TypeError,KeyError,RecursionError):return False
