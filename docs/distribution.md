# Distribution pipeline for tui-ping

Status (2026-12-31): the packaging script, pty smoke, package-install CI, APT repo script, AppImage
packaging and draft release/apt workflows are in place. Linux packages are built in an Ubuntu 20.04
container (glibc 2.31 floor, shared with tui-du) by `packaging/build-linux-packages.sh`; the
AppImage is smoke-run on ubuntu-latest in the Packages workflow (`appimage-smoke` job). Deb, rpm,
slackware tgz and tarball build and package.sh is idempotent; rpm metadata carries License MIT and
Group net; apt-repo.sh builds a GPG-signed repo verified with gpg. The Nix flake builds on macOS via
gnat + gprbuild (nixpkgs Ada pattern, no alr in the sandbox). Still to do: a real tag release, first
gh-pages deploy (needs APT_GPG_KEY secret), and arm64 builds.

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
| RHEL/Fedora/Rocky | fpm -t rpm + rpmbuild    | Same staged tree; Requires glibc; License MIT, Group net. Tested on plex.           |
| Slackware         | tar + install/slack-desc | No fpm target; script packs .tgz, installpkg in CI. Tested on plex.                 |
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

Pinning: the packaging scripts are thin wrappers around the shared implementation in the sibling
`../tui-support/packaging/` checkout; app-specific names, aliases, docs, desktop/slack text and
smoke checks live in `packaging/app.conf`. The shared `docker-build-packages.sh` (run in the pinned
Ubuntu 20.04 container by the shared `build-linux-packages.sh`, which mounts the sibling `tui` and
`tui-support` checkouts at `/work/`, and used by Packages, Release and APT) downloads the tooling
into `/tmp/appimage-tools`, verifies sha256, exports `APPIMAGETOOL` and `APPIMAGE_RUNTIME`, then
runs `packaging/package.sh "$version" amd64 appimage`. All pins live once in
`../tui-support/packaging/pins.sh`:

- Ubuntu 20.04 base image:
  `ubuntu:20.04@sha256:8feb4d8ca5354def3d8fce243717141ce31e2c428701f6682bd2fafe15388214`
- Alire 2.0.2 with verified SHA-256; `fpm` 1.18.0
- appimagetool:
  `https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage`
  (continuous build 370, git 11d54c9), sha256
  `e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03`
- runtime: `https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64`,
  sha256 `617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46`

Both URLs point at upstream "continuous" assets, so the sha256 check fails loudly if upstream
rebuilds them; update URL, version note and hash together in `tui-support/packaging/pins.sh`. The
runtime is passed through `APPIMAGE_RUNTIME` so the build does not download it again or use a moving
runtime.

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
- `packaging/package.sh`: thin wrapper sourcing `../tui-support/packaging/package.sh`; deb, rpm,
  slackware, tarball and appimage were verified identical to the previous local copy (idempotent
  outputs, AppImage staging adds AppRun, desktop entry and icons).
- `packaging/icons/tui-ping.png`: 256x256 PNG used for the AppDir icon, `.DirIcon` and hicolor
  theme.
- `packaging/smoke-pty.sh`: thin wrapper sourcing the shared pty smoke plumbing and app.conf hooks;
  runs installed /usr/bin/tui_ping under script(1), strips ANSI cells, asserts header and braille
  bytes, quits on q.
- `packaging/build-linux-packages.sh` + `packaging/docker-build-packages.sh`: thin wrappers around
  the shared support scripts that run the Linux build and packaging in the pinned Ubuntu 20.04
  container with Alire 2.0.2 (SHA-256 verified), `fpm` 1.18.0 and the pinned AppImage toolkit,
  mounting the sibling `tui` and `tui-support` checkouts and chowning outputs back to the runner
  user; used by Packages, Release and APT.
- `.github/workflows/packages.yml`: builds packages (including the AppImage) through
  `packaging/build-linux-packages.sh` in the pinned Ubuntu 20.04 container, then installs and
  pty-smokes them in debian:stable, ubuntu:24.04, rockylinux:9 and aclemons/slackware:current
  containers. The Slackware job always checks `tui_ping --version` runs, then the pty smoke when
  `ping` is present. `appimage-smoke` runs the AppImage with `--appimage-extract-and-run` on
  ubuntu-latest (no FUSE, no live ping).
- `packaging/apt-repo.sh` (thin wrapper around shared support script) + `.github/workflows/apt.yml`:
  signed static APT repo (dpkg-scanpackages + apt-ftparchive + gpg clearsign), published to gh-pages
  on tags. Needs repo secret APT_GPG_KEY (armored private key), optional APT_GPG_KEY_ID; enable
  Pages for gh-pages.

## APT repo (free via GitHub Pages)

1. Add repo secret APT_GPG_KEY (a dedicated signing key, not the YubiKey).

2. Run the APT Repo workflow on a tag or manually; it pushes the repo to the gh-pages branch.

3. Enable Pages for gh-pages (<https://izaac.github.io/tui-ping>).

4. Users:

       sudo install -Dm644 key.asc /etc/apt/keyrings/tui-ping.asc
       echo 'deb [signed-by=/etc/apt/keyrings/tui-ping.asc] https://izaac.github.io/tui-ping stable main' | sudo tee /etc/apt/sources.list.d/tui-ping.list
       sudo apt update && sudo apt install tui-ping

Cloudsmith free tier is a zero-ops fallback.

## Nix

tui-ping has flake.nix (packages.default + devShell); nixos-config consumes it as a flake
input/overlay (replacing gping). Later submit to nixpkgs once stable.

## Release flow

- Tag `vX.Y.Z` matching alire.toml version.
- release.yml: build static binaries, package (including the x86_64 AppImage), checksums, GitHub
  Release assets. Optional later: COPR for RPM, Alire index entries, Arch.

## Security and hygiene

- Packages contain only the binary, docs, and license; no build artifacts.
- Publish checksums with every asset. Do not run untrusted PR artifacts.
- Version comes from one source: alire.toml; workflows and packaging scripts read it, and tests read
  the generated crate config. README, man page and parity docs are updated on release.
