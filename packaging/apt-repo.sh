#!/bin/sh
# Build a signed static APT repository from built .deb files, ready to serve
# from GitHub Pages (gh-pages branch root). Tools: dpkg-dev (dpkg-scanpackages),
# apt (apt-ftparchive), gnupg.
# Usage: packaging/apt-repo.sh <deb-dir> <out-dir>
# Env: GPG_KEY_ID (required, key id/email used to sign Release).
set -eu

DEB_DIR=${1:?deb directory required}
OUT=${2:?output directory required}
: "${GPG_KEY_ID:?GPG_KEY_ID environment variable required}"

rm -rf "$OUT"
mkdir -p "$OUT/pool/main/t/tui-ping"
cp "$DEB_DIR"/tui-ping_*.deb "$OUT/pool/main/t/tui-ping/"

(
   cd "$OUT"
   for arch in amd64 arm64; do
      mkdir -p "dists/stable/main/binary-$arch"
      dpkg-scanpackages --arch "$arch" pool \
         > "dists/stable/main/binary-$arch/Packages" 2>/dev/null || true
      gzip -9 -k -f "dists/stable/main/binary-$arch/Packages"
   done
   apt-ftparchive release dists/stable > dists/stable/Release
   gpg --batch --yes --local-user "$GPG_KEY_ID" --clearsign \
      -o dists/stable/InRelease dists/stable/Release
   gpg --batch --yes --local-user "$GPG_KEY_ID" -abs \
      -o dists/stable/Release.gpg dists/stable/Release
   gpg --batch --yes --local-user "$GPG_KEY_ID" --armor --export "$GPG_KEY_ID" \
      > key.asc
)

echo "APT repo built in $OUT"
echo "User setup (after pages deploy):"
echo "  sudo install -Dm644 key.asc /etc/apt/keyrings/tui-ping.asc"
echo "  echo 'deb [signed-by=/etc/apt/keyrings/tui-ping.asc] https://izaac.github.io/tui-ping stable main' | sudo tee /etc/apt/sources.list.d/tui-ping.list"
echo "  sudo apt update && sudo apt install tui-ping"
