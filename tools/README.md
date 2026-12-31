# TUI capture and screen comparison tools

Small dependency-free Python tools used to compare terminal UIs visually (gping vs tui-ping,
before/after layout changes, regression evidence).

- `pty_capture.py`: runs a command on a fresh pty with a fixed window size, records the raw ANSI
  stream for N seconds, then sends `q` and Ctrl-C. With `--stats` it also prints `capture_bytes`,
  `elapsed_ms` and the child peak RSS as `maxrss_bytes` (Linux: sampled from the child's
  `/proc/<pid>/status` VmHWM because `ru_maxrss` includes the Python parent; macOS: `ru_maxrss`
  bytes).
- `ansi_screen.py`: replays a raw capture (CUP/CHA/VPA, relative moves, ED/EL, ICH/DCH, save/restore
  cursor, SGR ignored) into the final text grid. Braille glyphs are single cells; colors are not
  shown.
- `test_ansi_screen.py`: deterministic parser checks, run in CI.

## Compare gping and tui-ping

From the tui-ping repo root (gping is `nix shell nixpkgs#gping -c gping` if not installed):

    python3 tools/pty_capture.py --cols 120 --rows 30 --seconds 12 \
      --out /tmp/gping.raw -- gping 1.1.1.1
    python3 tools/ansi_screen.py --cols 120 --rows 30 /tmp/gping.raw \
      > /tmp/gping.txt

    python3 tools/pty_capture.py --cols 120 --rows 30 --seconds 12 \
      --out /tmp/tuiping.raw -- bin/tui_ping 1.1.1.1
    python3 tools/ansi_screen.py --cols 120 --rows 30 /tmp/tuiping.raw \
      > /tmp/tuiping.txt

    diff -u /tmp/gping.txt /tmp/tuiping.txt

Reference captures from this procedure are in `docs/visual-parity/` and the change list is
`docs/gping-visual-parity.md`. For color-accurate snapshots of tui-ping views use `Tui.Testing` SVG
goldens (`alr test` / `UPDATE_SNAPSHOTS=1`) instead.
