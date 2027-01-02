# Distribution pipeline for tui-ping

Status (2026-12-31, current release 0.2.3): the packaging script, pty smoke, package-install CI, APT
repo script, AppImage packaging, and release/APT workflows are in place. Linux packages are built in
an Ubuntu 20.04 container (glibc 2.31 floor, shared with tui-du) by
`packaging/build-linux-packages.sh`; the AppImage is smoke-run on ubuntu-latest in the Packages
workflow (`appimage-smoke` job). Deb, rpm, Slackware tgz, tarball and AppImage packages plus the
macOS tarball are attached to releases with `SHA256SUMS`; `package.sh` is idempotent and native (no
Ruby/fpm), rpm metadata carries License MIT, Group net and Requires glibc, and `apt-repo.sh` builds
a GPG-signed repo verified with gpg. The Nix flake builds on macOS via gnat + gprbuild (nixpkgs Ada
pattern, no alr in the sandbox). The APT workflow is `workflow_dispatch` only; still to do are the
first gh-pages deploy (needs the `APT_GPG_KEY` secret and Pages enabled) and arm64 builds.

Decisions: static libgnat on Linux is the default (ldd shows only glibc); Flatpak is a non-goal (a
TUI in its sandbox has no controlling tty).

## Build once, package many

1. CI matrix {x86_64, aarch64} on Linux runners plus native macOS runners.
2. Toolchain from Alire (gnat_native + gprbuild) on the runner.
3. Static link on Linux: `alr build --release`; `ldd bin/tui_ping` must not list libgnat/libgnarl
   (nix gnat yields this automatically; fallback `gprbuild -P tui_ping.gpr -static`). macOS stays
   dynamic.
4. Smoke the binary under the pty harness before packaging (`alr test`).
5. Package from a staged tree (usr/bin/tui_ping, usr/share/doc/tui-ping/, LICENSE, README, parity
   and distribution docs, and usr/share/man/man1/tui-ping.1), per format. For `appimage` the staged
   tree becomes the AppDir and gains AppRun, a desktop entry and icons.

## Formats

| Target            | Tool                     | Notes                                                                               |
| ----------------- | ------------------------ | ----------------------------------------------------------------------------------- |
| Debian/Ubuntu     | dpkg-deb                 | Package tui-ping, Version, Architecture amd64/arm64, Depends libc6. Tested on plex. |
| RHEL/Fedora/Rocky | rpmbuild (pinned Nix)    | Same staged tree; Requires glibc; License MIT, Group net. Tested on plex.           |
| Slackware         | tar + install/slack-desc | Script packs .tgz with tar; installpkg in CI. Tested on plex.                       |
| Tarball           | tar.gz                   | usr/ tree only. Tested on plex.                                                     |
| AppImage          | appimagetool             | Linux x86_64 only; AppDir with AppRun, desktop entry and icons. Smoke-run in CI.    |
| Arch (optional)   | makepkg PKGBUILD         | Easy add later.                                                                     |
| Nix               | flake packages.default   | gnat + gprbuild, generated alr config projects; builds on macOS, CI on Linux.       |

Every format includes the man page at `usr/share/man/man1/tui-ping.1` (Nix installs and compresses
it to `$out/share/man/man1/tui-ping.1.gz`), so `man tui-ping` works after install.

## AppImage (Linux x86_64)

`packaging/package.sh <version> amd64 appimage` stages the same tree as an AppDir and runs
appimagetool, writing `tui-ping-<version>-x86_64.AppImage` to the repo root. AppImage is x86_64
only; the script exits 2 on any other arch. The AppDir contains:

- `usr/bin/tui_ping`
- `usr/share/doc/tui-ping/` (README, LICENSE-MIT, parity and distribution docs) and
  `usr/share/man/man1/tui-ping.1`
- `usr/share/applications/tui-ping.desktop` and `usr/share/icons/hicolor/256x256/apps/tui-ping.png`
- AppDir root: `AppRun`, `tui-ping.desktop`, `tui-ping.png` (256x256) and `.DirIcon`

