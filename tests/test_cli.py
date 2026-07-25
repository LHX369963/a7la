import tempfile,unittest
from contextlib import redirect_stdout
from io import StringIO
from a7la.capture import Capture
from a7la.cli import main
class CliTests(unittest.TestCase):
 def test_offline_measure(self):
  with tempfile.TemporaryDirectory() as d:
   Capture(1000,1,[1 if i%10<5 else 0 for i in range(100)]).save(d)
   out=StringIO()
   with redirect_stdout(out):main(['measure',d,'1'])
   self.assertIn('100.0',out.getvalue())
if __name__=='__main__':unittest.main()
