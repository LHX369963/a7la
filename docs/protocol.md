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

## Control payloads

`INFO` and `DISCOVER` return the 32-byte network-order structure
`model:u32, protocol:u16, firmware:u16, channels:u8, pwm_channels:u8,
reserved:u16, clock_hz:u32, bram_words:u32, ddr_bytes:u64,
capabilities:u32`.  The model value is ASCII `A7LA`.  Capability bits 0..4
identify PWM, BRAM capture, DDR capture, vector RLE and incremental Stream.

`STATUS` returns eight network-order `u32` values: flags, PWM enable mask,
capture ID, captured sample count, dropped datagram count, error count, raw
PHY status, and reserved.  Flags indicate ready, PHY link, DDR calibration,
capture active and capture complete in bits 0..4.

`PWM_SET` carries `channel:u8, enable:u8, reserved:u16, period_ticks:u32,
high_ticks:u32`. `PWM_GET` carries a channel byte and returns the same
12-byte structure. Invalid payloads return status 2; unsupported commands
return status 1.

`CAPTURE_CONFIG` is `sample_hz:u32, depth:u32, channel_mask:u32,
trigger_value:u32, trigger_mask:u32, trigger_mode:u8,
pretrigger_percent:u8, encoding:u8, reserved:u8`. `CAPTURE_ARM` has no
request payload and returns a `capture_id:u32`. `CAPTURE_READ` carries
`capture_id:u32, sample_offset:u64`; the response payload is a `DataBlock`.
The BRAM MVP intentionally returns one 32-bit sample per read. This is
inefficient but gives the finite-capture path deterministic retransmission
semantics before the DDR burst packetizer replaces it.
