#!/bin/sh
# Stage and package tui-ping using shared implementation in tui-support.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SUPPORT=${TUI_SUPPORT_DIR:-$ROOT/../tui-support}
[ -f "$SUPPORT/packaging/package.sh" ] || {
   echo "missing tui-support packaging script under $SUPPORT" >&2
   exit 1
}
# shellcheck disable=SC1091
. "$ROOT/packaging/app.conf"
# shellcheck disable=SC1091
. "$SUPPORT/packaging/package.sh"
