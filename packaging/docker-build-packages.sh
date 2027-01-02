#!/bin/bash
# Runs inside the pinned Ubuntu 20.04 container; delegates to the shared
# tui-support implementation.
set -euxo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SUPPORT=${TUI_SUPPORT_DIR:-$ROOT/../tui-support}
# shellcheck disable=SC1091
. "$ROOT/packaging/app.conf"
# shellcheck disable=SC1091
. "$SUPPORT/packaging/docker-build-packages.sh"
