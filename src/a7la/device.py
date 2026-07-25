"""Connected capture workflows layered on the reliable UDP transport."""
from __future__ import annotations
from dataclasses import dataclass
from pathlib import Path
import json
import struct
import time
from .capture import Capture
from .protocol import (
    CaptureConfig, Command, DataBlock, DeviceStatus, Flag, Kind, ProtocolError,
)
from .stream import CaptureAssembler
from .transport import UdpDevice, DeviceTimeout

U32 = struct.Struct("!I")
READ = struct.Struct("!IQ")

def _stream_loss_count(sequences: set[int],
                       terminal_sequence: int | None) -> int:
    """Count missing packets from sequence zero through the terminal packet."""
    if terminal_sequence is None:
        # A missing MORE=0 packet is itself one known loss.  Interior gaps up
        # to the largest packet received can still be counted exactly.
        return (max(sequences, default=-1) + 1 - len(sequences)) + 1
    if terminal_sequence >= 0x80000000:
        raise ProtocolError("stream sequence range is too large")
    if any(sequence > terminal_sequence for sequence in sequences):
        raise ProtocolError("data arrived after the stream terminator")
    return terminal_sequence + 1 - len(sequences)

@dataclass(frozen=True, slots=True)
class StreamFileResult:
    path: Path
    sample_count: int
    complete: bool
    dropped_packets: int
    interrupted: bool = False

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
    sequences: set[int] = set()
    terminal_sequence = None
    def accept(packet):
        nonlocal terminal_sequence
        if packet.kind != Kind.DATA:
            return
        if packet.command != Command.STREAM_START:
            raise ProtocolError("unexpected stream data command")
        assembler.add(packet.sequence, packet.payload)
        sequences.add(packet.sequence)
        if not packet.flags & Flag.MORE:
            if (terminal_sequence is not None and
                    terminal_sequence != packet.sequence):
                raise ProtocolError("multiple stream terminators")
            terminal_sequence = packet.sequence
    try:
        while time.monotonic() < deadline:
            try:
                packet = device.receive(min(0.25, max(0.001, deadline-time.monotonic())))
            except TimeoutError:
                continue
            accept(packet)
    finally:
        device.request(Command.STREAM_STOP)
        # STREAM_STOP closes the sampler first, then the FPGA emits the final
        # aligned partial block. Drain it after the stop acknowledgement.
        while True:
            try:
                accept(device.receive(0.05))
            except TimeoutError:
                break
    capture = assembler.finish(allow_partial=allow_partial)
    capture.dropped_packets = _stream_loss_count(
        sequences, terminal_sequence)
    capture.complete = (
        capture.complete and terminal_sequence is not None and
        capture.dropped_packets == 0
    )
    if not capture.complete and not allow_partial:
        raise ProtocolError("incomplete stream capture")
    capture.mode = "stream"
    return capture

def stream_capture_to_directory(device: UdpDevice, config: CaptureConfig,
                                seconds: float, directory: str | Path,
                                overwrite=False) -> StreamFileResult:
    """Capture Stream mode directly to disk without retaining samples in RAM."""
    path = Path(directory)
    if path.exists():
        if not path.is_dir():
            raise FileExistsError(f"capture path is not a directory: {path}")
        if any(path.iterdir()) and not overwrite:
            raise FileExistsError(f"capture directory is not empty: {path}")
    else:
        path.mkdir(parents=True)

    raw_path = path / "samples.u32le"
    device.request(Command.CAPTURE_CONFIG, config.encode())
    start = device.request(Command.STREAM_START)
    if len(start.payload) != 4:
        raise ProtocolError("invalid STREAM_START response")
    capture_id = U32.unpack(start.payload)[0]
    deadline = time.monotonic() + seconds
    sequences: set[int] = set()
    terminal_sequence = None
    terminal_end = None
    block_ranges: dict[int, int] = {}
    max_end = 0
    interrupted = False
    failure: Exception | None = None

    with raw_path.open("w+b", buffering=1024 * 1024) as raw_file:
        write_offset = None
        write_buffer = bytearray()

        def flush_samples():
            nonlocal write_offset
            if not write_buffer:
                return
            if raw_file.tell() != write_offset:
                raw_file.seek(write_offset)
            raw_file.write(write_buffer)
            write_buffer.clear()
            write_offset = None

        def accept(packet):
            nonlocal terminal_sequence,terminal_end,max_end,write_offset
            if packet.kind != Kind.DATA:
                return
            if packet.command != Command.STREAM_START:
                raise ProtocolError("unexpected stream data command")
            block = DataBlock.decode(packet.payload)
            if (block.capture_id != capture_id or
                block.sample_rate != config.sample_rate or
                block.channel_mask != config.channel_mask or
                block.encoding != 0):
                raise ProtocolError("data stream metadata changed")
            if packet.sequence >= 0x80000000:
                raise ProtocolError("stream sequence range is too large")
            if packet.sequence in sequences:
                return
            if block.sample_offset in block_ranges:
                raise ProtocolError("duplicate stream sample offset")
            sequences.add(packet.sequence)
            block_end = block.sample_offset + block.sample_count
            block_ranges[block.sample_offset] = block_end
            if not packet.flags & Flag.MORE:
                if (terminal_sequence is not None and
                        terminal_sequence != packet.sequence):
                    raise ProtocolError("multiple stream terminators")
                terminal_sequence = packet.sequence
                terminal_end = block_end
            byte_offset = block.sample_offset * 4
            if (write_offset is None or
                    byte_offset != write_offset + len(write_buffer)):
                flush_samples()
                write_offset = byte_offset
            write_buffer.extend(block.data)
            if len(write_buffer) >= 4 * 1024 * 1024:
                flush_samples()
            max_end = max(max_end, block_end)

        try:
            while time.monotonic() < deadline:
                try:
                    accept(device.receive(
                        min(0.25, max(0.001, deadline-time.monotonic()))))
                except TimeoutError:
                    continue
        except KeyboardInterrupt:
            interrupted = True
        except Exception as exc:
            failure = exc
        finally:
            try:
                device.request(Command.STREAM_STOP)
            except KeyboardInterrupt:
                interrupted = True
            except Exception as exc:
                if failure is None:
                    failure = exc
            try:
                while True:
                    try:
                        accept(device.receive(0.05))
                    except TimeoutError:
                        break
            except KeyboardInterrupt:
                interrupted = True
            except Exception as exc:
                if failure is None:
                    failure = exc
            finally:
                flush_samples()
                raw_file.truncate(max_end * 4)

    cursor = 0
    offsets_contiguous = True
    for block_offset, block_end in sorted(block_ranges.items()):
        if block_end == block_offset:
            continue
        if block_offset != cursor:
            offsets_contiguous = False
        cursor = max(cursor, block_end)
    dropped = _stream_loss_count(sequences, terminal_sequence)
    complete = (
        dropped == 0 and offsets_contiguous and
        terminal_sequence is not None and terminal_end == max_end and
        not interrupted and failure is None
    )
    manifest = {
        "sample_rate": config.sample_rate,
        "channel_mask": config.channel_mask,
        "mode": "stream",
        "complete": complete,
        "dropped_packets": dropped,
        "interrupted": interrupted,
        "terminal_received": terminal_sequence is not None,
        "trigger_index": None,
        "format_version": 1,
        "sample_count": max_end,
        "created_unix": time.time(),
        "raw_file": raw_path.name,
    }
    (path / "manifest.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    if failure is not None:
        raise failure
    return StreamFileResult(path, max_end, complete, dropped, interrupted)
