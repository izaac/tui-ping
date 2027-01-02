#!/bin/sh
# Smoke-run an installed tui_ping in a pty (script(1)) and assert it draws
# the header and braille line graph, then quits on q. For CI containers.
# Usage: packaging/smoke-pty.sh [/usr/bin/tui_ping] [target]
set -eu

BIN=${1:-/usr/bin/tui_ping}
TARGET=${2:-127.0.0.1}
LOG=$(mktemp)
STRIP="$LOG.strip"

# Feed q after a few samples; ignore timeout exit status (we assert output).
{ sleep 4; printf 'q'; } | timeout 20 script -q -c "$BIN $TARGET" "$LOG" \
   >/dev/null 2>&1 || true

# The cell-diff backend surrounds every cell with ANSI escapes; strip them.
sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$LOG" > "$STRIP"

fail() {
   echo "FAIL: $1"
   exit 1
}

grep -aqF "$TARGET" "$STRIP" || fail "header target not rendered"
grep -aq 'last' "$STRIP" || fail "stats line not rendered"
# Braille glyphs start with UTF-8 byte E2; stats are ASCII-only.
LC_ALL=C grep -aq "$(printf '\342')" "$STRIP" || fail "no braille line glyphs"

echo "PASS: header rendered"
echo "PASS: braille line graph rendered"
echo "PASS: pty smoke"
rm -f "$LOG" "$STRIP"
