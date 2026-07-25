"""Connected capture workflows layered on the reliable UDP transport."""
from __future__ import annotations
import struct
import time
from .capture import Capture
from .protocol import (
    CaptureConfig, Command, DataBlock, DeviceStatus, Kind, ProtocolError,
)
from .stream import CaptureAssembler
from .transport import UdpDevice, DeviceTimeout

U32 = struct.Struct("!I")
READ = struct.Struct("!IQ")

def read_status(device: UdpDevice) -> DeviceStatus:
    return DeviceStatus.decode(device.request(Command.STATUS).payload)

def finite_capture(device: UdpDevice, config: CaptureConfig, timeout=30.0) -> Capture:
    device.request(Command.CAPTURE_CONFIG, config.encode())
    arm = device.request(Command.CAPTURE_ARM)
    if len(arm.payload) != 4:
        raise ProtocolError("invalid CAPTURE_ARM response")
    capture_id = U32.unpack(arm.payload)[0]
    deadline = time.monotonic() + timeout
    while True:
        status = read_status(device)
        if status.capture_id == capture_id and status.flags & 0x10:
            break
        if time.monotonic() >= deadline:
            device.request(Command.STOP)
            raise DeviceTimeout("capture did not complete before timeout")
        time.sleep(0.02)

    assembler = CaptureAssembler(capture_id, config.sample_rate,
                                 config.channel_mask)
    offset = 0
    block_sequence = 0
    while offset < config.depth:
        packet = device.request(Command.CAPTURE_READ,
                                READ.pack(capture_id, offset))
        block = DataBlock.decode(packet.payload)
        if block.sample_offset != offset or block.sample_count == 0:
            raise ProtocolError("device returned a non-progressing capture block")
        assembler.add(block_sequence, packet.payload)
        block_sequence += 1
        offset += block.sample_count
    return assembler.finish(config.depth)

def stream_capture(device: UdpDevice, config: CaptureConfig, seconds: float,
                   allow_partial=True) -> Capture:
    device.request(Command.CAPTURE_CONFIG, config.encode())
    start = device.request(Command.STREAM_START)
    if len(start.payload) != 4:
        raise ProtocolError("invalid STREAM_START response")
    capture_id = U32.unpack(start.payload)[0]
    assembler = CaptureAssembler(capture_id, config.sample_rate,
                                 config.channel_mask)
    deadline = time.monotonic() + seconds
    first = last = None
    try:
        while time.monotonic() < deadline:
            try:
                packet = device.receive(min(0.25, max(0.001, deadline-time.monotonic())))
            except TimeoutError:
                continue
            if packet.kind != Kind.DATA:
                continue
            assembler.add(packet.sequence, packet.payload)
            first = packet.sequence if first is None else min(first, packet.sequence)
            last = packet.sequence if last is None else max(last, packet.sequence)
    finally:
        device.request(Command.STREAM_STOP)
    capture = assembler.finish(allow_partial=allow_partial)
    if first is not None and last is not None:
        capture.dropped_packets = len(assembler.missing_sequences(first, last))
        capture.complete = capture.dropped_packets == 0
    capture.mode = "stream"
    return capture
