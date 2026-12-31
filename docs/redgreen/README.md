# Red-green evidence: variadic ioctl stack smash

Subject: the `tui-ping` app, exercised through the pty integration harness in
`tests/interactive/src/pty_driver.adb` against `127.0.0.1`.

Broken baseline: commit `0bfb5da` of the `tui` library. The Ada bindings imported the variadic C
function `ioctl` directly. On arm64 a variadic call reads its third argument from the stack, so the
call stack was smashed during terminal setup.

Failure mode (`red-app.log`):

- Header timeout: the pty driver never matched the `TUI Ping Monitor` header or the `sent` stats
  line because the child crashed before drawing. (These logs predate the P0 stats header; the pty
  driver now matches the target string and the `last` stats label.)
- No restore sequences: `ESC[?1049l` (alt screen leave) and `ESC[?25h` (cursor show) were never
  captured.
- Nonzero exit: exit status 1 instead of 0.

Fix: a fixed-argument C shim `tui_ioctl3` in the `tui` library (`src/posix/tui_ioctl.c`), bound from
Ada. `green-app.log` shows all checks pass: header and stats matched, exit status 0, alt screen
enter/leave and cursor hide/show captured.

Rerun: `alr test` from the repository root. The test action runs the AUnit suite, then builds
`tui_ping` and the pty driver and runs the pty integration check.

## Red-green evidence: pty bridge teardown with orphaned grandchild

Subject: `tests/interactive/src/pty_bridge.c`, the pty relay used by the interactive harness
(identical copy in both repositories).

Failure mode: the subject exits and is reaped (`child_done=1`) while a grandchild in the same
process group survives. When stdin later reaches EOF, teardown skipped `kill(-pid, SIGKILL)` because
of the `!child_done` guard, so the grandchild survived. It also kept the pty slave open; on Linux
that makes the final unbounded drain `read(master)` block forever (CI hang), and it leaks the
process on every platform. On macOS the slave is revoked when the session leader exits, so the drain
returns EIO instead of hanging, but the orphan still leaks.

Red (`red-bridge.log`): `sleep 0.5 | pty_bridge sh -c 'trap "" HUP; sleep 30 & exit 0'` exits with
status 0 and leaves a surviving `sleep 30` pid.

Fix: always kill the subject process group with `kill(-pid, SIGKILL)` (ignoring ESRCH) on stdin EOF
or error and again after the main loop, even when the leader was already reaped; then reap the
leader if needed and replace the unbounded drain with a bounded poll loop (200 ms slices, 1 s total
cap).

Green (`green-bridge.log`): the same command exits in 0.55 s with no surviving sleep process.

## Automated orphan-teardown regression check

Orphan teardown is now enforced by the pty driver itself, not only by manual logs.
`tests/interactive/src/pty_driver.adb` spawns the bridge with
`sh -c 'trap "" HUP; sleep 31.5 & exit 0'`, closes the bridge's stdin pipe (the public
`GNAT.Expect.Get_Input_Fd` plus `GNAT.OS_Lib.Close`, because `GNAT.Expect.Close_Input` sits in the
private part of GNAT 16.2), and asserts within 5 s that the bridge exits with status 0 and that
`pgrep -f 'sleep 31[.]5'` finds no survivor. On failure the driver kills any leftover sleeper so
reruns stay clean. The check counts in the suite total (8 pty checks for tui, 9 for tui-ping).

Red (`red-orphan.log`): the pre-fix bridge from the git index, built in a scratch copy of the
interactive crate, fails the check. The bridge does not terminate within the 5 s bound and the
orphan sleeper survives.

Green (`green-orphan.log`): the fixed bridge passes every pty check, including orphan teardown.
