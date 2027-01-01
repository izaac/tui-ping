#!/bin/sh
# Build the pure-logic fuzz harnesses and run AFL++ in QEMU mode on Linux.
# On macOS use --smoke to run the seeds through the harness binaries only;
# --dumb uses AFL++ dumb mode (-n, no QEMU or afl-qemu-trace) on Linux and
# falls back to --smoke on macOS.
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

SECONDS_PER_HARNESS=20
ONLY_HARNESS=
AFL_OUT=
SMOKE=0
NO_BUILD=0
DUMB=0
HARNESSES="fuzz_ping_parse fuzz_ping_cli fuzz_ping_stats"

usage() {
   cat <<'EOF'
Usage: run_fuzz.sh [--seconds N] [--harness NAME] [--afl-out DIR]
                   [--dumb] [--smoke] [--no-build]

Options:
  --seconds N    Seconds to fuzz each harness (default: 20)
  --harness NAME Run only one harness
  --afl-out DIR  Keep AFL output and logs under DIR instead of a temp dir
  --dumb         Use AFL++ dumb mode (-n, no QEMU) instead of QEMU (-Q)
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
      --dumb)
         DUMB=1
         shift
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
   if [ "$DUMB" -eq 1 ]; then
      echo "AFL++ --dumb mode runs on Linux CI; running seed smoke on $(uname -s)"
   else
      echo "AFL++ QEMU mode requires Linux; running seed smoke on $(uname -s)"
   fi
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

if [ "$DUMB" -eq 1 ]; then
   MODE_FLAG=-n
   TOOLS="afl-fuzz"
else
   MODE_FLAG=-Q
   TOOLS="afl-fuzz afl-qemu-trace"
fi
for tool in $TOOLS; do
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

get_plot_stat() {
   awk -F', *' -v key="$1" '
      /^#/ {
         for (i = 1; i <= NF; i++) {
            name = $i
            sub(/^# */, "", name)
            col[name] = i
         }
         next
      }
      NF > 0 {
         for (name in col) {
            vals[name] = $(col[name])
         }
      }
      END {
         val = vals[key]
         gsub(/^[ \t]+|[ \t]+$/, "", val)
         print val
      }
   ' "$2"
}

count_files() {
   dir=$1
   n=0
   if [ -d "$dir" ]; then
      for f in "$dir"/*; do
         [ -f "$f" ] || continue
         case "$f" in
            */README.txt) ;;
            *) n=$((n + 1)) ;;
         esac
      done
   fi
   echo "$n"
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
         afl-fuzz "$MODE_FLAG" -V "$SECONDS_PER_HARNESS" \
            -i "$SEEDS" -o "$HARNESS_OUT" -x "$DICT" -- "$BIN" \
            >"$LOG" 2>&1
   else
      AFL_SKIP_CPUFREQ=1 \
      AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1 \
      AFL_NO_UI=1 \
         afl-fuzz "$MODE_FLAG" -V "$SECONDS_PER_HARNESS" \
            -i "$SEEDS" -o "$HARNESS_OUT" -- "$BIN" \
            >"$LOG" 2>&1
   fi
   RC=$?
   set -e
   STATS="$HARNESS_OUT/default/fuzzer_stats"
   PLOT="$HARNESS_OUT/default/plot_data"
   if [ -f "$STATS" ]; then
      EDGES=$(get_stat edges_found "$STATS")
      CVG=$(get_stat bitmap_cvg "$STATS")
      CRASHES=$(get_stat saved_crashes "$STATS")
      HANGS=$(get_stat saved_hangs "$STATS")
      STATS_SOURCE=$STATS
   elif [ -f "$HARNESS_OUT/fuzzer_stats" ]; then
      STATS="$HARNESS_OUT/fuzzer_stats"
      EDGES=$(get_stat edges_found "$STATS")
      CVG=$(get_stat bitmap_cvg "$STATS")
      CRASHES=$(get_stat saved_crashes "$STATS")
      HANGS=$(get_stat saved_hangs "$STATS")
      STATS_SOURCE=$STATS
   elif [ -f "$PLOT" ]; then
      EDGES=$(get_plot_stat edges_found "$PLOT")
      CVG=$(get_plot_stat map_size "$PLOT")
      CRASHES=$(get_plot_stat saved_crashes "$PLOT")
      HANGS=$(get_plot_stat saved_hangs "$PLOT")
      STATS_SOURCE=$PLOT
   elif [ -f "$HARNESS_OUT/plot_data" ]; then
      PLOT="$HARNESS_OUT/plot_data"
      EDGES=$(get_plot_stat edges_found "$PLOT")
      CVG=$(get_plot_stat map_size "$PLOT")
      CRASHES=$(get_plot_stat saved_crashes "$PLOT")
      HANGS=$(get_plot_stat saved_hangs "$PLOT")
      STATS_SOURCE=$PLOT
   else
      echo "$h: AFL failed (exit $RC), no fuzzer_stats or plot_data; log tail:" >&2
      tail -n 40 "$LOG" >&2 || true
      FAILED=1
      continue
   fi
   echo "$h: edges_found=$EDGES bitmap_cvg=$CVG crashes=$CRASHES hangs=$HANGS"
   if [ "$RC" -ne 0 ]; then
      echo "$h: AFL exited $RC" >&2
      FAILED=1
   fi
   if [ -z "$EDGES" ] || [ -z "$CVG" ] || [ -z "$CRASHES" ] || [ -z "$HANGS" ]; then
      echo "$h: missing stats in $STATS_SOURCE" >&2
      FAILED=1
   else
      TOTAL_CRASHES=$CRASHES
      for d in "$HARNESS_OUT/default/crashes" "$HARNESS_OUT/crashes"; do
         C=$(count_files "$d")
         if [ "$C" -gt "$TOTAL_CRASHES" ]; then
            TOTAL_CRASHES=$C
         fi
      done
      TOTAL_HANGS=$HANGS
      for d in "$HARNESS_OUT/default/hangs" "$HARNESS_OUT/hangs"; do
         C=$(count_files "$d")
         if [ "$C" -gt "$TOTAL_HANGS" ]; then
            TOTAL_HANGS=$C
         fi
      done
      if [ "$TOTAL_CRASHES" -ne 0 ] || [ "$TOTAL_HANGS" -ne 0 ]; then
         echo "$h: crashes or hangs found; see $HARNESS_OUT" >&2
         tail -n 40 "$LOG" >&2 || true
         FAILED=1
      fi
   fi
done

if [ -n "$AFL_OUT" ]; then
   echo "AFL output kept in $OUT_ROOT"
fi
exit "$FAILED"
