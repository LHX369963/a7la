"""A7LA version-1 wire protocol.

All integer fields use network byte order. CRC-32 covers the complete header
with its CRC field cleared followed by the payload.
"""
from __future__ import annotations

from dataclasses import dataclass
from enum import IntEnum, IntFlag
import struct
import zlib

MAGIC = b"A7LA"
VERSION = 1
HEADER = struct.Struct("!4sBBHIIHHIII")
MAX_PAYLOAD = 1400

class Kind(IntEnum):
    REQUEST = 1
    RESPONSE = 2
    EVENT = 3
    DATA = 4

class Flag(IntFlag):
    NONE = 0
    ACK_REQUIRED = 1
    ERROR = 2
    MORE = 4

class Command(IntEnum):
    DISCOVER = 1
    INFO = 2
    STATUS = 3
    STOP = 4
    REG_READ = 5
    REG_WRITE = 6
    PWM_SET = 16
    PWM_GET = 17
    CAPTURE_CONFIG = 32
    CAPTURE_ARM = 33
    CAPTURE_READ = 34
    CAPTURE_RETRY = 35
    CAPTURE_CONFIG64 = 36
    STREAM_START = 40
    STREAM_STOP = 41

class ProtocolError(ValueError):
    pass

@dataclass(frozen=True, slots=True)
class Packet:
    kind: Kind
    command: Command
    payload: bytes = b""
    session: int = 0
    sequence: int = 0
    flags: Flag = Flag.NONE
    status: int = 0

    def encode(self) -> bytes:
        if len(self.payload) > MAX_PAYLOAD:
            raise ProtocolError(f"payload exceeds {MAX_PAYLOAD} bytes")
        fields = (MAGIC, VERSION, int(self.kind), int(self.flags),
                  self.session, self.sequence, int(self.command), self.status,
                  len(self.payload), 0, 0)
        header = HEADER.pack(*fields)
        crc = zlib.crc32(header + self.payload) & 0xFFFFFFFF
        fields = fields[:-2] + (crc, 0)
        return HEADER.pack(*fields) + self.payload

    @classmethod
    def decode(cls, raw: bytes) -> "Packet":
        if len(raw) < HEADER.size:
            raise ProtocolError("truncated header")
        (magic, version, kind, flags, session, sequence, command, status,
         payload_len, received_crc, reserved) = HEADER.unpack_from(raw)
        if magic != MAGIC:
            raise ProtocolError("bad magic")
        if version != VERSION:
            raise ProtocolError(f"unsupported protocol version {version}")
        if reserved:
            raise ProtocolError("reserved field is nonzero")
        if payload_len > MAX_PAYLOAD or len(raw) != HEADER.size + payload_len:
            raise ProtocolError("invalid payload length")
        cleared = bytearray(raw)
        struct.pack_into("!I", cleared, 24, 0)
        actual_crc = zlib.crc32(cleared) & 0xFFFFFFFF
        if actual_crc != received_crc:
            raise ProtocolError("CRC mismatch")
        try:
            return cls(Kind(kind), Command(command), raw[HEADER.size:], session,
                       sequence, Flag(flags), status)
        except ValueError as exc:
            raise ProtocolError(str(exc)) from exc

PWM_SET = struct.Struct("!BBHII")  # channel, enable, reserved, period, high
INFO = struct.Struct("!IHHBBHIIQI")
STATUS = struct.Struct("!IIIIIIII")
CAPTURE_CONFIG = struct.Struct("!IIIIIBBBB")
CAPTURE_CONFIG64 = struct.Struct("!IIQQQBBBB")
# sample_hz, depth, channel_mask, trigger_value, trigger_mask,
# trigger_mode, pretrigger_percent, encoding

@dataclass(frozen=True, slots=True)
class PwmConfig:
    channel: int
    enabled: bool
    period_ticks: int
    high_ticks: int

    def encode(self) -> bytes:
        if not 0 <= self.channel < 4:
            raise ProtocolError("PWM channel must be 0..3")
        if not 1 <= self.period_ticks <= 0xFFFFFFFF:
            raise ProtocolError("period_ticks must be nonzero")
        if not 0 <= self.high_ticks <= self.period_ticks:
            raise ProtocolError("high_ticks exceeds period")
        return PWM_SET.pack(self.channel, self.enabled, 0,
                            self.period_ticks, self.high_ticks)

    @classmethod
    def decode(cls, payload: bytes) -> "PwmConfig":
        if len(payload) != PWM_SET.size:
            raise ProtocolError("invalid PWM payload")
        channel, enabled, reserved, period, high = PWM_SET.unpack(payload)
        if reserved or enabled > 1:
            raise ProtocolError("invalid PWM payload fields")
        value = cls(channel, bool(enabled), period, high)
        value.encode()
        return value

