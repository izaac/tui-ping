# tui-ping development notes

## Build profiles

    alr build                # development
    alr build --release      # release binary bin/tui_ping
    alr build --validation   # warnings as errors, style checks, validity checks

`just build`, `just validate`, `just test` and `just clean` wrap the Alire commands for this crate.

## Shared tools

`tools/` keeps relative symlinks into the sibling `../tui-support` checkout pinned at signed tag
`v0.1.3` (`f1471131e8109ce74d516ffb589932c2bc0b499e`): `ansi_screen.py`, `pty_capture.py`,
`apply_gnatdoc_theme.py`, `fix_gnatdoc_links.py`, `gen_docs.sh`, `py_check.sh`, `c_audit.sh`,
`md_check.sh`, `nix_pinned.sh`, `pins.sh` and the shared test files. Local development needs
`tui-support` cloned next to `tui-ping`; CI checks out `izaac/tui-support` at the pinned commit SHA
as a sibling directory. S3a also symlinks the shared test-only `tests/interactive/src/pty_bridge.c`,
`capture_filter.ads/.adb`, and `tests/fuzz/src/fuzz_support.ads/.adb` from `../tui-support`, sources
the shared fuzz helper/runner from `../tui-support/fuzz/`, and delegates `packaging/` scripts to
`../tui-support/packaging/` with per-app metadata in `packaging/app.conf`. S3a assets shipped in
signed `v0.1.1`; S3b tools and composite actions shipped in signed `v0.1.2`
(`0e7fe68e5d89ed3e2c2c1b0986a1f9851926c94d`); S3c shipped in signed `v0.1.3`
(`f1471131e8109ce74d516ffb589932c2bc0b499e`) with Nix-pinned C audit tools, hermetic smoke
containers and native packaging (no Ruby/fpm), and workflows and docs pin `v0.1.3`.
`tools/README.md` is specific to tui-ping.

## C shim security audit

tui-ping has no application C shim; the only C source is the test-only
`tests/interactive/src/pty_bridge.c` (canonical copy in `../tui-support/tests/interactive/src/`,
symlinked here) shared with tui and tui-du. `just c-audit` runs the shared `tools/c_audit.sh`
symlink into `../tui-support`; CI calls the shared `.github/actions/c-audit` composite action, which
installs pinned Nix and provisions every tool from the pinned nixpkgs revision (no apt packages).
Gate steps, family findings (including the pty bridge fixes), suppressions, tool versions and limits
are canonical in `../tui-support/docs/development.md#c-shim-security-audit`. Repo-specific harnesses
are `tests/c/test_pty_bridge.py` (ASan/UBSan/Valgrind) and `tests/c/formal/cbmc_pty_bridge.c`
(`write_all`, `now_ms`). The loopback pty Valgrind smoke earlier found a 16-byte caller-owned
`ANSI_Backend` leak in `src/tui_ping.adb`; the backend is now a stack `aliased` object passed with
`'Unchecked_Access` and the pty tests pass.

## Python security audit

`just py-check`, `just py-fmt` and `just py-test` invoke the shared `tools/py_check.sh` symlink into
`../tui-support`. The shared gate, strict config rules, pinned nixpkgs toolchain, security controls,
property-test conventions and workflow are canonical in
`../tui-support/docs/development.md#strict-python-gate`. `pyproject.toml` here keeps the same strict
config and per-file overrides; coverage includes the shared tools through the symlinks plus the
app's `tests/c/` pty bridge Python tests. `.github/workflows/python-audit.yml` checks out pinned
support and app siblings and calls the shared `python-audit` composite action on `ubuntu-latest`
with `permissions: contents: read`, `persist-credentials: false`, and no secrets. The pty
integration drivers also run inside `alr test` on Darwin and Linux.

## Supply chain and workflow hardening

Canonical rules for SHA-pinned Actions, composite actions, least-privilege permissions,
credential-free checkouts, dependency review/Dependency Graph, pinned nixpkgs
(`tools/pins.sh`/`tools/nix_pinned.sh`), Markdown checks/downloads, container digest policy and
remaining limits live in
`../tui-support/docs/development.md#ci-composite-actions-and-container-pins`. Repo-specific deltas:

- Workflows: `ci.yml` (build/validation/test and shared `markdown-lint` action), `python-audit.yml`,
  `c-audit.yml`, `prove.yml`, `fuzz.yml`, `packages.yml`, `release.yml`, `apt.yml` (dispatch-only,
  job-level `contents: write` for gh-pages plus `APT_GPG_KEY`/optional `APT_GPG_KEY_ID` secrets used
  only there), and `dependency-review.yml`, plus `.github/dependabot.yml` (`github-actions`, weekly
  grouped); `release.yml` has job-level `contents: write` on tag pushes. All workflows keep
  top-level `contents: read`, all checkouts set `persist-credentials: false`, and no `pull_request`
  workflow references secrets. Dependency Graph and Dependabot security updates are enabled on all
  five repositories (including support, which also carries Dependabot and dependency-review
  workflows); `flake.lock` nixpkgs is unified to `cdaea047...` in `tui-ping`, `tui-du` and `tui-top`
  (`tui` and `tui-support` have no flake; the tool pin lives in `tools/pins.sh`).
- Packaging pins live in `../tui-support/packaging/pins.sh` (Ubuntu 20.04 digest, Alire 2.0.2
  SHA-256, AppImage tool/runtime URLs and hashes); packaging is native (dpkg-deb, pinned nixpkgs
  `rpmbuild` from `../tui-support/tools/pins.sh`, tar, appimagetool) with no Ruby/fpm. App-specific
  names/aliases/docs/smoke hooks live in `packaging/app.conf`. Packages, Release and APT install Nix
  with the pinned nix-installer action and use `packaging/build-linux-packages.sh`; the package
  smoke containers in `packages.yml` are pinned by OCI index digest, install only the local package
  and use the deterministic ping stub for pty smoke, and the `bbt` and `sysinfo` sources are fetched
  at pinned commit SHAs. See `../tui-support/docs/development.md#packaging-and-distribution-notes`.
- Version single source: `alire.toml` holds the release version (`0.2.3`) and `tui ~0.4.0`;
  `Ping_CLI.Version` reads generated `Tui_Ping_Config.Crate_Version`, tests assert `Version`/banner
  against it, and packaging scripts read `alire.toml`. Workflows pin `izaac/tui` at `v0.4.0`
  (`188e0e530abbb994773a363a1dd863d79b9ebebf`). README, man page and parity docs carry the release
  version and are updated on release.
