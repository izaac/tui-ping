#!/bin/sh
# Stage and package tui_ping from an already-built bin/tui_ping.
# Usage: packaging/package.sh <version> <arch> <deb|rpm|slackware|tarball>
# Tools: dpkg-deb for deb, fpm for rpm, tar for slackware/tarball.
set -eu

VERSION=${1:?version required}
ARCH=${2:?arch required}
FORMAT=${3:?format required: deb, rpm, slackware, tarball}

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BIN="$ROOT/bin/tui_ping"
STAGE="$ROOT/packaging/.stage"

[ -x "$BIN" ] || { echo "missing $BIN (run alr build first)" >&2; exit 1; }

# Map the machine arch to package names.
case "$ARCH" in
   amd64|arm64) ;;
   x86_64) ARCH=amd64 ;;
   aarch64) ARCH=arm64 ;;
   *) ;;
esac
# RPM uses the canonical architecture names, not Debian's.
case "$ARCH" in
   amd64) RPM_ARCH=x86_64 ;;
   arm64) RPM_ARCH=aarch64 ;;
   *) RPM_ARCH=$ARCH ;;
esac

rm -rf "$STAGE"
mkdir -p "$STAGE/usr/bin" "$STAGE/usr/share/doc/tui-ping" \
   "$STAGE/usr/share/man/man1"
cp "$BIN" "$STAGE/usr/bin/tui_ping"
chmod 755 "$STAGE/usr/bin/tui_ping"
cp "$ROOT/README.md" "$ROOT/LICENSE-MIT" "$STAGE/usr/share/doc/tui-ping/"
cp "$ROOT/docs/parity.md" "$ROOT/docs/distribution.md" \
   "$STAGE/usr/share/doc/tui-ping/"
cp "$ROOT/docs/tui-ping.1" "$STAGE/usr/share/man/man1/tui-ping.1"
chmod 644 "$STAGE/usr/share/man/man1/tui-ping.1"

case "$FORMAT" in
   deb)
      rm -f "$ROOT/tui-ping_${VERSION}_${ARCH}.deb"
      mkdir -p "$STAGE/DEBIAN"
      cat > "$STAGE/DEBIAN/control" <<EOF
Package: tui-ping
Version: $VERSION
Section: net
Priority: optional
Architecture: $ARCH
Depends: libc6
Maintainer: Izaac Zavaleta <izaac@linux.com>
Homepage: https://github.com/izaac/tui-ping
Description: Terminal ping monitor in Ada, built on the tui library.
 Shows live ping latency as a braille line graph with running stats.
EOF
      dpkg-deb --build --root-owner-group "$STAGE" \
         "$ROOT/tui-ping_${VERSION}_${ARCH}.deb"
      ;;
   rpm)
      rm -f "$ROOT"/tui-ping-*.rpm
      mkdir -p "$ROOT/dist"
      fpm -s dir -t rpm -n tui-ping -v "$VERSION" --architecture "$RPM_ARCH" \
         --maintainer "Izaac Zavaleta <izaac@linux.com>" \
         --url "https://github.com/izaac/tui-ping" \
         --license MIT --category net \
         --description "Terminal ping monitor in Ada, built on the tui library" \
         --depends glibc \
         -C "$STAGE" usr
      ;;
   slackware)
      rm -f "$ROOT/tui-ping-${VERSION}-${ARCH}-1.tgz"
      mkdir -p "$STAGE/install"
      cat > "$STAGE/install/slack-desc" <<'EOF'
tui-ping: tui-ping (terminal ping monitor in Ada)
tui-ping:
tui-ping: Live ping latency as a braille line graph with running stats,
tui-ping: built on the tui terminal UI library.
tui-ping:
tui-ping:
tui-ping:
tui-ping:
tui-ping:
tui-ping:
EOF
      (cd "$STAGE" && tar czf \
         "$ROOT/tui-ping-${VERSION}-${ARCH}-1.tgz" usr install)
      ;;
   tarball)
      rm -f "$ROOT/tui-ping-${VERSION}-${ARCH}.tar.gz"
      tar czf "$ROOT/tui-ping-${VERSION}-${ARCH}.tar.gz" -C "$STAGE" usr
      ;;
   *)
      echo "unknown format: $FORMAT" >&2
      exit 2
      ;;
esac

rm -rf "$STAGE"
echo "packaged tui-ping $VERSION ($ARCH, $FORMAT)"
