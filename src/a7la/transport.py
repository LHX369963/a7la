"""Reliable request/response layer over A7LA UDP."""
from __future__ import annotations
import random
import socket
import time
from collections import deque
from .protocol import Packet, Kind, Command, Flag, ProtocolError

class DeviceTimeout(TimeoutError):
    pass

class UdpDevice:
    def __init__(self, host="192.168.7.2", port=47000, timeout=0.25, retries=4):
        self.address = (host, port)
        self.timeout = timeout
        self.retries = retries
        self.session = random.getrandbits(32)
        self.sequence = 0
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        # Stream packets arrive back-to-back at line rate.  Linux doubles this
        # value internally and clamps it to net.core.rmem_max; requesting the
        # normal maximum prevents scheduler jitter from overflowing the small
        # default (~208 KiB) queue.
        self.sock.setsockopt(
            socket.SOL_SOCKET, socket.SO_RCVBUF, 32 * 1024 * 1024
        )
        self.sock.settimeout(timeout)
        self._pending: deque[Packet] = deque()

    def close(self):
        self.sock.close()

    def __enter__(self): return self
    def __exit__(self, *_): self.close()

    def request(self, command: Command, payload=b"") -> Packet:
        self.sequence = (self.sequence + 1) & 0xFFFFFFFF
        request = Packet(Kind.REQUEST, command, payload, self.session,
                         self.sequence, Flag.ACK_REQUIRED).encode()
        for _ in range(self.retries):
            self.sock.sendto(request, self.address)
            deadline = time.monotonic() + self.timeout
            while True:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    break
                self.sock.settimeout(remaining)
                try:
                    raw, peer = self.sock.recvfrom(2048)
                except socket.timeout:
                    break
                if peer != self.address:
                    continue
                try:
                    response = Packet.decode(raw)
                except ProtocolError:
                    continue
                if (response.kind == Kind.RESPONSE and
                    response.session == self.session and
                    response.sequence == self.sequence and
                    response.command == command):
                    self.sock.settimeout(self.timeout)
                    if response.status:
                        raise RuntimeError(f"device error {response.status}")
                    return response
                if response.kind == Kind.DATA and response.session == self.session:
                    self._pending.append(response)
        self.sock.settimeout(self.timeout)
        raise DeviceTimeout(f"no response from {self.address[0]}:{self.address[1]}")

    def receive(self, timeout: float | None = None) -> Packet:
        """Receive the next valid packet from this device.

        This is used by incremental Stream mode after STREAM_START has been
        acknowledged. Foreign peers and malformed datagrams are ignored.
        """
        previous = self.sock.gettimeout()
        if self._pending:
            return self._pending.popleft()
        if timeout is not None:
            self.sock.settimeout(timeout)
        try:
            while True:
                raw, peer = self.sock.recvfrom(2048)
                if peer != self.address:
                    continue
                try:
                    packet = Packet.decode(raw)
                except ProtocolError:
                    continue
                if packet.session == self.session:
                    return packet
        finally:
            self.sock.settimeout(previous)
