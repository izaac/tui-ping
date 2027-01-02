#!/usr/bin/env python3
"""Deterministic regression driver for tests/interactive/src/pty_bridge.c."""

import os
import select
import signal
import subprocess
import sys
import time


class Bridge:
    def __init__(self, prefix, binary):
        self.cmd = list(prefix) + [binary]

    def popen(self, args):
        return subprocess.Popen(
            self.cmd + args,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )


def finish(proc, timeout=10.0):
    try:
        rc = proc.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=timeout)
        raise AssertionError("pty_bridge timed out")
    out = proc.stdout.read()
    err = proc.stderr.read()
    proc.stdin.close()
    proc.stdout.close()
    proc.stderr.close()
    return rc, out, err


def read_until(stream, need, timeout=10.0):
    deadline = time.monotonic() + timeout
    data = b""
    while need not in data:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise AssertionError("timed out waiting for " + repr(need))
        ready, _, _ = select.select([stream], [], [], remaining)
        if not ready:
            continue
        chunk = os.read(stream.fileno(), 4096)
        if not chunk:
            break
        data += chunk
    return data


def cleanup(proc):
    if proc.poll() is None:
        proc.kill()
        proc.wait(timeout=10)
    for stream in (proc.stdin, proc.stdout, proc.stderr):
        if stream is not None:
            try:
                stream.close()
            except OSError:
                pass


def test_exit_status(bridge):
    proc = bridge.popen(
        ["/bin/sh", "-c", "printf 'bridge-ok\\n'; exit 7"]
    )
    try:
        rc, out, err = finish(proc)
    finally:
        cleanup(proc)
    assert rc == 7, (rc, out, err)
    assert b"bridge-ok" in out, (out, err)


def test_missing_program(bridge):
    proc = bridge.popen(["/definitely/not/a/program"])
    try:
        rc, out, err = finish(proc)
    finally:
        cleanup(proc)
    assert rc == 127, (rc, out, err)


def test_signal_teardown(bridge):
    proc = bridge.popen(
        ["/bin/sh", "-c", "printf ready; exec sleep 30"]
    )
    try:
        out = read_until(proc.stdout, b"ready")
        assert b"ready" in out, out
        proc.send_signal(signal.SIGTERM)
        rc = proc.wait(timeout=10)
        assert rc == 143, rc
    finally:
        cleanup(proc)


def test_stdin_eof_teardown(bridge):
    proc = bridge.popen(
        ["/bin/sh", "-c", "printf before; exec sleep 30"]
    )
    try:
        out = read_until(proc.stdout, b"before")
        assert b"before" in out, out
        proc.stdin.close()
        rc = proc.wait(timeout=10)
        assert rc == 137, rc
    finally:
        cleanup(proc)


def main():
    args = sys.argv[1:]
    if not args:
        print("usage: test_pty_bridge.py [--valgrind] <pty_bridge>", file=sys.stderr)
        return 2
    prefix = []
    if args[0] == "--valgrind":
        prefix = [
            "valgrind",
            "--quiet",
            "--error-exitcode=99",
            "--leak-check=full",
            "--errors-for-leak-kinds=definite,indirect",
            "--show-leak-kinds=definite,indirect",
            "--child-silent-after-fork=yes",
        ]
        args = args[1:]
    if len(args) != 1:
        print("usage: test_pty_bridge.py [--valgrind] <pty_bridge>", file=sys.stderr)
        return 2
    bridge = Bridge(prefix, args[0])
    test_exit_status(bridge)
    test_missing_program(bridge)
    test_signal_teardown(bridge)
    test_stdin_eof_teardown(bridge)
    label = "test_pty_bridge (valgrind)" if prefix else "test_pty_bridge"
    print(label + ": ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
