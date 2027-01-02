#!/usr/bin/env python3
"""Deterministic regression driver for tests/interactive/src/pty_bridge.c."""

from __future__ import annotations

import contextlib
import os
import select
import signal
import subprocess  # nosec B404
import sys
import time
from typing import TYPE_CHECKING, Final

if TYPE_CHECKING:
    from collections.abc import Sequence
    from typing import IO

TIMEOUT_SECONDS: Final = 10.0
READ_SIZE: Final = 4096
EXIT_STATUS_ERROR: Final = 7
EXIT_STATUS_MISSING: Final = 127
EXIT_STATUS_SIGNAL: Final = 143
EXIT_STATUS_EOF: Final = 137
USAGE: Final = "usage: test_pty_bridge.py [--valgrind] <pty_bridge>"
VALGRIND_PREFIX: Final[tuple[str, ...]] = (
    "valgrind",
    "--quiet",
    "--error-exitcode=99",
    "--leak-check=full",
    "--errors-for-leak-kinds=definite,indirect",
    "--show-leak-kinds=definite,indirect",
    "--child-silent-after-fork=yes",
)


class DriverFailureError(RuntimeError):
    """Raised when a pty bridge regression check fails."""


def check(condition: bool, message: str) -> None:
    """Raise DriverFailureError when a test condition does not hold."""
    if not condition:
        raise DriverFailureError(message)


def parse_driver_args(argv: Sequence[str]) -> tuple[list[str], str] | None:
    """Parse driver arguments into (command prefix, bridge path)."""
    args = list(argv)
    if not args:
        return None
    prefix: list[str] = []
    if args[0] == "--valgrind":
        prefix = list(VALGRIND_PREFIX)
        args = args[1:]
    if len(args) != 1:
        return None
    return prefix, args[0]


class Bridge:
    """Thin launcher for the compiled pty_bridge test binary."""

    def __init__(self, prefix: Sequence[str], binary: str) -> None:
        """Store the command prefix and binary path."""
        self.cmd = [*prefix, binary]

    def popen(self, args: Sequence[str]) -> subprocess.Popen[bytes]:
        """Spawn the bridge with extra arguments and captured pipes."""
        return subprocess.Popen(  # nosec B603
            [*self.cmd, *args],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )


def _streams(proc: subprocess.Popen[bytes]) -> tuple[IO[bytes], IO[bytes], IO[bytes]]:
    """Return non-null stdin/stdout/stderr streams for a bridge process."""
    if proc.stdin is None or proc.stdout is None or proc.stderr is None:
        msg = "bridge process pipes are not available"
        raise DriverFailureError(msg)
    return proc.stdin, proc.stdout, proc.stderr


def _close_streams(proc: subprocess.Popen[bytes]) -> None:
    """Close all open process streams, ignoring already-closed handles."""
    for stream in (proc.stdin, proc.stdout, proc.stderr):
        if stream is not None:
            with contextlib.suppress(OSError):
                stream.close()


def finish(
    proc: subprocess.Popen[bytes],
    timeout: float = TIMEOUT_SECONDS,
) -> tuple[int, bytes, bytes]:
    """Wait for bridge exit and return (rc, stdout, stderr)."""
    _, stdout, stderr = _streams(proc)
    try:
        rc = proc.wait(timeout=timeout)
    except subprocess.TimeoutExpired as error:
        proc.kill()
        proc.wait(timeout=timeout)
        msg = "pty_bridge timed out"
        raise DriverFailureError(msg) from error
    out = stdout.read()
    err = stderr.read()
    _close_streams(proc)
    return rc, out, err


def read_until(
    stream: IO[bytes],
    need: bytes,
    timeout: float = TIMEOUT_SECONDS,
) -> bytes:
    """Read from stream until need appears or the deadline expires."""
    deadline = time.monotonic() + timeout
    data = b""
    while need not in data:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            msg = "timed out waiting for " + repr(need)
            raise DriverFailureError(msg)
        ready, _, _ = select.select([stream], [], [], remaining)
        if not ready:
            continue
        chunk = os.read(stream.fileno(), READ_SIZE)
        if not chunk:
            break
        data += chunk
    return data


def cleanup(proc: subprocess.Popen[bytes]) -> None:
    """Kill a surviving bridge and close its streams."""
    if proc.poll() is None:
        proc.kill()
        proc.wait(timeout=TIMEOUT_SECONDS)
    _close_streams(proc)


def test_exit_status(bridge: Bridge) -> None:
    """Verify the bridge forwards a child's nonzero exit status."""
    proc = bridge.popen(["/bin/sh", "-c", "printf 'bridge-ok\\n'; exit 7"])
    try:
        rc, out, err = finish(proc)
    finally:
        cleanup(proc)
    check(rc == EXIT_STATUS_ERROR, f"exit status: {(rc, out, err)!r}")
    check(b"bridge-ok" in out, f"missing bridge stdout: {(out, err)!r}")


def test_missing_program(bridge: Bridge) -> None:
    """Verify a missing child program maps to exit status 127."""
    proc = bridge.popen(["/definitely/not/a/program"])
    try:
        rc, out, err = finish(proc)
    finally:
        cleanup(proc)
    check(rc == EXIT_STATUS_MISSING, f"missing program status: {(rc, out, err)!r}")


def test_signal_teardown(bridge: Bridge) -> None:
    """Verify SIGTERM tears the bridge down with status 143."""
    proc = bridge.popen(["/bin/sh", "-c", "printf ready; exec sleep 30"])
    try:
        _, stdout, _ = _streams(proc)
        out = read_until(stdout, b"ready")
        check(b"ready" in out, f"missing ready marker: {out!r}")
        proc.send_signal(signal.SIGTERM)
        rc = proc.wait(timeout=TIMEOUT_SECONDS)
        check(rc == EXIT_STATUS_SIGNAL, f"signal status: {rc!r}")
    finally:
        cleanup(proc)


def test_stdin_eof_teardown(bridge: Bridge) -> None:
    """Verify closing stdin tears the bridge down with status 137."""
    proc = bridge.popen(["/bin/sh", "-c", "printf before; exec sleep 30"])
    try:
        stdin, stdout, _ = _streams(proc)
        out = read_until(stdout, b"before")
        check(b"before" in out, f"missing before marker: {out!r}")
        stdin.close()
        rc = proc.wait(timeout=TIMEOUT_SECONDS)
        check(rc == EXIT_STATUS_EOF, f"stdin EOF status: {rc!r}")
    finally:
        cleanup(proc)


def main(argv: Sequence[str] | None = None) -> int:
    """Run the pty bridge regression suite."""
    args = list(sys.argv[1:] if argv is None else argv)
    parsed = parse_driver_args(args)
    if parsed is None:
        print(USAGE, file=sys.stderr)
        return 2
    prefix, binary = parsed
    bridge = Bridge(prefix, binary)
    test_exit_status(bridge)
    test_missing_program(bridge)
    test_signal_teardown(bridge)
    test_stdin_eof_teardown(bridge)
    label = "test_pty_bridge (valgrind)" if prefix else "test_pty_bridge"
    print(f"{label}: ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
