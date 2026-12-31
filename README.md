# tui-ping

Ping, but it draws a graph.

tui-ping is a tiny live ping monitor written in Ada 2022 on top of the `tui` terminal UI library. It
pings a host, parses the replies, and paints a braille line graph of latency with y-axis labels, an
axis frame and time labels, plus a top stats line with last, min, max, avg, jitter, p95 and timeout
counts. Press `q` or Ctrl-C to quit, and your shell comes back exactly as it was.

The default target is `1.1.1.1`. Pass a host to watch something else:

    tui_ping example.com

## Install

Prebuilt Linux x86_64 packages are attached to every GitHub Release, with checksums in `SHA256SUMS`:
<https://github.com/izaac/tui-ping/releases>

### Debian, Ubuntu

Download `tui-ping_0.1.0_amd64.deb` from the latest release, then:

    sudo apt install ./tui-ping_0.1.0_amd64.deb

### Fedora, RHEL, Rocky Linux

Download `tui-ping-0.1.0-1.x86_64.rpm`, then:

    sudo dnf install ./tui-ping-0.1.0-1.x86_64.rpm

### Slackware

Download `tui-ping-0.1.0-amd64-1.tgz`, then:

    sudo installpkg tui-ping-0.1.0-amd64-1.tgz

### Any Linux (tarball)

    tar xzf tui-ping-0.1.0-amd64.tar.gz
    sudo install -Dm755 usr/bin/tui_ping /usr/local/bin/tui_ping

### Nix and NixOS (Linux and macOS)

Run it straight from the flake:

    nix run github:izaac/tui-ping -- 1.1.1.1

Install it into your profile:

    nix profile install github:izaac/tui-ping

Or add the flake as an input and use its package. The nixos-config setup in this dotfiles collection
does exactly that and swaps `gping` for `tui-ping`.

### macOS

Prebuilt Apple Silicon tarballs are attached to releases as `tui-ping-0.1.0-darwin-arm64.tar.gz`
(the binary links only libSystem):

    tar xzf tui-ping-0.1.0-darwin-arm64.tar.gz bin/tui_ping
    sudo mkdir -p /usr/local/bin
    sudo install -m 755 bin/tui_ping /usr/local/bin/tui_ping

With Nix, `nix run github:izaac/tui-ping` works too. Without either, build from source with Alire
(below).

### APT repository

A signed APT repository is planned on GitHub Pages. Until then use the `.deb` link above.

### From source

You need Alire with a GNAT Ada 2022 toolchain and a sibling checkout of the `tui` library (the pin
points at `../tui`):

    git clone https://github.com/izaac/tui-ping
    git clone https://github.com/izaac/tui
    cd tui-ping
    alr build
    alr run -- example.com

## Replace the stock ping

`tui_ping` is an interactive monitor, not a flag compatible `ping`. It takes one optional host
argument and has no `-c`, `-i` or `-W`. The safe way to make it your default is a shell alias for
interactive use, keeping the stock `ping` untouched for scripts and cron:

    # zsh (~/.zshrc) or bash (~/.bashrc)
    alias ping='tui_ping'

Bypass the alias any time with `\ping` or `command ping` when you need the original flags.

On NixOS or with home-manager, set the alias declaratively:

    programs.zsh.shellAliases.ping = "tui_ping";

The nixos-config setup in this collection already replaces `gping` with `tui-ping` and sets
`ping = "tui_ping"`.

## What it shows

- Braille line graph of the last 30 seconds of latency, newest on the right, with a left y-axis
  gutter in ms, a `│` axis column and `└───` bottom edge
- Three `HH:MM:SS` time labels under the graph (start, middle, end)
- Top line with the target on the left and right-aligned stats: `last`, `min`, `max`, `avg`, `jtr`,
  `p95` and `t/o` in ms with 3 decimals; low priority fields drop on narrow terminals instead of
  overlapping
- Lost replies break the line and are counted under `t/o`
- Raw mode and the alternate screen via the `tui` library, restored on exit and on exceptions

## Build and test

    alr build
    alr test
    nix build
    nix develop

`alr test` runs headless AUnit tests for the macOS and Linux reply parser, capture buffering,
statistics (including jitter and p95) and ring buffer math, snapshot tests that render the monitor
headless through `Tui.Testing` (120x30 frame plus narrow-layout checks), then the pty integration
harness which checks the target header, `last` stats, braille output, clean exit and terminal
restore.

The snapshot tests compare `tests/snapshots/tui-ping/ping_fixture.txt` (UTF-8 plain text) and
`ping_fixture.svg` against the golden files. Regenerate them with `UPDATE_SNAPSHOTS=1 alr test`; a
mismatch prints a line diff and fails the suite. Design notes and the gping parity tracker live in
`docs/`.

## Requirements

- Linux or macOS with `ping` on PATH
- A real terminal (the app uses raw mode and the alternate screen)
- Alire with GNAT 2022 only when building from source

## License

MIT. See LICENSE-MIT.
