# Distribution pipeline for tui-ping

Status (2026-12-31): the packaging script, pty smoke, package-install CI, APT repo script and draft
release/apt workflows are in place. Verified on Linux (plex): deb, rpm, slackware tgz and tarball
build, and package.sh is idempotent; rpm metadata carries License MIT and Group net; apt-repo.sh
builds a GPG-signed repo verified with gpg. The Nix flake builds on macOS via gnat + gprbuild
(nixpkgs Ada pattern, no alr in the sandbox). Still to do: a real tag release, first gh-pages deploy
(needs APT_GPG_KEY secret), and arm64 builds.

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
   and distribution docs, and usr/share/man/man1/tui-ping.1), per format.

## Formats

| Target            | Tool                     | Notes                                                                               |
| ----------------- | ------------------------ | ----------------------------------------------------------------------------------- |
| Debian/Ubuntu     | dpkg-deb                 | Package tui-ping, Version, Architecture amd64/arm64, Depends libc6. Tested on plex. |
| RHEL/Fedora/Rocky | fpm -t rpm + rpmbuild    | Same staged tree; Requires glibc; License MIT, Group net. Tested on plex.           |
| Slackware         | tar + install/slack-desc | No fpm target; script packs .tgz, installpkg in CI. Tested on plex.                 |
| Tarball           | tar.gz                   | usr/ tree only. Tested on plex.                                                     |
| Arch (optional)   | makepkg PKGBUILD         | Easy add later.                                                                     |
| Nix               | flake packages.default   | gnat + gprbuild, generated alr config projects; builds on macOS, CI on Linux.       |

Every format includes the man page at `usr/share/man/man1/tui-ping.1` (Nix installs and compresses
it to `$out/share/man/man1/tui-ping.1.gz`), so `man tui-ping` works after install.

## Tested pipeline pieces

- `packaging/package.sh`: deb, rpm, slackware, tarball; idempotent (cleans old outputs first).
- `packaging/smoke-pty.sh`: runs installed /usr/bin/tui_ping under script(1), strips ANSI cells,
  asserts header and braille bytes, quits on q.
- `.github/workflows/packages.yml`: builds packages, then installs and pty-smokes them in
  debian:stable, ubuntu:24.04, rockylinux:9 and aclemons/slackware:current containers. Slackware
  tracks current (its glibc runs binaries built on ubuntu-latest; Slackware 15.0's glibc 2.33
  cannot). The Slackware job always checks `tui_ping --version` runs, then the pty smoke when `ping`
  is present.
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
- release.yml: build static binaries, package, checksums, GitHub Release assets. Optional later:
  COPR for RPM, Alire index entries, Arch.

## Security and hygiene

- Packages contain only the binary, docs, and license; no build artifacts.
- Publish checksums with every asset. Do not run untrusted PR artifacts.
- Version comes from one source: alire.toml; workflows read it.
