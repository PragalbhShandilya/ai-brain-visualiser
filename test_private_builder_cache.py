"""The advanced private QA builder may use only pre-existing verified assets."""
import ast
import hashlib
from pathlib import Path
import tempfile

source=ast.parse(Path("build-release.py").read_text())
functions=[node for node in source.body if isinstance(node,ast.FunctionDef) and node.name in {"sha","obtain"}]
namespace={"hashlib":hashlib}
exec(compile(ast.Module(body=functions,type_ignores=[]),"cache_policy","exec"),namespace)
with tempfile.TemporaryDirectory(prefix="qa-cache-fixture-") as t:
    cache=Path(t);payload=b"synthetic pinned asset";name="fixture.tar.gz"
    asset=(name,hashlib.sha256(payload).hexdigest(),len(payload))
    try:namespace["obtain"](cache,asset)
    except RuntimeError as err:assert "absent" in str(err)
    else:raise AssertionError("missing cache was accepted")
    assert list(cache.iterdir())==[]
    (cache/name).write_bytes(payload)
    assert namespace["obtain"](cache,asset)==cache/name
    (cache/name).write_bytes(payload[::-1])
    try:namespace["obtain"](cache,asset)
    except RuntimeError as err:assert "hash mismatch" in str(err)
    else:raise AssertionError("invalid cache was accepted")
    assert not any(p.name.endswith(".partial") for p in cache.iterdir())
print("PASS missing private QA asset fails closed without writes or network; exact pinned cache accepted, altered asset rejected")
