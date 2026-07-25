import tempfile,unittest
from pathlib import Path
from a7la.capture import Capture
from a7la.analysis import measure,search_edges,search_pattern,select
from a7la.export import csv_samples,vcd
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
if __name__=='__main__':unittest.main()
