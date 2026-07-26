import tempfile,unittest,zipfile
from pathlib import Path
from a7la.capture import Capture
from a7la.analysis import measure,search_edges,search_pattern,select
from a7la.export import csv_samples,vcd,sigrok
from a7la.decode import uart

class CaptureTests(unittest.TestCase):
 def test_roundtrip_measure_search_export(self):
  samples=[1 if i%10<5 else 0 for i in range(100)]
  c=Capture(1000,1,samples,trigger_index=25)
  m=measure(c,1);self.assertAlmostEqual(m.frequency,100);self.assertAlmostEqual(m.duty,.5)
  self.assertEqual(search_edges(c,1,'rising')[:2],[10,20]);self.assertEqual(search_pattern(c,1,1)[0],0)
  self.assertEqual(select(c,10,30).trigger_index,15)
  with tempfile.TemporaryDirectory() as d:
   c.save(d);self.assertEqual(Capture.load(d).samples,samples)
   csv_samples(c,Path(d)/'x.csv');vcd(c,Path(d)/'x.vcd')
   self.assertIn('CH1',(Path(d)/'x.vcd').read_text())
 def test_uart(self):
  # 100 kS/s, 10 kbaud: idle, start, 0xA5 LSB first, stop
  bits=[1]*20
  for v in [0,1,0,1,0,0,1,0,1,1]:bits += [v]*10
  bits += [1]*10
  c=Capture(100000,1,bits)
  self.assertEqual(uart(c,1,10000)[0].value,0xA5)
 def test_64_channel_roundtrip(self):
  mask=0xffffffffffffffff
  samples=[0,1<<63,0xffffffffffffffff]
  c=Capture(200_000_000,mask,samples)
  with tempfile.TemporaryDirectory() as d:
   c.save(d)
   self.assertEqual(Capture.load(d).samples,samples)
   self.assertTrue((Path(d)/'samples.u64le').exists())
   self.assertEqual(Capture.load(d).channel(64),[0,1,1])
 def test_sigrok_export(self):
  c=Capture(1_000_000,3,[0,1,3,2])
  with tempfile.TemporaryDirectory() as d:
   path=Path(d)/'capture.sr';sigrok(c,path)
   with zipfile.ZipFile(path) as archive:
    self.assertEqual(archive.read('version'),b'2')
    self.assertEqual(len(archive.read('logic-1')),16)
    self.assertIn(b'samplerate=1000000 Hz',archive.read('metadata'))
if __name__=='__main__':unittest.main()
