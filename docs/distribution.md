# Distribution pipeline for tui-ping

Status: plan plus draft scripts. Nothing here is committed or exercised in CI
yet. The portable artifact is a statically linked binary per architecture;
distro packages then just ship that binary, so no distro needs a GNAT
toolchain to install the app.

## Build once, package many

1. CI matrix {x86_64, aarch64} on Linux runners (ubuntu-latest, ubuntu-24.04-arm
   when available or cross via qemu) plus native macOS runners.
2. Toolchain from Alire (gnat_native + gprbuild) on the runner.
3. Static link on Linux:

       alr build --release
       # verify: ldd bin/tui_ping must not list libgnat/libgnarl
       # fallback explicit: gprbuild -P tui_ping.gpr -static

   macOS has no fully static libc; ship the normal dynamic binary there.
4. Smoke the binary under the pty harness before packaging (`alr test`).
5. Package from a staged tree (usr/bin/tui_ping, usr/share/doc/tui-ping/,
   LICENSE, README, changelog), per format.

## Formats

| Target | Tool | Notes |
| --- | --- | --- |
| Debian/Ubuntu | dpkg-deb (build-essential) | control: Package tui-ping, Version, Architecture amd64/arm64, Depends libc6, Description. Lintian later. |
| RHEL/Fedora/Rocky | fpm -t rpm (or rpmbuild spec) | Same staged tree; Requires glibc; group Applications/System. |
| Slackware | tar + install/slack-desc + install/doinst.sh | No fpm target; small script packs .tgz and installs via installpkg. |
| Arch (optional) | makepkg PKGBUILD | Easy add, binary package. |
| Nix | flake packages.<system>.default | stdenv.mkDerivation with gnat and gprbuild, installPhase copying bin/tui_ping, plus devShell. Available on x86_64/aarch64 Linux and aarch64-darwin. |

Flatpak is a non-goal (decided 2026-12-30): sandbox blocks the controlling
tty/raw mode and the TUI is a poor fit for Flathub review. Not pursued.

## Nix

A flake in tui-ping with `packages.default = stdenv.mkDerivation {...}` and a
devShell pins gnat/gprbuild from nixpkgs; `nix build` yields the binary for
the four supported systems. Later submit to nixpkgs once the crate is stable.

## Release flow

- Tag `vX.Y.Z` matching alire.toml version.
- release.yml builds native binaries, packages deb/rpm/slackware tgz/nix
  closure, writes sha256sums, attaches them to the GitHub Release.
- Optional later: APT repo on gh-pages (reprepro), COPR for RPM, Alire index
  entry for the library and app.

## Security and hygiene

- Packages contain only the binary, docs, and license; no build artifacts.
- Publish checksums with every asset. Do not run untrusted PR artifacts.
- Version comes from one source: alire.toml; the workflow reads it.

## Open choices for the maintainer

- Static binary (large, no GNAT dependency) confirmed as the default?
- First release targets: deb + rpm + Slackware tgz + Nix; Arch optional later.
- Signing: minisign/cosign for assets later.
