"""Explicit, read-only local inventory. No inference, credentials or persistence."""
import http.client
import hashlib
import socket
import threading
import time
import json
import math
import re

PATHS = {"lmstudio": "/api/v1/models", "mlx-lm": "/v1/models", "openai-compatible": "/v1/models", "llamacpp": "/metrics"}
LIMIT = 2 * 1024 * 1024
ORIGIN = re.compile(r"http://(localhost|127\.0\.0\.1|\[::1\]):([1-9][0-9]{0,4})/?")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._:/+-]{0,127}")
REMOTE = re.compile(r"(?:^|[/:._@+-])(cloud|remote)(?:$|[/:._@+-])", re.I)
MAX_SAFE = 9007199254740991


def safe_name(key):
    if not isinstance(key,str) or not NAME.fullmatch(key) or REMOTE.search(key): return False
    if re.search(r"(?:sk-|gh[pousr]_|github_pat_|xox[baprs]-)[A-Za-z0-9_-]{16,}",key,re.I):return False
    if key.count("/")>1 or "://" in key or ".." in key or re.match(r"^[A-Za-z]:/",key): return False
    if "/" in key and key.split("/",1)[0].lower() in {"users","home","documents","desktop","downloads","mnt","var","tmp","library","volumes"}: return False
    return True


def unique_object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("duplicate JSON fields")
    return obj


def uncertain(row, *, nullable_format=False):
    # Reject explicit remote signals even when another field suggests local.
    if not isinstance(row, dict):
        return True
    for field, value in row.items():
        key = field.lower().replace("_", "").replace("-", "")
        if key.startswith(("remote", "cloud", "iscloud", "isremote")) and value not in (False, None, ""):
            return True
        if key in ("local", "islocal") and value is not True:
            return True
        if key in ("location", "source", "provider", "backend", "hosting", "execution"):
            if not isinstance(value, str) or value.lower() not in ("local", "lmstudio", "llama.cpp", "mlx"):
                return True
        if key in ("format", "type"):
            # Native LM Studio v1 documents format as GGUF, MLX, or null.
            # Null cannot establish locality; preserve unknown format only.
            if nullable_format and key == "format" and value is None: continue
            if not isinstance(value, str) or REMOTE.search(value) or "://" in value:
                return True
        if key in ("details", "metadata", "config") and uncertain(value):
            return True
    return False


def positive_integer(value, maximum=MAX_SAFE):
    # Model metadata is a declared integer, not live usage; malformed and
    # absent values remain unknown without inventing zeros or rounding.
    return value if type(value) is int and 0 < value <= maximum else None


def lm_metadata(row, instances):
    kind = row.get("type")
    fmt = row.get("format")
    kind = kind if isinstance(kind, str) and kind in ("llm", "embedding", "decision") else None
    fmt = fmt if isinstance(fmt, str) and fmt in ("gguf", "mlx") else None
    contexts = []
    if instances is not None:
        for instance in instances:
            config = instance.get("config")
            context = positive_integer(config.get("context_length"), 10**9) if isinstance(config, dict) else None
            if context is not None:
                contexts.append(context)
    return dict(model_type=kind, format=fmt, size_bytes=positive_integer(row.get("size_bytes")),
                max_context_length=positive_integer(row.get("max_context_length"), 10**9),
                configured_context_min=min(contexts) if contexts else None,
                configured_context_max=max(contexts) if contexts else None,
                context_reports=len(contexts) if instances is not None else None)


def inventory_json(raw):
    def reject_constant(_value):
        raise ValueError("nonfinite JSON")
    def finite_float(value):
        n = float(value)
        if not math.isfinite(n): raise ValueError("nonfinite JSON")
        return n
    return json.loads(raw.decode("utf8"), object_pairs_hook=unique_object,
                      parse_constant=reject_constant, parse_float=finite_float)


def parse_rows(payload, native, namespace):
    rows = payload.get("models" if native else "data") if isinstance(payload, dict) else None
    if not isinstance(rows, list) or len(rows) > 256 or uncertain(payload):
        raise ValueError("invalid inventory")
    found, blocked, seen = {}, set(), set()
    for row in rows:
        key = row.get("key" if native else "id") if isinstance(row, dict) else None
        if not safe_name(key):
            continue
        duplicate = key in seen
        seen.add(key)
        if duplicate or uncertain(row, nullable_format=native) or REMOTE.search(key):
            blocked.add(key)
            continue
        loaded = count = instances = None
        if native and "loaded_instances" in row:
            instances = row["loaded_instances"]
            if not isinstance(instances, list) or len(instances) > 256 or any(
                uncertain(i) or not isinstance(i.get("id"), str)
                or not NAME.fullmatch(i["id"]) or REMOTE.search(i["id"]) for i in instances
            ) or len({i["id"] for i in instances}) != len(instances):
                continue
            count = len(instances)
            loaded = count > 0
        found[key] = dict(provider=namespace, model_id=namespace + ":" + hashlib.sha256(key.encode()).hexdigest()[:24],
                          name=key, advertised=True, installed=None, loaded=loaded,
                          loaded_instances=count, active=None, locality="unverified",
                          identity_verified=False, routable=False, usage=None,
                          model_metadata=lm_metadata(row, instances) if native else None)
    models = [found[k] for k in sorted(found) if k not in blocked]
    return models, len(rows) - len(models)


