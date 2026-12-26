"""Explicit, read-only local inventory. No inference, credentials or persistence."""
import http.client
import json
import re
from urllib.parse import quote

PATHS = {"lmstudio": "/api/v1/models", "openai-compatible": "/v1/models"}
LIMIT = 2 * 1024 * 1024
ORIGIN = re.compile(r"http://(localhost|127\.0\.0\.1|\[::1\]):([1-9][0-9]{0,4})/?")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._:/@+-]{0,255}")
REMOTE = re.compile(r"(?:^|[/:._@+-])(cloud|remote)(?:$|[/:._@+-])", re.I)


def unique_object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("duplicate JSON fields")
    return obj


def uncertain(row):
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
            if not isinstance(value, str) or REMOTE.search(value) or "://" in value:
                return True
        if key in ("details", "metadata", "config") and uncertain(value):
            return True
    return False


def parse_rows(payload, native, namespace):
    rows = payload.get("models" if native else "data") if isinstance(payload, dict) else None
    if not isinstance(rows, list) or len(rows) > 4096 or uncertain(payload):
        raise ValueError("invalid inventory")
    found, blocked, seen = {}, set(), set()
    for row in rows:
        key = row.get("key" if native else "id") if isinstance(row, dict) else None
        if not isinstance(key, str) or not NAME.fullmatch(key) or "://" in key:
            continue
        duplicate = key in seen
        seen.add(key)
        if duplicate or uncertain(row) or REMOTE.search(key):
            blocked.add(key)
            continue
        loaded = count = None
        if native and "loaded_instances" in row:
            instances = row["loaded_instances"]
            if not isinstance(instances, list) or any(
                uncertain(i) or not isinstance(i.get("id"), str)
                or not NAME.fullmatch(i["id"]) or REMOTE.search(i["id"]) for i in instances
            ) or len({i["id"] for i in instances}) != len(instances):
                continue
            count = len(instances)
            loaded = count > 0
        found[key] = dict(provider=namespace, model_id=namespace + ":" + quote(key, safe=""),
                          name=key, advertised=True, installed=None, loaded=loaded,
                          loaded_instances=count, active=None, locality="unverified",
                          identity_verified=False, routable=False, usage=None)
    models = [found[k] for k in sorted(found) if k not in blocked]
    return models, len(rows) - len(models)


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
        state = dict(provider=self.provider, kind=self.kind, status="unavailable",
                     connected=False, discovery_available=False, models=None, excluded_models=None,
                     capabilities=dict(advertised=True, loaded_instances=native, active=False,
                                       installed=False, exact_usage=False, routing=False))
        conn = http.client.HTTPConnection(self.host, self.port, timeout=self.timeout)
        try:
            conn.request("GET", PATHS[self.kind], headers={"Accept": "application/json"})
            response = conn.getresponse()
            state.update(connected=True, status="degraded")
            if response.status != 200:
                return dict(state, reason="http_" + str(response.status))
            body = response.read(LIMIT + 1)
            if len(body) > LIMIT or (response.length is not None and response.length > 0):
                return dict(state, reason="invalid_size")
            models, excluded = parse_rows(json.loads(body.decode("utf8"), object_pairs_hook=unique_object),
                                          native, self.provider)
            state.update(discovery_available=True, models=models, excluded_models=excluded,
                         status="degraded" if excluded else "available")
            if excluded:
                state["reason"] = "excluded_entries"
            return state
        except TimeoutError:
            return dict(state, reason="timeout")
        except (OSError, http.client.HTTPException):
            return dict(state, reason="transport")
        except (ValueError, RecursionError):
            return dict(state, reason="invalid_inventory")
        finally:
            conn.close()
