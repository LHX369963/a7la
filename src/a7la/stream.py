"""Sequence-aware reconstruction of finite and interrupted sample streams."""
from __future__ import annotations
import struct
from .protocol import (
    DataBlock,ENCODING_RAW32,ENCODING_RAW64,ENCODING_RLE32,ProtocolError,
)
from .capture import Capture

class CaptureAssembler:
 def __init__(self,capture_id,sample_rate,channel_mask):
  self.capture_id=capture_id;self.sample_rate=sample_rate;self.channel_mask=channel_mask;self.blocks={};self.sequences=set();self.duplicates=0
 def add(self,sequence,payload):
  b=DataBlock.decode(payload)
  if (b.capture_id,b.sample_rate,b.channel_mask)!=(self.capture_id,self.sample_rate,self.channel_mask):raise ProtocolError('data stream metadata changed')
  if sequence in self.sequences:self.duplicates+=1;return
  if b.sample_offset in self.blocks:raise ProtocolError('duplicate stream sample offset')
  self.sequences.add(sequence);self.blocks[b.sample_offset]=b
 def missing_sequences(self,first,last):return [x for x in range(first,last+1) if x not in self.sequences]
 def finish(self,expected_samples=None,allow_partial=False):
  samples=[];offset=0;complete=True
  for at,b in sorted(self.blocks.items()):
   if at!=offset:
    complete=False
    if not allow_partial:raise ProtocolError(f'sample gap at {offset}')
    if at>offset:samples += [0]*(at-offset)
   if b.encoding==ENCODING_RAW32:values=[x[0] for x in struct.iter_unpack('<I',b.data)]
   elif b.encoding==ENCODING_RAW64:values=[x[0] for x in struct.iter_unpack('<Q',b.data)]
   elif b.encoding==ENCODING_RLE32:
    values=[]
    for value,count in struct.iter_unpack('<II',b.data):
     if count==0:raise ProtocolError('zero-length RLE run')
     values.extend([value]*count)
   else:raise ProtocolError('unsupported encoding')
   if len(values)!=b.sample_count:raise ProtocolError('decoded sample count mismatch')
   samples.extend(values);offset=at+len(values)
  if expected_samples is not None and len(samples)!=expected_samples:complete=False
  if not complete and not allow_partial:raise ProtocolError('incomplete capture')
  return Capture(self.sample_rate,self.channel_mask,samples,'buffer',complete,0)
