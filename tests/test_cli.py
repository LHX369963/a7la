import tempfile,unittest
from contextlib import redirect_stdout
from io import StringIO
from a7la.capture import Capture
from a7la.cli import main,parser
class CliTests(unittest.TestCase):
 def test_offline_measure(self):
  with tempfile.TemporaryDirectory() as d:
   Capture(1000,1,[1 if i%10<5 else 0 for i in range(100)]).save(d)
   out=StringIO()
   with redirect_stdout(out):main(['measure',d,'1'])
   self.assertIn('100.0',out.getvalue())
 def test_default_64_channel_capture(self):
  args=parser().parse_args(['capture','run','capture-dir'])
  self.assertEqual(args.rate,200_000_000)
  self.assertEqual(args.channels,'all')
  stream=parser().parse_args(['capture','stream','stream-dir'])
  self.assertEqual(stream.channels,'0xffffffff')
 def test_eight_pwm_channels(self):
  args=parser().parse_args(['pwm','8','1000000','50'])
  self.assertEqual(args.channel,8)
if __name__=='__main__':unittest.main()
