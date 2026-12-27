"""Experimental Linux read-only resource adapter using fixed procfs files.

Metrics describe the kernel/network namespace visible to this process, not a
particular model; containers and virtual machines may not reflect the laptop.
No PID enumeration, shell commands, sysfs scanning, or privilege escalation.
"""
import re
from pathlib import Path

MAX_PROC_BYTES = 1 << 20
MEMORY_CONVENTION = "MemTotal minus MemAvailable; approximate used RAM (kernel-visible scope)"
NETWORK_SCOPE = "Visible network namespace, all interfaces except lo; virtual/VPN/bridge traffic may be counted twice"
CPU_CONVENTION = "Aggregate kernel-visible CPU ticks; idle includes I/O wait and VM steal time; guest ticks not counted twice"


def _counter(value):
    if not isinstance(value, str) or not re.fullmatch(r"[0-9]{1,20}", value):
        raise ValueError("invalid kernel counter")
    result = int(value)
    if result >= 2**64:
        raise ValueError("kernel counter out of range")
    return result


def parse_proc_stat(text):
    """Canonical Mach-compatible tuple: user, system+IRQ, idle+iowait+steal, nice."""
    if not isinstance(text, str):
        return None
    rows = [line.split() for line in text.splitlines() if re.match(r"^cpu\s", line)]
    if len(rows) != 1 or len(rows[0]) != 11:
        return None
    try:
        user, nice, system, idle, iowait, irq, softirq, steal, guest, guest_nice = map(_counter, rows[0][1:])
        # Linux user/nice already include guest/guest_nice. Never add them.
        if guest > user or guest_nice > nice:
            return None
        result = (user, system + irq + softirq, idle + iowait + steal, nice)
        return result if max(result) < 2**64 else None
    except ValueError:
        return None


def parse_meminfo(text):
    if not isinstance(text, str):
        return None
    rows = {}
    for line in text.splitlines():
        key, sep, value = line.partition(":")
        if key not in ("MemTotal", "MemAvailable"):
            continue
        if not sep or key in rows:
            return None
        parts = value.split()
        if len(parts) != 2 or parts[1] != "kB":
            return None
        try:
            rows[key] = _counter(parts[0]) * 1024
        except ValueError:
            return None
    total = rows.get("MemTotal", 0)
    available = rows.get("MemAvailable")
    if not 0 < total < 2**64:
        return None
    # A kernel lacking MemAvailable has a known total but no safe used value.
    if available is None:
        return {"used_bytes": None, "total_bytes": total}
    if not 0 <= available <= total:
        return None
    return {"used_bytes": total - available, "total_bytes": total}


def parse_proc_net_dev(text):
    if not isinstance(text, str):
        return None
    lines = text.splitlines()
    if len(lines) < 2:
        return None
    if [p.strip() for p in lines[0].split("|")] != ["Inter-", "Receive", "Transmit"]:
        return None
    header = [p.split() for p in lines[1].split("|")]
    if header != [["face"], ["bytes", "packets", "errs", "drop", "fifo", "frame", "compressed", "multicast"], ["bytes", "packets", "errs", "drop", "fifo", "colls", "carrier", "compressed"]]:
        return None
    records = {}
    seen = set()
    for line in lines[2:]:
        name, sep, raw = line.strip().partition(":")
        name = name.strip()
        if not sep or not re.fullmatch(r"[^\s:/\x00-\x1f\x7f]{1,15}", name) or name in seen:
            return None
        seen.add(name)
        fields = raw.split()
        if len(fields) != 16:
            return None
        try:
            values = tuple(map(_counter, fields))
        except ValueError:
            return None
        if name != "lo":
            records[name] = (values[0], values[8])
    return records or None


class LinuxResources:
    memory_convention = MEMORY_CONVENTION
    network_scope = NETWORK_SCOPE
    cpu_convention = CPU_CONVENTION
    memory_label = "Estimated used RAM"
    network_label = "Network (non-loopback)"

    def __init__(self, reader=None):
        self._reader = reader if reader is not None else self._read

    @staticmethod
    def _read(path):
        try:
            with Path(path).open("rb") as stream:
                data = stream.read(MAX_PROC_BYTES + 1)
            if len(data) > MAX_PROC_BYTES:
                return None
            return data.decode("ascii")
        except (OSError, UnicodeError):
            return None

    def _sample(self, path, parser):
        try:
            return parser(self._reader(path))
        except (OSError, ValueError, UnicodeError, TypeError, OverflowError):
            return None

    def cpu(self):
        return self._sample("/proc/stat", parse_proc_stat)

    def memory(self):
        return self._sample("/proc/meminfo", parse_meminfo)

    def network(self):
        return self._sample("/proc/net/dev", parse_proc_net_dev)
