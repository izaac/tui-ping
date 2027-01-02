#!/bin/sh
# Build Linux packages in the pinned Ubuntu 20.04 container using shared
# implementation in tui-support. Usage: packaging/build-linux-packages.sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SUPPORT=${TUI_SUPPORT_DIR:-$ROOT/../tui-support}
[ -f "$SUPPORT/packaging/build-linux-packages.sh" ] || {
   echo "missing tui-support packaging script under $SUPPORT" >&2
   exit 1
}
# shellcheck disable=SC1091
. "$ROOT/packaging/app.conf"
# shellcheck disable=SC1091
. "$SUPPORT/packaging/build-linux-packages.sh"
