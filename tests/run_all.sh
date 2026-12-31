#!/bin/sh
# Root test action: pure AUnit suite, then build tui_ping and drive it through
# a pty on loopback to prove the interactive path still works.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

# Compile the tui library with its validation profile so -gnata/-gnato/-gnatVa
# checks and contracts run in the library code exercised by these tests.
TUI_PROFILE=validation
export TUI_PROFILE

echo "== AUnit suite (tests) =="
alr -n -C "$ROOT/tests" run

echo "== Build subject (tui_ping) =="
alr -n -C "$ROOT" build --validation

echo "== Build pty driver (tests/interactive) =="
alr -n -C "$ROOT/tests/interactive" build

echo "== Pty integration (tui_ping 127.0.0.1) =="
"$ROOT/tests/interactive/bin/pty_driver" "$ROOT/bin/tui_ping" 127.0.0.1