@dataclass(frozen=True, slots=True)
class DeviceInfo:
    model: int
    protocol_version: int
    firmware_version: int
    channels: int
    pwm_channels: int
    clock_hz: int
    bram_words: int
    ddr_bytes: int
    capabilities: int

    @classmethod
    def decode(cls, payload: bytes) -> "DeviceInfo":
        if len(payload) != INFO.size:
            raise ProtocolError("invalid INFO payload")
        model, proto, firmware, channels, pwm, reserved, clock, bram, ddr, caps = INFO.unpack(payload)
        if reserved:
            raise ProtocolError("invalid INFO reserved field")
        return cls(model, proto, firmware, channels, pwm, clock, bram, ddr, caps)

    def as_dict(self) -> dict[str, int | str]:
        return {
            "model": self.model.to_bytes(4, "big").decode("ascii", "replace"),
            "protocol_version": self.protocol_version,
            "firmware_version": f"{self.firmware_version >> 8}.{self.firmware_version & 255}",
            "channels": self.channels,
            "pwm_channels": self.pwm_channels,
            "clock_hz": self.clock_hz,
            "bram_words": self.bram_words,
            "ddr_bytes": self.ddr_bytes,
            "capabilities": self.capabilities,
        }

@dataclass(frozen=True, slots=True)
class DeviceStatus:
    flags: int
    pwm_enable: int
    capture_id: int
    captured_samples: int
    dropped_packets: int
    error_count: int
    phy_status: int
    reserved: int

    @classmethod
    def decode(cls, payload: bytes) -> "DeviceStatus":
        if len(payload) != STATUS.size:
            raise ProtocolError("invalid STATUS payload")
        value = cls(*STATUS.unpack(payload))
        if value.reserved:
            raise ProtocolError("invalid STATUS reserved field")
        return value

    def as_dict(self) -> dict[str, int | bool]:
        return {
            "ready": bool(self.flags & 1),
            "phy_link": bool(self.flags & 2),
            "ddr_calibrated": bool(self.flags & 4),
            "capture_active": bool(self.flags & 8),
            "capture_done": bool(self.flags & 16),
            "capture_error": bool(self.flags & 32),
            "pwm_enable_mask": self.pwm_enable,
            "capture_id": self.capture_id,
            "captured_samples": self.captured_samples,
            "dropped_packets": self.dropped_packets,
            "error_count": self.error_count,
            "phy_status": self.phy_status,
        }

DATA_META = struct.Struct("!IQIIB3xI")
DATA_META64 = struct.Struct("!IQIQB3xI")
ENCODING_RAW32 = 0
ENCODING_RLE32 = 1
ENCODING_RAW64 = 2

@dataclass(frozen=True, slots=True)
class DataBlock:
    capture_id: int
    sample_offset: int
    sample_rate: int
    channel_mask: int
    encoding: int
    sample_count: int
    data: bytes

    def encode(self) -> bytes:
        if self.encoding not in (
                ENCODING_RAW32, ENCODING_RLE32, ENCODING_RAW64):
            raise ProtocolError("unknown sample encoding")
        if not 0 <= self.capture_id <= 0xFFFFFFFF:
            raise ProtocolError("invalid capture ID")
        if not 0 <= self.sample_offset <= 0xFFFFFFFFFFFFFFFF:
            raise ProtocolError("invalid sample offset")
        if not 0 <= self.sample_rate <= 0xFFFFFFFF:
            raise ProtocolError("invalid sample rate")
        if not 0 <= self.channel_mask <= 0xFFFFFFFFFFFFFFFF:
            raise ProtocolError("invalid channel mask")
        if not 0 <= self.sample_count <= 0xFFFFFFFF:
            raise ProtocolError("invalid sample count")
        if self.encoding == ENCODING_RAW32 and len(self.data) != 4*self.sample_count:
            raise ProtocolError("raw sample length mismatch")
        if self.encoding == ENCODING_RAW64 and len(self.data) != 8*self.sample_count:
            raise ProtocolError("raw sample length mismatch")
        if self.encoding == ENCODING_RLE32:
            if len(self.data) % 8:
                raise ProtocolError("RLE sample length mismatch")
            decoded = 0
            for _, count in struct.iter_unpack("<II", self.data):
                if count == 0:
                    raise ProtocolError("zero-length RLE run")
                decoded += count
            if decoded != self.sample_count:
                raise ProtocolError("RLE sample count mismatch")
        metadata = DATA_META64 if self.encoding == ENCODING_RAW64 else DATA_META
        return metadata.pack(self.capture_id, self.sample_offset,
                             self.sample_rate, self.channel_mask,
                             self.encoding, self.sample_count) + self.data

    @classmethod
    def decode(cls, payload: bytes) -> "DataBlock":
        if len(payload) < DATA_META.size:
            raise ProtocolError("truncated data metadata")
        # RAW64 places its encoding byte at offset 24.  A legacy block's byte
        # 24 is the high byte of its per-datagram sample count, always zero.
        is_raw64 = len(payload) >= DATA_META64.size and payload[24] == ENCODING_RAW64
        metadata = DATA_META64 if is_raw64 else DATA_META
        fields = metadata.unpack_from(payload)
        block = cls(*fields, payload[metadata.size:])
        block.encode()
        return block

