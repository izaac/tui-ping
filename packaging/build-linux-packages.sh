#!/bin/sh
# Build the release binary and Linux packages inside Ubuntu 20.04 so the
# resulting glibc floor (2.31) runs on older distros such as Slackware 15.0.
# Requires docker and a sibling tui checkout at ../tui (the Alire path pin).
# Usage: packaging/build-linux-packages.sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PARENT=$(CDPATH= cd -- "$ROOT/.." && pwd)

[ -d "$PARENT/tui" ] || {
   echo "missing sibling tui checkout at $PARENT/tui" >&2
   exit 1
}

OWNER=$(id -u):$(id -g)

# Pin the Ubuntu 20.04 base image digest (resolved 2026-12-31 with
# `skopeo inspect --override-os linux --override-arch amd64
# docker://docker.io/library/ubuntu:20.04`).
UBUNTU_IMAGE="ubuntu:20.04@sha256:8feb4d8ca5354def3d8fce243717141ce31e2c428701f6682bd2fafe15388214"

exec docker run --rm \
   -e OWNER="$OWNER" \
   -v "$PARENT/tui:/work/tui" \
   -v "$ROOT:/work/tui-ping" \
   -w /work/tui-ping \
   "$UBUNTU_IMAGE" \
   bash /work/tui-ping/packaging/docker-build-packages.sh
