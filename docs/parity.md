# gping feature parity tracker

Purpose: track how the Ada `tui-ping` app covers the feature surface of gping,
area by area, with the status of each feature and the evidence behind it. This
document is descriptive, not a design spec. M1c closed 2026-12-30; kept
current per the update rule below.

Baseline: gping 1.21.0, unchanged (sources: local `gping --version` and local
`gping --help`, both run 2026-12-30). tui-ping M1c closed 2026-12-30.
Sources: local `gping --help` output (authoritative CLI surface, verified
2026-12-30), and the orf/gping README on GitHub (fetched 2026-12-30) for
display features (graph, stats, multi-host, colours). Where the README does
not state a behavior (for example whether gping displays loss as a
percentage) it is not claimed here.

## Status legend

- Done: implemented and covered by tests at the stated milestone.
- Partial: implemented with a documented limitation relative to gping; the
  limitation is stated in the row and lifted once test evidence covers it.
- In progress: implementation underway for the stated milestone; becomes Done
  once the app's tests exist and the limitation is lifted.
- Planned: scheduled or accepted, not started.
- Deferred: recognized gping feature, intentionally postponed beyond the first
  release or to be evaluated later.
- Non-goal: explicitly out of scope.

tui-ping M1c baseline (closed 2026-12-30): single host CLI argument (default
1.1.1.1), spawns system `ping -i 1` (ICMP), parses latency/timeout lines,
rolling-window braille line graph drawn with UTF-8 glyph cells via the `tui`
library (Tui.Canvas; Max_Window = 200 samples, clipped to terminal chart
columns), header showing the single target, lost samples marked 'x', stats
sent/lost/min/avg/max/last, `q` / Ctrl-C quit, RAII terminal restore,
headless parser and canvas tests, pty test asserting braille rendered. Library
roadmap gates: chart axes and sparkline widgets at M2, key input decoder and
Symbols set at M3, Unicode display width at M4.

## Graph

| Feature | gping behavior | tui-ping status | milestone/dependency | evidence |
| --- | --- | --- | --- | --- |
| Time-series graph per host | Draws ping latency over time as a graph (README) | Partial | M1c, line graph M2 | Braille line graph via Tui.Canvas (src/tui_ping.adb Render, src/tui-canvas.adb); canvas tests in ../tui/tests/src/test_canvas.adb; pty check "braille line graph rendered" in tests/interactive/src/pty_driver.adb. Limitation: no axes or labels |
| Rolling window | `-b` sets seconds shown in the graph, default 30 | Partial | M1c, `-b` Planned | tests/src/test_stats.adb (Test_History_Rolling) proves Max_Window = 200 bound. Limitation: window is Max_Window = 200 samples AND clipped to terminal chart columns; time-based/configurable window (`-b`) Planned |
| Braille plot rendering | Default graph uses braille dots (README: `-s` uses dot characters instead of braille) | Partial | M2 | Default graph is a braille line graph (Tui.Canvas; pty check "braille line graph rendered" in tests/interactive/src/pty_driver.adb). Limitation: no `-s` simple mode yet; single marker set |
| Simple graphics (`-s`) | Uses dot characters instead of braille | Planned | `tui` M3 symbols, with `-s` flag | No flag yet; needs only a symbol table, not chart widgets |
| Axes, labels, y bounds | Y axis in ms; `--ymin`, `--ymax`, `-0` (ymin=0) | Planned | `tui` M2 chart widget; post-M1c CLI | No axes at M1c |
| Margins | `--vertical-margin` default 1, `--horizontal-margin` default 0 | Planned | `tui` M2 layout/block padding | No flags yet |
| Multiple series overlaid | Graphs ping time for multiple hosts on one graph, each coloured (README) | Planned | Post-M1c multi-host; `tui` M2 chart | M1c is single series |
| Host legend | Shows a per-series host legend | Partial | M1c header; multi-host legend Planned | src/tui_ping.adb Render header shows the single target. Limitation: multi-host legend Planned (needs multi-host); no automated render test |
| Loss rendering | Draws a distinct loss marker in the graph | Partial | M1c; richer marker Planned with chart widgets M2 | Loss parsing tests in tests/src/test_parse.adb (Test_Mac_Timeout, Test_Linux_Timeout) and window storage in tests/src/test_stats.adb (Test_History_Rolling); M1c renders 'x' per lost sample. Limitation: richer loss marker Planned with chart widgets at M2; render not directly tested |

## Stats

gping shows a per-series stats row under the graph (min/avg/max and packet
counts) as seen in the README example; exact field wording is not stated in
the README.

