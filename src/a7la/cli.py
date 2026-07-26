from __future__ import annotations
import argparse,json,sys,shlex
from pathlib import Path
from .protocol import (Command,PwmConfig,DeviceInfo,DeviceStatus,CaptureConfig,
                       TriggerMode,ENCODING_RAW32,ENCODING_RAW64,
                       ENCODING_RLE32)
from .transport import UdpDevice
from .capture import Capture
from .device import finite_capture,stream_capture_to_directory
from .analysis import measure,search_edges,search_pattern,select
from .export import csv_samples,csv_edges,vcd,sigrok
from .decode import uart,spi,i2c

def parser():
 p=argparse.ArgumentParser(prog='a7la');p.add_argument('--host',default='192.168.7.2')
 sub=p.add_subparsers(dest='action',required=True)
 sub.add_parser('list');sub.add_parser('info');sub.add_parser('status');sub.add_parser('stop');sub.add_parser('session')
 pwm=sub.add_parser('pwm');pwm.add_argument('channel',type=int,choices=range(1,9));pwm.add_argument('frequency',type=float);pwm.add_argument('duty',type=float);pwm.add_argument('--off',action='store_true')
 cap=sub.add_parser('capture');caps=cap.add_subparsers(dest='capture_action',required=True)
 for name in ('run','stream'):
  cp=caps.add_parser(name);cp.add_argument('output')
  cp.add_argument('--rate',type=int,default=20_000_000 if name=='stream' else 200_000_000)
  cp.add_argument('--samples',type=int,default=4096)
  cp.add_argument('--channels',default='0xffffffff' if name=='stream' else 'all')
  cp.add_argument('--trigger',choices=[x.name.lower() for x in TriggerMode],default='immediate')
  cp.add_argument('--trigger-mask',type=lambda x:int(x,0))
  cp.add_argument('--trigger-value',type=lambda x:int(x,0),default=0)
  cp.add_argument('--pretrigger',type=int,default=50);cp.add_argument('--rle',action='store_true')
  cp.add_argument('--overwrite',action='store_true')
  if name=='stream':cp.add_argument('--seconds',type=float,default=10)
 m=sub.add_parser('measure');m.add_argument('capture');m.add_argument('channel',type=int)
 s=sub.add_parser('search');s.add_argument('capture');s.add_argument('--channel',type=int);s.add_argument('--edge',choices=['rising','falling','either']);s.add_argument('--mask',type=lambda x:int(x,0));s.add_argument('--value',type=lambda x:int(x,0))
 f=sub.add_parser('filter');f.add_argument('capture');f.add_argument('output');f.add_argument('--start',type=int,default=0);f.add_argument('--stop',type=int);f.add_argument('--channels',type=lambda x:[int(y) for y in x.split(',')]);f.add_argument('--overwrite',action='store_true')
 e=sub.add_parser('export');e.add_argument('capture');e.add_argument('output');e.add_argument('--format',choices=['csv','edges','vcd','sigrok'],required=True)
 d=sub.add_parser('decode');d.add_argument('capture');ds=d.add_subparsers(dest='decoder',required=True)
 u=ds.add_parser('uart');u.add_argument('channel',type=int);u.add_argument('baud',type=int)
 sp=ds.add_parser('spi');sp.add_argument('clk',type=int);sp.add_argument('mosi',type=int);sp.add_argument('--cs',type=int);sp.add_argument('--cpol',type=int,choices=[0,1],default=0);sp.add_argument('--cpha',type=int,choices=[0,1],default=0)
 ic=ds.add_parser('i2c');ic.add_argument('scl',type=int);ic.add_argument('sda',type=int)
 return p

def _device(args,cmd,payload=b''):
 with UdpDevice(args.host) as dev:return dev.request(cmd,payload)
def _channel_mask(value,channel_count=32):
 if value=='all':return (1<<channel_count)-1
 if value.startswith('0x'):return int(value,0)
 mask=0
 for item in value.split(','):
  channel=int(item)
  if not 1<=channel<=channel_count:
   raise SystemExit(f'channels must be 1..{channel_count}')
  mask|=1<<(channel-1)
 return mask
