#!/usr/bin/env python3
"""Compile and exercise the real extracted resolver policy with disposable stubs.
No native UI, installed Python changes, live process probes, or model inference.
Usage: python3 test-python-resolver.py PATH/Observatory.swift
"""
import pathlib
import subprocess
import sys
import tempfile

source=pathlib.Path(sys.argv[1]).read_text()
policy=source[source.index("enum ObservatoryPythonResolver {"):source.index("// End Python resolver policy.")]
tests=r'''
let bad="/mock/intel/python3",old="/mock/old/python3",good="/mock/arm/python3",missing="/mock/missing/python3"
let system="/usr/bin/python3"
var probes:[String]=[]
var cltChecks=0
func choose(_ candidates:[String],_ compatible:Set<String>,clt:Bool)->URL? {
    ObservatoryPythonResolver.select(candidates:candidates,isExecutable:{$0 != missing},
        developerToolsAvailable:{cltChecks+=1;return clt},
        probe:{url in probes.append(url.path);return compatible.contains(url.path)})
}
precondition(ObservatoryPythonResolver.probeArguments.prefix(3)==["-I","-B","-c"])
let code=ObservatoryPythonResolver.probeArguments.last!
precondition(code.contains("sys.version_info >= (3,9)") && code.contains("platform.machine() == 'arm64'"))
let path=ObservatoryPythonResolver.candidates(path:"relative:/mock/intel:/mock/arm:")
precondition(path.prefix(2)==[bad,good] && path.contains("/opt/homebrew/bin/python3") && path.last==system)
let fallback=choose([missing,bad,old,bad,good],[good],clt:false)
precondition(fallback?.path==good && probes==[bad,old,good] && cltChecks==0)
probes=[];cltChecks=0
precondition(choose([system,good],[system,good],clt:false)?.path==good)
precondition(probes==[good] && cltChecks==1)
probes=[];cltChecks=0
precondition(choose([system,good],[system,good],clt:true)?.path==system)
precondition(probes==[system] && cltChecks==1)
probes=[];cltChecks=0
precondition(choose([missing,bad,old,system],[],clt:false)==nil)
precondition(probes==[bad,old] && cltChecks==1)
print("PASS: actual resolver policy, native ARM64 probe arguments, minimum version, ordered fallback, de-duplication, absent CLT stub avoidance and no compatible interpreter.")
'''
with tempfile.TemporaryDirectory(prefix="resolver-fixture-") as temp:
    path=pathlib.Path(temp)/"main.swift"
    path.write_text("import Foundation\n"+policy+"\n"+tests)
    subprocess.run(["/usr/bin/xcrun","swift",str(path)],check=True,timeout=35)
