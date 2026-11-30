# Resource Sampling

Two scripts that answer "what is this machine actually waiting on?" over hours of real
workload rather than at one moment.

- `scripts/resource-sample.sh` — collects one CSV row per interval
- `scripts/resource-report.sh` — summarises, incrementally or whole

Neither needs root. Both read only procfs and sysfs.

## Why a sampler rather than a snapshot

A snapshot of load, `free`, or `top` will mislead on a bursty machine. Measured on hamsa, the
kernel's own CPU pressure figure `some avg10` read **11.91 and 0.51 within minutes of each
other** — the same machine, two opposite conclusions, depending only on when the sample landed.

Peak temperature has the same hazard in a sharper form. A reading taken between builds showed
80–81 °C and suggested comfortable thermal headroom. Sampling across actual Lean builds found
**99 °C, with 87% of intervals above 90 °C** — reversing the conclusion entirely.

So the unit of evidence is a window, not an instant.

## What makes the pressure columns trustworthy

`/proc/pressure/{cpu,memory,io}` exposes a `total=` field: a cumulative count of microseconds
during which tasks were stalled waiting for that resource. The sampler records the **delta**
across each interval and divides by the interval, giving the true fraction of wall time
something was stalled.

That is immune to sampling position in a way the kernel's own `avg10`/`avg60`/`avg300` averages
are not, because nothing is being averaged over a window you did not choose.

Two levels are reported:

- `some` — at least one task was stalled on this resource
- `full` — every runnable task was stalled; this is the one that correlates with the machine
  feeling stuck

A threshold matters when counting `full` intervals. PSI counters tick at microsecond
granularity, so "any nonzero full stall" is satisfied by noise: on hamsa, `io_full` was nonzero
in *every* interval at a mean of 0.04%, which reads as alarming and means nothing. The reporter
counts only intervals at or above 1%.

## Collecting

```bash
# 10s interval, auto-named file under $XDG_STATE_HOME/metrics
./scripts/resource-sample.sh

# explicit interval and destination
./scripts/resource-sample.sh 10 /path/to/samples.csv

# detached, surviving the shell that started it
nohup setsid ./scripts/resource-sample.sh 10 /path/to/samples.csv >/dev/null 2>&1 &
```

`METRICS_DIR` overrides the default directory. The default is `$XDG_STATE_HOME/metrics` rather
than any absolute path, so the scripts carry no assumption about which filesystems a given host
has.

Stop it by killing the PID. Note that the *data* survives independently of the process, so a
reboot or a kill costs only the samples not yet taken; relaunching against the same file appends,
and the reporter's watermark picks up where it left off.

## Reporting

```bash
./scripts/resource-report.sh              # only rows added since the last run, then the trend
./scripts/resource-report.sh --all        # whole capture, leaves the watermark untouched
./scripts/resource-report.sh --reset      # forget the watermark
./scripts/resource-report.sh --csv FILE   # a specific capture
```

The default mode is incremental. It keeps a watermark beside the capture (`<csv>.watermark`) and
appends each window's headline numbers to a history (`<csv>.windows`), so repeated runs answer
"what changed since we last looked" instead of re-averaging everything and burying the change.
The trend table at the end of each report shows the most recent windows side by side.

Two details worth knowing when reading a report:

- **Busy intervals are separated out.** Any interval with four or more compile-shaped processes
  (`lean`, `lake`, `cc1plus`, `rustc`, …) is counted separately, so "what binds during a build"
  is answered rather than diluted by idle time.
- **Power policy is recorded on every row.** `platform_profile` and `energy_performance_preference`
  appear per sample, and the report warns when a window contains more than one value. A capture
  that straddles a policy change is not a valid before/after comparison, and this is how you find
  out rather than quietly averaging two regimes.

## Cost

Measured on hamsa over 1847 seconds of continuous 10-second sampling:

| | |
|---|---|
| CPU | 23.08 cpu-seconds — 1.25% of one core, 0.052% of 24 threads |
| Per sample | ~125 ms of CPU |
| RSS | 4.4 MB |
| Disk | 150 bytes/row → ~1.2 MB/day at a 10s interval |

Nearly all of the CPU is fork overhead: 21.58 of those 23.08 cpu-seconds were child processes,
not the script. Each sample spawns roughly twenty short-lived `awk`, `cat` and `ps` calls. That
is irrelevant for an hours-long diagnostic run, and would be worth collapsing into bash builtins
and a single `awk` if the sampler ever became a permanent service.

Nothing rotates the output. A capture grows without bound at ~1.2 MB/day, so a long-lived run
needs pruning by hand.

## Column reference

| Column | Meaning |
|---|---|
| `ts` | ISO-8601 sample time |
| `interval_s` | Actual elapsed seconds since the previous sample |
| `cpu_some_pct` … `io_full_pct` | Percentage of the interval stalled, per resource and level |
| `load1`, `running` | 1-minute load average; currently runnable tasks |
| `mem_avail_kb` | `MemAvailable` — the figure that matters, not `free` |
| `swap_used_kb`, `zram_used_kb` | Swap in use; compressed bytes held by zram |
| `freq_mean_khz` | Mean `scaling_cur_freq` across all CPUs |
| `temp_max_c` | Hottest thermal zone |
| `top_rss_kb`, `top_proc` | Largest resident process and its name |
| `build_procs` | Count of compile-shaped processes |
| `platform_profile`, `epp` | Power policy in force at sample time |
