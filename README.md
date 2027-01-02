# tui-ping

<p align="center"><img src="docs/icon.png?v=2" alt="tui-ping icon" width="128"></p>

Ping, but it draws a graph.

tui-ping is a tiny live ping monitor written in Ada 2022 on top of the `tui` terminal UI library. It
pings a host, parses the replies, and paints a braille line graph of latency with y-axis labels, an
axis frame and time labels, plus a top stats line with last, min, max, avg, jitter, p95 and timeout
counts. Press `q` or Ctrl-C to quit, and your shell comes back exactly as it was.

The default target is `1.1.1.1`. Pass a host to watch something else:

    tui_ping example.com

## Options

    tui-ping [OPTIONS] [HOST]

- `-h`, `--help`: show usage, options, keys, examples and exit status, then exit 0. Works with
  stdout piped or redirected; no terminal or `ping` spawn is needed.
- `-v`, `-V`, `--version`: print `tui-ping 0.2.3` and exit 0.
- `-b SEC`, `-bSEC`, `--buffer SEC`, `--buffer=SEC`: seconds shown in the graph, a positive integer
  (default 30). The 200-sample history covers 40 seconds at the default 0.2 second interval, so
  wider windows clip to 200 samples. For example `tui_ping -b 60 example.com`.
- `-n SEC`, `-nSEC`, `--watch-interval SEC`, `--watch-interval=SEC`: ping interval in positive
  decimal seconds, up to 60 (default 0.2, matching the gping ping default). It sets the system
  `ping -i` interval and the spacing of sample ages on the graph. For example
  `tui_ping -n 0.5 example.com`.
- `--ymin MS`, `--ymin=MS`: bottom of the y axis in milliseconds, a nonnegative number (default 0).
  For example `tui_ping --ymin 10 1.1.1.1`.
- `--ymax MS`, `--ymax=MS`: top of the y axis in milliseconds, a number greater than 0 (default:
  automatic from the window maximum). If both bounds are given, `--ymin` must be less than `--ymax`.
  For example `tui_ping --ymin 10 --ymax 100 1.1.1.1`.
- `-0`: same as `--ymin 0`, an explicit zero floor, accepted for gping compatibility.
- `--`: end of options; the next argument is treated as `HOST` even if it starts with `-`.
- `HOST`: host name or address to ping, one optional positional argument, default `1.1.1.1`.

Arguments are processed left to right; the first help or version option wins over any later
arguments, and the first invalid argument exits 2 with a message on stderr. In the monitor, press
`q` or Ctrl-C to quit. Exit status is 0 on success, 1 on a runtime failure such as missing `ping`,
and 2 on invalid command line arguments.

The packaged builds install a man page at `usr/share/man/man1/tui-ping.1`, so `man tui-ping` works
after installing a package (deb, rpm, Slackware tgz, tarball or Nix).

## Install

Prebuilt Linux x86_64 packages are attached to every GitHub Release, with checksums in `SHA256SUMS`:
<https://github.com/izaac/tui-ping/releases>

### Debian, Ubuntu

Download `tui-ping_0.2.3_amd64.deb` from the latest release, then:

    sudo apt install ./tui-ping_0.2.3_amd64.deb

### Fedora, RHEL, Rocky Linux

Download `tui-ping-0.2.3-1.x86_64.rpm`, then:

    sudo dnf install ./tui-ping-0.2.3-1.x86_64.rpm

### Slackware

Download `tui-ping-0.2.3-amd64-1.tgz`, then:

    sudo installpkg tui-ping-0.2.3-amd64-1.tgz

### Any Linux (tarball)

    tar xzf tui-ping-0.2.3-amd64.tar.gz
    sudo install -Dm755 usr/bin/tui_ping /usr/local/bin/tui_ping

### Nix and NixOS (Linux and macOS)

Run it straight from the flake:

    nix run github:izaac/tui-ping/v0.2.3 -- 1.1.1.1

