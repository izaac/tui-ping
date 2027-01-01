# Fuzzing

Pure Ada stdin harnesses for the parser, CLI and stats logic. They compile the app sources directly
without the `tui` dependency using validation switches
(`-gnat2022 -gnatwa -gnatwe -gnato -gnatVa -gnata -gnaty3 -gnatyM79 -gnaty`), so contracts and
assertions run on every call.

## Harnesses

- `fuzz_ping_parse`: splits stdin into LF/CRLF lines up to 64 KiB total and calls
  `Ping_Parse.Parse_Line`. Lines over 4 KiB are checked as a 4 KiB prefix and suffix; found,
  default, lost and reply time invariants are verified. Arbitrary control and UTF-8 bytes pass
  through safely.
- `fuzz_ping_cli`: decodes LF or NUL separated tokens (up to 32 arguments of 128 bytes) and calls
  `Ping_CLI.Parse`, checking the `Bad_Args` and `Run` Post conditions plus version and help text.
- `fuzz_ping_stats`: feeds parsed lines and byte-derived finite samples into `Ping_Stats.Add`,
  `Push`, `Window_Max`, `Jitter` and `P95`, checking counters, latency bounds, window maximum,
  jitter and P95 ranges.

## Seeds and dictionaries

`seeds/<harness>/` holds macOS and Linux reply lines, timeouts, malformed and long lines, CRLF,
control and UTF-8 bytes, CLI flag forms and errors, and sample streams that wrap the history window.
`dicts/<harness>.dict` holds AFL++ tokens for the same grammars.

## Running

    sh tests/fuzz/run_fuzz.sh --smoke
    sh tests/fuzz/run_fuzz.sh --seconds 20 --afl-out fuzz-out
    sh tests/fuzz/run_fuzz.sh --dumb --seconds 20
    sh tests/fuzz/run_fuzz.sh --harness fuzz_ping_parse --no-build

Options are `--seconds N` (default 20 per harness), `--harness NAME`, `--afl-out DIR`, `--dumb`,
`--smoke` and `--no-build`. On Linux the default runs `afl-fuzz -Q` (coverage-guided AFL++ QEMU
mode); `--dumb` runs `afl-fuzz -n` (dumb mutation mode, no QEMU or `afl-qemu-trace` requirement).
Both set `AFL_SKIP_CPUFREQ`, `AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES` and `AFL_NO_UI`, print
`edges_found`, `bitmap_cvg`, `crashes` and `hangs` from `fuzzer_stats`, and fail on crashes, hangs
or AFL failures. Output goes to a temporary directory that is cleaned on exit unless `--afl-out` is
given. On macOS, `--smoke` runs every seed and empty input through the binaries without AFL, and
`--dumb` falls back to the same smoke run. `just fuzz` wraps the script.

## CI

`.github/workflows/fuzz.yml` runs on pushes to main, pull requests, workflow dispatch and a weekly
schedule on `ubuntu-latest`. It installs Nix and runs the script with `gnat`, `gprbuild` and
`aflplusplus` using `--dumb` for 20 seconds per harness, because the AFL++ QEMU fork server fails on
the GitHub runner while coverage-guided QEMU mode remains the local Linux/plex default. Output is
tarred to `fuzz-artifacts.tgz` and uploaded as a single artifact.
