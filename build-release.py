#!/usr/bin/env python3
"""Build a pre-release, ad-hoc-signed arm64 macOS 14+ beta candidate.

Builder requirements: macOS Apple Silicon, Xcode CLI/SDK, Python >=3.14
(for zstd notices extraction). Recipients do not need Xcode or Python.
No publishing, notarization, developer identity selection or model weights.
"""
import argparse
import hashlib
import json
import os
import platform
import plistlib
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.parse
import urllib.request
from compression import zstd

ROOT=Path(__file__).resolve().parent
VERSION="3.0.0"
BUILD="30027"
RUNTIME_ASSETS=[
    ("cpython-3.13.18+20261215-aarch64-apple-darwin-install_only_stripped.tar.gz",
     "d48c41b0e03bb060c3a87e18b00e4b1947671fb0286fa6c9066e1637f40c82c8",22986874),
    ("cpython-3.13.18+20261215-aarch64-apple-darwin-pgo+lto-full.tar.zst",
     "6ad47cac88184b0b23167ac7554c3a11f73f455c0df8420f4c32ec18a992759a",53332445),
]
BASE="https://github.com/astral-sh/python-build-standalone/releases/download/20261215/"
SOURCE_FILES=("Observatory.swift","MenuBarMonitor.swift","gemma-monitor.py","local_inventory.py","routed_usage.py","device_resources.py","index.html","AppIcon.icns","AppIcon.png","LICENSE")
def sha(path):
    with path.open("rb") as fp:return hashlib.file_digest(fp,"sha256").hexdigest()
def run(*args,**kw):
    return subprocess.run(args,check=True,text=True,**kw)
def obtain(cache,asset):
    name,digest,size=asset;path=cache/name
    if path.exists():
        if path.stat().st_size!=size or sha(path)!=digest:raise RuntimeError("Cached asset hash mismatch: "+name)
        return path
    temp=path.with_suffix(path.suffix+".partial")
    url=BASE+urllib.parse.quote(name,safe="")
    try:
        request=urllib.request.Request(url,headers={"User-Agent":"AI-Brain-Visualiser-private-release-builder"})
        with urllib.request.urlopen(request,timeout=60) as r,temp.open("wb") as f:
            if urllib.parse.urlsplit(r.geturl()).hostname not in {"github.com","release-assets.githubusercontent.com","objects.githubusercontent.com"}:
                raise RuntimeError("Unexpected runtime download host")
            shutil.copyfileobj(r,f)
        if temp.stat().st_size!=size or sha(temp)!=digest:raise RuntimeError("Runtime asset hash/size mismatch")
        temp.replace(path)
    finally:
        if temp.exists():temp.unlink()
    return path
def extract_notices(full,target):
    target.mkdir(parents=True,exist_ok=True)
    count=0;metadata=None
    with zstd.ZstdFile(full) as compressed,tarfile.open(fileobj=compressed,mode="r|") as archive:
        for member in archive:
            parts=PurePosixPath(member.name).parts
            if member.name=="python/PYTHON.json" and member.isfile():
                metadata=json.load(archive.extractfile(member))
            if len(parts)==3 and parts[:2]==("python","licenses") and re.fullmatch(r"LICENSE\.[A-Za-z0-9_.-]+\.txt",parts[2]) and member.isfile():
                (target/parts[2]).write_bytes(archive.extractfile(member).read())
                count+=1
    if count<20 or not metadata:raise RuntimeError("Upstream dependency notices or metadata missing")
    if metadata.get("python_version")!="3.13.18":raise RuntimeError("Notices version mismatch")
    return count
def macho_files(root):
    magics={b"\xfe\xed\xfa\xce",b"\xce\xfa\xed\xfe",b"\xfe\xed\xfa\xcf",b"\xcf\xfa\xed\xfe",b"\xca\xfe\xba\xbe",b"\xbe\xba\xfe\xca",b"\xca\xfe\xba\xbf",b"\xbf\xba\xfe\xca"}
    for path in sorted(root.rglob("*")):
        if path.is_symlink() or not path.is_file():continue
        with path.open("rb") as fp:magic=fp.read(4)
        if magic in magics:
            out=run("/usr/bin/file","-b",str(path),capture_output=True).stdout
            if "Mach-O" in out:yield path