Install it into your profile:

    nix profile install github:izaac/tui-ping/v0.2.3

Or add the flake as an input and use its package. The nixos-config setup in this dotfiles collection
does exactly that and swaps `gping` for `tui-ping`.

### macOS

Prebuilt Apple Silicon tarballs are attached to releases as `tui-ping-0.2.3-darwin-arm64.tar.gz`
(the binary links only libSystem):

    tar xzf tui-ping-0.2.3-darwin-arm64.tar.gz bin/tui_ping
    sudo mkdir -p /usr/local/bin
    sudo install -m 755 bin/tui_ping /usr/local/bin/tui_ping

With Nix, `nix run github:izaac/tui-ping/v0.2.3` works too. Without either, build from source with
Alire (below).

### APT repository

A signed APT repository workflow (`apt.yml`, dispatch-only) publishes to GitHub Pages once the
`APT_GPG_KEY` secret and gh-pages Pages site exist; otherwise use the `.deb` link above.

### From source

You need Alire with a GNAT Ada 2022 toolchain and sibling checkouts of the `tui` library (the pin
points at `../tui`) and `tui-support` at signed tag `v0.1.3`
(`f1471131e8109ce74d516ffb589932c2bc0b499e`) for the symlinked tools and gates:

    git clone https://github.com/izaac/tui-ping
    git clone --branch v0.4.0 https://github.com/izaac/tui
    git clone https://github.com/izaac/tui-support
    git -C tui-support checkout v0.1.3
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

- Braille line graph of the last 30 seconds of latency (change the window with `-b` and the sampling
  interval with `-n`), newest on the right, with a left y-axis gutter in ms (set bounds with
  `--ymin`, `--ymax` or `-0`), a `│` axis column and `└───` bottom edge
- Three `HH:MM:SS` time labels under the graph (start, middle, end)
- Top line with the target on the left and right-aligned stats: `last`, `min`, `max`, `avg`, `jtr`,
  `p95` and `t/o` in ms with 3 decimals; low priority fields drop on narrow terminals instead of
  overlapping
- Lost replies break the line and are counted under `t/o`
- Raw mode and the alternate screen via the `tui` library, restored on exit and on exceptions

## Build and test

Python tooling and pty bridge helpers are checked by `just py-check` (ruff, format, mypy strict,
bandit and Hypothesis property tests) using pinned nixpkgs tools; shared tools, the test-only pty
bridge/capture filter, fuzz support and packaging scripts come from the sibling `../tui-support`
checkout pinned at signed tag `v0.1.3` (`f1471131e8109ce74d516ffb589932c2bc0b499e`). S3a shared
files shipped in `v0.1.1`; the S3b shared tools and composite actions shipped in `v0.1.2`; S3c
shipped in `v0.1.3` with Nix-pinned C audit tools, hermetic smoke containers with a deterministic
ping stub, and native packaging (no Ruby/fpm).

    alr build
    alr test
    nix build
    nix develop

`alr test` runs headless AUnit tests for the macOS and Linux reply parser, capture buffering,
statistics (including jitter and p95) and ring buffer math, snapshot tests that render the monitor
headless through `Tui.Testing` (120x30 frame plus narrow-layout checks), then the pty integration
harness which checks the target header, `last` stats, braille output, clean exit and terminal
restore. The test and interactive GPRs compile test code with `-gnata`, `-gnato` and `-gnatVa`, and
`tests/run_all.sh` exports `TUI_PROFILE=validation` so the linked `tui` library is built with its
validation profile and its contracts and assertions run too; the pty subject is built with
`--validation` as well. `just test` calls `alr test`, so runtime checks are on by default in local
runs and CI.

