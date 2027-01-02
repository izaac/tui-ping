#!/bin/sh
# C shim security audit gate for tui and its sibling apps.
#
# Runs the same checks locally and in CI: strict compiler warnings,
# clang static analyzer, clang-tidy, cppcheck, flawfinder, GCC
# -fanalyzer, ASan+UBSan C harnesses, Valgrind (when available) and
# CBMC bounded checks (when available). Tools are expected on PATH; the
# justfile and workflow recipes put the pinned Nix or apt versions there.
#
# Usage: sh tools/c_audit.sh [--repo DIR]
# Environment: C_AUDIT_REQUIRE_ALL=1 fails if an optional tool is missing.

set -eu

ROOT=$(pwd)
if [ "${1:-}" = "--repo" ]; then
   if [ $# -lt 2 ]; then
      echo "usage: sh tools/c_audit.sh [--repo DIR]" >&2
      exit 2
   fi
   ROOT=$2
fi
ROOT=$(CDPATH= cd -- "$ROOT" && pwd)
cd "$ROOT"

REQUIRE_ALL=${C_AUDIT_REQUIRE_ALL:-0}
OS=$(uname -s)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/tui-c-audit.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM

fail() {
   echo "c-audit: FAIL: $*" >&2
   exit 1
}

require_tool() {
   if ! command -v "$1" >/dev/null 2>&1; then
      if [ "$REQUIRE_ALL" = "1" ]; then
         fail "required tool missing: $1"
      fi
      echo "c-audit: skipping $1 (not on PATH)"
      return 1
   fi
   return 0
}

run_timeout() {
   secs=$1
   shift
   if command -v timeout >/dev/null 2>&1; then
      timeout "$secs" "$@"
   else
      perl -e 'alarm shift; exec @ARGV' "$secs" "$@"
   fi
}

SRC_FILES=""
for f in src/posix/tui_ioctl.c src/du_posix_c.c src/tui_top_platform_c.c \
         tests/interactive/src/pty_bridge.c; do
   if [ -f "$ROOT/$f" ]; then
      SRC_FILES="$SRC_FILES $f"
   fi
done
[ -n "$SRC_FILES" ] || fail "no C shims found under $ROOT"

echo "== c-audit: repo $ROOT =="
echo "== tool versions =="
if command -v clang >/dev/null 2>&1; then clang --version | head -n 1; fi
if command -v clang-tidy >/dev/null 2>&1; then
   clang-tidy --version | grep -m1 version || true
fi
if command -v cppcheck >/dev/null 2>&1; then cppcheck --version; fi
if command -v flawfinder >/dev/null 2>&1; then
   flawfinder --version 2>&1 | head -n 1
fi
if command -v gcc >/dev/null 2>&1; then gcc --version | head -n 1; fi
if command -v cbmc >/dev/null 2>&1; then cbmc --version; fi
if command -v valgrind >/dev/null 2>&1; then
   valgrind --version | head -n 1
fi
if command -v frama-c >/dev/null 2>&1; then
   frama-c -version 2>&1 | head -n 1
fi
if command -v python3 >/dev/null 2>&1; then python3 --version; fi

CFLAGS_COMMON="-std=c11 -fstack-protector-strong -Wall -Wextra -Wpedantic \
-Wconversion -Wsign-conversion -Wshadow -Wcast-qual -Wstrict-prototypes \
-Wmissing-prototypes -Wformat=2"

echo "== strict clang and gcc -fanalyzer =="
require_tool clang || true
require_tool gcc || true
for f in $SRC_FILES; do
   abs="$ROOT/$f"
   inc="-I$(dirname "$abs")"
   extra=""
   case "$f" in
      *pty_bridge.c) extra="-Wno-analyzer-fd-leak" ;;
   esac
   if [ "$OS" != "Darwin" ]; then
      gcc_extra="$extra -O2 -D_FORTIFY_SOURCE=2"
   else
      gcc_extra="$extra"
   fi
   # shellcheck disable=SC2086
   clang $CFLAGS_COMMON -Werror $inc -c "$abs" -o "$TMP/obj-clang.o" \
      || fail "clang strict compile: $f"
   # shellcheck disable=SC2086
   gcc $CFLAGS_COMMON -fanalyzer $gcc_extra -Werror $inc -c "$abs" \
      -o "$TMP/obj-gcc.o" || fail "gcc -fanalyzer: $f"
   if [ "$OS" = "Darwin" ] && [ "$f" = "src/tui_top_platform_c.c" ]; then
      # shellcheck disable=SC2086
      clang -U__APPLE__ $CFLAGS_COMMON -Werror $inc -c "$abs" \
         -o "$TMP/obj-clang-stub.o" \
         || fail "clang strict compile (Linux stub branch): $f"
      # shellcheck disable=SC2086
      gcc -U__APPLE__ $CFLAGS_COMMON -fanalyzer $gcc_extra -Werror $inc \
         -c "$abs" -o "$TMP/obj-gcc-stub.o" \
         || fail "gcc -fanalyzer (Linux stub branch): $f"
   fi
