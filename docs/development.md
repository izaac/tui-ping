# tui-ping development notes

## Build profiles

    alr build                # development
    alr build --release      # release binary bin/tui_ping
    alr build --validation   # warnings as errors, style checks, validity checks

`just build`, `just validate`, `just test` and `just clean` wrap the Alire commands for this crate.

## C shim security audit

tui-ping has no application C shim; the only C source is the test-only
`tests/interactive/src/pty_bridge.c` shared with tui and tui-du. `just c-audit` runs the per-repo
vendored copy `tools/c_audit.sh` (byte-identical to `../tui/tools/c_audit.sh`; keep the copies in
sync when changing the gate). `.github/workflows/c-audit.yml` runs the same gate standalone with
only its own SHA-pinned checkout; the tools are apt-installed (not hermetic or pinned, a future
hygiene stage).

The gate covers strict C11 compile with `clang` and `gcc` (including `-fanalyzer`, `-Werror`,
`-fstack-protector-strong`, and `-O2 -D_FORTIFY_SOURCE=2` on Linux), `clang --analyze`,
`clang-tidy`, `cppcheck`, `flawfinder` level 3+, ASan+UBSan `tests/c/test_pty_bridge.py` against a
sanitized bridge, Valgrind on Linux, and the CBMC harnesses in `tests/c/formal/cbmc_pty_bridge.c`.

Findings fixed in `pty_bridge.c` (shared with tui and tui-du):

- Medium: `write_all` returned success or spun when `write` returned 0, and accepted `n > len`;
  `n <= 0` or `n > len` now fails with -1 (CWE-835). `now_ms` used an uninitialized `timespec` when
  `clock_gettime` failed and could overflow `tv_sec * 1000` or the drain deadline (CWE-457/CWE-190);
  it now zero-initializes, checks the call, saturates and clamps.
- Medium: `child_pid` was `volatile pid_t` instead of `volatile sig_atomic_t`, the handler modified
  `errno`, and `signal()` had implementation-defined restart semantics; the handler now preserves
  `errno`, uses non-restarting `sigaction` with failure cleanup, and `child_pid` is `sig_atomic_t`.
- Low: early `grantpt`/`unlockpt`/`ptsname`/`fork` errors leaked the pty master; the child ignored
  `setsid`, `TIOCSCTTY` and `dup2` failures; the dead `child_done` store and `fprintf` usage call
  were removed. ASan/UBSan, Valgrind and CBMC (`write_all`, `now_ms`) pass.

Suppressions and limitations match the family-wide list in
`../tui/docs/development.md#c-shim-security-audit`: `clang-tidy` excludes
`bugprone-easily-swappable-parameters`, `cert-err33-c` and the C11 Annex K buffer-handling check;
`gcc -fanalyzer` disables only the intentional stdio `dup2` leak warning on `pty_bridge`;
`flawfinder` blocks level 3+ with inline justification for the `execvp` test-subject call; CBMC
bounds are small fixed harness arrays; Frama-C is not used for this repo; Valgrind on the loopback
pty smoke showed no C errors and only the existing 16-byte Ada `new ANSI_Backend` leak in
`tui_ping.adb` (outside the C shims, left as a follow-up).

Tool versions recorded for this audit (2027-01-01): macOS Apple clang 21.0.0, clang-tidy 21.1.8,
cppcheck 2.23.0, flawfinder 2.0.20, gcc 16.2.0, CBMC 6.11.0, Python 3.15.3; Linux x86_64 NixOS
clang/clang-tidy 21.1.8, cppcheck 2.22.0, flawfinder 2.0.20, gcc 16.2.0, CBMC 6.11.0, Valgrind
3.27.1, Python 3.14.10. The script prints the exact versions at the start of each run, including
Ubuntu apt runs in CI.
