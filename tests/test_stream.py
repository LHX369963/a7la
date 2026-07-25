import struct,unittest
from a7la.protocol import *
from a7la.stream import CaptureAssembler
class StreamTests(unittest.TestCase):
 def test_raw_reorder_duplicate(self):
  a=CaptureAssembler(7,1000,3)
  b0=DataBlock(7,0,1000,3,ENCODING_RAW32,2,struct.pack('<II',1,2)).encode()
  b1=DataBlock(7,2,1000,3,ENCODING_RAW32,2,struct.pack('<II',3,0)).encode()
  a.add(11,b1);a.add(10,b0);a.add(10,b0)
  self.assertEqual(a.finish(4).samples,[1,2,3,0]);self.assertEqual(a.duplicates,1)
 def test_rle_and_gap(self):
  a=CaptureAssembler(1,10,1);b=DataBlock(1,0,10,1,ENCODING_RLE32,5,struct.pack('<II',1,3)+struct.pack('<II',0,2))
  a.add(1,b.encode());self.assertEqual(a.finish().samples,[1,1,1,0,0])
  c=CaptureAssembler(1,10,1);d=DataBlock(1,2,10,1,0,1,struct.pack('<I',1));c.add(3,d.encode())
  with self.assertRaises(ProtocolError):c.finish()
if __name__=='__main__':unittest.main()
