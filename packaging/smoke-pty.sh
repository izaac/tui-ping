#!/bin/sh
# Smoke-run an installed tui_ping in a pty; shared plumbing and checks in
# tui-support. Usage: packaging/smoke-pty.sh [/usr/bin/tui_ping] [target]
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
if [ -f "$ROOT/packaging/app.conf" ]; then
   CONF="$ROOT/packaging/app.conf"
   SUPPORT=${TUI_SUPPORT_DIR:-$ROOT/../tui-support}
elif [ -f "$SCRIPT_DIR/app.conf" ]; then
   # Downloaded CI smoke artifact: wrapper and app.conf sit next to each other.
   CONF="$SCRIPT_DIR/app.conf"
   SUPPORT=${TUI_SUPPORT_DIR:-$SCRIPT_DIR/../tui-support}
else
   echo "missing packaging/app.conf" >&2
   exit 1
fi
[ -f "$SUPPORT/packaging/smoke-pty.sh" ] || {
   echo "missing tui-support smoke-pty script under $SUPPORT" >&2
   exit 1
}
# shellcheck disable=SC1091
. "$CONF"
# shellcheck disable=SC1091
. "$SUPPORT/packaging/smoke-pty.sh"
