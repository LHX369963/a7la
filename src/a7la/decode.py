"""Small deterministic UART, SPI, and I2C decoders for captured logic."""
from __future__ import annotations
from dataclasses import dataclass
from .capture import Capture

@dataclass(frozen=True,slots=True)
class Decoded:
    sample:int; kind:str; value:int|str

def uart(c:Capture,channel:int,baud:int,data_bits=8,idle=1):
    b=c.channel(channel); spb=c.sample_rate/baud; out=[]; i=1
    while i<len(b):
        if b[i-1]==idle and b[i]!=idle:
            start=i; value=0
            for n in range(data_bits):
                k=round(start+(1.5+n)*spb)
                if k>=len(b):return out
                value|=b[k]<<n
            out.append(Decoded(start,'uart',value));i=round(start+(data_bits+2)*spb)
        else:i+=1
    return out

def spi(c:Capture,clk:int,mosi:int,cs:int|None=None,cpol=0,cpha=0,bits=8):
    ck=c.channel(clk);di=c.channel(mosi);sel=[0]*len(ck) if cs is None else c.channel(cs)
    out=[];value=0;n=0
    for i in range(1,len(ck)):
        active=sel[i]==0
        leading=(ck[i-1]==cpol and ck[i]!=cpol)
        if active and leading!=bool(cpha):
            value=(value<<1)|di[i];n+=1
            if n==bits:out.append(Decoded(i,'spi',value));value=0;n=0
        elif not active:n=0;value=0
    return out

def i2c(c:Capture,scl:int,sda:int):
    ck=c.channel(scl);da=c.channel(sda);out=[];value=0;n=0
    for i in range(1,len(ck)):
        if ck[i] and da[i-1] and not da[i]:out.append(Decoded(i,'start',''));n=0
        elif ck[i] and not da[i-1] and da[i]:out.append(Decoded(i,'stop',''));n=0
        elif not ck[i-1] and ck[i]:
            if n<8:value=(value<<1)|da[i];n+=1
            else:out.append(Decoded(i,'i2c',value));out.append(Decoded(i,'ack',0 if not da[i] else 1));value=0;n=0
    return out
