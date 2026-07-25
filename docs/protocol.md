# A7LA wire protocol version 1

A7LA uses IPv4/UDP. Control requests go to port 47000 and sample data originates
from port 47001. Multi-byte values are network byte order. Datagram payloads
stay at or below 1432 bytes to avoid fragmentation on a 1500-byte Ethernet MTU.

The fixed 32-byte header is `magic[4], version:u8, kind:u8, flags:u16,
session:u32, sequence:u32, command:u16, status:u16, payload_length:u32,
crc32:u32, reserved:u32`. CRC-32 is calculated over the header with `crc32`
zeroed followed by the payload.

Requests are idempotent by `(source IP, source port, session, sequence)`. The
FPGA caches the latest response so host retries cannot repeat side effects.
Unknown versions, bad lengths, bad CRCs and malformed command payloads are
discarded or receive a nonzero status without changing hardware state.

Data datagrams use the same header and carry a capture identifier, sample
offset and packed sample block. A finite capture is complete only after every
sequence is present; missing blocks are requested with `CAPTURE_RETRY`.
