#!/bin/sh
# Stage and package tui_ping from an already-built bin/tui_ping.
# Usage: packaging/package.sh <version> <arch> <deb|rpm|slackware|tarball|appimage>
# Tools: dpkg-deb for deb, fpm for rpm, tar for slackware/tarball,
# appimagetool for appimage (set APPIMAGETOOL to its path; optional
# APPIMAGE_RUNTIME points at a pinned type2 runtime for --runtime-file).
set -eu

VERSION=${1:?version required}
ARCH=${2:?arch required}
FORMAT=${3:?format required: deb, rpm, slackware, tarball, appimage}

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BIN="$ROOT/bin/tui_ping"
STAGE="$ROOT/packaging/.stage"
ICON="$ROOT/packaging/icons/tui-ping.png"
trap 'rm -rf "$STAGE"' EXIT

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
   appimage)
      if [ "$ARCH" != amd64 ]; then
         echo "appimage format supports x86_64 only (got $ARCH)" >&2
         exit 2
      fi
      [ -f "$ICON" ] || { echo "missing icon $ICON" >&2; exit 1; }
      TOOL=${APPIMAGETOOL:-appimagetool}
      tool=$(command -v "$TOOL" 2>/dev/null || true)
      [ -n "$tool" ] || {
         echo "appimagetool not found: $TOOL (set APPIMAGETOOL)" >&2
         exit 1
      }
      if [ -n "${APPIMAGE_RUNTIME:-}" ] && [ ! -f "$APPIMAGE_RUNTIME" ]; then
         echo "APPIMAGE_RUNTIME not found: $APPIMAGE_RUNTIME" >&2
         exit 1
      fi
      OUT="$ROOT/tui-ping-${VERSION}-x86_64.AppImage"
      # AppDir root: icon, .DirIcon, desktop entry and AppRun next to usr/.
      cp "$ICON" "$STAGE/tui-ping.png"
      cp "$ICON" "$STAGE/.DirIcon"
      chmod 644 "$STAGE/tui-ping.png" "$STAGE/.DirIcon"
      mkdir -p "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/icons/hicolor/256x256/apps"
      cp "$ICON" "$STAGE/usr/share/icons/hicolor/256x256/apps/tui-ping.png"
      cat > "$STAGE/tui-ping.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=tui-ping
Comment=Terminal ping monitor with a braille latency graph
Exec=tui_ping
Icon=tui-ping
Terminal=true
Categories=Network;
EOF
      cp "$STAGE/tui-ping.desktop" "$STAGE/usr/share/applications/tui-ping.desktop"
      if command -v desktop-file-validate >/dev/null 2>&1; then
         desktop-file-validate "$STAGE/tui-ping.desktop"
      fi
      cat > "$STAGE/AppRun" <<'EOF'
#!/bin/sh
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec "$HERE/usr/bin/tui_ping" "$@"
EOF
      chmod 755 "$STAGE/AppRun"
      set -- "$STAGE" "$OUT"
      if [ -n "${APPIMAGE_RUNTIME:-}" ]; then
         set -- --runtime-file "$APPIMAGE_RUNTIME" "$@"
      fi
      set -- --no-appstream "$@"
      # An appimagetool AppImage cannot rely on FUSE in containers; run it
      # extracted. Native binaries (magic not "AI") are called directly.
      if [ "$(dd if="$tool" bs=1 skip=8 count=2 2>/dev/null)" = "AI" ]; then
         set -- --appimage-extract-and-run "$@"
      fi
      rm -f "$OUT"
      ARCH=x86_64 "$tool" "$@"
      [ -f "$OUT" ] || { echo "appimagetool did not create $OUT" >&2; exit 1; }
      ;;
   *)
      echo "unknown format: $FORMAT" >&2
      exit 2
      ;;
esac

rm -rf "$STAGE"
echo "packaged tui-ping $VERSION ($ARCH, $FORMAT)"