done

if require_tool clang; then
   echo "== clang static analyzer =="
   for f in $SRC_FILES; do
      abs="$ROOT/$f"
      inc="-I$(dirname "$abs")"
      # shellcheck disable=SC2086
      if out=$(clang --analyze -Xanalyzer -analyzer-output=text \
         $CFLAGS_COMMON $inc "$abs" -o /dev/null 2>&1); then
         rc=0
      else
         rc=$?
      fi
      findings=$(printf '%s\n' "$out" | grep -F "$abs:" || true)
      if [ "$rc" -ne 0 ] || [ -n "$findings" ]; then
         printf '%s\n' "$findings"
         printf '%s\n' "$out" | tail -n 20
         fail "clang static analyzer reported findings: $f"
      fi
      if [ "$OS" = "Darwin" ] && [ "$f" = "src/tui_top_platform_c.c" ]; then
         # shellcheck disable=SC2086
         if out=$(clang -U__APPLE__ --analyze -Xanalyzer \
            -analyzer-output=text $CFLAGS_COMMON $inc "$abs" \
            -o /dev/null 2>&1); then
            rc=0
         else
            rc=$?
         fi
         findings=$(printf '%s\n' "$out" | grep -F "$abs:" || true)
         if [ "$rc" -ne 0 ] || [ -n "$findings" ]; then
            printf '%s\n' "$findings"
            printf '%s\n' "$out" | tail -n 20
            fail "clang static analyzer (stub) reported: $f"
         fi
      fi
   done
fi

if require_tool clang-tidy; then
   echo "== clang-tidy =="
   tidy_sdk=""
   if [ "$OS" = "Darwin" ]; then
      tidy_sdk="-isysroot $(xcrun --show-sdk-path)"
   fi
   for f in $SRC_FILES; do
      abs="$ROOT/$f"
      inc="-I$(dirname "$abs")"
      out="$TMP/clang-tidy.log"
      # shellcheck disable=SC2086
      if ! clang-tidy --quiet \
         -checks='security-*,cert-*,bugprone-*,clang-analyzer-*,-bugprone-easily-swappable-parameters,-cert-err33-c,-clang-analyzer-security.insecureAPI.DeprecatedOrUnsafeBufferHandling' \
         "$abs" -- -std=c11 $tidy_sdk $inc -Wall -Wextra \
         >"$out" 2>&1; then
         cat "$out"
         fail "clang-tidy could not process: $f"
      fi
      if grep -qF "$abs:" "$out"; then
         grep -F "$abs:" "$out" | head -n 80
         fail "clang-tidy reported findings: $f"
      fi
   done
fi

if require_tool cppcheck; then
   echo "== cppcheck =="
   # shellcheck disable=SC2086
   if ! cppcheck --enable=warning,style,performance,portability \
      --inconclusive --std=c11 --template=gcc --error-exitcode=1 \
      --suppress=missingIncludeSystem \
      $(for f in $SRC_FILES; do printf '%s ' "$ROOT/$f"; done) \
      >"$TMP/cppcheck.log" 2>&1; then
      cat "$TMP/cppcheck.log"
      fail "cppcheck reported findings"
   fi
fi

