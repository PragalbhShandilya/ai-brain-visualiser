"""Source-only Windows/Linux/Mac portable backend checks; no dependency install."""
import pathlib
import subprocess
import sys
ROOT=pathlib.Path(__file__).resolve().parent.parent
assert sys.version_info >= (3,9), "Existing Python 3.9+ required"
print("Portable source checks:",sys.platform,sys.version,flush=True)
def run(*args):
    subprocess.run([sys.executable,"-B",*args],cwd=ROOT,check=True,timeout=90)
run("-m","unittest","-v","test_inventory.py","test_device_resources.py","test_windows_resources.py","test_linux_resources.py")
for file in ("test_portable.py","test_monitor.py","test_ollama_stream_framing.py","test_ollama_buffered_relay.py","test_native_phase_rates.py",
             "test_model_aliases.py","test_power_accuracy.py","test_discovery_endpoint.py","test_external_route.py",
             "test_llama_metrics.py","test_llama_endpoint.py","test_responses_coverage.py","test_security.py","test_faults.py","test_restore_disabled.py"):
    run(file)
print("PASS portable source-only fixture suite")
