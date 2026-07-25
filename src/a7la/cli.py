from __future__ import annotations
import argparse,json,sys
from pathlib import Path
from .protocol import Command,PwmConfig
from .transport import UdpDevice
from .capture import Capture
from .analysis import measure,search_edges,search_pattern,select
from .export import csv_samples,csv_edges,vcd
from .decode import uart,spi,i2c

def parser():
 p=argparse.ArgumentParser(prog='a7la');p.add_argument('--host',default='192.168.7.2')
 sub=p.add_subparsers(dest='action',required=True)
 sub.add_parser('list');sub.add_parser('info');sub.add_parser('status')
 pwm=sub.add_parser('pwm');pwm.add_argument('channel',type=int,choices=range(1,5));pwm.add_argument('frequency',type=float);pwm.add_argument('duty',type=float);pwm.add_argument('--off',action='store_true')
 m=sub.add_parser('measure');m.add_argument('capture');m.add_argument('channel',type=int)
 s=sub.add_parser('search');s.add_argument('capture');s.add_argument('--channel',type=int);s.add_argument('--edge',choices=['rising','falling','either']);s.add_argument('--mask',type=lambda x:int(x,0));s.add_argument('--value',type=lambda x:int(x,0))
 f=sub.add_parser('filter');f.add_argument('capture');f.add_argument('output');f.add_argument('--start',type=int,default=0);f.add_argument('--stop',type=int);f.add_argument('--channels',type=lambda x:[int(y) for y in x.split(',')]);f.add_argument('--overwrite',action='store_true')
 e=sub.add_parser('export');e.add_argument('capture');e.add_argument('output');e.add_argument('--format',choices=['csv','edges','vcd'],required=True)
 d=sub.add_parser('decode');d.add_argument('capture');ds=d.add_subparsers(dest='decoder',required=True)
 u=ds.add_parser('uart');u.add_argument('channel',type=int);u.add_argument('baud',type=int)
 sp=ds.add_parser('spi');sp.add_argument('clk',type=int);sp.add_argument('mosi',type=int);sp.add_argument('--cs',type=int);sp.add_argument('--cpol',type=int,choices=[0,1],default=0);sp.add_argument('--cpha',type=int,choices=[0,1],default=0)
 ic=ds.add_parser('i2c');ic.add_argument('scl',type=int);ic.add_argument('sda',type=int)
 return p

def _device(args,cmd,payload=b''):
 with UdpDevice(args.host) as dev:return dev.request(cmd,payload)
def main(argv=None):
 a=parser().parse_args(argv)
 if a.action in ('info','status','list'):
  cmd={'info':Command.INFO,'status':Command.STATUS,'list':Command.DISCOVER}[a.action]
  r=_device(a,cmd)
  try:print(json.dumps(json.loads(r.payload),indent=2,ensure_ascii=False))
  except (UnicodeDecodeError,json.JSONDecodeError):print(r.payload.hex())
 elif a.action=='pwm':
  if not 0<a.frequency<=20_000_000:raise SystemExit('frequency must be 0..20 MHz')
  if not 0<=a.duty<=100:raise SystemExit('duty must be 0..100')
  period=max(1,round(125_000_000/a.frequency));high=round(period*a.duty/100)
  _device(a,Command.PWM_SET,PwmConfig(a.channel-1,not a.off,period,high).encode());print(f"PWM{a.channel}: {'off' if a.off else 'on'}")
 elif a.action=='measure':
  m=measure(Capture.load(a.capture),a.channel);print(json.dumps({'edges':m.edges,'rising':m.rising,'falling':m.falling,'frequency_hz':m.frequency,'duty':m.duty},indent=2))
 elif a.action=='search':
  c=Capture.load(a.capture)
  if a.channel and a.edge:found=search_edges(c,a.channel,a.edge)
  elif a.mask is not None and a.value is not None:found=search_pattern(c,a.mask,a.value)
  else:raise SystemExit('use --channel N --edge TYPE or --mask M --value V')
  print('\n'.join(map(str,found)))
 elif a.action=='filter':select(Capture.load(a.capture),a.start,a.stop,a.channels).save(a.output,a.overwrite)
 elif a.action=='export':
  c=Capture.load(a.capture);{'csv':csv_samples,'edges':csv_edges,'vcd':vcd}[a.format](c,a.output)
 elif a.action=='decode':
  c=Capture.load(a.capture)
  if a.decoder=='uart':rows=uart(c,a.channel,a.baud)
  elif a.decoder=='spi':rows=spi(c,a.clk,a.mosi,a.cs,a.cpol,a.cpha)
  else:rows=i2c(c,a.scl,a.sda)
  for x in rows:print(json.dumps({'sample':x.sample,'time_s':x.sample/c.sample_rate,'kind':x.kind,'value':x.value}))
if __name__=='__main__':main()