| Feature | gping behavior | tui-ping status | milestone/dependency | evidence |
| --- | --- | --- | --- | --- |
| Latency stats | Per-series min, avg, max and current | Partial | M1c | tests/src/test_stats.adb (Test_Stats_Math, Test_Stats_First_Lost) covers sent/lost/min/avg/max/last. Limitation: single host, plain text, no colour; per-series layout needs multi-host |
| Packet counts | Received and lost totals per series | Partial | M1c | tests/src/test_stats.adb (Test_Stats_Math, Test_Stats_First_Lost) covers sent and lost counts. Limitation: single host; no per-series layout. Fidelity gap: tui-ping "sent" counts parsed samples (received or timeout), not packets actually sent; gping reports its own pinger totals |

## Hosts and modes

| Feature | gping behavior | tui-ping status | milestone/dependency | evidence |
| --- | --- | --- | --- | --- |
| ICMP ping of one host | One or more host arguments; targets resolved and pinged over ICMP | Done | M1c | src/tui_ping.adb accepts exactly one host argument (default 1.1.1.1) and spawns system `ping -i 1`; tests/src/test_parse.adb (macOS and Linux reply/timeout routines) and tests/src/test_capture.adb cover output handling; pty harness tests/interactive/src/pty_driver.adb drives a live spawn against 127.0.0.1 and matches header and stats, with red/green logs in docs/redgreen/. Single host tracked under Multiple hosts; fixed interval under `-n` Planned |
| Multiple hosts concurrently | Graphs several hosts in parallel, one colour per host | Planned | Post-M1c; `tui` M2 chart | M1c is single series |
| Command timing (`--cmd`) | Graphs execution time of commands passed as arguments instead of pinging | Deferred | After v1 evaluation | Not in M1c scope; needs command spawner and timing path |
| Cloud shorthands | `aws:<region>` shorthands (aws only, per README) | Deferred | After v1 evaluation | README only names aws; requires cloud endpoint table |
| TCP ping (`--tcp`, `--tcp-rst`, `--tcp-port`) | TCP connect timing, RST treated as pong or drop, default port 80 | Deferred | After v1 evaluation | Not in M1c scope; needs TCP connect probe |

## CLI flags

Flag descriptions verified against local gping 1.21.0 `--help` on 2026-12-30.

| Feature | gping behavior | tui-ping status | milestone/dependency | evidence |
| --- | --- | --- | --- | --- |
| `HOSTS_OR_COMMANDS...` | Positional hosts or commands, multiple allowed | Partial | M1c | src/tui_ping.adb single host argument only (see Hosts); tests/src/test_suite.adb covers the ping output path, no automated CLI arg test. Limitation: multiple positional hosts Planned |
| `-n, --watch-interval` | Interval seconds, fractional allowed; default 0.2 ping, 0.5 cmd | Planned | Post-M1c CLI parser | M1c hardcodes `ping -i 1` |
| `-b, --buffer` | Seconds displayed in the graph, default 30 | Planned | Post-M1c CLI parser; M2 graph | M1c window is 200 samples clipped to terminal columns, not time-based |
| `-4` | Resolve to IPv4 | Planned | Post-M1c CLI parser | Not implemented |
| `-6` | Resolve to IPv6 | Planned | Post-M1c CLI parser | Not implemented |
| `-i, --interface` | Interface to use when pinging | Planned | Post-M1c CLI parser | Not implemented |
| `-s, --simple-graphics` | Dot characters instead of braille | Planned | `tui` M3 symbols | Not implemented; needs only a symbol table, not chart widgets |
| `--vertical-margin` | Top and bottom margin, default 1 | Planned | `tui` M2 layout | Not implemented |
| `--horizontal-margin` | Left and right margin, default 0 | Planned | `tui` M2 layout | Not implemented |
| `--ymin` | Vertical axis min in ms | Planned | `tui` M2 chart | Not implemented |
| `--ymax` | Vertical axis max in ms | Planned | `tui` M2 chart | Not implemented |
| `-0` | Equivalent to `--ymin=0` | Planned | `tui` M2 chart | Not implemented |
| `-c, --color` | Comma-separated or repeated color per graph entry, order matched | Planned | `tui` M2 (Style colors exist at M1a); post-M1c CLI | Not implemented |
| `--clear` | Clear the graph from the terminal after exit | Planned | Post-M1c terminal exit path | Not implemented; RAII restore is in M1c |
| `--ping-args` | Extra platform-dependent arguments passed to `ping` | Planned | Post-M1c CLI parser | Not implemented |
| `-h, --help` | Prints help | Planned | Post-M1c CLI parser | Not implemented |
| `-V, --version` | Prints version | Planned | Post-M1c CLI parser | Not implemented |
| Invalid flag handling | Rejects unknown flags with non-zero exit | Planned | Post-M1c CLI parser | No flag parsing yet |

