#!/usr/bin/env python3
"""Experimental source-only local browser preview for Windows and Linux.

No installers, dependencies, provider launches or model requests. The user
manually opens the printed canonical URL in an existing browser. Foreground
process owns the monitor; Ctrl+C stops only that process.
"""
import argparse
import importlib.util
from pathlib import Path
import sys
import uuid
import signal

ROOT=Path(__file__).resolve().parent

def port(value):
    try:result=int(value)
    except ValueError:raise argparse.ArgumentTypeError("Enter a numeric port.")
    if not 1024<=result<=65535:raise argparse.ArgumentTypeError("Use a port from 1024 to 65535.")
    return result

def load_monitor():
    spec=importlib.util.spec_from_file_location("local_visualiser_monitor",ROOT/"gemma-monitor.py")
    monitor=importlib.util.module_from_spec(spec);spec.loader.exec_module(monitor)
    return monitor

def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port",type=port,default=11435,help="Exact local viewer port; no port scanning.")
    parser.add_argument("--upstream-port",type=port,default=11434,help="Exact already-running local Ollama API port.")
    args=parser.parse_args(argv)
    if sys.version_info<(3,9):
        parser.error("Python 3.9 or later already installed is required. This launcher installs nothing.")
    if args.port==args.upstream_port:
        parser.error("Viewer and existing runtime ports must differ.")
    monitor=load_monitor()
    # Private source preview intentionally owns its server in this foreground
    # process, never adopts an existing listener or auto-opens a browser.
    try:
        server=monitor.Server(args.port,args.upstream_port,instance_id=uuid.uuid4().hex,
                              display_name="AI Brain Visualiser - Browser Preview",portable=True)
    except OSError:
        print("Could not exclusively bind the requested local viewer port. Stop only your own previous monitor or choose another explicit --port. No browser was opened.",file=sys.stderr,flush=True)
        return 2
    with server:
        url=f"http://127.0.0.1:{server.server_port}/observatory"
        print("AI Brain Visualiser - experimental local browser preview",flush=True)
        print("Open this URL in your existing browser: "+url,flush=True)
        print("No runtime or model is started. Closing the tab does not stop the monitor; Ctrl+C here to stop.",flush=True)
        if getattr(signal,"SIGBREAK",None) is not None:
            def interrupted(_signum,_frame):raise KeyboardInterrupt()
            signal.signal(signal.SIGBREAK,interrupted)
        try:server.serve_forever(poll_interval=.2)
        except KeyboardInterrupt:pass
    print("Local monitor stopped.",flush=True)
    return 0

if __name__=="__main__":raise SystemExit(main())
