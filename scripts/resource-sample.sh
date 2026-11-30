#!/usr/bin/env bash
# Longitudinal resource sampler for hamsa.
#
# Writes one CSV row per interval describing where the machine is actually
# stalling, so a tuning decision rests on hours of real workload rather than a
# snapshot. Snapshots mislead here: CPU "some avg10" was measured swinging from
# 11.91 to 0.51 within minutes on this host.
#
# The pressure columns are the point. /proc/pressure/*'s `total=` is a
# cumulative microsecond counter, so the DELTA across an interval divided by that
# interval is the true fraction of wall time something was stalled waiting on
# that resource -- unlike the kernel's own avg10/avg60 figures, this is immune to
# where the sample lands. `some` means at least one task stalled; `full` means
# every runnable task stalled, which is the one that correlates with the machine
# feeling stuck.
#
# Power policy is recorded per row on purpose: it makes a before/after
# comparison across a platform_profile or EPP change valid, instead of silently
# mixing two regimes in one dataset.
#
# Needs no root. Reads procfs and sysfs only.
#
#   ./resource-sample.sh [interval_seconds] [output_csv]
#   ./resource-sample.sh --summary <output_csv>
set -uo pipefail

# Process names counted as compile-shaped work, so a stall can be attributed to
# a Lean build rather than to a browser tab.
# Bracket expressions rather than backslash escapes for '+': awk's ERE treats
# \+ as an invalid escape and warns once per interval.
BUILD_COMMS='^(lean|lake|cc1plus|cc1|collect2|ld|lto1|rustc|clang|clang[+][+]|gcc|g[+][+]|ghc|nix|nix-build|nix-daemon)$'

psi_total() { # $1=cpu|memory|io  $2=some|full
  awk -v k="$2" '$1==k { for (i=2;i<=NF;i++) if ($i ~ /^total=/) { sub(/^total=/,"",$i); print $i; exit } }' \
    "/proc/pressure/$1" 2>/dev/null || echo 0
}

summarize() {
  local f="$1"
  [[ -r "$f" ]] || { echo "cannot read $f" >&2; exit 1; }
  awk -F, 'NR>1 && $2 ~ /^[0-9.]+$/ {
    n++
    cs+=$3; cf+=$4; ms+=$5; mf+=$6; ios+=$7; iof+=$8
    if ($3>cs_max) cs_max=$3
    if ($5>ms_max) ms_max=$5
    if ($7>ios_max) ios_max=$7
    if ($4>0) cf_n++
    if ($6>0) mf_n++
    if ($8>0) iof_n++
    load+=$9
    if (mem_min=="" || $11<mem_min) mem_min=$11
    sw+=$12; if ($12>sw_max) sw_max=$12
    fr+=$14; if ($15>t_max) t_max=$15
    if ($17>b_max) b_max=$17
    prof[$18]++; epp[$19]++
    # Busy intervals only: what binds when real work is in flight.
    if ($17>=4) { bn++; bcs+=$3; bms+=$5; bios+=$7; bfr+=$14; if ($15>bt_max) bt_max=$15 }
  } END {
    if (!n) { print "no data rows"; exit 1 }
    printf "samples                : %d\n", n
    printf "\n-- mean %% of wall time stalled (the ranking that matters) --\n"
    printf "  cpu    some %7.3f%%   full %7.3f%%\n", cs/n, cf/n
    printf "  memory some %7.3f%%   full %7.3f%%\n", ms/n, mf/n
    printf "  io     some %7.3f%%   full %7.3f%%\n", ios/n, iof/n
    printf "\n-- worst single interval --\n"
    printf "  cpu some %.2f%%   memory some %.2f%%   io some %.2f%%\n", cs_max, ms_max, ios_max
    printf "\n-- intervals with FULL stall (every task blocked) --\n"
    printf "  cpu %d/%d   memory %d/%d   io %d/%d\n", cf_n, n, mf_n, n, iof_n, n
    printf "\n-- resources --\n"
    printf "  mean load          : %.2f  (24 threads)\n", load/n
    printf "  min MemAvailable   : %.1f GiB\n", mem_min/1048576
    printf "  mean swap used     : %.0f MiB   peak %.0f MiB\n", sw/n/1024, sw_max/1024
    printf "  mean CPU freq      : %.2f GHz  (5.16 GHz max)\n", fr/n/1e6
    printf "  peak temp          : %d C\n", t_max
    printf "  peak build procs   : %d\n", b_max
    if (bn) {
      printf "\n-- BUSY intervals only (>=4 build processes), %d of %d --\n", bn, n
      printf "  cpu some %7.3f%%   memory some %7.3f%%   io some %7.3f%%\n", bcs/bn, bms/bn, bios/bn
      printf "  mean CPU freq %.2f GHz   peak temp %d C\n", bfr/bn/1e6, bt_max
    } else {
      printf "\n-- no busy intervals captured (>=4 build processes); run it during a build --\n"
    }
    printf "\n-- power policy during run (a mix invalidates the comparison) --\n"
    for (p in prof) printf "  profile %-18s %d samples\n", p, prof[p]
    for (e in epp)  printf "  epp     %-18s %d samples\n", e, epp[e]
  }' "$f"
}

