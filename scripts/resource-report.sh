#!/usr/bin/env bash
# Incremental reporter for resource-sample.sh output.
#
# Default mode reports only the rows added since the last run, so repeated
# invocations answer "what happened since we last looked" rather than
# re-averaging the whole history and burying any change. A watermark file holds
# the last row consumed; each run also appends that window's headline numbers to
# a windows history, which is what makes a trend visible across checks.
#
# Deliberately a separate file from the sampler: bash reads a script
# incrementally, so rewriting the sampler's own file while its loop is running
# risks the interpreter resuming at a stale byte offset.
#
#   ./resource-report.sh                 # rows since last check, then the trend
#   ./resource-report.sh --all           # whole file, does not move the watermark
#   ./resource-report.sh --reset         # forget the watermark
#   ./resource-report.sh --csv <file>    # report on a specific capture
set -uo pipefail

DIR="${METRICS_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/metrics}"
CSV=""
MODE=since

while [[ $# -gt 0 ]]; do
  case "$1" in
    --all)   MODE=all; shift ;;
    --reset) MODE=reset; shift ;;
    --csv)   CSV="${2:?--csv needs a path}"; shift 2 ;;
    -h|--help) sed -n '1,20p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$CSV" ]]; then
  if [[ -r "$DIR/CURRENT" ]]; then CSV=$(cat "$DIR/CURRENT"); else
    # find+sort rather than ls: shellcheck SC2012, and a NUL-delimited sort is
    # correct for names ls would mangle.
    CSV=$(find "$DIR" -maxdepth 1 -name 'samples-*.csv' -printf '%T@\t%p\0' 2>/dev/null \
      | sort -zrn | head -zn1 | cut -zf2- | tr -d '\0')
  fi
fi
[[ -n "$CSV" && -r "$CSV" ]] || { echo "no readable capture found (looked at $DIR/CURRENT)" >&2; exit 1; }

WM="${CSV}.watermark"
HIST="${CSV}.windows"

if [[ "$MODE" == reset ]]; then
  rm -f "$WM"; echo "watermark cleared for $(basename "$CSV")"; exit 0
fi

total_rows=$(wc -l < "$CSV")          # includes the header line
data_rows=$(( total_rows - 1 ))
(( data_rows < 0 )) && data_rows=0

