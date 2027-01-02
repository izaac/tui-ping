# Visual parity with gping

Reference captures (120x30 pty, same target 1.1.1.1, ANSI reconstructed to a text grid, color
escapes dropped) live in `docs/visual-parity/`:

- `gping-120x30.txt`: gping 1.21.0 (from nixpkgs, `gping 1.1.1.1`, ~12 s)
- `tuiping-120x30.txt`: tui-ping from this repo (`tui_ping 1.1.1.1`, ~12 s)

The tui-ping capture predates the P0 frame below; the current frame is recorded by the snapshot
goldens `tests/snapshots/tui-ping/ping_fixture.txt` and `.svg` (120x30, fixed clock). Capture
method: `tools/pty_capture.py` (120x30 pty, TERM xterm-256color, send `q` and Ctrl-C after the
window) plus `tools/ansi_screen.py` (replay CSI CUP/CHA/VPA, relative moves, ED/EL, ICH/DCH into a
text grid). See `tools/README.md` for the exact commands. Color is not represented in the text grid;
compare styles from the code and SVG snapshots.

Note: gping 1.21.0 itself overlaps its top stats labels on this build (the raw bytes literally
contain "last 25.505mmin 24.012ms..."), so do not copy that collision; tui-ping should lay the same
fields out without overlap.

## What gping draws

- Top line: `1.1.1.1 (1.1.1.1)` on the left, then stats on the right: `last`, `min`, `max`, `avg`,
  `jtr` (jitter), `p95`, `t/o` (timeouts), values in ms with ~3 decimals and units.
- Graph body: left gutter with right-aligned y-axis labels in ms (`122.366ms`, `105.573ms`, ...,
  `21.61ms`, about 6-7 labels over the window) followed by a `│` column; the axis column continues
  as `│` on unlabeled rows; the bottom edge is `└────...`.
- Braille line graph to the right of the gutter, full graph height, newest sample at the right edge;
  window is time-based (default 30 s, `-b`).
- Bottom x-axis row: three HH:MM:SS timestamps (start, middle, end).
- No footer hint line; stats live in the top line instead of the bottom.
- Single-series graph uses one color; labels are dim/gray, data colored.

## What tui-ping draws today

- Top line: target on the left in Light_Cyan bold; stats right-aligned in Light_Green: `last`,
  `min`, `max`, `avg`, `jtr`, `p95`, `t/o`, values in ms with 3 decimals. On narrow frames fields
  drop in order `p95`, `jtr`, `t/o`, then fall back to `last` only instead of colliding. Frames
  smaller than 40x12 render only the target on row 0.
- Graph body: left gutter with right-aligned y-axis labels in ms (3 decimals) derived from the
  window max, `│` on every graph row, `└───` bottom edge, and a plot starting after the axis plus
  one space gap.
- Braille line graph over the full graph height (rows 1 .. H-3), newest at the right edge, showing
  the samples inside the `-b` window using interval-derived sample ages from `-n` (default 0.2 s,
  capped by the 200-sample history); losses break the line, no `x` markers.
- Bottom x-axis row: three HH:MM:SS timestamps for start, middle and end of the window (row H-1), no
  footer hint line.
- Colors: target Light_Cyan bold, stats Light_Green, axis/labels Dark_Gray, line Light_Green.

## Change list to reach visual parity

Priority P0 = visible in every gping frame, P1 = flags/features, P2 = extras. Status values: Done
(implemented and tested), Partial (implemented with a stated limitation), Pending (not started).

