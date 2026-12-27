import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from linux_resources import LinuxResources, parse_proc_stat, parse_meminfo, parse_proc_net_dev

HEADER = "Inter-|   Receive                                                |  Transmit\n face |bytes packets errs drop fifo frame compressed multicast|bytes packets errs drop fifo colls carrier compressed\n"


def netrow(name, rx=10, tx=20):
    return f"{name}: {rx} 0 0 0 0 0 0 0 {tx} 0 0 0 0 0 0 0\n"


class TestLinuxResources(unittest.TestCase):
    def test_cpu_guest_not_twice(self):
        self.assertEqual(parse_proc_stat("cpu 100 20 30 300 15 2 3 5 10 2\ncpu0 1 2 3\n"), (100, 35, 320, 20))
        self.assertEqual(parse_proc_stat("cpu 100 20 30 300 15 2 3 5 0 0\n"), (100, 35, 320, 20))

    def test_cpu_invalid(self):
        for text in (None, "cpu0 1 2", "cpu 1 2 3 4", "cpu 1 2 3 4 5 6 7 8 9 0", "cpu -1 0 0 0 0 0 0 0 0 0", "cpu 18446744073709551616 0 0 0 0 0 0 0 0 0", "cpu 1 0 0 0 0 0 0 0 0 0\ncpu 1 0 0 0 0 0 0 0 0 0"):
            self.assertIsNone(parse_proc_stat(text))

    def test_memory(self):
        self.assertEqual(parse_meminfo("MemTotal: 100 kB\nMemAvailable: 30 kB\nMemFree: 3 kB"), {"used_bytes": 70 * 1024, "total_bytes": 100 * 1024})
        self.assertEqual(parse_meminfo("MemTotal: 100 kB\nMemFree: 3 kB"), {"used_bytes": None, "total_bytes": 100 * 1024})
        self.assertEqual(parse_meminfo("MemTotal: 100 kB\nMemAvailable: 100 kB"), {"used_bytes": 0, "total_bytes": 100 * 1024})

    def test_memory_invalid(self):
        for text in ("MemTotal: 0 kB\nMemAvailable: 0 kB", "MemTotal: 100 kB\nMemAvailable: 101 kB", "MemTotal: 100 kB\nMemAvailable: 20 MB", "MemTotal: 100 kB\nMemTotal: 110 kB", "MemAvailable: 30 kB", "MemTotal: -1 kB", "MemTotal: 18446744073709551615 kB"):
            self.assertIsNone(parse_meminfo(text))

    def test_network_scope(self):
        self.assertEqual(parse_proc_net_dev(HEADER + netrow("lo", 999, 999) + netrow("eth0", 100, 200) + netrow("wg0", 12, 13)), {"eth0": (100, 200), "wg0": (12, 13)})
        self.assertIsNone(parse_proc_net_dev(HEADER + netrow("lo")))

    def test_network_invalid(self):
        for text in ("", HEADER + netrow("eth0") * 2, HEADER + "eth0: 1 2\n", HEADER + netrow("eth0", -1), HEADER + netrow("eth0", 2**64), HEADER + netrow("bad/path"), HEADER.replace("Transmit", "Other") + netrow("eth0")):
            self.assertIsNone(parse_proc_net_dev(text))

    def test_fixed_files_and_partial_failure(self):
        reads = []
        def reader(path):
            reads.append(path)
            if path == "/proc/stat":
                raise PermissionError()
            return {"/proc/meminfo": "MemTotal: 80 kB\nMemAvailable: 40 kB", "/proc/net/dev": HEADER + netrow("eth0")}[path]
        adapter = LinuxResources(reader)
        self.assertIsNone(adapter.cpu())
        self.assertEqual(adapter.memory()["used_bytes"], 40 * 1024)
        self.assertEqual(adapter.network(), {"eth0": (10, 20)})
        self.assertEqual(reads, ["/proc/stat", "/proc/meminfo", "/proc/net/dev"])

    def test_bounded_read_and_permissions(self):
        with tempfile.TemporaryDirectory() as path:
            sample = Path(path) / "sample"
            with patch("linux_resources.MAX_PROC_BYTES", 4):
                sample.write_bytes(b"1234")
                self.assertEqual(LinuxResources._read(sample), "1234")
                sample.write_bytes(b"12345")
                self.assertIsNone(LinuxResources._read(sample))
                sample.write_bytes(b"\xff")
                self.assertIsNone(LinuxResources._read(sample))
                self.assertIsNone(LinuxResources._read(Path(path) / "absent"))


if __name__ == "__main__":
    unittest.main()
