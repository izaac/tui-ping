#!/bin/sh
# Build the pure-logic fuzz harnesses and run AFL++ in QEMU mode on Linux.
# On macOS use --smoke to run the seeds through the harness binaries only.
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

SECONDS_PER_HARNESS=20
ONLY_HARNESS=
AFL_OUT=
SMOKE=0
NO_BUILD=0
HARNESSES="fuzz_ping_parse fuzz_ping_cli fuzz_ping_stats"

usage() {
   cat <<'EOF'
Usage: run_fuzz.sh [--seconds N] [--harness NAME] [--afl-out DIR]
                   [--smoke] [--no-build]

Options:
  --seconds N    Seconds to fuzz each harness (default: 20)
  --harness NAME Run only one harness
  --afl-out DIR  Keep AFL output and logs under DIR instead of a temp dir
  --smoke        Run seeds and empty input through the binaries, no AFL
  --no-build     Skip gprbuild
EOF
}

while [ "$#" -gt 0 ]; do
   case "$1" in
      --seconds)
         [ "$#" -ge 2 ] || { echo "--seconds needs a value" >&2; exit 2; }
         SECONDS_PER_HARNESS=$2
         shift 2
         ;;
      --harness)
         [ "$#" -ge 2 ] || { echo "--harness needs a value" >&2; exit 2; }
         ONLY_HARNESS=$2
         shift 2
         ;;
      --afl-out)
         [ "$#" -ge 2 ] || { echo "--afl-out needs a value" >&2; exit 2; }
         AFL_OUT=$2
         shift 2
         ;;
      --smoke)
         SMOKE=1
         shift
         ;;
      --no-build)
         NO_BUILD=1
         shift
         ;;
      -h|--help)
         usage
         exit 0
         ;;
      *)
         echo "unknown option: $1" >&2
         usage >&2
         exit 2
         ;;
   esac
done

case "$SECONDS_PER_HARNESS" in
   ''|*[!0-9]*)
      echo "--seconds must be a positive integer" >&2
      exit 2
      ;;
esac
[ "$SECONDS_PER_HARNESS" -ge 1 ] || {
   echo "--seconds must be a positive integer" >&2
   exit 2
}

if [ -n "$ONLY_HARNESS" ]; then
   case " $HARNESSES " in
      *" $ONLY_HARNESS "*) SELECTED=$ONLY_HARNESS ;;
      *)
         echo "unknown harness: $ONLY_HARNESS" >&2
         echo "harnesses: $HARNESSES" >&2
         exit 2
         ;;
   esac
else
   SELECTED=$HARNESSES
fi

if [ "$NO_BUILD" -eq 0 ]; then
   echo "== Build fuzz harnesses =="
   (cd "$SCRIPT_DIR" && gprbuild -p -P fuzz.gpr)
fi

for h in $SELECTED; do
   [ -x "$SCRIPT_DIR/bin/$h" ] || {
      echo "missing harness binary: $SCRIPT_DIR/bin/$h" >&2
      exit 1
   }
   [ -d "$SCRIPT_DIR/seeds/$h" ] || {
      echo "missing seeds: $SCRIPT_DIR/seeds/$h" >&2
      exit 1
   }
done

if [ "$SMOKE" -ne 1 ] && [ "$(uname -s)" != "Linux" ]; then
   echo "AFL++ QEMU mode requires Linux; running seed smoke on $(uname -s)"
   SMOKE=1
fi

