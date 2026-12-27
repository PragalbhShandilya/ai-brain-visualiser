#!/usr/bin/env python3
"""Test ONLY the isolated launcher copy with fake OS tools and disposable files.
Never starts an app, touches existing backups, or runs actual codesign/Swift.
"""
import os, pathlib, shutil, subprocess, tempfile

ROOT = pathlib.Path(__file__).resolve().parent
RAW = (ROOT/"Open Observatory.command").read_text()
REQUIRED = ("Observatory.swift","MenuBarMonitor.swift","UsageSummary.swift","gemma-monitor.py","local_inventory.py","routed_usage.py","device_resources.py","index.html","AppIcon.icns","AppIcon.png","LICENSE")
APP = "AI Brain Visualiser Developer.app"
TOOLS = {
    "uname":'''case "$1" in -s) echo Darwin;; -m) echo arm64;; *) exit 2;; esac''',
    "sw_vers":'echo 14.7',
    "xcode-select":'echo /fixture/sdk',
    "python3":'exit 0',
    "plutil":'exit 0',
    "pgrep":'[[ "$FIXTURE_CASE" == active ]]',
    "xcrun":'''
        if [[ "$*" == "--find swiftc" ]]; then echo /fixture/swiftc; exit 0; fi
        if [[ "$*" == "--sdk macosx --show-sdk-version" ]]; then echo 14.5; exit 0; fi
        [[ "$1" == swiftc ]] || exit 4
        [[ "$FIXTURE_CASE" != compile ]] || exit 5
        while [[ $# -gt 0 ]]; do
            if [[ "$1" == -o ]]; then shift; printf '#!/bin/bash\\nexit 0\\n' > "$1"; chmod +x "$1"; exit 0; fi
            shift
        done
        exit 6
    ''',
    "codesign":'''
        printf '%s\\n' "$*" >> "$FIXTURE_LOG"
        if [[ "$1" == "--verify" ]]; then
            last="${!#}"
            if [[ "$FIXTURE_CASE" == stage && "$last" == *"/.observatory-build."* ]]; then exit 7; fi
            if [[ "$FIXTURE_CASE" == post && "$last" == "$FIXTURE_APP" ]]; then exit 8; fi
        fi
        exit 0
    ''',
    "mv":'''
        printf 'mv %s\\n' "$*" >> "$FIXTURE_LOG"
        src="$1"; dest="$2"
        if [[ "$FIXTURE_CASE" == move && "$src" == *"/.observatory-build."* && "$dest" == "$FIXTURE_APP" ]]; then exit 9; fi
        /bin/mv "$@"
        if [[ "$FIXTURE_CASE" == interrupt && "$src" == "$FIXTURE_APP" && "$dest" == *"/.Observatory-previous-"* ]]; then kill -TERM "$PPID"; fi
    ''',
    "open":'echo "ERROR: unexpected app launch" >&2; exit 20',
}
def one(case, prior):
    # Space-containing temp path makes quoting regressions visible.
    with tempfile.TemporaryDirectory(prefix="launcher mock test ",dir="/tmp") as tmp:
        p=pathlib.Path(tmp)
        project=p/"source folder";project.mkdir()
        tools=p/"fixture tools";tools.mkdir()
        for f in REQUIRED:(project/f).write_text("fixture")
        for name,code in TOOLS.items():
            q=tools/name;q.write_text("#!/bin/bash\n"+code+"\n");q.chmod(0o755)
        app=project/APP
        if prior:app.mkdir();(app/"old.txt").write_text("existing app")
        older=project/".Observatory-previous-older"/APP;older.mkdir(parents=True);(older/"older.txt").write_text("unrelated earlier backup")
        log=p/"log"
        # Replace exact absolute vendor commands with quoted fixture equivalents.
        # Relative tool names use the fixture PATH. Everything else is filesystem-only.
        test=RAW
        for n in ("sw_vers","xcode-select","xcrun","plutil","codesign","pgrep"):
            test=test.replace("/usr/bin/"+n,'"'+str(tools/n)+'"')
        script=project/"Open Observatory.command";script.write_text(test)
        env={**os.environ,"PATH":str(tools)+":"+os.environ["PATH"],"FIXTURE_CASE":case,"FIXTURE_LOG":str(log),"FIXTURE_APP":str(app)}
        r=subprocess.run(["/bin/bash",str(script),"--no-launch"],env=env,text=True,capture_output=True,timeout=15)
        assert (older/"older.txt").read_text()=="unrelated earlier backup", (case,"older backup lost")
        assert not (project/".observatory-build.lock").exists(),(case,"own lock left")
        assert not list(project.glob(".observatory-build.??????")),(case,"temporary stage left")
        events=log.read_text().splitlines() if log.exists() else []
        if case=="success":
            assert r.returncode==0,(r.stdout,r.stderr)
            assert (app/"Contents/MacOS/Observatory").is_file()
            if prior:
                preserved=[f for f in project.glob(".Observatory-previous-*") if (f/APP/"old.txt").is_file()]
                assert len(preserved)==1,(case,preserved)
                stage=next(i for i,e in enumerate(events) if e.startswith("--verify") and "/.observatory-build." in e)
                swap=next(i for i,e in enumerate(events) if e.startswith("mv ") and str(app) in e)
                assert stage<swap,(case,events)
        else:
            assert r.returncode!=0,(case,r.stdout,r.stderr)
            assert prior and (app/"old.txt").read_text()=="existing app",(case,r.stdout,r.stderr,events)
            assert not (app/"Contents").exists()
            if case in ("compile","stage","active"):assert not any(e.startswith("mv ") for e in events),(case,events)
        print("PASS",case,"existing app" if prior else "clean first run")

for case,prior in [("success",False),("success",True),("compile",True),("stage",True),("post",True),("move",True),("active",True),("interrupt",True)]:
    one(case,prior)
