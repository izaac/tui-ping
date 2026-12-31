# tui-ping

A small live ping monitor in Ada 2022, built on the `tui` terminal UI
library. It spawns the system `ping` against a target, parses replies from
macOS or Linux output, and shows a rolling braille line graph with running
sent, lost, min, avg, max, and last statistics. Press q or Ctrl-C to quit.

This is the ping monitor test vehicle for the `tui` library, milestone M1c.
The library is pinned locally to `../tui` and its design notes live in
[../tui/docs/design.md](../tui/docs/design.md).

## Build

    alr build

## Run

    alr run
    alr run -- <target>

The default target is 1.1.1.1. `ping` is resolved from PATH. The app needs a
real terminal because it switches to raw mode and the alternate screen.

## Test

    alr test

The nested tests/ crate runs headless AUnit tests for the ping line parser
(macOS and Linux replies and timeouts, garbage rejection) and the running
stats and rolling window math. It does not need a TTY or a network.

## Requirements

- Alire 2.1 with a GNAT Ada 2022 toolchain
- macOS or Linux, with `ping` on PATH

## License

MIT. See LICENSE-MIT.
