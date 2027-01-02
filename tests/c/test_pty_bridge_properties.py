#!/usr/bin/env python3
"""Deterministic Hypothesis property tests for pty bridge test helpers."""

from __future__ import annotations

import sys
from datetime import timedelta
from pathlib import Path
from typing import Final

from hypothesis import given, settings
from hypothesis import strategies as st

sys.dont_write_bytecode = True
HERE: Final = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import test_pty_bridge  # noqa: E402

MAX_EXAMPLES: Final = 40
DEADLINE: Final = timedelta(milliseconds=1000)
SETTINGS: Final = settings(
    max_examples=MAX_EXAMPLES,
    deadline=DEADLINE,
    derandomize=True,
)


class PropertyFailureError(RuntimeError):
    """Raised when a property check fails."""


def expect(condition: bool, message: str) -> None:
    """Raise PropertyFailureError when a property check fails."""
    if not condition:
        raise PropertyFailureError(message)


@SETTINGS
@given(binary=st.text(min_size=1, max_size=60))
def property_parse_plain_args(binary: str) -> None:
    """Parse a single non-valgrind argument with an empty prefix."""
    if binary == "--valgrind":
        expect(
            test_pty_bridge.parse_driver_args([binary]) is None,
            "bare --valgrind must be rejected",
        )
        return
    parsed = test_pty_bridge.parse_driver_args([binary])
    expect(
        parsed == ([], binary),
        f"single argument parsed incorrectly: {parsed!r}",
    )


@SETTINGS
@given(
    argv=st.lists(st.text(max_size=20), min_size=1, max_size=4),
    valgrind=st.booleans(),
)
def property_parse_driver_args_shape(
    argv: list[str],
    valgrind: bool,
) -> None:
    """Preserve the command prefix and binary when parsing driver args."""
    args = (["--valgrind"] if valgrind else []) + list(argv)
    has_flag = args[0] == "--valgrind"
    effective = args[1:] if has_flag else args
    parsed = test_pty_bridge.parse_driver_args(args)
    if len(effective) != 1:
        expect(parsed is None, f"expected rejection for {args!r}, got {parsed!r}")
        return
    expected_prefix = list(test_pty_bridge.VALGRIND_PREFIX) if has_flag else []
    expect(
        parsed == (expected_prefix, effective[0]),
        f"parsed incorrectly: {parsed!r} for {args!r}",
    )


@SETTINGS
@given(binary=st.text(min_size=1, max_size=40))
def property_bridge_command(binary: str) -> None:
    """Bridge command is the prefix followed by the binary path."""
    bridge = test_pty_bridge.Bridge([], binary)
    expect(bridge.cmd == [binary], f"unexpected bridge command: {bridge.cmd!r}")


PROPERTIES: Final = (
    property_parse_plain_args,
    property_parse_driver_args_shape,
    property_bridge_command,
)


def main() -> int:
    """Run every property test."""
    for prop in PROPERTIES:
        prop()
    print(f"PROPERTY PASS: {len(PROPERTIES)} properties")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