class TriggerMode(IntEnum):
    IMMEDIATE=0; RISING=1; FALLING=2; EITHER=3; HIGH=4; LOW=5; PATTERN=6

@dataclass(frozen=True, slots=True)
class CaptureConfig:
    sample_rate: int
    depth: int
    channel_mask: int = 0xffffffff
    trigger_value: int = 0
    trigger_mask: int = 0
    trigger_mode: TriggerMode = TriggerMode.IMMEDIATE
    pretrigger_percent: int = 50
    encoding: int = ENCODING_RAW32

    def encode(self):
        if self.sample_rate not in (1_000_000,2_000_000,4_000_000,5_000_000,10_000_000,20_000_000,25_000_000,40_000_000,50_000_000,100_000_000,200_000_000):
            raise ProtocolError("unsupported sample rate")
        if not 1 <= self.depth <= 0xffffffff: raise ProtocolError("invalid capture depth")
        for name, value in (
            ("channel mask", self.channel_mask),
            ("trigger value", self.trigger_value),
            ("trigger mask", self.trigger_mask),
        ):
            if not 0 <= value <= 0xffffffffffffffff:
                raise ProtocolError(f"invalid {name}")
        try:
            mode = TriggerMode(self.trigger_mode)
        except ValueError as exc:
            raise ProtocolError("invalid trigger mode") from exc
        if not 0 <= self.pretrigger_percent <= 100: raise ProtocolError("invalid pretrigger percentage")
        if self.encoding not in (
                ENCODING_RAW32, ENCODING_RLE32, ENCODING_RAW64):
            raise ProtocolError("unknown sample encoding")
        use_64 = (
            self.encoding == ENCODING_RAW64 or
            max(self.channel_mask,self.trigger_value,self.trigger_mask) >
            0xffffffff
        )
        if use_64:
            if self.encoding != ENCODING_RAW64:
                raise ProtocolError("64-channel capture requires raw64 encoding")
            return CAPTURE_CONFIG64.pack(
                self.sample_rate,self.depth,self.channel_mask,
                self.trigger_value,self.trigger_mask,int(mode),
                self.pretrigger_percent,self.encoding,0)
        return CAPTURE_CONFIG.pack(
            self.sample_rate,self.depth,self.channel_mask,
            self.trigger_value,self.trigger_mask,int(mode),
            self.pretrigger_percent,self.encoding,0)

    @property
    def command(self) -> Command:
        return (Command.CAPTURE_CONFIG64
                if len(self.encode()) == CAPTURE_CONFIG64.size
                else Command.CAPTURE_CONFIG)

    @classmethod
    def decode(cls,payload):
        if len(payload)==CAPTURE_CONFIG.size:
            fields=CAPTURE_CONFIG.unpack(payload)
            if fields[-2] == ENCODING_RAW64:
                raise ProtocolError("raw64 requires 64-channel configuration")
        elif len(payload)==CAPTURE_CONFIG64.size:
            fields=CAPTURE_CONFIG64.unpack(payload)
            if fields[-2] != ENCODING_RAW64:
                raise ProtocolError("64-channel configuration requires raw64")
        else:
            raise ProtocolError("invalid capture configuration")
        rate,depth,mask,value,tmask,mode,pre,enc,res=fields
        if res:raise ProtocolError("capture reserved byte is nonzero")
        try:
            result = cls(rate,depth,mask,value,tmask,TriggerMode(mode),pre,enc)
        except ValueError as exc:
            raise ProtocolError("invalid trigger mode") from exc
        result.encode()
        return result