## Colors and graphics

| Feature | gping behavior | tui-ping status | milestone/dependency | evidence |
| --- | --- | --- | --- | --- |
| Named colors | 16 names: black, red, green, yellow, blue, magenta, cyan, gray, dark-gray, light-red, light-green, light-yellow, light-blue, light-magenta, light-cyan, white | Planned | `tui` M2 (Style has 16 names at M1a) | `-c` not implemented |
| Hex colors | `#RRGGBB` accepted | Planned | `tui` M2 (RGB style exists at M1a) | `-c` not implemented |
| Order-matched assignments | Color list matched in order against hosts or commands | Planned | Post-M1c multi-host | Single host at M1c |
| Default palette per host | Distinct colour per graph entry (README custom colours; defaults not stated) | Planned | Post-M1c multi-host; `tui` M2 | M1c monochrome text bars |
| Styled graph and stats | Colored series lines and legend | Planned | `tui` M2 chart; post-M1c | M1c plain text |

## Platform and cross-cutting

| Feature | gping behavior | tui-ping status | milestone/dependency | evidence |
| --- | --- | --- | --- | --- |
| macOS | Supported | Done | M1c | M1c built and tests/src/test_suite.adb 14/14 pass on macOS (2026-12-30); system ping spawn in src/tui_ping.adb; pty harness tests/interactive/src/pty_driver.adb passes on macOS, with red/green logs in docs/redgreen/ |
| Linux | Supported | Done | M1c | tests/src/test_suite.adb 14/14 pass on Linux (2026-12-30), including Linux parser cases in tests/src/test_parse.adb (Test_Linux_Reply, Test_Linux_Timeout); validation clean; pty harness tests/interactive/src/pty_driver.adb is wired into `alr test` and CI on Linux, with the red/green app logs in docs/redgreen/ |
| Windows | Supported | Non-goal | v1 | Explicit project decision: macOS and Linux scope only, matching the tui crate |
| Output parser | gping uses its own Rust pinger, separate from system ping | Partial | M1c | tests/src/test_parse.adb (9 routines) and tests/src/test_capture.adb (2 routines) cover latency, timeout and line splitting; 14/14 local and Linux. Limitation: platform variants limited to tested samples |
| Terminal restore | Restores terminal on exit | Partial | M1c | Library M1b Done (tui/docs/parity.md) is the satisfied dependency; app RAII wiring in src/tui_ping.adb (Tui.Terminal); pty harness tests/interactive/src/pty_driver.adb checks ESC[?1049l (alt screen leave), ESC[?25h (cursor show) and exit status 0 after quit, with red/green logs in docs/redgreen/. Limitation: pty harness checks escape sequences and clean exit on normal quit, not raw mode (termios) restoration directly nor restore during exception unwinding |
| Parser test suite (our addition) | Not applicable in gping | Done | M1c | tests/src/test_parse.adb (9), tests/src/test_stats.adb (3), tests/src/test_capture.adb (2); tests/src/test_suite.adb runs 14/14 local and Linux, merged at M1c close 2026-12-30 |
| No Rust, no ncurses, no downloaded toolchains | gping is written in Rust | Non-goal | v1 | Hard rule in tui AGENTS.md; tui-ping is pure Ada over system ping |

## Additions beyond gping

- Default target 1.1.1.1 when no host argument is given (gping help does not
  document a default).
- Headless parser tests runnable without a TTY.
- Pure Ada spawn of the system `ping` binary with the `tui` library; no Rust
  and no ncurses.

## Update rule

Refresh this tracker at the end of every milestone (or whenever a feature
changes status). Every row marked Done must link the test file or test case
that proves it. A Partial row is promoted to Done only when tests cover the
full gping behavior and the stated limitation is removed from the row (or the
row is split and the remainder tracked separately). When a Deferred item is
evaluated, change its status to Planned, Done, or Non-goal with a short reason.
Baseline version is reviewed when gping publishes a new release. At each
milestone close, re-check every row tagged with that milestone against the
built artifact; give a test-file link or downgrade the row. Re-verify the
gping baseline against the local binary (`--version`, `--help`) at each
refresh.