| #   | Priority | Change                                                                                                                                                                                       | Status  | Notes                                                                                                                                                                                                                                                                                                  |
| --- | -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1   | P0       | Reserve a left gutter for y-axis labels: right-align, print `ms`, 3 decimals when width allows, fewer on narrow terminals; draw `│` after the gutter and `└` plus `─` across the bottom edge | Partial | Gutter, right-aligned 3-decimal labels, `│` column and `└───` edge are in `src/ping_render.adb`. Valid frames are 40x12 and up and keep fixed 3 decimals; no fewer-decimals mode inside valid frames.                                                                                                  |
| 2   | P0       | Add horizontal reference labels at evenly spaced fractions of the y range (~6-7 labels, rounded rows) on the rows where they fall                                                            | Done    | 2 to 7 ticks (`min (7, Graph_Rows / 2)`, at least 2) at rounded rows; values are fractions of `Y_Max`, not nice-rounded numbers.                                                                                                                                                                       |
| 3   | P0       | Add an x-axis time row under `└───`: three timestamps (start, middle, end) as `HH:MM:SS`, aligned left, center, right of the plot area                                                       | Done    | Row H-1, fixed clock injected into `Ping_Render.Render`; snapshot golden shows `11:59:30`, `11:59:45`, `12:00:00`.                                                                                                                                                                                     |
| 4   | P0       | Shift the braille plot to start after the gutter and use the full height above the axis row; keep newest at the right edge                                                                   | Done    | Canvas spans `Graph_Rows = H - 3` rows and `Plot_Cols = W - gutter - 2` columns; newest sample maps to the right edge.                                                                                                                                                                                 |
| 5   | P0       | Scale y from the window max with a padded ceiling so the top grid label sits above the top sample, and recompute labels each frame                                                           | Partial | `Y_Max` defaults to `max (Window_Max (Hist), 1.0)` and `--ymax` overrides it; `--ymin`/`--ymax`/`-0` clamp the axis bounds in `Ping_Render.Render`. No extra padded headroom, so the auto top label equals the window max.                                                                             |
| 6   | P0       | Move stats into the top line: target on the left; stats right-aligned: `last`, `min`, `max`, `avg`, `jtr`, `p95`, `t/o`                                                                      | Done    | Target is the host string only, no resolved IP suffix.                                                                                                                                                                                                                                                 |
| 7   | P0       | Lay stats out in non-overlapping columns computed from terminal width; drop `p95`, then `jtr`, then `t/o` on narrow terminals                                                                | Done    | `Test_Snapshot.Test_Narrow_Layout` checks fields drop at 80 columns and target stays at top-left.                                                                                                                                                                                                      |
| 8   | P0       | Add the missing statistics to Ping_Stats: jitter, p95, and a timeouts counter (displayed as `t/o`)                                                                                           | Partial | `Jitter` and `P95` over `History` added with `Test_Jitter` and `Test_P95`; timeouts display `Summary.Lost` as `t/o`, no separate `Timeouts` field.                                                                                                                                                     |
| 9   | P0       | Remove the `q to quit` footer line; keep the bottom axis as the last row                                                                                                                     | Done    | Row H-1 is the time label row; `Test_Narrow_Layout` asserts no `q to quit`.                                                                                                                                                                                                                            |
| 10  | P0       | Prefer line gap on timeouts and report them through `t/o` instead of `x` loss markers                                                                                                        | Done    | `Draw_Line` breaks on `Lost`; snapshot golden shows two gaps for losses at seq 12 and 31.                                                                                                                                                                                                              |
| 11  | P0       | Match gping styling: dim/gray axis labels, colored stats (warning colors on high latency or timeouts), one accent color for the line, no bold page title                                     | Partial | Target Light_Cyan bold, stats and line Light_Green, axis/labels Dark_Gray; no high-latency or timeout color thresholds.                                                                                                                                                                                |
| 12  | P0       | Keep 1-decimal stats optional; align decimals to fixed width so values do not jitter columns                                                                                                 | Done    | Fixed 3 decimals in top stats and y labels.                                                                                                                                                                                                                                                            |
| 13  | P1       | Make the graph window time-based in seconds (`-b`, default 30) to match the x-axis timestamps; store a timestamp per sample; keep the sample count cap only as a safety bound                | Partial | `-b`/`--buffer` (default 30) is parsed and passed to `Ping_Render.Render`, which maps samples by interval-derived ages (`K * Interval_Seconds`, capped by `Max_Window = 200`) and sets the x-axis labels. Limitation: `History` has no per-sample timestamps, so ages assume a constant `-n` interval. |
| 14  | P1       | Support `-n` watch interval (default 0.2 s like gping) instead of hard `ping -i 1`, and derive the axis span from `-b`                                                                       | Done    | `-n`/`--watch-interval` (default 0.2 s) is parsed in `Ping_CLI`, `tui_ping.adb` passes `ping -i <interval>` and `Interval_Seconds` to `Render`, and `Window_Seconds` from `-b` sets the axis span; tests cover option forms, rejection and a 0.5 s interval snapshot.                                  |
| 15  | P1       | Support `--ymin`, `--ymax`, `-0` (ymin = 0) in the axis scaling                                                                                                                              | Done    | `Ping_CLI` parses `--ymin`, `--ymax`, and `-0` (with `--ymin < --ymax` validation); `Ping_Render.Render` clamps to the requested bounds; `Test_Y_Bounds_Options`, `Test_Y_Bounds_Rejects`, `Test_Zero_Min` and the bounds snapshot cover them.                                                         |
| 16  | P1       | `-s/--simple-graphics`: dot characters instead of braille                                                                                                                                    | Pending | No flag yet.                                                                                                                                                                                                                                                                                           |
| 17  | P2       | Multiple hosts overlaid on one graph with per-host colors and a host legend on the left                                                                                                      | Pending | Needs multi-series chart datasets and multi-host spawn.                                                                                                                                                                                                                                                |
| 18  | P2       | `--clear` clear graph on exit; raw args passthrough; TCP mode and `--cmd`                                                                                                                    | Pending | TCP mode and `--cmd` remain deferred per the parity tracker.                                                                                                                                                                                                                                           |