if require_tool flawfinder; then
   echo "== flawfinder =="
   # shellcheck disable=SC2086
   if ! flawfinder --minlevel=3 --error-level=3 --column \
      $(for f in $SRC_FILES; do printf '%s ' "$ROOT/$f"; done) \
      >"$TMP/flawfinder.log" 2>&1; then
      cat "$TMP/flawfinder.log"
      fail "flawfinder reported level 3+ findings"
   fi
fi

if [ "$OS" = "Darwin" ]; then
   ASAN_ENV="ASAN_OPTIONS=detect_leaks=0:abort_on_error=1"
else
   ASAN_ENV="ASAN_OPTIONS=detect_leaks=1:abort_on_error=1"
fi
UBSAN_ENV="UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1"
SAN_FLAGS="-std=c11 -g -O1 -Wall -Wextra -Wpedantic -Werror -fstack-protector-strong -fsanitize=address,undefined -fno-omit-frame-pointer"

echo "== ASan+UBSan C harnesses =="
if require_tool clang; then
   if [ -f "$ROOT/src/posix/tui_ioctl.c" ]; then
      # shellcheck disable=SC2086
      clang $SAN_FLAGS -I"$ROOT/src/posix" \
         "$ROOT/tests/c/test_tui_ioctl.c" "$ROOT/src/posix/tui_ioctl.c" \
         -o "$TMP/test_tui_ioctl"
      env $ASAN_ENV $UBSAN_ENV "$TMP/test_tui_ioctl"
   fi
   if [ -f "$ROOT/src/du_posix_c.c" ]; then
      # shellcheck disable=SC2086
      clang $SAN_FLAGS -I"$ROOT/src" \
         "$ROOT/tests/c/test_du_posix_c.c" "$ROOT/src/du_posix_c.c" \
         -o "$TMP/test_du_posix_c"
      env $ASAN_ENV $UBSAN_ENV "$TMP/test_du_posix_c"
   fi
   if [ -f "$ROOT/src/tui_top_platform_c.c" ]; then
      # shellcheck disable=SC2086
      clang $SAN_FLAGS -I"$ROOT/src" \
         "$ROOT/tests/c/test_tui_top_platform_c.c" \
         "$ROOT/src/tui_top_platform_c.c" -o "$TMP/test_tui_top_platform_c"
      env $ASAN_ENV $UBSAN_ENV "$TMP/test_tui_top_platform_c"
      if [ "$OS" = "Darwin" ]; then
         # shellcheck disable=SC2086
         clang -U__APPLE__ $SAN_FLAGS -I"$ROOT/src" \
            "$ROOT/tests/c/test_tui_top_platform_c.c" \
            "$ROOT/src/tui_top_platform_c.c" \
            -o "$TMP/test_tui_top_platform_c_stub"
         env $ASAN_ENV $UBSAN_ENV "$TMP/test_tui_top_platform_c_stub"
      fi
   fi
   if [ -f "$ROOT/tests/interactive/src/pty_bridge.c" ] && \
      command -v python3 >/dev/null 2>&1; then
      # shellcheck disable=SC2086
      clang $SAN_FLAGS "$ROOT/tests/interactive/src/pty_bridge.c" \
         -o "$TMP/pty_bridge_asan"
      env $ASAN_ENV $UBSAN_ENV python3 \
         "$ROOT/tests/c/test_pty_bridge.py" "$TMP/pty_bridge_asan"
   fi
fi