`AppRun` resolves its own directory and execs `usr/bin/tui_ping`. The desktop entry uses
`Exec=tui_ping`, `Icon=tui-ping`, `Terminal=true` and `Categories=Network;`, so a desktop launcher
opens a terminal. The stage directory is removed after packaging.

Environment variables: `APPIMAGETOOL` selects the tool (default `appimagetool` from `PATH`);
`APPIMAGE_RUNTIME` is optional and, when set, is passed as `--runtime-file` to embed a pinned type2
runtime. When the tool file has the AppImage magic (`AI` at offset 8) the script invokes it with
`--appimage-extract-and-run --no-appstream`, so an appimagetool AppImage runs without FUSE or a
native glibc match. Native binaries and stub scripts (no AppImage magic) are called directly with
`--no-appstream`. `desktop-file-validate` runs when available.

Pinning: packaging scripts are thin wrappers around the shared implementation in the sibling
`../tui-support/packaging/` checkout; app-specific names, aliases, docs, desktop/slack text, icons,
man page and smoke checks stay here (`packaging/app.conf`). Shared packaging pins (Ubuntu 20.04
digest, Alire 2.0.2 version/SHA-256, AppImage tool/runtime continuous URLs and SHA-256 digests) live
once in `../tui-support/packaging/pins.sh` and are documented in
[`tui-support/docs/development.md`](https://github.com/izaac/tui-support/blob/v0.1.3/docs/development.md#packaging-and-distribution-notes).
Packaging is native and uses no Ruby or fpm: `dpkg-deb` builds the deb, `rpmbuild` from the pinned
nixpkgs revision in `../tui-support/tools/pins.sh` builds the rpm, `tar` builds Slackware/tarball,
and pinned `appimagetool` builds the AppImage. The host `build-linux-packages.sh` requires Nix and
mounts `/nix/store` read-only plus the pinned `RPMBUILD` binary into the Ubuntu 20.04 container
alongside the sibling `tui` and `tui-support` checkouts at `/work/`. The shared
`docker-build-packages.sh` downloads the AppImage tooling into `/tmp/appimage-tools`, verifies
sha256, exports `APPIMAGETOOL` and `APPIMAGE_RUNTIME`, then runs
`packaging/package.sh "$version" amd64 appimage`. Upstream continuous assets fail the sha256 check
loudly if rebuilt; update URL, version note and hash together in `tui-support/packaging/pins.sh`.
The runtime is passed through `APPIMAGE_RUNTIME` so the build does not download it again or use a
moving runtime.

glibc floor: the deb, rpm, Slackware tgz, tarball and AppImage are all built inside that Ubuntu
20.04 container (glibc 2.31), matching tui-du, so they run on Slackware 15.0 (glibc 2.33) and newer.
The Packages and Release workflows both call `packaging/build-linux-packages.sh` on ubuntu-latest
(docker) instead of building natively on the runner; APT uses the same script.

FUSE: AppImages normally mount through FUSE. Where FUSE is unavailable (containers, some distros,
NixOS), run `./tui-ping-<version>-x86_64.AppImage --appimage-extract-and-run <host>` or use
`appimage-run` on NixOS. On NixOS a generic dynamically linked AppImage fails direct execution with
a stub-ld error, so use `appimage-run` or `--appimage-extract-and-run` inside an FHS sandbox.
`--appimage-extract` unpacks `squashfs-root/` without FUSE.

Release assets: `SHA256SUMS` includes `tui-ping-*.AppImage`; the release workflow uploads
`tui-ping/tui-ping-*.AppImage`, and the Packages workflow uploads it as an artifact and runs
`appimage-smoke` on `ubuntu-latest`: `--appimage-extract-and-run --version`, `--help` (no live
ping), and an extraction check for AppRun, the binary, desktop entry, man page and icon.

## Tested pipeline pieces

- `packaging/app.conf`: per-app metadata (package and binary names, section, summaries, desktop and
  slackware text, smoke command and checks) consumed by the shared support scripts.
- `packaging/package.sh`: thin wrapper sourcing `../tui-support/packaging/package.sh`; native
  deb/rpm/slackware/tarball/appimage packaging (idempotent outputs, rpm spec metadata and install
  paths, AppImage staging adds AppRun, desktop entry and icons).
- `packaging/icons/tui-ping.png`: 256x256 PNG used for the AppDir icon, `.DirIcon` and hicolor
  theme.
- `packaging/smoke-pty.sh`: thin wrapper sourcing the shared pty smoke plumbing and app.conf hooks;
  runs installed /usr/bin/tui_ping under script(1), strips ANSI cells, asserts header and braille
  bytes, quits on q.
- `packaging/build-linux-packages.sh` + `packaging/docker-build-packages.sh`: thin wrappers around
  the shared support scripts that run the Linux build and native packaging in the pinned Ubuntu
  20.04 container with Alire 2.0.2 (SHA-256 verified), pinned nixpkgs `rpmbuild` mounted from
  `/nix/store` and the pinned AppImage toolkit; no Ruby/fpm or distro rpm package, mounting the
  sibling `tui` and `tui-support` checkouts and chowning outputs back to the runner user; used by
  Packages, Release and APT.
- `.github/workflows/packages.yml`: builds packages (including the AppImage) through
  `packaging/build-linux-packages.sh` in the pinned Ubuntu 20.04 container, then installs and
  pty-smokes them in debian:stable, ubuntu:24.04, rockylinux:9 and aclemons/slackware:current
  containers pinned by OCI index digest (resolved 2027-01-01 in the workflow matrix / container
  images). Smoke jobs install only the built package (`dpkg -i` or `rpm -i`; `installpkg` on
  Slackware) with no apt/dnf package installs and inject
  `../tui-support/packaging/smoke-ping-stub.sh` as an executable `ping` on PATH, so the pty smoke
  validates the installed binary, header, stats, braille graph and q exit without `iputils-ping`;
  host pty tests keep the real ping. The Slackware job always checks `tui_ping --version` runs, then
  runs the same stubbed pty smoke. `appimage-smoke` runs the AppImage with
  `--appimage-extract-and-run` on ubuntu-latest (no FUSE, no live ping).
- `packaging/apt-repo.sh` (thin wrapper around shared support script) + `.github/workflows/apt.yml`:
  signed static APT repo (dpkg-scanpackages + apt-ftparchive + gpg clearsign), published to gh-pages
  when the workflow is run manually (`workflow_dispatch` only). Needs repo secret APT_GPG_KEY
  (armored private key), optional APT_GPG_KEY_ID; enable Pages for gh-pages.

## APT repo (free via GitHub Pages)

1. Add repo secret APT_GPG_KEY (a dedicated signing key, not the YubiKey).

2. Run the APT Repo workflow manually (`workflow_dispatch` only); it pushes the repo to the gh-pages
   branch.

3. Enable Pages for gh-pages (<https://izaac.github.io/tui-ping>).

4. Users:

       sudo install -Dm644 key.asc /etc/apt/keyrings/tui-ping.asc
       echo 'deb [signed-by=/etc/apt/keyrings/tui-ping.asc] https://izaac.github.io/tui-ping stable main' | sudo tee /etc/apt/sources.list.d/tui-ping.list
       sudo apt update && sudo apt install tui-ping

Cloudsmith free tier is a zero-ops fallback.

## Nix

tui-ping has flake.nix (packages.default + devShell); nixos-config consumes it as a flake
input/overlay (replacing gping). Its `flake.lock` pins nixpkgs to
`cdaea047fcab9e534ffff5011e32872ec500665d`, unified with `tui-du`, `tui-top` and the support
`tools/pins.sh` revision. Later submit to nixpkgs once stable.

## Release flow

- Tag `vX.Y.Z` matching alire.toml version.
- release.yml: build static binaries, package (including the x86_64 AppImage), checksums, GitHub
  Release assets. Optional later: COPR for RPM, Alire index entries, Arch.

## Security and hygiene

- Packages contain only the binary, docs, and license; no build artifacts.
- Publish checksums with every asset. Do not run untrusted PR artifacts.
- Dependabot (`github-actions`, weekly grouped) and `dependency-review.yml` run without secrets;
  Dependency Graph and Dependabot security updates are enabled on all five suite repositories.
- Version comes from one source: alire.toml; workflows and packaging scripts read it, and tests read
  the generated crate config. README, man page and parity docs are updated on release.
