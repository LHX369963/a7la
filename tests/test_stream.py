import struct
import unittest

from a7la.protocol import (
    DataBlock,
    ENCODING_RAW32,
    ENCODING_RAW64,
    ENCODING_RLE32,
    ProtocolError,
)
from a7la.stream import CaptureAssembler


class StreamTests(unittest.TestCase):
    def test_raw_reorder_duplicate(self):
        assembler = CaptureAssembler(7, 1000, 3)
        block0 = DataBlock(
            7, 0, 1000, 3, ENCODING_RAW32, 2,
            struct.pack("<II", 1, 2),
        ).encode()
        block1 = DataBlock(
            7, 2, 1000, 3, ENCODING_RAW32, 2,
            struct.pack("<II", 3, 0),
        ).encode()
        assembler.add(11, block1)
        assembler.add(10, block0)
        assembler.add(10, block0)
        self.assertEqual(assembler.finish(4).samples, [1, 2, 3, 0])
        self.assertEqual(assembler.duplicates, 1)

    def test_rle_and_gap(self):
        assembler = CaptureAssembler(1, 10, 1)
        block = DataBlock(
            1, 0, 10, 1, ENCODING_RLE32, 5,
            struct.pack("<II", 1, 3) + struct.pack("<II", 0, 2),
        )
        assembler.add(1, block.encode())
        self.assertEqual(assembler.finish().samples, [1, 1, 1, 0, 0])

        gap = CaptureAssembler(1, 10, 1)
        block = DataBlock(
            1, 2, 10, 1, ENCODING_RAW32, 1, struct.pack("<I", 1),
        )
        gap.add(3, block.encode())
        with self.assertRaises(ProtocolError):
            gap.finish()

    def test_raw64(self):
        mask = 0xffffffffffffffff
        assembler = CaptureAssembler(3, 200_000_000, mask)
        values = [0x8000000000000001, 0xffffffffffffffff]
        block = DataBlock(
            3, 0, 200_000_000, mask, ENCODING_RAW64, 2,
            struct.pack("<QQ", *values),
        )
        assembler.add(0, block.encode())
        self.assertEqual(assembler.finish(2).samples, values)


if __name__ == "__main__":
    unittest.main()
