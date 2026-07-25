import struct
import unittest
from a7la.device import finite_capture
from a7la.protocol import (
    CaptureConfig, Command, DataBlock, DeviceStatus, Kind, Packet, STATUS,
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

if __name__=='__main__':unittest.main()
