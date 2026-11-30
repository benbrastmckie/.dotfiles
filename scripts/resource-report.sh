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

# Frequency ceiling per core class, read from the host the report runs on. The
# class with the highest cpuinfo_max_freq is "hi", every other CPU is "lo"; a
# part with one core class has no "lo" CPUs. A single "fraction of max clock"
# against the highest ceiling misstates every CPU that cannot reach it. Empty
# when cpufreq is absent, in which case fractions are simply not printed.
read -r HI_MAX HI_N LO_MAX LO_N < <(
  cat /sys/devices/system/cpu/cpu[0-9]*/cpufreq/cpuinfo_max_freq 2>/dev/null | awk '
    { mx[NR]=$1+0; if ($1+0>top) top=$1+0 }
    END {
      for (i=1;i<=NR;i++) if (mx[i]==top) hn++; else { ln++; if (mx[i]>lo) lo=mx[i] }
      printf "%d %d %d %d\n", top, hn, lo, ln
    }'
)
HI_MAX="${HI_MAX:-0}"; HI_N="${HI_N:-0}"; LO_MAX="${LO_MAX:-0}"; LO_N="${LO_N:-0}"

# Package-power plateaus to count time at, in watts. The defaults are the two
# firmware limits observed on hamsa under the balanced platform profile.
PLATEAUS_W="${PLATEAUS_W:-25 15}"

# summarize_stream: the capture's header line followed by data rows on stdin,
# one labelled block out. Columns are looked up by header name, so a capture
# lacking the later columns still reports; those lines read "not recorded".
summarize_stream() {
  awk -F, -v hi_max="$HI_MAX" -v hi_n="$HI_N" -v lo_max="$LO_MAX" -v lo_n="$LO_N" \
      -v plateaus="$PLATEAUS_W" '
  function v(name) { return (name in col) ? $(col[name]) : "" }
  function pct(a, b) { return b ? a/b*100 : 0 }
  NR==1 {
    for (i=1;i<=NF;i++) col[$i]=i
    np_=split(plateaus, plat, " ")
    next
  }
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
    busy=($17>=4)
    if (busy) { bn++; bcs+=$3; bms+=$5; bios+=$7; bfr+=$14; bload+=$9; if ($15>bt_max) bt_max=$15 }
    first=(first==""?$1:first); last=$1

    w=v("pkg_power_w")
    if (w!="") {
      pn++; pw+=w; if (w>pw_max) pw_max=w
      if (busy) bpn++
      hit=0
      for (i=1;i<=np_;i++) if (w>=plat[i]-0.5 && w<=plat[i]+0.5) { at[i]++; if (busy) bat[i]++; hit=1; break }
      if (!hit) { other++; if (busy) bother++ }
    }
    f=v("fan_rpm");          if (f!="") { fn++; fan+=f; if (f>fan_max) fan_max=f }
    h=v("busy_freq_hi_khz"); if (h!="") { hn++; hf+=h }
    l=v("busy_freq_lo_khz"); if (l!="") { ln++; lf+=l }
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
    # The all-CPU mean includes idle cores, so it is compared against the mean
    # ceiling of every thread, never against the fastest core alone.
    all_max=(hi_n+lo_n) ? (hi_n*hi_max+lo_n*lo_max)/(hi_n+lo_n) : 0
    if (all_max)
      printf "    freq mean        %.2f GHz, all CPUs idle included  (%.0f%% of the %.2f GHz all-thread mean ceiling)\n", fr/n/1e6, fr/n/all_max*100, all_max/1e6
    else
      printf "    freq mean        %.2f GHz, all CPUs idle included\n", fr/n/1e6
    printf "    temp peak        %d C   >=90C in %d/%d intervals   >=95C in %d/%d\n", t_max, hot90+0, n, hot95+0, n
    printf "    build procs peak %d\n", b_max

    printf "\n  busy-thread clock by core class (threads >=50%% utilised)\n"
    if (!("busy_freq_hi_khz" in col)) {
      printf "    not recorded in this capture\n"
    } else {
      if (hn) {
        printf "    hi class  %.2f GHz", hf/hn/1e6
        if (hi_max) printf "  = %.0f%% of its %.2f GHz ceiling", hf/hn/hi_max*100, hi_max/1e6
        printf "   (%d/%d intervals with a busy thread)\n", hn, n
      } else printf "    hi class  no busy thread in this window\n"
      if (ln) {
        printf "    lo class  %.2f GHz", lf/ln/1e6
        if (lo_max) printf "  = %.0f%% of its %.2f GHz ceiling", lf/ln/lo_max*100, lo_max/1e6
        printf "   (%d/%d intervals with a busy thread)\n", ln, n
      } else if (lo_n) printf "    lo class  no busy thread in this window\n"
    }

    printf "\n  package power\n"
    if (!("pkg_power_w" in col)) {
      printf "    not recorded in this capture\n"
    } else if (!pn) {
      printf "    no sensor reading in this window\n"
    } else {
      printf "    mean %.2f W   peak %.2f W   (%d/%d samples with a reading)\n", pw/pn, pw_max, pn, n
      for (i=1;i<=np_;i++)
        printf "    within 0.5 W of %g W : %5.1f%% of samples (%d/%d)\n", plat[i], pct(at[i], pn), at[i]+0, pn
      printf "    elsewhere            : %5.1f%% of samples (%d/%d)\n", pct(other, pn), other+0, pn
      if (bpn) {
        printf "    BUSY intervals only  :"
        for (i=1;i<=np_;i++) printf " %g W %.1f%%,", plat[i], pct(bat[i], bpn)
        printf " elsewhere %.1f%%  (%d samples)\n", pct(bother, bpn), bpn
      }
    }
    if (!("fan_rpm" in col)) printf "    fan                  : not recorded in this capture\n"
    else if (fn) printf "    fan mean %d RPM, peak %d RPM\n", fan/fn, fan_max
    else printf "    fan                  : no sensor reading in this window\n"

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
  summarize_stream < "$CSV" 2>/dev/null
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
  out=$({ head -n 1 "$CSV"; tail -n +$(( wm + 2 )) "$CSV"; } | summarize_stream 2>"$histfile")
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
