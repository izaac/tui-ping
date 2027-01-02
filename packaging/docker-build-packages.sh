#!/bin/bash
# Runs inside Ubuntu 20.04 (glibc 2.31) from packaging/build-linux-packages.sh.
# Installs Alire and its GNAT toolchain, builds bin/tui_ping --release, verifies
# the static libgnat linkage, then builds deb, rpm, Slackware tgz, tarball and
# AppImage.
set -euxo pipefail

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
   ca-certificates curl unzip build-essential git xz-utils file \
   dpkg-dev rpm ruby ruby-dev desktop-file-utils

# alr 2.1.1 needs GLIBC_2.34 and cannot run on Ubuntu 20.04; 2.0.2 needs
# only GLIBC_2.28.
ALR_VERSION=2.0.2
ALR_SHA256=579de127341a1a684e07410b8b7a15ea7c2b39c47fd1a21179202203afe4be23
curl -fsSL \
   "https://github.com/alire-project/alire/releases/download/v${ALR_VERSION}/alr-${ALR_VERSION}-bin-x86_64-linux.zip" \
   -o /tmp/alr.zip
printf '%s  %s\n' "$ALR_SHA256" /tmp/alr.zip > /tmp/alr.zip.sha256
sha256sum -c /tmp/alr.zip.sha256
unzip -q /tmp/alr.zip -d /tmp/alr-dist
install -m 755 /tmp/alr-dist/bin/alr /usr/local/bin/alr
alr -n toolchain --select gnat_native gprbuild

cd /work/tui-ping
alr -n build --release

if ldd bin/tui_ping | grep -q libgnat; then
   echo "libgnat is dynamically linked" >&2
   exit 1
fi
echo "glibc symbol versions used (max):"
objdump -T bin/tui_ping | grep -oE 'GLIBC_[0-9.]+' | sort -uV | tail -n 5

# Pinned AppImageKit tooling. The URLs are the "continuous" release assets, so
# the sha256 check below fails loudly if upstream rebuilds them.
mkdir -p /tmp/appimage-tools
curl -fsSL -o /tmp/appimage-tools/appimagetool-x86_64.AppImage \
   https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
curl -fsSL -o /tmp/appimage-tools/runtime-x86_64 \
   https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64
cat > /tmp/appimage-tools/SHA256SUMS <<'EOF'
e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03  appimagetool-x86_64.AppImage
617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46  runtime-x86_64
EOF
(cd /tmp/appimage-tools && sha256sum -c SHA256SUMS)
chmod +x /tmp/appimage-tools/appimagetool-x86_64.AppImage
export APPIMAGETOOL=/tmp/appimage-tools/appimagetool-x86_64.AppImage
export APPIMAGE_RUNTIME=/tmp/appimage-tools/runtime-x86_64

gem install fpm -v 1.18.0 --no-document
chmod +x packaging/package.sh
version=$(sed -n 's/^version = "\([0-9.]*\).*"/\1/p' alire.toml)
for fmt in deb rpm slackware tarball appimage; do
   sh packaging/package.sh "$version" amd64 "$fmt"
done

if [ -n "${OWNER:-}" ]; then
   chown -R "$OWNER" /work/tui-ping
fi