The snapshot tests compare `tests/snapshots/tui-ping/ping_fixture.txt` (UTF-8 plain text) and
`ping_fixture.svg`, `ping_fixture_bounds.txt` and `ping_fixture_bounds.svg` for a 10 second window
with fixed y bounds, and `ping_fixture_interval.txt` and `ping_fixture_interval.svg` for a 10 second
window at a 0.5 second interval, against the golden files. Regenerate them with
`UPDATE_SNAPSHOTS=1 alr test`; a mismatch prints a line diff and fails the suite. Design notes and
the gping parity tracker live in `docs/`. `just bbt` builds `bin/tui_ping` and runs the black box
scenarios in `docs/cli-tests.md`; install bbt with `alr install bbt` and put `~/.alire/bin` on
`PATH`, or build it from source.

The pure core (`Ping_Parse_Core` and `Ping_Stats`) is SPARK with contracts. `prove.gpr` is the
standalone proof project and `.github/workflows/prove.yml` runs
`gnatprove -P prove.gpr --level=2 -j8 --timeout=5` in CI; `just prove` runs the same command on
x86_64 Linux or plex. The public `Ping_Parse.Parse_Line` function keeps its out-parameter API and
forwards to the proved `Ping_Parse_Core.Parse_Line_Core`, which carries the same contract. Proof
status (2027-01-01): 205 checks all proved (116 run-time checks, 40 assertions, 19 functional
contracts, 11 initialization checks, 19 termination checks), 0 unproved, 0 justified, no
`pragma Assume`.

The test-only C pty bridge is covered by the C shim security audit gate: `just c-audit` runs the
shared `tools/c_audit.sh` symlink from `../tui-support` (pinned at signed tag `v0.1.3`,
`f1471131e8109ce74d516ffb589932c2bc0b499e`) with strict C11 compile, clang analyzer and clang-tidy,
cppcheck, flawfinder, GCC `-fanalyzer`, ASan/UBSan harnesses, Valgrind on Linux and CBMC bounded
checks. CI runs the standalone `.github/workflows/c-audit.yml` with SHA-pinned checkouts of
`tui-support` and `tui-ping` through the shared `c-audit` composite action, which provisions all
audit tools from the pinned nixpkgs revision via Nix (no apt packages). See
[docs/development.md](docs/development.md) for scope and the canonical support audit notes.

### Fuzzing

`tests/fuzz/` holds pure Ada stdin harnesses for `Ping_Parse.Parse_Line`, `Ping_CLI.Parse` and
`Ping_Stats` (add, push, window max, jitter and p95). They compile the app sources directly with
`-gnat2022 -gnatwa -gnatwe -gnato -gnatVa -gnata -gnaty3 -gnatyM79 -gnaty`, so contracts and
assertions run on every call, and check the parser and CLI Post conditions plus stats and P95
bounds. Seeds and AFL++ dictionaries live in `tests/fuzz/seeds/` and `tests/fuzz/dicts/`.

`just fuzz` runs `tests/fuzz/run_fuzz.sh`, a thin wrapper around the shared runner in
`../tui-support/fuzz/` (harness list, seeds and dictionaries stay in `tui-ping`), which builds the
harnesses with `gprbuild`. On Linux the default runs `afl-fuzz -Q` (coverage-guided AFL++ QEMU mode)
for 20 seconds per harness, printing `edges_found`, `bitmap_cvg`, crashes and hangs and failing on
any crash or hang; `--dumb` uses AFL++ dumb mutation mode (`-n`) without QEMU. On macOS use
`just fuzz --smoke`, which runs every seed and empty input through the binaries without AFL;
`--dumb` falls back to the same smoke run. The Fuzz workflow runs the script with `--dumb` on
`ubuntu-latest` with Nix `gnat`, `gprbuild` and `aflplusplus`, because the QEMU fork server fails on
the GitHub runner, and uploads the tarred `fuzz-artifacts.tgz` logs and crashes as a single
artifact.

## Requirements

- Linux or macOS with `ping` on PATH
- A real terminal (the app uses raw mode and the alternate screen)
- Alire with GNAT 2022 only when building from source

## License

MIT. See LICENSE-MIT.