## Library work this implies

- `Tui.Widgets.Chart` now ships in `tui` v0.4.0 (gutter + y labels + axes + datasets over
  Tui.Canvas, pure and snapshot-tested through Tui.Testing). tui-ping still draws its frame inside
  `src/ping_render.adb` while the app-specific gutter, loss-gap and time-label layout settles; see
  the portability and scalability model below.
- Keep the app render in Ping_Render pure (takes Summary/Hist, Now, Window_Seconds, Y bounds and
  Interval_Seconds) with injected clock values for deterministic snapshots. Done:
  `tests/src/test_snapshot.adb` uses a fixed 2026-12-31 12:00:00 clock.
- Extend Ping_Stats with jitter/p95/timeouts and tests. Jitter and P95 done and covered by
  `Test_Jitter` and `Test_P95`; timeouts reuse `Summary.Lost`.
- Update snapshot goldens (`ping_fixture.txt/.svg`) and add a 120x30 fixture matching the gping
  reference capture for review. Done: the default fixture is 120x30 and renders the last 30
  one-second ages of the 40-sample history at the default 1.0 s render interval (losses at seq 12,
  age 28 and seq 31, age 9); the bounds and 0.5 s interval fixtures cover `--ymin`/`--ymax` and `-n`
  spacing.

## Portability and scalability model

ratatui and gping separate platform concerns from drawing. `ratatui-core` is platform-independent
and plugs into a terminal backend (crossterm, termion, termwiz, or TestBackend for headless tests).
gping pairs a crossterm backend with the surge-ping ICMP engine, so its drawing code does not
contain OS terminal calls and its tests can render frames without a tty.

`tui` follows the same split with four layers:

- Pure core: `Tui.Buffer`, `Tui.Style`, `Tui.Canvas` and `Tui.Testing`. Cell grids, style patching,
  braille dot rasterization, text and SVG snapshots do no IO and make no OS calls.
- Backend interface: `Tui.Backends` with the ANSI backend emitting escape sequences from buffer
  diffs. A different terminal protocol only adds a backend, not changes to widgets or apps.
- OS layer: `Tui.Posix` holds the per-OS termios, winsize and ioctl shim (including the small
  fixed-argument C ioctl shim) selected by the GPR project for the host. The public terminal API
  stays OS-neutral.
- App split: `Ping_Parse`, `Ping_Stats` and `Ping_Render` are pure and take values (samples,
  history, summary, clock, window seconds); `tui_ping.adb` owns the OS spawn of system `ping`,
  output capture, raw-mode input and the RAII terminal lifecycle.

Adding Windows or another OS therefore costs a new OS layer (console modes, raw input, window size,
process spawn and capture differences) and any platform variants of the system `ping` command and
parser output. The pure core, canvas, renderer, stats, and snapshot tests are unchanged. An ANSI VT
console can reuse the ANSI backend; a console without VT support adds one backend. The headless
AUnit suite and the snapshot goldens are the cross-OS regression net: a layout, axis, glyph or style
change fails the same golden on every platform, while the pty harness and package smoke check only
coarse bytes (target header, `last` stats, braille glyphs) per OS.

For scalability to multiple series and richer axes, the growth path is to extend the pure chart data
first and then promote the frame code. Chart axes remain in `Ping_Render` even though
`Tui.Widgets.Chart` now exists in `tui` v0.4.0: the app-specific gutter, time-label, bounds and
loss-gap layout can move into the widget once per-sample timestamps, multiple datasets, per-series
colors and the legend shape settle. The planned promotion moves the gutter, tick loop, axis edge,
time labels and canvas plot into `Tui.Widgets.Chart` at that point, and the current text and SVG
goldens carry over as its first tests.
