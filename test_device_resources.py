import unittest
from device_resources import *
VM="Mach Virtual Memory Statistics: (page size of 16384 bytes)\nPages active: 100.\nPages wired down: 40.\nPages occupied by compressor: 10.\nPages inactive: 20.\n"
NET="""Name       Mtu   Network       Address            Ipkts Ierrs Ibytes Opkts Oerrs Obytes Coll
en0        1500  <Link#4>      01:02:03:04:05:06        10    0 2000   10   0    3000    0
en0        1500  192.1.1/24    192.1.1.2                 10    0 2000    10   0    3000    0
lo0        16384 <Link#1>      01:02:03:04:05:06        99    0 9999    99   0    9999    0
utun0      1500  <Link#7>      01:02:03:04:05:06        99    0 9999    99   0    9999    0
"""
class ResourceTest(unittest.TestCase):
    def test_cpu(self):
        self.assertEqual(cpu_percent((100,100,100,100),(120,110,160,110),3),40.)
        self.assertEqual(cpu_percent((0,0,0,0),(0,0,5,0),3),0.)
        self.assertIsNone(cpu_percent((3,3,3,3),(2,3,4,5),3))
        self.assertIsNone(cpu_percent((1,1,1,1),(1,1,1,1),3))
        self.assertIsNone(cpu_percent((0,0,0,0),(1,1,1,1),99))
    def test_ram(self):
        self.assertEqual(parse_vm_stat(VM,16*1024**3)["used_bytes"],150*16384)
        self.assertIsNone(parse_vm_stat(VM,1))
        self.assertIsNone(parse_vm_stat(VM.replace("Pages active: 100.","Pages active: -9."),16*1024**3))
        self.assertIsNone(parse_vm_stat(VM.replace("Pages wired down: 40.",""),16*1024**3))
        self.assertIsNone(parse_vm_stat(None,16*1024**3))
    def test_net(self):
        self.assertEqual(parse_network_counters(NET),{"en0":(2000,3000)})
        self.assertIsNone(parse_network_counters(NET.replace("2000   10","bad   10",1)))
        self.assertIsNone(parse_network_counters(NET.splitlines()[0]))
        self.assertEqual(network_rates({"en0":(100,200)},{"en0":(400,800)},3),{"rx_bytes_s":100.,"tx_bytes_s":200.})
        self.assertEqual(network_rates({"en0":(100,200)},{"en0":(100,200)},3),{"rx_bytes_s":0.,"tx_bytes_s":0.})
        self.assertIsNone(network_rates({"en0":(100,200)},{"en0":(0,900)},3))
        self.assertIsNone(network_rates({"en0":(100,200)},{"en1":(400,900)},3))
        self.assertIsNone(network_rates({"en0":(0,0)},{"en0":(10**15,1)},1.))
    def test_sampler_and_stale(self):
        class FakeMach:
            ticks=(0,0,0,0)
            def cpu(self):return self.ticks
            def memory_total(self):return 16*1024**3
        m=FakeMach();now=[0.];current=[NET]
        sampler=DeviceResources(m,lambda args: VM if "vm_stat" in args[0] else current[0],lambda:now[0])
        self.assertIsNone(sampler.snapshot()["cpu_percent"])
        sampler.sample();first=sampler.snapshot()
        self.assertIsNone(first["cpu_percent"]);self.assertIsNone(first["network_rx_bytes_s"]);self.assertGreater(first["memory_used_bytes"],0)
        now[0]=3.;m.ticks=(20,10,60,10);current[0]=NET.replace("2000","2300").replace("3000","3600")
        sampler.sample();second=sampler.snapshot()
        self.assertEqual(second["cpu_percent"],40.)
        self.assertEqual(second["network_rx_bytes_s"],100.)
        now[0]=6.;current[0]=None;m.ticks=None
        sampler.sample();self.assertIsNone(sampler.snapshot()["network_rx_bytes_s"]);self.assertIsNone(sampler.snapshot()["cpu_percent"])
        now[0]=9.;current[0]=NET;m.ticks=(1,2,3,4);sampler.sample()
        self.assertIsNone(sampler.snapshot()["network_rx_bytes_s"]);self.assertIsNone(sampler.snapshot()["cpu_percent"])
        now[0]=20.;self.assertIsNone(sampler.snapshot()["memory_used_bytes"])
    def test_slow_sampling_uses_oldest_acquisition_age(self):
        class FakeMach:
            ticks=(0,0,0,0)
            def cpu(self):return self.ticks
            def memory_total(self):return 16*1024**3
        m=FakeMach();now=[0.];current=[NET]
        def delayed_command(args):
            # Two bounded 2-second subprocesses after CPU acquisition.
            now[0]+=2.0
            return VM if "vm_stat" in args[0] else current[0]
        sampler=DeviceResources(m,delayed_command,lambda:now[0])
        sampler.sample()
        self.assertEqual(now[0],4.0)
        self.assertEqual(sampler.snapshot()["age"],4.0)
        self.assertIsNone(sampler.snapshot()["cpu_percent"]) # no interval yet
        self.assertGreater(sampler.snapshot()["memory_used_bytes"],0)
        now[0]=7.0;m.ticks=(20,10,60,10)
        current[0]=NET.replace("2000","2700").replace("3000","4400")
        sampler.sample()
        self.assertEqual(now[0],11.0)
        valid=sampler.snapshot()
        self.assertEqual(valid["age"],4.0)
        self.assertEqual(valid["cpu_percent"],40.0)
        self.assertEqual(valid["network_rx_bytes_s"],100.0)
        self.assertEqual(valid["network_tx_bytes_s"],200.0)
        now[0]=16.0 # exactly 9s since acquisition; still acceptable
        self.assertEqual(sampler.snapshot()["cpu_percent"],40.0)
        now[0]=17.0 # 6s after completion, 10s since CPU acquisition
        stale=sampler.snapshot()
        self.assertEqual(stale["age"],10.0)
        for key in ("cpu_percent","memory_used_bytes","memory_total_bytes","network_rx_bytes_s","network_tx_bytes_s"):
            self.assertIsNone(stale[key],key)
        # A fresh cycle recovers; freshness is not permanently disabled.
        m.ticks=(40,20,120,20)
        current[0]=NET.replace("2000","3700").replace("3000","6400")
        sampler.sample()
        again=sampler.snapshot()
        self.assertEqual(again["age"],4.0)
        self.assertEqual(again["cpu_percent"],40.0)
        self.assertEqual(again["network_rx_bytes_s"],100.0)
        self.assertEqual(again["network_tx_bytes_s"],200.0)
    def test_missing_hardware(self):
        class Missing:
            def cpu(self):return None
            def memory_total(self):return None
        s=DeviceResources(Missing(),lambda _:None,lambda:1.)
        s.sample();r=s.snapshot()
        for field in ("cpu_percent","memory_used_bytes","memory_total_bytes","network_rx_bytes_s","network_tx_bytes_s"):self.assertIsNone(r[field])
if __name__=="__main__":unittest.main()
