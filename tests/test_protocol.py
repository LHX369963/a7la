import unittest
from a7la.protocol import *

class ProtocolTests(unittest.TestCase):
    def test_golden_roundtrip(self):
        packet = Packet(Kind.REQUEST, Command.INFO, b"abc", 0x12345678,
                        9, Flag.ACK_REQUIRED)
        raw = packet.encode()
        self.assertEqual(raw.hex(), "41374c41010100011234567800000009000200000000000353a6f98a00000000616263")
        self.assertEqual(Packet.decode(raw), packet)

    def test_crc_rejected(self):
        raw = bytearray(Packet(Kind.REQUEST, Command.STATUS, b"x").encode())
        raw[-1] ^= 1
        with self.assertRaisesRegex(ProtocolError, "CRC"):
            Packet.decode(raw)

    def test_length_rejected(self):
        raw = Packet(Kind.REQUEST, Command.INFO).encode() + b"x"
        with self.assertRaisesRegex(ProtocolError, "length"):
            Packet.decode(raw)

    def test_capture_config(self):
        cfg = CaptureConfig(100_000_000, 4096, 0xff, 1, 1, TriggerMode.RISING, 25, ENCODING_RLE32)
        self.assertEqual(CaptureConfig.decode(cfg.encode()), cfg)
        with self.assertRaises(ProtocolError): CaptureConfig(3, 1).encode()
        with self.assertRaises(ProtocolError):
            CaptureConfig(1_000_000, 1, encoding=3).encode()
        malformed = bytearray(cfg.encode())
        malformed[-2] = 2
        with self.assertRaises(ProtocolError):
            CaptureConfig.decode(malformed)

    def test_data_block_validation(self):
        raw = DataBlock(1, 0, 1_000_000, 3, ENCODING_RAW32, 1,
                        b"\x01\x00\x00\x00")
        self.assertEqual(DataBlock.decode(raw.encode()), raw)
        with self.assertRaisesRegex(ProtocolError, "unknown"):
            DataBlock(1, 0, 1, 1, 3, 0, b"").encode()
        with self.assertRaisesRegex(ProtocolError, "zero-length"):
            DataBlock(1, 0, 1, 1, ENCODING_RLE32, 1,
                      b"\0" * 8).encode()
        with self.assertRaisesRegex(ProtocolError, "sample count"):
            DataBlock(1, 0, 1, 1, ENCODING_RLE32, 2,
                      b"\x01\0\0\0\x01\0\0\0").encode()
        raw64 = DataBlock(
            2, 7, 200_000_000, 0xffffffffffffffff, ENCODING_RAW64, 2,
            struct.pack("<QQ", 0x8000000000000001, 0xffffffffffffffff))
        self.assertEqual(DataBlock.decode(raw64.encode()), raw64)

    def test_capture_config64(self):
        cfg = CaptureConfig(
            200_000_000, 1024, 0xffffffffffffffff,
            0x8000000000000000, 0xffffffffffffffff,
            TriggerMode.RISING, 50, ENCODING_RAW64)
        self.assertEqual(len(cfg.encode()), CAPTURE_CONFIG64.size)
        self.assertEqual(cfg.command, Command.CAPTURE_CONFIG64)
        self.assertEqual(CaptureConfig.decode(cfg.encode()), cfg)

    def test_pwm(self):
        cfg = PwmConfig(3, True, 100, 33)
        self.assertEqual(PwmConfig.decode(cfg.encode()), cfg)
        with self.assertRaises(ProtocolError): PwmConfig(4, True, 1, 1).encode()
        with self.assertRaises(ProtocolError): PwmConfig(0, True, 10, 11).encode()

    def test_device_info_and_status(self):
        info = DeviceInfo.decode(INFO.pack(
            0x41374c41, 1, 1, 32, 4, 0, 125_000_000, 4096,
            512 * 1024 * 1024, 0x1f))
        self.assertEqual(info.as_dict()["model"], "A7LA")
        self.assertEqual(info.ddr_bytes, 512 * 1024 * 1024)
        status = DeviceStatus.decode(
            STATUS.pack(0b10111, 5, 7, 100, 2, 0, 0x7948, 0))
        self.assertTrue(status.as_dict()["capture_done"])
        self.assertFalse(status.as_dict()["capture_active"])
        self.assertFalse(status.as_dict()["capture_error"])

if __name__ == "__main__": unittest.main()
