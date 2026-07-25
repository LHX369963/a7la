"""Offline measurements, transitions, and capture selection."""
from __future__ import annotations
from dataclasses import dataclass
from .capture import Capture

@dataclass(frozen=True,slots=True)
class Measurement:
    edges:int; rising:int; falling:int; frequency:float|None; duty:float

def transitions(bits):
    return [(i,bits[i]) for i in range(1,len(bits)) if bits[i]!=bits[i-1]]

def measure(capture:Capture, channel:int)->Measurement:
    bits=capture.channel(channel); edges=transitions(bits)
    rising=sum(v==1 for _,v in edges); falling=len(edges)-rising
    rising_at=[i for i,v in edges if v]
    freq=None
    if len(rising_at)>=2:
        freq=capture.sample_rate*(len(rising_at)-1)/(rising_at[-1]-rising_at[0])
    return Measurement(len(edges),rising,falling,freq,sum(bits)/len(bits) if bits else 0.0)

def search_edges(capture,channel,edge='either'):
    wanted={'rising':1,'falling':0,'either':None}[edge]
    return [i for i,v in transitions(capture.channel(channel)) if wanted is None or v==wanted]

def search_pattern(capture,mask,value):
    return [i for i,s in enumerate(capture.samples) if s&mask==value&mask]

def select(capture:Capture,start=0,stop=None,channels=None):
    stop=len(capture.samples) if stop is None else stop
    if not 0<=start<=stop<=len(capture.samples): raise ValueError("invalid sample range")
    mask=capture.channel_mask if channels is None else sum(1<<(c-1) for c in channels)
    mask &= capture.channel_mask
    if not mask: raise ValueError("selection has no captured channels")
    trigger=None if capture.trigger_index is None else capture.trigger_index-start
    if trigger is not None and not 0<=trigger<stop-start: trigger=None
    return Capture(capture.sample_rate,mask,[x&mask for x in capture.samples[start:stop]],capture.mode,capture.complete,capture.dropped_packets,trigger)
