import socket
import unittest
from collections import deque
from unittest.mock import patch

from a7la.protocol import Command, Flag, Kind, Packet
from a7la.transport import DeviceTimeout, UdpDevice


class FakeSocket:
    def __init__(self, packets=()):
        self.packets = deque(packets)
        self.timeout = None
        self.sent = []
        self.closed = False

    def setsockopt(self, *_):
        pass

    def settimeout(self, value):
        self.timeout = value

    def gettimeout(self):
        return self.timeout

    def sendto(self, data, address):
        self.sent.append((data, address))

    def recvfrom(self, _size):
        if not self.packets:
            raise socket.timeout
        item = self.packets.popleft()
        if isinstance(item, Exception):
            raise item
        return item

    def close(self):
        self.closed = True


class TransportTests(unittest.TestCase):
    def device(self, fake, **kwargs):
        with patch("a7la.transport.socket.socket", return_value=fake):
            return UdpDevice(timeout=0.25, **kwargs)

    def test_request_queues_stream_data_while_waiting_for_ack(self):
        fake = FakeSocket()
        dev = self.device(fake)
        data = Packet(
            Kind.DATA, Command.STREAM_START, b"data", dev.session, 0, Flag.MORE
        )
        response = Packet(
            Kind.RESPONSE, Command.STATUS, b"ok", dev.session, 1
        )
        fake.packets.extend(
            [(data.encode(), dev.address)] * 20
            + [(response.encode(), dev.address)]
        )

        self.assertEqual(dev.request(Command.STATUS).payload, b"ok")
        self.assertEqual(len(dev._pending), 20)
        self.assertEqual(dev.receive().payload, b"data")
        request = Packet.decode(fake.sent[0][0])
        self.assertEqual(request.sequence, 1)
        self.assertEqual(request.flags, Flag.ACK_REQUIRED)

    def test_receive_ignores_foreign_and_malformed_packets(self):
        fake = FakeSocket()
        dev = self.device(fake)
        expected = Packet(Kind.DATA, Command.STREAM_START, b"x", dev.session, 0)
        fake.packets.extend(
            [
                (b"invalid", dev.address),
                (expected.encode(), ("192.168.7.9", 47000)),
                (expected.encode(), dev.address),
            ]
        )

        self.assertEqual(dev.receive(timeout=0.01).payload, b"x")
        self.assertEqual(fake.timeout, 0.25)

    def test_receive_restores_timeout_after_timeout(self):
        fake = FakeSocket()
        dev = self.device(fake)
        with self.assertRaises(socket.timeout):
            dev.receive(timeout=0.01)
        self.assertEqual(fake.timeout, 0.25)

    def test_request_retries_then_times_out(self):
        fake = FakeSocket()
        dev = self.device(fake, retries=3)
        with self.assertRaises(DeviceTimeout):
            dev.request(Command.INFO)
        self.assertEqual(len(fake.sent), 3)

    def test_close_closes_socket(self):
        fake = FakeSocket()
        dev = self.device(fake)
        dev.close()
        self.assertTrue(fake.closed)


if __name__ == "__main__":
    unittest.main()
