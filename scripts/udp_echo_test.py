#!/usr/bin/env python3
import os, socket, sys, time
host = sys.argv[1] if len(sys.argv)>1 else "192.168.7.2"
payload = b"A7LA-RGMII-ECHO-" + os.urandom(32)
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.settimeout(0.5)
for attempt in range(10):
    s.sendto(payload, (host, 47000))
    try:
        data, peer = s.recvfrom(2048)
        if peer[0] == host and data == payload:
            print(f"echo ok: {len(data)} bytes from {peer[0]}:{peer[1]}")
            raise SystemExit(0)
        print("unexpected response", peer, data.hex())
    except socket.timeout:
        time.sleep(0.2)
print("no valid echo response", file=sys.stderr)
raise SystemExit(1)
