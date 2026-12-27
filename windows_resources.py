"""Optional nonprivileged Windows device metadata via documented Win32 APIs.

GetSystemTimes covers one processor group (up to 64 processors); refuse
multi-group systems rather than label a subset as whole-device CPU. Kernel
time includes idle. GlobalMemoryStatusEx supplies total and available
physical memory, not a model's working set. No network, GPU, power, process
inspection, downloads, or configuration changes are attempted.
"""
import ctypes
import sys

MEMORY_CONVENTION="Total physical minus available physical memory"
NETWORK_SCOPE="Network counters unavailable on Windows"
MEMORY_LABEL="RAM used"
NETWORK_LABEL="Network unavailable"

class FILETIME(ctypes.Structure):
    _fields_=[("low",ctypes.c_uint32),("high",ctypes.c_uint32)]

    @property
    def ticks(self):
        return (self.high<<32)|self.low

class MEMORYSTATUSEX(ctypes.Structure):
    _fields_=[
        ("length",ctypes.c_uint32),("load",ctypes.c_uint32),
        ("total_physical",ctypes.c_uint64),("available_physical",ctypes.c_uint64),
        ("total_page",ctypes.c_uint64),("available_page",ctypes.c_uint64),
        ("total_virtual",ctypes.c_uint64),("available_virtual",ctypes.c_uint64),
        ("available_extended_virtual",ctypes.c_uint64),
    ]

def _bind(lib,name,args,result):
    try:
        function=getattr(lib,name)
        function.argtypes=args
        function.restype=result
        return function
    except (OSError,AttributeError,TypeError):
        return None

class WindowsResources:
    memory_convention=MEMORY_CONVENTION
    network_scope=NETWORK_SCOPE
    memory_label=MEMORY_LABEL
    network_label=NETWORK_LABEL

    def __init__(self,kernel32=None,platform=None):
        self._group=self._times=self._memory=None
        platform=sys.platform if platform is None else platform
        if platform!="win32":return
        try:
            lib=kernel32 if kernel32 is not None else ctypes.WinDLL("kernel32.dll",use_last_error=True)
        except (OSError,AttributeError):return
        filetime=ctypes.POINTER(FILETIME)
        self._group=_bind(lib,"GetActiveProcessorGroupCount",[],ctypes.c_uint16)
        self._times=_bind(lib,"GetSystemTimes",[filetime,filetime,filetime],ctypes.c_int32)
        self._memory=_bind(lib,"GlobalMemoryStatusEx",[ctypes.POINTER(MEMORYSTATUSEX)],ctypes.c_int32)

    def cpu(self):
        """Canonical cumulative user, active kernel, idle, nice=0 counters."""
        if self._group is None or self._times is None:return None
        try:
            if self._group()!=1:return None
            idle,kernel,user=FILETIME(),FILETIME(),FILETIME()
            if not self._times(ctypes.byref(idle),ctypes.byref(kernel),ctypes.byref(user)):
                return None
            # One group only before and after acquisition; reject a change.
            if self._group()!=1:return None
            if kernel.ticks<idle.ticks:return None
            return (user.ticks,kernel.ticks-idle.ticks,idle.ticks,0)
        except (OSError,ValueError,OverflowError,TypeError,ctypes.ArgumentError):
            return None

    def memory(self):
        if self._memory is None:return None
        try:
            stats=MEMORYSTATUSEX()
            stats.length=ctypes.sizeof(stats)
            if not self._memory(ctypes.byref(stats)):return None
            total,available=stats.total_physical,stats.available_physical
            if not total or available>total:return None
            return {"used_bytes":total-available,"total_bytes":total}
        except (OSError,ValueError,OverflowError,TypeError,ctypes.ArgumentError):
            return None

    def network(self):
        # No universal, validated native Windows counter adapter in this
        # initial port. Do not substitute made-up zero or process traffic.
        return None
