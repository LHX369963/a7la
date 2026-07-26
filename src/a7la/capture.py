"""Loss-aware capture storage for packed 32-bit and 64-bit samples."""
from __future__ import annotations
from dataclasses import dataclass, asdict
from pathlib import Path
import json, struct, time

@dataclass(slots=True)
class Capture:
    sample_rate: int
    channel_mask: int
    samples: list[int]
    mode: str = "buffer"
    complete: bool = True
    dropped_packets: int = 0
    trigger_index: int | None = None

    def __post_init__(self):
        if self.sample_rate <= 0: raise ValueError("sample_rate must be positive")
        if not 0 < self.channel_mask <= 0xffffffffffffffff: raise ValueError("invalid channel mask")
        if any(not 0 <= x <= 0xffffffffffffffff for x in self.samples): raise ValueError("sample out of range")

    @property
    def duration(self): return len(self.samples)/self.sample_rate

    def save(self, directory: str|Path, overwrite=False):
        path=Path(directory)
        if path.exists() and any(path.iterdir()) and not overwrite:
            raise FileExistsError(f"capture directory is not empty: {path}")
        path.mkdir(parents=True, exist_ok=True)
        sample_bytes=8 if self.channel_mask>0xffffffff else 4
        raw_name='samples.u64le' if sample_bytes==8 else 'samples.u32le'
        raw=b''.join(struct.pack('<Q' if sample_bytes==8 else '<I', x)
                     for x in self.samples)
        (path/raw_name).write_bytes(raw)
        manifest={k:v for k,v in asdict(self).items() if k!='samples'}
        manifest.update(format_version=2 if sample_bytes==8 else 1,
                        sample_bytes=sample_bytes,
                        sample_count=len(self.samples),created_unix=time.time(),
                        raw_file=raw_name)
        (path/'manifest.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')

    @classmethod
    def load(cls, directory: str|Path):
        path=Path(directory); meta=json.loads((path/'manifest.json').read_text())
        raw=(path/meta.get('raw_file','samples.u32le')).read_bytes()
        sample_bytes=meta.get('sample_bytes',8 if meta.get('format_version')==2 else 4)
        if sample_bytes not in (4,8) or len(raw)%sample_bytes:
            raise ValueError("truncated packed sample file")
        samples=[x[0] for x in struct.iter_unpack(
            '<Q' if sample_bytes==8 else '<I',raw)]
        if len(samples)!=meta['sample_count']: raise ValueError("sample count mismatch")
        return cls(meta['sample_rate'],meta['channel_mask'],samples,meta['mode'],meta['complete'],meta['dropped_packets'],meta.get('trigger_index'))

    def channel(self, channel: int):
        if not 1<=channel<=64: raise ValueError("channel must be 1..64")
        bit=1<<(channel-1)
        if not self.channel_mask&bit: raise ValueError("channel was not captured")
        return [1 if x&bit else 0 for x in self.samples]
