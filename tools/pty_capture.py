#!/usr/bin/env python3
"""Capture a TUI program running under a pseudo-terminal.

Spawns COMMAND on a fresh pty with a fixed window size, records raw ANSI
output for --seconds, then sends the quit key (q by default) and Ctrl-C and
drains what is left. Output goes to --out (or stdout). Use ansi_screen.py to
turn the capture into a readable screen grid.
"""
import argparse
import fcntl
import os
import pty
import resource
import select
import struct
import subprocess
import sys
import termios
import time


def read_vm_hwm_kb(pid):
    try:
        with open(f"/proc/{pid}/status", encoding="ascii") as status:
            for line in status:
                if line.startswith("VmHWM:"):
                    return int(line.split()[1])
    except (OSError, ValueError):
        return 0
    return 0


def capture(command, cols, rows, seconds, quit_key=b"q"):
    master, slave = pty.openpty()
    winsize = struct.pack("HHHH", rows, cols, 0, 0)
    fcntl.ioctl(slave, termios.TIOCSWINSZ, winsize)
    fcntl.ioctl(master, termios.TIOCSWINSZ, winsize)
    env = os.environ.copy()
    env.setdefault("TERM", "xterm-256color")
    proc = subprocess.Popen(
        command, stdin=slave, stdout=slave, stderr=slave, env=env,
        preexec_fn=os.setsid, close_fds=True,
    )
    os.close(slave)
    out = bytearray()
    peak_kb = 0
    deadline = time.time() + seconds
    while time.time() < deadline:
        peak_kb = max(peak_kb, read_vm_hwm_kb(proc.pid))
        ready, _, _ = select.select([master], [], [], 0.05)
        if ready:
            try:
                chunk = os.read(master, 65536)
            except OSError:
                break
            if not chunk:
                break
            out += chunk
        if proc.poll() is not None:
            break
    peak_kb = max(peak_kb, read_vm_hwm_kb(proc.pid))
    for key in (quit_key, b"\x03"):
        try:
            os.write(master, key)
        except OSError:
            break
        time.sleep(0.4)
        peak_kb = max(peak_kb, read_vm_hwm_kb(proc.pid))
        try:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                chunk = os.read(master, 65536)
                if chunk:
                    out += chunk
        except OSError:
            break
    try:
        proc.kill()
        proc.wait(timeout=2)
    except Exception:
        pass
    try:
        os.close(master)
    except OSError:
        pass
    return bytes(out), peak_kb


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--cols", type=int, default=80)
    parser.add_argument("--rows", type=int, default=24)
    parser.add_argument("--seconds", type=float, default=10.0)
    parser.add_argument("--out", default="-", help="raw output file, - for stdout")
    parser.add_argument("--quit-key", default="q")
    parser.add_argument("--stats", action="store_true",
                        help="print elapsed_ms and child peak RSS (maxrss_bytes) to stderr")
    parser.add_argument("command", nargs=argparse.REMAINDER,
                        help="command to run (prefix with --)")
    args = parser.parse_args()
    command = args.command
    if command and command[0] == "--":
        command = command[1:]
    if not command:
        parser.error("command required, e.g. -- gping 1.1.1.1")
    started = time.monotonic()
    raw, peak_kb = capture(command, args.cols, args.rows, args.seconds,
                           args.quit_key.encode())
    elapsed_ms = int((time.monotonic() - started) * 1000)
    if args.out == "-":
        sys.stdout.buffer.write(raw)
    else:
        with open(args.out, "wb") as fh:
            fh.write(raw)
    if args.stats:
        # Linux ru_maxrss through RUSAGE_CHILDREN includes the parent Python
        # RSS at fork time, so use the child's /proc VmHWM peak instead.
        # macOS ru_maxrss is bytes and is not polluted.
        if sys.platform == "darwin":
            maxrss = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
        else:
            maxrss = peak_kb * 1024
        print(f"capture_bytes={len(raw)} elapsed_ms={elapsed_ms} "
              f"maxrss_bytes={maxrss}", file=sys.stderr)
    else:
        print(f"captured {len(raw)} bytes at {args.cols}x{args.rows}",
              file=sys.stderr)


if __name__ == "__main__":
    main()