if [ "$SMOKE" -eq 1 ]; then
   FAILED=0
   for h in $SELECTED; do
      count=0
      for seed in "$SCRIPT_DIR/seeds/$h"/*; do
         [ -f "$seed" ] || continue
         count=$((count + 1))
         if ! "$SCRIPT_DIR/bin/$h" < "$seed" >/dev/null; then
            echo "smoke FAIL: $h seed $seed" >&2
            FAILED=1
         fi
      done
      if [ "$count" -eq 0 ]; then
         echo "no seeds for $h" >&2
         FAILED=1
      fi
      if ! "$SCRIPT_DIR/bin/$h" < /dev/null >/dev/null; then
         echo "smoke FAIL: $h empty input" >&2
         FAILED=1
      fi
      echo "smoke $h: $count seeds + empty input ok"
   done
   exit "$FAILED"
fi

for tool in afl-fuzz afl-qemu-trace; do
   command -v "$tool" >/dev/null 2>&1 || {
      echo "$tool not found; install AFL++ (for example nixpkgs#aflplusplus)" >&2
      exit 1
   }
done

TMP_BASE=
cleanup() {
   if [ -n "$TMP_BASE" ]; then
      rm -rf "$TMP_BASE"
   fi
}
trap cleanup EXIT HUP INT TERM

if [ -n "$AFL_OUT" ]; then
   OUT_ROOT=$AFL_OUT
   mkdir -p "$OUT_ROOT"
else
   TMP_BASE=$(mktemp -d "${TMPDIR:-/tmp}/tui-ping-fuzz.XXXXXX")
   OUT_ROOT=$TMP_BASE
fi

get_stat() {
   awk -v key="$1" '
      {
         name = $0
         sub(/:.*/, "", name)
         gsub(/[ \t]+$/, "", name)
         if (name == key) {
            val = $0
            sub(/^[^:]*:/, "", val)
            gsub(/^[ \t]+|[ \t]+$/, "", val)
            last = val
         }
      }
      END { print last }
   ' "$2"
}

FAILED=0
for h in $SELECTED; do
   BIN="$SCRIPT_DIR/bin/$h"
   SEEDS="$SCRIPT_DIR/seeds/$h"
   HARNESS_OUT="$OUT_ROOT/$h"
   LOG="$HARNESS_OUT/afl.log"
   DICT="$SCRIPT_DIR/dicts/$h.dict"
   rm -rf "$HARNESS_OUT"
   mkdir -p "$HARNESS_OUT"
   echo "== Fuzz $h for ${SECONDS_PER_HARNESS}s =="
   set +e
   if [ -f "$DICT" ]; then
      AFL_SKIP_CPUFREQ=1 \
      AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1 \
      AFL_NO_UI=1 \
         afl-fuzz -Q -V "$SECONDS_PER_HARNESS" \
            -i "$SEEDS" -o "$HARNESS_OUT" -x "$DICT" -- "$BIN" \
            >"$LOG" 2>&1
   else
      AFL_SKIP_CPUFREQ=1 \
      AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1 \
      AFL_NO_UI=1 \
         afl-fuzz -Q -V "$SECONDS_PER_HARNESS" \
            -i "$SEEDS" -o "$HARNESS_OUT" -- "$BIN" \
            >"$LOG" 2>&1
   fi
   RC=$?
   set -e
   STATS="$HARNESS_OUT/default/fuzzer_stats"
   if [ ! -f "$STATS" ]; then
      echo "$h: AFL failed (exit $RC), no fuzzer_stats; log tail:" >&2
      tail -n 40 "$LOG" >&2 || true
      FAILED=1
      continue
   fi
   EDGES=$(get_stat edges_found "$STATS")
   CVG=$(get_stat bitmap_cvg "$STATS")
   CRASHES=$(get_stat saved_crashes "$STATS")
   HANGS=$(get_stat saved_hangs "$STATS")
   echo "$h: edges_found=$EDGES bitmap_cvg=$CVG crashes=$CRASHES hangs=$HANGS"
   if [ "$RC" -ne 0 ]; then
      echo "$h: AFL exited $RC" >&2
      FAILED=1
   fi
   if [ -z "$EDGES" ] || [ -z "$CVG" ] || [ -z "$CRASHES" ] || [ -z "$HANGS" ]; then
      echo "$h: missing stats in $STATS" >&2
      FAILED=1
   else
      if [ "$CRASHES" -ne 0 ] || [ "$HANGS" -ne 0 ]; then
         echo "$h: crashes or hangs found; see $HARNESS_OUT/default" >&2
         tail -n 40 "$LOG" >&2 || true
         FAILED=1
      fi
   fi
done

if [ -n "$AFL_OUT" ]; then
   echo "AFL output kept in $OUT_ROOT"
fi
exit "$FAILED"
