#!/usr/bin/env python3
"""Log in on a QEMU serial console (unix socket) and run commands.

    qemu-console.py SOCKET LOGFILE CMD...

Waits for "login:", logs in as root with the Kiln default password
("root", ad5x-data on a fresh data partition), runs each CMD and prints the
output. Trial debugging aid only.
"""
import socket
import sys
import time

sock_path, log_path, cmds = sys.argv[1], sys.argv[2], sys.argv[3:]
s = socket.socket(socket.AF_UNIX)
for _ in range(100):
    try:
        s.connect(sock_path)
        break
    except OSError:
        time.sleep(0.2)
s.settimeout(1)
buf = b""
log = open(log_path, "ab")


def read_until(token, timeout):
    global buf
    end = time.time() + timeout
    while time.time() < end:
        try:
            d = s.recv(4096)
        except socket.timeout:
            d = b""
        if d:
            buf += d
            log.write(d)
            log.flush()
            if token in buf:
                return True
    return False


def send(line):
    s.sendall(line.encode() + b"\n")


if not read_until(b"login:", 600):
    print("no login prompt")
    sys.exit(1)
time.sleep(5)
buf = b""
send("root")
read_until(b"assword", 20)
send("root")
time.sleep(3)
for c in cmds:
    buf = b""
    send(c + "; echo __DO''NE__")
    read_until(b"__DONE__\r\n", 120)
    print(buf.decode(errors="replace"))