def audit_and_sign(app):
    files=list(macho_files(app/"Contents"))
    for f in files:
        architectures=run("/usr/bin/lipo","-archs",str(f),capture_output=True).stdout.split()
        if "arm64" not in architectures:raise RuntimeError("Runtime architecture mismatch: "+str(f.relative_to(app)))
        # Absolute dynamic-library dependencies must be Apple system libraries.
        lines=run("/usr/bin/otool","-L",str(f),capture_output=True).stdout.splitlines()[1:]
        for line in lines:
            # Apple's own dylibs or bundle-relative install names only.
            dep=line.strip().split(" (compatibility",1)[0].split(" (current",1)[0]
            if dep.startswith("/") and not dep.startswith(("/usr/lib/","/System/Library/")):
                raise RuntimeError("External runtime linkage: "+dep)
        loads=run("/usr/bin/otool","-l",str(f),capture_output=True).stdout
        for path in re.findall(r"\bpath (.+?) \(offset \d+\)",loads):
            if path.startswith("/") and not path.startswith(("/usr/lib/","/System/Library/")):
                raise RuntimeError("External absolute runtime search path: "+path)
        run("/usr/bin/codesign","--force","--sign","-",str(f),stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    run("/usr/bin/codesign","--force","--sign","-",str(app))
    run("/usr/bin/codesign","--verify","--deep","--strict",str(app))
    return len(files)
def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--name",default="AI Brain Visualiser",help="Beta display name; not a cleared trademark")
    ap.add_argument("--output",type=Path,default=ROOT/"dist")
    args=ap.parse_args()
    if platform.system()!="Darwin" or platform.machine()!="arm64":ap.error("Build this candidate on Apple Silicon macOS.")
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 -]{0,59}",args.name):ap.error("Use a neutral ASCII display name, 1–60 letters/numbers/spaces/hyphens.")
    cache=ROOT/".release-cache";cache.mkdir(exist_ok=True)
    output=args.output.resolve();output.mkdir(parents=True,exist_ok=True)
    runtime=obtain(cache,RUNTIME_ASSETS[0]);full=obtain(cache,RUNTIME_ASSETS[1])
    source_commit=run("/usr/bin/git","-C",str(ROOT),"rev-parse","HEAD",capture_output=True).stdout.strip()
    dirty=bool(run("/usr/bin/git","-C",str(ROOT),"status","--porcelain",capture_output=True).stdout.strip())
    with tempfile.TemporaryDirectory(prefix="observatory-build-",dir=output) as scratch:
        stage=Path(scratch);app=stage/(args.name+".app")
        macos=app/"Contents/MacOS";res=app/"Contents/Resources";macos.mkdir(parents=True);res.mkdir()
        env={**os.environ,"MACOSX_DEPLOYMENT_TARGET":"14.0"}
        shutil.copy2(ROOT/"Observatory.swift",stage/"main.swift")
        run("/usr/bin/xcrun","swiftc","-target","arm64-apple-macos14.0","-O",str(stage/"main.swift"),str(ROOT/"MenuBarMonitor.swift"),"-framework","AppKit","-framework","WebKit","-o",str(macos/"Observatory"),env=env)
        for name in SOURCE_FILES[2:]:shutil.copy2(ROOT/name,res/name)
        runtime_root=res/"runtime";runtime_root.mkdir()
        with tarfile.open(runtime,"r:gz") as archive:archive.extractall(runtime_root,filter="data")
        python=runtime_root/"python/bin/python3"
        assert python.exists() and os.access(python,os.X_OK)
        notices=res/"ThirdPartyNotices";count=extract_notices(full,notices)
        # All upstream texts are retained, even if some describe unneeded optional extensions.
        (notices/"RUNTIME-SOURCES.txt").write_text("Redistributable CPython via Astral Python Build Standalone, release 20261215\n"+"\n".join(BASE+urllib.parse.quote(a[0],safe="")+"\nSHA-256: "+a[1] for a in RUNTIME_ASSETS)+"\n")
        plist={"CFBundleExecutable":"Observatory","CFBundleIdentifier":"local.ai.brainvisualiser.beta","CFBundleName":args.name,
               "CFBundleDisplayName":args.name,"CFBundlePackageType":"APPL","CFBundleIconFile":"AppIcon.icns",
               "CFBundleShortVersionString":VERSION,"CFBundleVersion":BUILD,"LSMinimumSystemVersion":"14.0",
               "LSRequiresNativeExecution":True,"NSHighResolutionCapable":True,"ObservatoryBundledRuntime":True,
               "ObservatoryReleaseChannel":"private-beta","NSAppTransportSecurity":{"NSAllowsLocalNetworking":True}}
        (app/"Contents/Info.plist").write_bytes(plistlib.dumps(plist))
        manifest={"release_channel":"private-beta-ad-hoc-not-notarized","macos_min":"14.0","arch":"arm64",
                  "source_commit":source_commit,"working_tree_dirty":dirty,"display_name":args.name,
                  "source_files_sha256":{name:sha(ROOT/name) for name in SOURCE_FILES},
                  "runtime":{"python":"3.13.18","release":"20261215","assets":[{"name":n,"sha256":h,"bytes":z,"source":BASE+urllib.parse.quote(n,safe="")} for n,h,z in RUNTIME_ASSETS],"dependency_license_texts":count}}
        (res/"ReleaseManifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
        (res/"PrivateBetaReadme.txt").write_text("Private beta, Apple Silicon macOS 14+. Python is bundled; local Ollama is separately required for model activity. This is not Developer ID signed or notarized. Do not distribute publicly. No model weights or user data are included.\n")
        detected=run(str(python),"-I","-B","-c","import sys,ssl,plistlib,http.server,platform; print(sys.version_info[:3],platform.machine()); assert sys.version_info[:3]==(3,13,18) and platform.machine()=='arm64'",env={"PATH":"/not-installed","HOME":str(stage)},capture_output=True)
        print("Runtime",detected.stdout.strip())
        signed=audit_and_sign(app);print("Signed and audited Mach-O files:",signed)
        slug=re.sub(r"-+","-",args.name.lower().replace(" ","-")).strip("-")
        archive=output/(slug+"-3.0.0-beta.27-macos-arm64.zip")
        candidate=output/(archive.name+".new")
        if candidate.exists():candidate.unlink()
        run("/usr/bin/ditto","-c","-k","--sequesterRsrc","--keepParent",str(app),str(candidate))
        candidate.replace(archive)
        (output/(archive.name+".sha256")).write_text(sha(archive)+"  "+archive.name+"\n")
        print("Private beta candidate:",archive.name,"bytes",archive.stat().st_size,"sha256",sha(archive))
if __name__=="__main__":main()