def _session(host):
 with UdpDevice(host) as dev:
  while True:
   try:line=input('a7la> ')
   except (EOFError,KeyboardInterrupt):print();return
   words=shlex.split(line)
   if not words:continue
   if words[0] in ('quit','exit'):return
   try:
    if words[0] in ('info','status'):
     cmd=Command.INFO if words[0]=='info' else Command.STATUS
     response=dev.request(cmd)
     value=(DeviceInfo.decode(response.payload).as_dict() if cmd==Command.INFO
            else DeviceStatus.decode(response.payload).as_dict())
     print(json.dumps(value,indent=2))
    elif words[0]=='stop':dev.request(Command.STOP);print('stopped')
    elif words[0]=='pwm' and len(words)==4:
     channel=int(words[1]);frequency=float(words[2]);duty=float(words[3])
     period=max(1,round(125_000_000/frequency));high=round(period*duty/100)
     dev.request(Command.PWM_SET,PwmConfig(channel-1,True,period,high).encode())
     print(f'PWM{channel}: on')
    else:print('commands: info, status, stop, pwm CHANNEL HZ DUTY, quit')
   except Exception as exc:print(f'error: {exc}',file=sys.stderr)
def main(argv=None):
 a=parser().parse_args(argv)
 if a.action in ('info','status','list'):
  cmd={'info':Command.INFO,'status':Command.STATUS,'list':Command.DISCOVER}[a.action]
  r=_device(a,cmd)
  try:
   value=DeviceStatus.decode(r.payload).as_dict() if a.action=='status' else DeviceInfo.decode(r.payload).as_dict()
   print(json.dumps(value,indent=2,ensure_ascii=False))
  except ValueError:print(r.payload.hex())
 elif a.action=='pwm':
  if not 0<a.frequency<=20_000_000:raise SystemExit('frequency must be 0..20 MHz')
  if not 0<=a.duty<=100:raise SystemExit('duty must be 0..100')
  period=max(1,round(125_000_000/a.frequency));high=round(period*a.duty/100)
  _device(a,Command.PWM_SET,PwmConfig(a.channel-1,not a.off,period,high).encode());print(f"PWM{a.channel}: {'off' if a.off else 'on'}")
 elif a.action=='stop':
  _device(a,Command.STOP);print('stopped')
 elif a.action=='capture':
  with UdpDevice(a.host) as dev:
   info=DeviceInfo.decode(dev.request(Command.INFO).payload)
   mask=_channel_mask(a.channels,info.channels)
   trigger_mask=(1<<info.channels)-1 if a.trigger_mask is None else a.trigger_mask
   if mask>0xffffffff and a.rle:
    raise SystemExit('64-channel buffer currently uses raw64; omit --rle')
   encoding=(ENCODING_RLE32 if a.rle else
             ENCODING_RAW64 if mask>0xffffffff else ENCODING_RAW32)
   cfg=CaptureConfig(a.rate,a.samples,mask,a.trigger_value,trigger_mask,
       TriggerMode[a.trigger.upper()],a.pretrigger,encoding)
   if a.capture_action=='stream' and (
       a.rle or mask>0xffffffff):
    raise SystemExit('Stream supports raw32 channels 1..32 only')
   if a.capture_action=='stream' and a.rate>20_000_000:
    raise SystemExit('full-width Stream rate must be at most 20 MHz')
   if a.capture_action=='stream' and a.seconds<=0:
    raise SystemExit('stream duration must be greater than zero')
   if a.capture_action=='run':
    capture=finite_capture(dev,cfg)
    capture.save(a.output,a.overwrite)
    result={'output':str(a.output),'samples':len(capture.samples),
            'complete':capture.complete,
            'dropped_packets':capture.dropped_packets}
   else:
    capture=stream_capture_to_directory(
        dev,cfg,a.seconds,a.output,a.overwrite)
    result={'output':str(capture.path),'samples':capture.sample_count,
            'complete':capture.complete,
            'dropped_packets':capture.dropped_packets,
            'interrupted':capture.interrupted}
  print(json.dumps(result,indent=2))
 elif a.action=='session':_session(a.host)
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
  c=Capture.load(a.capture);{'csv':csv_samples,'edges':csv_edges,'vcd':vcd,'sigrok':sigrok}[a.format](c,a.output)
 elif a.action=='decode':
  c=Capture.load(a.capture)
  if a.decoder=='uart':rows=uart(c,a.channel,a.baud)
  elif a.decoder=='spi':rows=spi(c,a.clk,a.mosi,a.cs,a.cpol,a.cpha)
  else:rows=i2c(c,a.scl,a.sda)
  for x in rows:print(json.dumps({'sample':x.sample,'time_s':x.sample/c.sample_rate,'kind':x.kind,'value':x.value}))
if __name__=='__main__':main()
