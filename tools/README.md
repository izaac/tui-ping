# TUI capture and screen comparison tools

Small dependency-free Python tools used to compare terminal UIs visually (gping vs tui-ping,
before/after layout changes, regression evidence).

Shared tooling lives in the sibling `tui-support` repository pinned at signed tag `v0.1.0`
(`9eb44f732e04b7997c47dd3ea1442ca5a80464f9`). `ansi_screen.py`, `pty_capture.py`,
`apply_gnatdoc_theme.py`, `fix_gnatdoc_links.py`, `gen_docs.sh`, `py_check.sh`, `c_audit.sh` and the
shared tests are relative symlinks into `../../tui-support/tools/` (see
`../tui-support/tools/README.md`). Running them from this repository requires the sibling
`tui-support` checkout at `../tui-support`; CI checks out the pinned commit SHA as a sibling
directory. `tools/README.md` is specific to tui-ping.

- `pty_capture.py`: runs a command on a fresh pty with a fixed window size and records the raw ANSI
  stream. Interactive commands are stopped after `--seconds` with `q` and Ctrl-C; one-shot commands
  exit on their own and the capture finishes immediately. With `--stats` it also prints
  `capture_bytes`, `elapsed_ms`, the child peak RSS as `maxrss_bytes` (Linux: sampled from the
  child's `/proc/<pid>/status` VmHWM because `ru_maxrss` includes the Python parent; macOS:
  `ru_maxrss` bytes) and `exit_status`.
- `ansi_screen.py`: replays a raw capture (CUP/CHA/VPA, relative moves, ED/EL, ICH/DCH, save/restore
  cursor, SGR ignored) into the final text grid. Braille glyphs are single cells; colors are not
  shown.
- `py_check.sh`: shared strict Python gate (`just py-check`); the app keeps its `tests/c/` pty
  bridge tests and `pyproject.toml` overrides.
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

Run `just py-check` from the repository root for the full strict gate (ruff, format check, mypy,
bandit, tests and property tests); `just py-fmt` formats with ruff.
