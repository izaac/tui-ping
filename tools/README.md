# tui-ping local tools

Shared tooling and full usage notes (`pty_capture.py`, `ansi_screen.py`, `gen_docs.sh`,
`py_check.sh`, `c_audit.sh`, `md_check.sh`, `nix_pinned.sh`, `pins.sh` and the shared Python tests)
live in the sibling `tui-support` repository and are canonical in
[`tui-support/tools/README.md`](https://github.com/izaac/tui-support/blob/v0.1.3/tools/README.md)
and
[`tui-support/docs/development.md`](https://github.com/izaac/tui-support/blob/v0.1.3/docs/development.md).
This repository keeps relative symlinks under `tools/` into `../../tui-support/tools/`; local
development requires the sibling checkout at `../tui-support`, and CI checks out the pinned support
commit as a sibling directory. The current pin is signed tag `v0.1.3`
(`f1471131e8109ce74d516ffb589932c2bc0b499e`); S3a assets shipped in `v0.1.1`, S3b shared tools and
composite actions shipped in signed `v0.1.2`, and S3c (Nix-pinned C audit tools, hermetic smoke
containers, native packaging without Ruby/fpm) shipped in signed `v0.1.3`.

tui-ping-specific pieces and deltas:

- `tests/c/test_pty_bridge.py` and `tests/c/formal/cbmc_pty_bridge.c`: pty bridge Python and CBMC
  tests run through the shared `c_audit.sh` gate.
- `pyproject.toml`: strict Python config with app overrides; `tests/` and the app's `tests/c/`
  scripts extend the shared gate.
- `docs/gping-visual-parity.md`: command-by-command visual comparison notes and reference captures
  in `docs/visual-parity/`.

## Compare gping and tui-ping

From the tui-ping repo root (gping is
`nix shell github:NixOS/nixpkgs/cdaea047fcab9e534ffff5011e32872ec500665d#gping -c gping` if not
installed):

    python3 tools/pty_capture.py --cols 120 --rows 30 --seconds 12 \
      --out /tmp/gping.raw -- gping 1.1.1.1
    python3 tools/ansi_screen.py --cols 120 --rows 30 /tmp/gping.raw \
      > /tmp/gping.txt

    python3 tools/pty_capture.py --cols 120 --rows 30 --seconds 12 \
      --out /tmp/tuiping.raw -- bin/tui_ping 1.1.1.1
    python3 tools/ansi_screen.py --cols 120 --rows 30 /tmp/tuiping.raw \
      > /tmp/tuiping.txt

    diff -u /tmp/gping.txt /tmp/tuiping.txt

For color-accurate snapshots of tui-ping views use `Tui.Testing` SVG goldens (`alr test` /
`UPDATE_SNAPSHOTS=1`). Run `just py-check` for the strict Python gate.
