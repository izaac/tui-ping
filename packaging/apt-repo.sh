#!/bin/sh
# Build a signed static APT repository using shared implementation in
# tui-support. Usage: packaging/apt-repo.sh <deb-dir> <out-dir>
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SUPPORT=${TUI_SUPPORT_DIR:-$ROOT/../tui-support}
[ -f "$SUPPORT/packaging/apt-repo.sh" ] || {
   echo "missing tui-support packaging script under $SUPPORT" >&2
   exit 1
}
# shellcheck disable=SC1091
. "$ROOT/packaging/app.conf"
# shellcheck disable=SC1091
. "$SUPPORT/packaging/apt-repo.sh"
