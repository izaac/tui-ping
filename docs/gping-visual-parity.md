# Visual parity with gping

Reference captures (120x30 pty, same target 1.1.1.1, ANSI reconstructed to a
text grid, color escapes dropped) live in `docs/visual-parity/`:

- `gping-120x30.txt`: gping 1.21.0 (from nixpkgs, `gping 1.1.1.1`, ~12 s)
- `tuiping-120x30.txt`: tui-ping from this repo (`tui_ping 1.1.1.1`, ~12 s)

Capture method: `tools/pty_capture.py` (120x30 pty, TERM xterm-256color, send
`q` and Ctrl-C after the window) plus `tools/ansi_screen.py` (replay CSI
CUP/CHA/VPA, relative moves, ED/EL, ICH/DCH into a text grid). See
`tools/README.md` for the exact commands. Color is not represented in the
text grid; compare styles from the code and SVG snapshots.

Note: gping 1.21.0 itself overlaps its top stats labels on this build (the
raw bytes literally contain "last 25.505mmin 24.012ms..."), so do not copy
that collision; tui-ping should lay the same fields out without overlap.

## What gping draws

- Top line: `1.1.1.1 (1.1.1.1)` on the left, then stats on the right: `last`,
  `min`, `max`, `avg`, `jtr` (jitter), `p95`, `t/o` (timeouts), values in ms
  with ~3 decimals and units.
- Graph body: left gutter with right-aligned y-axis labels in ms
  (`122.366ms`, `105.573ms`, ..., `21.61ms`, about 6-7 labels over the
  window) followed by a `│` column; the axis column continues as `│` on
  unlabeled rows; the bottom edge is `└────...`.
- Braille line graph to the right of the gutter, full graph height, newest
  sample at the right edge; window is time-based (default 30 s, `-b`).
- Bottom x-axis row: three HH:MM:SS timestamps (start, middle, end).
- No footer hint line; stats live in the top line instead of the bottom.
- Single-series graph uses one color; labels are dim/gray, data colored.

## What tui-ping draws today

- Top line: `TUI Ping Monitor  target: 1.1.1.1` (title + target).
- Braille line chart in the full width, no y-axis labels, no axis glyphs, no
  x-axis time labels, sample-count window (200 samples, -i 1 s).
- Bottom two stats lines: `sent/lost/min`, `avg/max/last` in 1 decimal, plus
  `q to quit` footer.
- Losses drawn as red `x` on the baseline row.

## Change list to reach visual parity

Priority P0 = visible in every gping frame, P1 = flags/features, P2 = extras.

### P0: graph frame and axes

1. Reserve a left gutter for y-axis labels: compute label width from the
   formatted max (e.g. `122.366ms`), right-align, print `ms` unit, 3 decimals
   when width allows, fewer on narrow terminals. Draw `│` after the gutter on
   every graph row and `└` plus `─` across the bottom edge.
2. Add horizontal reference labels at evenly spaced fractions of the y range
   (~6-7 labels, rounded nice values like gping shows) on the rows where they
   fall; other rows keep the bare `│`.
3. Add an x-axis time row under `└───`: three timestamps (start, middle, end)
   as `HH:MM:SS`, aligned left, center, right of the plot area.
4. Shift the braille plot to start after the gutter and use the full height
   above the axis row; keep newest at the right edge.
5. Scale y from the window max with a padded ceiling so the top grid label
   sits above the top sample, and recompute labels each frame.

### P0: layout and stats

6. Move stats into the top line to match gping: target text (host and
   resolved IP if available, else host) on the left; stats right-aligned:
   `last`, `min`, `max`, `avg`, `jtr`, `p95`, `t/o`.
7. Lay stats out in non-overlapping columns computed from terminal width;
   drop low-priority fields (`p95`, `jtr`, then `t/o`) on narrow terminals
   instead of colliding like gping does at 80/120 cols.
8. Add the missing statistics to Ping_Stats: jitter (mean absolute difference
   of successive received latencies), p95 (nearest-rank over received
   samples), and a `Timeouts` counter (lost samples, displayed as `t/o`).
9. Remove the `q to quit` footer line (gping has none) or gate it behind a
   wide-terminal/optional flag; keep the bottom axis as the last row.
10. Keep `x` loss markers only if they do not disturb the gap style; gping's
    graph leaves a gap on timeouts and reports them through `t/o`. Preferred:
    break the line (gap) and show `t/o` in the header.

### P0: color and typography

11. Match gping styling: dim/gray axis labels, colored stats (accent for
    normal values, red/yellow on high latency or timeouts), one accent color
    for the line (green/cyan choice is fine, document it), no bold page title.
12. Keep 1-decimal stats optional; align decimals to fixed width so values do
    not jitter the columns.

### P1: window semantics needed for the axes

13. Make the graph window time-based in seconds (`-b`, default 30) to match
    the x-axis timestamps; store a timestamp per sample; keep the sample
    count cap only as a safety bound.
14. Support `-n` watch interval (default 0.2 s like gping) instead of hard
    `ping -i 1`, and derive the axis span from `-b`.
15. Support `--ymin`, `--ymax`, `-0` (ymin = 0) in the axis scaling.
16. `-s/--simple-graphics`: dot characters instead of braille.

### P2: multi-series and extras

17. Multiple hosts overlaid on one graph with per-host colors and a host
    legend on the left (gping colors each series; needs library chart
    datasets with several line styles).
18. `--clear` clear graph on exit; raw args passthrough; TCP mode and `--cmd`
    remain deferred per the parity tracker.

## Library work this implies

- Add `Tui.Widgets.Chart` (or `Tui.Chart`): gutter + y labels + axis lines +
  x labels + plot area, taking bounds, tick count, label format, and datasets
  (one or more polylines using Tui.Canvas). Pure, headless, snapshot-tested
  through Tui.Testing (text + SVG goldens), no terminal needed.
- Keep the app render in Ping_Render pure (already takes Summary/Hist) and
  add the time axis labels as injected clock values for deterministic
  snapshots.
- Extend Ping_Stats with jitter/p95/timeouts and tests.
- Update snapshot goldens (`ping_fixture.txt/.svg`) and add a 120x30 fixture
  matching the gping reference capture for review.
