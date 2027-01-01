# Distribution pipeline for tui-ping

Status (2026-12-31): the packaging script, pty smoke, package-install CI, APT repo script, AppImage
packaging and draft release/apt workflows are in place. Verified on Linux (plex): deb, rpm,
slackware tgz and tarball build, and package.sh is idempotent; rpm metadata carries License MIT and
Group net; apt-repo.sh builds a GPG-signed repo verified with gpg. The AppImage is built and
smoke-run on ubuntu-latest in the Packages and Release workflows (`appimage-smoke` job). The Nix
flake builds on macOS via gnat + gprbuild (nixpkgs Ada pattern, no alr in the sandbox). Still to do:
a real tag release, first gh-pages deploy (needs APT_GPG_KEY secret), and arm64 builds.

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

Pinning: the Linux build steps in `.github/workflows/packages.yml` and
`.github/workflows/release.yml` download the tooling into `/tmp/appimage-tools`, verify sha256,
export `APPIMAGETOOL` and `APPIMAGE_RUNTIME`, then run
`packaging/package.sh "$version" amd64 appimage`:

- appimagetool:
  `https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage`
  (continuous build 370, git 11d54c9), sha256
  `e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03`
- runtime: `https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64`,
  sha256 `617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46`

Both URLs point at upstream "continuous" assets, so the sha256 check fails loudly if upstream
rebuilds them; update URL, version note and hash together (and keep both workflows in sync). The
runtime is passed through `APPIMAGE_RUNTIME` so the build does not download it again or use a moving
runtime.

glibc caveat: unlike tui-du, tui-ping's Linux packages and AppImage are built directly on
`ubuntu-latest`, not inside an Ubuntu 20.04 container. The AppImage therefore has the same glibc
baseline as the deb, rpm and tarball built by the same workflow (the ubuntu-latest runner glibc;
Slackware 15.0's glibc 2.33 is too old, Slackware current works). If an older floor is needed later,
move the build into the pinned Ubuntu 20.04 image digest used by tui-du
(`ubuntu:20.04@sha256:8feb4d8ca5354def3d8fce243717141ce31e2c428701f6682bd2fafe15388214`).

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

- `packaging/package.sh`: deb, rpm, slackware, tarball, appimage; idempotent (cleans old outputs
  first); AppImage staging adds AppRun, desktop entry and icons.
- `packaging/icons/tui-ping.png`: 256x256 PNG used for the AppDir icon, `.DirIcon` and hicolor
  theme.
- `packaging/smoke-pty.sh`: runs installed /usr/bin/tui_ping under script(1), strips ANSI cells,
  asserts header and braille bytes, quits on q.
- `.github/workflows/packages.yml`: builds packages (including the AppImage), then installs and
  pty-smokes them in debian:stable, ubuntu:24.04, rockylinux:9 and aclemons/slackware:current
  containers. Slackware tracks current (its glibc runs binaries built on ubuntu-latest; Slackware
  15.0's glibc 2.33 cannot). The Slackware job always checks `tui_ping --version` runs, then the pty
  smoke when `ping` is present. `appimage-smoke` runs the AppImage with `--appimage-extract-and-run`
  on ubuntu-latest (no FUSE, no live ping).
- `packaging/apt-repo.sh` + `.github/workflows/apt.yml`: signed static APT repo (dpkg-scanpackages +
  apt-ftparchive + gpg clearsign), published to gh-pages on tags. Needs repo secret APT_GPG_KEY
  (armored private key), optional APT_GPG_KEY_ID; enable Pages for gh-pages.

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
- Version comes from one source: alire.toml; workflows read it.