if require_tool valgrind; then
   echo "== Valgrind memcheck =="
   VG_FLAGS="--quiet --error-exitcode=99 --leak-check=full \
--errors-for-leak-kinds=definite,indirect --show-leak-kinds=definite,indirect \
--track-origins=yes"
   PLAIN="-std=c11 -g -O1 -Wall -Wextra -Wpedantic -Werror -fstack-protector-strong"
   run_vg() {
      # shellcheck disable=SC2086
      valgrind $VG_FLAGS "$1" || fail "valgrind: $(basename "$1")"
   }
   if [ -f "$ROOT/src/posix/tui_ioctl.c" ]; then
      # shellcheck disable=SC2086
      clang $PLAIN -I"$ROOT/src/posix" "$ROOT/tests/c/test_tui_ioctl.c" \
         "$ROOT/src/posix/tui_ioctl.c" -o "$TMP/vg_tui_ioctl"
      run_vg "$TMP/vg_tui_ioctl"
   fi
   if [ -f "$ROOT/src/du_posix_c.c" ]; then
      # shellcheck disable=SC2086
      clang $PLAIN -I"$ROOT/src" "$ROOT/tests/c/test_du_posix_c.c" \
         "$ROOT/src/du_posix_c.c" -o "$TMP/vg_du_posix_c"
      run_vg "$TMP/vg_du_posix_c"
   fi
   if [ -f "$ROOT/src/tui_top_platform_c.c" ]; then
      # shellcheck disable=SC2086
      clang $PLAIN -I"$ROOT/src" \
         "$ROOT/tests/c/test_tui_top_platform_c.c" \
         "$ROOT/src/tui_top_platform_c.c" -o "$TMP/vg_ttop"
      run_vg "$TMP/vg_ttop"
   fi
   if [ -f "$ROOT/tests/interactive/src/pty_bridge.c" ] && \
      command -v python3 >/dev/null 2>&1; then
      # shellcheck disable=SC2086
      clang $PLAIN "$ROOT/tests/interactive/src/pty_bridge.c" \
         -o "$TMP/vg_pty_bridge"
      python3 "$ROOT/tests/c/test_pty_bridge.py" --valgrind \
         "$TMP/vg_pty_bridge"
   fi
fi

if require_tool cbmc; then
   echo "== CBMC bounded verification =="
   run_cbmc() {
      harness=$1
      fn=$2
      unwind=$3
      log="$TMP/cbmc-$fn.log"
      if ! run_timeout 60 cbmc "$ROOT/$harness" --function "$fn" \
         --bounds-check --pointer-check --signed-overflow-check \
         --unwind "$unwind" >"$log" 2>&1; then
         tail -n 60 "$log"
         fail "cbmc failed or timed out: $fn"
      fi
      if ! grep -q "VERIFICATION SUCCESSFUL" "$log"; then
         tail -n 60 "$log"
         fail "cbmc did not prove: $fn"
      fi
   }
   if [ -f "$ROOT/src/posix/tui_ioctl.c" ]; then
      run_cbmc tests/c/formal/cbmc_tui_ioctl.c harness_ioctl 12
   fi
   if [ -f "$ROOT/src/du_posix_c.c" ]; then
      run_cbmc tests/c/formal/cbmc_du_posix_c.c harness_lstat 12
   fi
   if [ -f "$ROOT/tests/interactive/src/pty_bridge.c" ]; then
      run_cbmc tests/c/formal/cbmc_pty_bridge.c harness_write_all 12
      run_cbmc tests/c/formal/cbmc_pty_bridge.c harness_now_ms 12
   fi
   if [ -f "$ROOT/src/tui_top_platform_c.c" ]; then
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c harness_copy_bounded 20
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c harness_sat_add 20
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c harness_ticks_to_ns 20
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c harness_net_slot 20
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c \
         harness_proc_conversions 20
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c \
         harness_format_procargs2 20
      run_cbmc tests/c/formal/cbmc_tui_top_platform_c.c harness_readlink 20
   fi
fi

if [ -f "$ROOT/src/tui_top_platform_c.c" ]; then
   if require_tool frama-c; then
      echo "== Frama-C WP/RTE =="
      run_frama() {
         fn=$1
         log="$TMP/frama-$fn.log"
         if ! run_timeout 60 frama-c -wp -wp-rte \
            -cpp-command "gcc -C -E -I src" -wp-fct "$fn" \
            "$ROOT/src/tui_top_platform_c.c" >"$log" 2>&1; then
            tail -n 40 "$log"
            fail "frama-c failed or timed out: $fn"
         fi
         if ! awk '/Proved goals:/ { if ($4 != $6) exit 1; found=1 }
                    END { if (!found) exit 1 }' "$log"; then
            tail -n 40 "$log"
            fail "frama-c did not prove all goals: $fn"
         fi
      }
      run_frama tui_top_ticks_to_ns
      run_frama sat_add_u64
   fi
fi

echo "c-audit: OK ($ROOT)"
