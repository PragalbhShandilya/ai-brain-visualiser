import ctypes
import sys
import time
import unittest
from windows_resources import FILETIME,MEMORYSTATUSEX,WindowsResources

class Function:
    def __init__(self,f):self.f=f;self.calls=0
    def __call__(self,*args):self.calls+=1;return self.f(*args)

def set_ticks(ptr,value):
    value_obj=ctypes.cast(ptr,ctypes.POINTER(FILETIME)).contents
    value_obj.low=value&0xffffffff
    value_obj.high=value>>32

class Fixture:
    def __init__(self):
        self.groups=[1];self.values=(2**40,2**40+300,2**39+100)
        self.ram=(16*2**30,6*2**30);self.times_ok=True;self.memory_ok=True
        self.GetActiveProcessorGroupCount=Function(self.group)
        self.GetSystemTimes=Function(self.times)
        self.GlobalMemoryStatusEx=Function(self.memory)
    def group(self):
        return self.groups.pop(0) if len(self.groups)>1 else self.groups[0]
    def times(self,*args):
        for ptr,v in zip(args,self.values):set_ticks(ptr,v)
        return self.times_ok
    def memory(self,arg):
        ref=ctypes.cast(arg,ctypes.POINTER(MEMORYSTATUSEX)).contents
        assert ref.length==64
        ref.total_physical,ref.available_physical=self.ram
        return self.memory_ok
    def adapter(self):return WindowsResources(kernel32=self,platform="win32")

class ResourceTests(unittest.TestCase):
    def test_windows_abi_size(self):
        self.assertEqual(ctypes.sizeof(FILETIME),8)
        self.assertEqual(ctypes.sizeof(MEMORYSTATUSEX),64)
        self.assertEqual(MEMORYSTATUSEX.total_physical.offset,8)
    def test_counters_exact_64_bit(self):
        f=Fixture();adapter=f.adapter()
        self.assertEqual(adapter.cpu(),(2**39+100,300,2**40,0))
        f.values=(2**40+200,2**40+700,2**39+200)
        self.assertEqual(adapter.cpu(),(2**39+200,500,2**40+200,0))
    def test_group_unknown_or_changes(self):
        for group in [0,2,64,65535]:
            f=Fixture();f.groups=[group];self.assertIsNone(f.adapter().cpu())
            self.assertEqual(f.GetSystemTimes.calls,0)
        f=Fixture();f.groups=[1,2];self.assertIsNone(f.adapter().cpu())
    def test_failure_and_invalid_timing(self):
        f=Fixture();f.times_ok=False;self.assertIsNone(f.adapter().cpu())
        f=Fixture();f.values=(301,300,100);self.assertIsNone(f.adapter().cpu())
        f=Fixture();del f.GetSystemTimes;self.assertIsNone(f.adapter().cpu())
    def test_available_ram_and_genuine_zero(self):
        f=Fixture();a=f.adapter()
        self.assertEqual(a.memory(),{"used_bytes":10*2**30,"total_bytes":16*2**30})
        f.ram=(16*2**30,16*2**30)
        self.assertEqual(a.memory(),{"used_bytes":0,"total_bytes":16*2**30})
    def test_invalid_ram_unavailable(self):
        for pair in [(0,0),(10,11)]:
            f=Fixture();f.ram=pair;self.assertIsNone(f.adapter().memory())
        f=Fixture();f.memory_ok=False;self.assertIsNone(f.adapter().memory())
    def test_off_platform_and_missing_functions(self):
        f=Fixture();a=WindowsResources(kernel32=f,platform="darwin")
        self.assertEqual((a.cpu(),a.memory(),a.network()),(None,None,None))
        self.assertEqual(f.GetActiveProcessorGroupCount.calls,0)
        self.assertEqual(f.GetSystemTimes.calls,0)
        self.assertEqual(f.GlobalMemoryStatusEx.calls,0)
        a=WindowsResources(kernel32=object(),platform="win32")
        self.assertEqual((a.cpu(),a.memory(),a.network()),(None,None,None))
    @unittest.skipUnless(sys.platform=="win32","requires a real Windows runner")
    def test_native_win32_smoke(self):
        adapter=WindowsResources()
        self.assertIsNotNone(adapter._group,"processor-group API unavailable")
        self.assertIsNotNone(adapter._times,"CPU API unavailable")
        self.assertIsNotNone(adapter._memory,"memory API unavailable")
        group=adapter._group()
        self.assertGreaterEqual(group,1)
        ram=adapter.memory()
        self.assertIsNotNone(ram)
        self.assertGreater(ram["total_bytes"],0)
        self.assertGreaterEqual(ram["used_bytes"],0)
        self.assertLessEqual(ram["used_bytes"],ram["total_bytes"])
        before=adapter.cpu()
        if group!=1:
            self.assertIsNone(before)
        else:
            self.assertIsNotNone(before)
            time.sleep(.05)
            after=adapter.cpu()
            self.assertIsNotNone(after)
            self.assertTrue(all(b>=a for a,b in zip(before,after)))
            self.assertGreater(sum(after),sum(before))
        self.assertIsNone(adapter.network())
    def test_network_not_fabricated(self):
        f=Fixture();a=f.adapter();self.assertIsNone(a.network())
        self.assertIn("unavailable",a.network_scope.lower())

if __name__=="__main__":unittest.main()