# Unlabelled server-level counters only. Never expose arbitrary metric names,
# labels, comments, paths or token content from an endpoint.
METRICS = {
    "llamacpp:prompt_tokens_total": ("processed_input", True),
    "llamacpp:tokens_predicted_total": ("processed_output", True),
    "llamacpp:requests_processing": ("active_requests", True),
    "llamacpp:requests_deferred": ("queued_requests", True),
    "llamacpp:predicted_tokens_seconds": ("output_tokens_per_second", False),
}
METRIC_NUMBER = re.compile(r"[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?")

def parse_metrics(raw):
    values = {}
    for line in raw.decode("utf8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"): continue
        name = re.split(r"[\s{]", line, maxsplit=1)[0]
        if name not in METRICS: continue
        key, integer = METRICS[name]
        fields = line.split()
        if key in values or len(fields) != 2 or fields[0] != name or len(fields[1])>64 or not METRIC_NUMBER.fullmatch(fields[1]):
            raise ValueError("invalid known metric")
        # Decimal avoids rounding a fractional token into an integer and keeps
        # counts representable in JavaScript without precision loss.
        from decimal import Decimal, InvalidOperation
        try: number = Decimal(fields[1])
        except InvalidOperation: raise ValueError("invalid number")
        if not number.is_finite() or number < 0 or number > MAX_SAFE:
            raise ValueError("metric range")
        if integer and number != number.to_integral_value(): raise ValueError("fractional count")
        values[key] = int(number) if integer else float(number)
    required = {"processed_input","processed_output","active_requests","queued_requests"}
    if not required.issubset(values): raise ValueError("incomplete metrics")
    return values

class Inventory:
    def __init__(self, kind, origin, *, timeout=1.5):
        match = ORIGIN.fullmatch(origin) if isinstance(origin, str) else None
        if kind not in PATHS or not match or int(match[2]) > 65535 or not 0 < timeout <= 5:
            raise ValueError("expected a supported provider and explicit HTTP loopback origin with port")
        self.host = "::1" if match[1] == "[::1]" else "127.0.0.1"
        self.port = int(match[2])
        self.kind, self.timeout = kind, timeout
        self.provider = f"{kind}@{'v6' if self.host == '::1' else 'v4'}-{self.port}"

    def snapshot(self):
        native = self.kind == "lmstudio"
        metrics = self.kind == "llamacpp"
        state = dict(provider=self.provider, kind=self.kind, status="unavailable",
                     connected=False, discovery_available=False, models=None, excluded_models=None,
                     capabilities=dict(advertised=True, loaded_instances=native, model_metadata=native, active=False,
                                       installed=False, exact_usage=False, routing=False))
        if metrics:
            state.update(metrics_available=False, metrics=None, capabilities=dict(server_metrics=True, exact_usage=False, routing=False))
        conn = http.client.HTTPConnection(self.host, self.port, timeout=self.timeout)
        timer=None
        deadline=time.monotonic()+self.timeout
        expired=threading.Event()
        try:
            conn.connect()
            sock=conn.sock
            def expire():
                expired.set()
                if sock is not None:
                    try: sock.shutdown(socket.SHUT_RDWR)
                    except OSError: pass
            remaining=deadline-time.monotonic()
            if remaining<=0: return dict(state,reason="timeout")
            timer=threading.Timer(remaining,expire)
            timer.daemon=True;timer.start()
            conn.request("GET", PATHS[self.kind], headers={"Accept": "text/plain", "Accept-Encoding": "identity"} if metrics else {"Accept": "application/json", "Accept-Encoding": "identity"})
            response = conn.getresponse()
            state.update(connected=True, status="degraded")
            if response.status != 200:
                return dict(state, reason="http_" + str(response.status))
            if response.getheader("Content-Encoding", "identity").strip().lower() != "identity":
                return dict(state, reason="invalid_encoding")
            if response.length is not None and response.length > LIMIT:
                return dict(state,reason="invalid_size")
            body = response.read(LIMIT + 1)
            if expired.is_set() or time.monotonic()>deadline:
                return dict(state,reason="timeout")
            if len(body) > LIMIT or (response.length is not None and response.length > 0):
                return dict(state, reason="invalid_size")
            if metrics:
                return dict(state, status="available", metrics_available=True, metrics=parse_metrics(body))
            models, excluded = parse_rows(inventory_json(body), native, self.provider)
            state.update(discovery_available=True, models=models, excluded_models=excluded,
                         status="degraded" if excluded else "available")
            if excluded:
                state["reason"] = "excluded_entries"
            return state
        except TimeoutError:
            return dict(state, reason="timeout")
        except (OSError, http.client.HTTPException):
            return dict(state, reason="timeout" if expired.is_set() else "transport")
        except (ValueError, RecursionError):
            return dict(state, reason="invalid_inventory")
        finally:
            if timer:timer.cancel()
            conn.close()
