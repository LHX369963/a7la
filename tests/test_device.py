import json
import struct
import tempfile
import unittest
from pathlib import Path
from a7la.device import (
    finite_capture, stream_capture, stream_capture_to_directory,
)
from a7la.protocol import (
    CaptureConfig, Command, DataBlock, DeviceStatus, Flag, Kind, Packet, STATUS,
)

class FakeDevice:
    def __init__(self):
        self.commands=[]
    def request(self,command,payload=b''):
        self.commands.append(command)
        if command==Command.CAPTURE_CONFIG:return Packet(Kind.RESPONSE,command)
        if command==Command.CAPTURE_ARM:return Packet(Kind.RESPONSE,command,struct.pack('!I',9))
        if command==Command.STATUS:
            return Packet(Kind.RESPONSE,command,STATUS.pack(0x11,0,9,4,0,0,0,0))
        if command==Command.CAPTURE_READ:
            capture_id,offset=struct.unpack('!IQ',payload)
            values=[1,3,2,0][offset:offset+2]
            raw=b''.join(struct.pack('<I',x) for x in values)
            block=DataBlock(capture_id,offset,1_000_000,3,0,len(values),raw)
            return Packet(Kind.RESPONSE,command,block.encode())
        raise AssertionError(command)

class DeviceTests(unittest.TestCase):
    def test_finite_capture(self):
        fake=FakeDevice()
        result=finite_capture(fake,CaptureConfig(1_000_000,4,3))
        self.assertEqual(result.samples,[1,3,2,0])
        self.assertEqual(fake.commands.count(Command.CAPTURE_READ),2)

    def test_stream_drains_final_partial_block(self):
        class FakeStream:
            def __init__(self): self.packets=[];self.commands=[]
            def request(self,command,payload=b''):
                self.commands.append(command)
                if command==Command.CAPTURE_CONFIG:
                    return Packet(Kind.RESPONSE,command)
                if command==Command.STREAM_START:
                    return Packet(Kind.RESPONSE,command,struct.pack('!I',12))
                if command==Command.STREAM_STOP:
                    for seq,offset,values in ((0,0,[1,2]),(1,2,[3])):
                        raw=b''.join(struct.pack('<I',x) for x in values)
                        block=DataBlock(12,offset,1_000_000,3,0,len(values),raw)
                        flags = Flag.MORE if seq == 0 else Flag.NONE
                        self.packets.append(Packet(
                            Kind.DATA, Command.STREAM_START, block.encode(),
                            0, seq, flags))
                    return Packet(Kind.RESPONSE,command)
                raise AssertionError(command)
            def receive(self,timeout=None):
                if self.packets:return self.packets.pop(0)
                raise TimeoutError
        fake=FakeStream()
        result=stream_capture(fake,CaptureConfig(1_000_000,64,3),0)
        self.assertEqual(result.samples,[1,2,3])
        self.assertTrue(result.complete)

    def test_stream_without_terminator_is_incomplete(self):
        class FakeStream:
            def request(self,command,payload=b''):
                if command==Command.STREAM_START:
                    return Packet(Kind.RESPONSE,command,struct.pack('!I',12))
                return Packet(Kind.RESPONSE,command)
            def receive(self,timeout=None):
                if hasattr(self,"sent"):
                    raise TimeoutError
                self.sent=True
                block=DataBlock(
                    12,0,1_000_000,3,0,1,struct.pack("<I",7))
                return Packet(Kind.DATA,Command.STREAM_START,block.encode(),
                              0,0,Flag.MORE)
        result=stream_capture(
            FakeStream(),CaptureConfig(1_000_000,64,3),0.001)
        self.assertEqual(result.samples,[7])
        self.assertFalse(result.complete)
        self.assertEqual(result.dropped_packets,1)

    def test_stream_directory_reassembles_out_of_order(self):
        class FakeStream:
            def __init__(self):
                self.packets=[]
            def request(self,command,payload=b''):
                if command==Command.STREAM_START:
                    return Packet(Kind.RESPONSE,command,struct.pack('!I',12))
                if command==Command.STREAM_STOP:
                    for seq,offset,values,flags in (
                        (1,2,[3],Flag.NONE),
                        (0,0,[1,2],Flag.MORE),
                    ):
                        data=b"".join(struct.pack("<I",x) for x in values)
                        block=DataBlock(
                            12,offset,1_000_000,3,0,len(values),data)
                        self.packets.append(Packet(
                            Kind.DATA,Command.STREAM_START,block.encode(),
                            0,seq,flags))
                return Packet(Kind.RESPONSE,command)
            def receive(self,timeout=None):
                if self.packets:
                    return self.packets.pop(0)
                raise TimeoutError
        with tempfile.TemporaryDirectory() as temporary:
            output=Path(temporary)/"capture"
            result=stream_capture_to_directory(
                FakeStream(),CaptureConfig(1_000_000,64,3),0,output)
            self.assertTrue(result.complete)
            self.assertEqual(result.sample_count,3)
            self.assertEqual(
                (output/"samples.u32le").read_bytes(),
                struct.pack("<III",1,2,3))

    def test_stream_directory_preserves_interrupted_capture(self):
        class FakeStream:
            def __init__(self):
                self.receive_count=0
                self.packets=[]
            def request(self,command,payload=b''):
                if command==Command.STREAM_START:
                    return Packet(Kind.RESPONSE,command,struct.pack('!I',12))
                if command==Command.STREAM_STOP:
                    block=DataBlock(
                        12,2,1_000_000,3,0,1,struct.pack("<I",3))
                    self.packets.append(Packet(
                        Kind.DATA,Command.STREAM_START,block.encode(),
                        0,1,Flag.NONE))
                return Packet(Kind.RESPONSE,command)
            def receive(self,timeout=None):
                if self.packets:
                    return self.packets.pop(0)
                if self.receive_count:
                    raise KeyboardInterrupt
                self.receive_count+=1
                block=DataBlock(
                    12,0,1_000_000,3,0,2,struct.pack("<II",1,2))
                return Packet(Kind.DATA,Command.STREAM_START,block.encode(),
                              0,0,Flag.MORE)
        with tempfile.TemporaryDirectory() as temporary:
            output=Path(temporary)/"capture"
            result=stream_capture_to_directory(
                FakeStream(),CaptureConfig(1_000_000,64,3),10,output)
            manifest=json.loads((output/"manifest.json").read_text())
            self.assertTrue(result.interrupted)
            self.assertFalse(result.complete)
            self.assertEqual(result.sample_count,3)
            self.assertTrue(manifest["interrupted"])
            self.assertFalse(manifest["complete"])
            self.assertEqual(
                (output/"samples.u32le").read_bytes(),
                struct.pack("<III",1,2,3))

    def test_stream_directory_writes_manifest_before_stop_error(self):
        class FakeStream:
            def request(self,command,payload=b''):
                if command==Command.STREAM_START:
                    return Packet(Kind.RESPONSE,command,struct.pack('!I',12))
                if command==Command.STREAM_STOP:
                    raise TimeoutError("stop timed out")
                return Packet(Kind.RESPONSE,command)
            def receive(self,timeout=None):
                raise TimeoutError
        with tempfile.TemporaryDirectory() as temporary:
            output=Path(temporary)/"capture"
            with self.assertRaisesRegex(TimeoutError,"stop timed out"):
                stream_capture_to_directory(
                    FakeStream(),CaptureConfig(1_000_000,64,3),0,output)
            manifest=json.loads((output/"manifest.json").read_text())
            self.assertFalse(manifest["complete"])
            self.assertFalse(manifest["terminal_received"])
            self.assertEqual((output/"samples.u32le").read_bytes(),b"")

    def test_stream_rejects_duplicate_offset_with_new_sequence(self):
        class FakeStream:
            def __init__(self):
                self.packets=[]
            def request(self,command,payload=b''):
                if command==Command.STREAM_START:
                    return Packet(Kind.RESPONSE,command,struct.pack('!I',12))
                if command==Command.STREAM_STOP:
                    for sequence in (0,1):
                        block=DataBlock(
                            12,0,1_000_000,3,0,1,struct.pack("<I",sequence))
                        self.packets.append(Packet(
                            Kind.DATA,Command.STREAM_START,block.encode(),
                            0,sequence,Flag.MORE))
                return Packet(Kind.RESPONSE,command)
            def receive(self,timeout=None):
                if self.packets:
                    return self.packets.pop(0)
                raise TimeoutError
        with self.assertRaisesRegex(
                ValueError,"duplicate stream sample offset"):
            stream_capture(
                FakeStream(),CaptureConfig(1_000_000,64,3),0)

if __name__=='__main__':unittest.main()