if [[ "${1:-}" == "--summary" ]]; then
  summarize "${2:?usage: --summary <csv>}"
  exit 0
fi

INTERVAL="${1:-10}"
METRICS_DIR="${METRICS_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/metrics}"
OUT="${2:-$METRICS_DIR/samples-$(date +%Y%m%d-%H%M%S).csv}"
mkdir -p "$(dirname "$OUT")"

if [[ ! -f "$OUT" ]]; then
  echo "ts,interval_s,cpu_some_pct,cpu_full_pct,mem_some_pct,mem_full_pct,io_some_pct,io_full_pct,load1,running,mem_avail_kb,swap_used_kb,zram_used_kb,freq_mean_khz,temp_max_c,top_rss_kb,build_procs,platform_profile,epp,top_proc" > "$OUT"
fi

# Prime the cumulative counters so the first emitted row is a real delta.
p_cs=$(psi_total cpu some);    p_cf=$(psi_total cpu full)
p_ms=$(psi_total memory some); p_mf=$(psi_total memory full)
p_is=$(psi_total io some);     p_if=$(psi_total io full)
p_t=$(awk '{print $1}' /proc/uptime)

while :; do
  sleep "$INTERVAL"

  c_cs=$(psi_total cpu some);    c_cf=$(psi_total cpu full)
  c_ms=$(psi_total memory some); c_mf=$(psi_total memory full)
  c_is=$(psi_total io some);     c_if=$(psi_total io full)
  c_t=$(awk '{print $1}' /proc/uptime)

  elapsed=$(awk -v a="$c_t" -v b="$p_t" 'BEGIN{d=a-b; print (d>0?d:1)}')
  pct() { awk -v c="$1" -v p="$2" -v e="$elapsed" 'BEGIN{d=c-p; if(d<0)d=0; printf "%.4f", d/1e6/e*100}'; }

  cs=$(pct "$c_cs" "$p_cs"); cf=$(pct "$c_cf" "$p_cf")
  ms=$(pct "$c_ms" "$p_ms"); mf=$(pct "$c_mf" "$p_mf")
  is=$(pct "$c_is" "$p_is"); iof=$(pct "$c_if" "$p_if")

  read -r load1 _ _ procs _ < /proc/loadavg
  running="${procs%%/*}"

  mem_avail=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
  sw_total=$(awk '/^SwapTotal:/{print $2}' /proc/meminfo)
  sw_free=$(awk '/^SwapFree:/{print $2}' /proc/meminfo)
  swap_used=$(( sw_total - sw_free ))
  zram_used=$(awk '{printf "%d", $2/1024}' /sys/block/zram0/mm_stat 2>/dev/null || echo 0)

  freq_mean=$(awk '{s+=$1; n++} END{printf "%d", (n?s/n:0)}' \
    /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null || echo 0)

  temp_max=0
  for z in /sys/class/thermal/thermal_zone*/temp; do
    [[ -r "$z" ]] || continue
    t=$(( $(cat "$z" 2>/dev/null || echo 0) / 1000 ))
    (( t > temp_max )) && temp_max=$t
  done

  # One ps call serves both the heaviest resident process and the build-work
  # count. awk rather than grep: no pattern-matching process is spawned, so this
  # cannot match itself, and it costs one fork per interval instead of two.
  ps_snapshot=$(ps -eo rss,comm --no-headers --sort=-rss 2>/dev/null)
  read -r top_rss top_proc <<<"$(printf '%s\n' "$ps_snapshot" | head -1)"
  build_procs=$(printf '%s\n' "$ps_snapshot" \
    | awk -v pat="$BUILD_COMMS" '$2 ~ pat {n++} END{print n+0}')

  profile=$(cat /sys/firmware/acpi/platform_profile 2>/dev/null || echo unknown)
  epp=$(cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference 2>/dev/null || echo unknown)

  printf '%s,%.1f,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
    "$(date -Is)" "$elapsed" "$cs" "$cf" "$ms" "$mf" "$is" "$iof" \
    "$load1" "$running" "$mem_avail" "$swap_used" "$zram_used" \
    "$freq_mean" "$temp_max" "${top_rss:-0}" "$build_procs" \
    "$profile" "$epp" "${top_proc:-unknown}" >> "$OUT"

  p_cs=$c_cs; p_cf=$c_cf; p_ms=$c_ms; p_mf=$c_mf; p_is=$c_is; p_if=$c_if; p_t=$c_t
done
