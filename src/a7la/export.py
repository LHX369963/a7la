"""CSV, VCD and native sigrok-session export."""
from __future__ import annotations
import csv, struct, zipfile
from pathlib import Path
from .capture import Capture

def _channels(c): return [i+1 for i in range(64) if c.channel_mask>>i&1]
def csv_samples(capture:Capture,path):
    ch=_channels(capture)
    with Path(path).open('w',newline='') as f:
        w=csv.writer(f); w.writerow(['sample','time_s']+[f'CH{x}' for x in ch])
        for i,s in enumerate(capture.samples): w.writerow([i,f'{i/capture.sample_rate:.12g}']+[(s>>(x-1))&1 for x in ch])
def csv_edges(capture:Capture,path):
    ch=_channels(capture)
    with Path(path).open('w',newline='') as f:
        w=csv.writer(f);w.writerow(['sample','time_s','channel','value'])
        prev=capture.samples[0] if capture.samples else 0
        for i,s in enumerate(capture.samples[1:],1):
            d=(s^prev)&capture.channel_mask
            for x in ch:
                if d>>(x-1)&1:w.writerow([i,f'{i/capture.sample_rate:.12g}',x,(s>>(x-1))&1])
            prev=s
def vcd(capture:Capture,path):
    ch=_channels(capture); ids=[chr(33+i) for i in range(len(ch))]
    scale=1_000_000_000
    with Path(path).open('w') as f:
        f.write('$timescale 1ns $end\n$scope module a7la $end\n')
        for x,k in zip(ch,ids):f.write(f'$var wire 1 {k} CH{x} $end\n')
        f.write('$upscope $end\n$enddefinitions $end\n')
        prev=None
        for i,s in enumerate(capture.samples):
            if s==prev:continue
            f.write(f'#{round(i*scale/capture.sample_rate)}\n')
            for x,k in zip(ch,ids):
                if prev is None or ((s^prev)>>(x-1))&1:f.write(f'{(s>>(x-1))&1}{k}\n')
            prev=s

def sigrok(capture:Capture,path):
    ch=_channels(capture)
    metadata=['[global]','sigrok version=0.5.2','',
              '[device 1]','capturefile=logic-1',
              f'samplerate={capture.sample_rate} Hz',
              f'unitsize={8 if capture.channel_mask>0xffffffff else 4}',
              f'total probes={len(ch)}']
    for x in ch:metadata.append(f'probe{x}=CH{x}')
    sample_format='<Q' if capture.channel_mask>0xffffffff else '<I'
    raw=b''.join(struct.pack(sample_format,s) for s in capture.samples)
    with zipfile.ZipFile(path,'w',zipfile.ZIP_DEFLATED) as archive:
        archive.writestr('version','2')
        archive.writestr('metadata','\n'.join(metadata)+'\n')
        archive.writestr('logic-1',raw)
