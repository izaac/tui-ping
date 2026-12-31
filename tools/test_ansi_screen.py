#!/usr/bin/env python3
"""Deterministic checks for tools/ansi_screen.py (no terminal needed)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ansi_screen import render_screen  # noqa: E402

failures = 0


def check(name, actual, expected):
    global failures
    if actual == expected:
        print(f"PASS: {name}")
    else:
        failures += 1
        print(f"FAIL: {name}\n  actual:   {actual!r}\n  expected: {expected!r}")


def lines(screen):
    return screen[:-1].split("\n") if screen.endswith("\n") else screen.split("\n")


check("CUP overwrite", lines(render_screen(b"\x1b[2J\x1b[1;1Hhello\x1b[1;3HXX", 10, 2)),
      ["heXXo", ""])
check("CHA column", lines(render_screen(b"\x1b[2;1Habc\x1b[2;5Hdef", 10, 2)),
      ["", "abc def"])
check("VPA row keeps column", lines(render_screen(b"\x1b[3;1Htop\x1b[1d\x1b[1GLOW", 10, 3)),
      ["LOW", "", "top"])
check("CU+D and CUF", lines(render_screen(b"\x1b[1;1Ha\x1b[2Cb\x1b[1Bc", 10, 2)),
      ["a  b", "    c"])
check("EL to end", lines(render_screen(b"abcdef\x1b[3G\x1b[K", 10, 1)),
      ["ab"])
check("ED screen", lines(render_screen(b"abc\x1b[2J", 10, 1)),
      [""])
check("SGR ignored + braille", lines(render_screen(
    b"\x1b[32m" + "\u2821".encode() + b"\x1b[0m", 4, 1)),
      ["\u2821"])
check("DCH and ICH", lines(render_screen(b"abcdef\x1b[2G\x1b[2P", 10, 1)),
      ["adef"])
check("save/restore cursor", lines(render_screen(b"ab\x1b[sX\x1b[uY", 10, 1)),
      ["abY"])
check("CR LF", lines(render_screen(b"one\rtwo\r\nthree", 10, 2)),
      ["two", "three"])

if failures:
    print(f"RESULT: FAIL ({failures} failing)")
    sys.exit(1)
print("RESULT: PASS")