# summarize_stream: headerless CSV rows on stdin, one labelled block out.
summarize_stream() {
  awk -F, '
  $2 ~ /^[0-9.]+$/ {
    n++
    cs+=$3; cf+=$4; ms+=$5; mf+=$6; ios+=$7; iof+=$8
    if ($3>cs_max) cs_max=$3
    if ($5>ms_max) ms_max=$5
    if ($7>ios_max) ios_max=$7
    # Count only stalls above a threshold that could matter. PSI counters tick
    # at microsecond granularity, so "any nonzero full stall" is satisfied by
    # noise -- on this host io_full was nonzero in every single interval at a
    # mean of 0.04%, which reads as alarming and means nothing.
    if ($4>=1) cf_n++; if ($6>=1) mf_n++; if ($8>=1) iof_n++
    load+=$9
    if (mem_min=="" || $11<mem_min) mem_min=$11
    sw+=$12; if ($12>sw_max) sw_max=$12
    fr+=$14; if ($15>t_max) t_max=$15
    if ($15>=95) hot95++
    if ($15>=90) hot90++
    if ($17>b_max) b_max=$17
    prof[$18]++; epp[$19]++; topc[$20]++
    if ($17>=4) { bn++; bcs+=$3; bms+=$5; bios+=$7; bfr+=$14; bload+=$9; if ($15>bt_max) bt_max=$15 }
    first=(first==""?$1:first); last=$1
  }
  END {
    if (!n) { print "  (no rows in this window)"; exit 0 }
    printf "  window      : %s  ->  %s\n", first, last
    printf "  samples     : %d  (~%.0f min at 10s)\n", n, n*10/60
    printf "\n  stalled %% of wall time\n"
    printf "    cpu    some %7.3f   full %7.3f   worst %6.2f\n", cs/n, cf/n, cs_max
    printf "    memory some %7.3f   full %7.3f   worst %6.2f\n", ms/n, mf/n, ms_max
    printf "    io     some %7.3f   full %7.3f   worst %6.2f\n", ios/n, iof/n, ios_max
    printf "    intervals with full stall >=1%%: cpu %d, memory %d, io %d of %d\n", cf_n+0, mf_n+0, iof_n+0, n
    printf "\n  resources\n"
    printf "    load mean        %.2f / 24 threads\n", load/n
    printf "    MemAvailable min %.1f GiB\n", mem_min/1048576
    printf "    swap mean %.0f MiB, peak %.0f MiB\n", sw/n/1024, sw_max/1024
    printf "    freq mean        %.2f GHz / 5.16 GHz  (%.0f%% of max)\n", fr/n/1e6, fr/n/5157895*100
    printf "    temp peak        %d C   >=90C in %d/%d intervals   >=95C in %d/%d\n", t_max, hot90+0, n, hot95+0, n
    printf "    build procs peak %d\n", b_max
    if (bn) {
      printf "\n  BUSY intervals only (>=4 build procs): %d of %d\n", bn, n
      printf "    cpu some %.3f   memory some %.3f   io some %.3f\n", bcs/bn, bms/bn, bios/bn
      printf "    load %.2f   freq %.2f GHz   temp peak %d C\n", bload/bn, bfr/bn/1e6, bt_max
    } else {
      printf "\n  no busy intervals (>=4 build procs) in this window\n"
    }
    np=0; for (p in prof) np++
    ne=0; for (e in epp) ne++
    printf "\n  power policy : "
    for (p in prof) printf "%s(%d) ", p, prof[p]
    for (e in epp)  printf "epp=%s(%d) ", e, epp[e]
    printf "\n"
    if (np>1 || ne>1) printf "  NOTE: policy changed mid-window -- this average mixes two regimes.\n"
    bestc=""; bestn=0
    for (c in topc) if (topc[c]>bestn) { bestn=topc[c]; bestc=c }
    printf "  heaviest RSS process, most intervals: %s (%d/%d)\n", bestc, bestn, n
    # Machine-readable tail for the windows history.
    printf "HIST\t%s\t%d\t%.3f\t%.3f\t%.3f\t%.2f\t%.2f\t%d\t%d\n", last, n, cs/n, ms/n, ios/n, load/n, fr/n/1e6, t_max, b_max > "/dev/stderr"
  }'
}

if [[ "$MODE" == all ]]; then
  echo "=== whole capture: $(basename "$CSV") ($data_rows rows) ==="
  tail -n +2 "$CSV" | summarize_stream 2>/dev/null
  exit 0
fi

wm=0
[[ -r "$WM" ]] && wm=$(cat "$WM" 2>/dev/null || echo 0)
[[ "$wm" =~ ^[0-9]+$ ]] || wm=0
(( wm > data_rows )) && wm=0   # file was rotated or truncated

new=$(( data_rows - wm ))

echo "=== since last check: $(basename "$CSV") ==="
if (( new <= 0 )); then
  echo "  no new samples since the last report ($data_rows rows total, watermark $wm)."
  echo "  the sampler may have stopped -- check: ps -o pid,etimes,args -C bash | grep resource-sample"
else
  echo "  $new new samples (of $data_rows total)"
  echo
  # The summarizer writes its human block to stdout and one machine-readable
  # HIST line to stderr; capture them separately in a single pass.
  histfile=$(mktemp)
  out=$(tail -n +$(( wm + 2 )) "$CSV" | summarize_stream 2>"$histfile")
  printf '%s\n' "$out"
  if [[ -s "$histfile" ]]; then
    grep '^HIST' "$histfile" | cut -f2- >> "$HIST" 2>/dev/null || true
  fi
  rm -f "$histfile"
  echo "$data_rows" > "$WM"
fi

if [[ -s "$HIST" ]]; then
  echo
  echo "=== trend across checks (most recent last) ==="
  printf '%-22s %6s %8s %8s %8s %7s %7s %6s %6s\n' \
    "window_end" "n" "cpu_some" "mem_some" "io_some" "load" "GHz" "degC" "build"
  tail -8 "$HIST" | awk -F'\t' '{printf "%-22s %6s %8s %8s %8s %7s %7s %6s %6s\n",$1,$2,$3,$4,$5,$6,$7,$8,$9}'
fi
