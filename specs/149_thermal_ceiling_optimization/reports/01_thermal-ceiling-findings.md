# Thermal Ceiling Findings — Seed Report

**Host**: hamsa (Framework Laptop 13 DIY, AMD Ryzen AI 9 HX 370, Radeon 890M)
**Captured**: 2026-11-30, 12:46–14:23 PST
**Method**: `scripts/resource-sample.sh` at 10s intervals, 575 samples (~96 min), during live
multi-agent Lean build and test workload
**Raw data**: `reports/capture-20261130.csv` (preserved alongside this report)
**Reproduce**: `METRICS_DIR=specs/149_thermal_ceiling_optimization/reports scripts/resource-report.sh --csv reports/capture-20261130.csv --all`

This report is evidence, not a plan. It states what was measured, what follows from it, and
which options were rejected and why. Research should test these conclusions, not assume them.

---

## 1. Headline

The machine is **thermally bound**. It is not CPU-bound, not memory-bound, and not I/O-bound.

Any optimization that does not increase heat removal, or reduce heat generated per unit of work,
is unlikely to change throughput.

## 2. Measured data

Whole capture, 575 samples:

| Metric | Value |
|---|---|
| CPU stall (`some`) | 2.905% of wall time, worst interval 66.37% |
| CPU stall (`full`) | 0.000%, zero intervals ≥1% |
| **Memory stall (`some`)** | **0.000%, worst interval 0.02%** |
| I/O stall (`some`) | 0.058%, worst interval 0.74% |
| Mean load | 8.58 of 24 threads |
| Min `MemAvailable` | 39.5 GiB |
| Swap used | 0 MiB throughout, peak 0 MiB |
| **Mean CPU frequency** | **2.56 GHz of 5.16 GHz max — 50%** |
| **Peak temperature** | **99 °C** |
| Intervals ≥90 °C | 498 / 575 (87%) |
| Intervals ≥95 °C | 363 / 575 (63%) |
| Peak build processes | 13 |
| Heaviest process | `lean`, in 559 of 575 intervals |
| Power policy throughout | `platform_profile=balanced`, `epp=balance_performance` |

Every sample had ≥4 compile-shaped processes, so the whole capture is "busy"; there is no idle
time diluting these figures.

## 3. The load-independence result

The strongest single finding comes from comparing two sub-windows at different load levels:

| | Window 1 (24 min) | Window 2 (66 min) |
|---|---|---|
| Mean load | 11.30 | **7.87** |
| Mean frequency | 2.57 GHz | **2.56 GHz** |
| Peak temp | 99 °C | 99 °C |
| Intervals ≥95 °C | 40% | **70%** |

**Load fell 30% and the clock did not move.** Temperature got proportionally worse. If the
machine were CPU-limited, fewer runnable threads would yield either higher per-core clocks or
lower temperatures; neither happened.

That is the signature of a fixed sustained power budget being redistributed rather than relaxed.
It is the basis for the thermally-bound conclusion, and it is the claim most worth attacking: it
rests on two windows from one session, and a research phase could falsify it by capturing a
genuinely low-load window (load < 4) and checking whether the clock finally rises.

## 4. What this rules out

**Memory is not a constraint, at any point.** Zero stall across 575 samples, 39.5 GiB minimum
available, swap untouched. The host was upgraded from 32 GB to 64 GB on this date; the upgrade
bought headroom and **no measurable throughput**, because throughput was never memory-limited.
Dual-channel operation was separately confirmed by a STREAM-style read of 59.3 GB/s, above the
44.8 GB/s a single 64-bit DDR5-5600 channel can deliver.

Implication for tuning: `zramSwap.memoryPercent` and swap sizing are not performance levers here.
They are safety margin, and the current settings are already generous.

**I/O is not a constraint.** 0.058% stall. Note this capture postdates relocating ~140 GB of
caches and archives to `/storage` on the same NVMe; that migration cost nothing measurable.

**The machine is not CPU-saturated.** Load 8.58 of 24 threads with 2.9% CPU stall. Adding
parallelism has no idle capacity to claim.

## 5. Options to evaluate

### 5a. Thermal remediation — the only lever with clear headroom

Fan curve, repaste, cooling stand, or an explicit sustained-power limit. At 87% of build time
above 90 °C and clocks at half of maximum, heat removal is the one change that could raise
sustained clock.

Open questions for research: what the Framework 13's fan curve is actually set to and whether it
is adjustable from NixOS; whether the stock paste on a 2025-era unit is a plausible cause;
whether `platform_profile=low-power` would paradoxically *raise* sustained throughput by holding
a cooler, flatter clock instead of boosting into the thermal wall.

### 5b. Concurrency tuning — cheap to test, uncertain sign

`nix.settings.max-jobs` was raised 2 → 4 on this host (`hosts/hamsa/default.nix`), giving
`max-jobs × cores = 24` concurrent compile units. **This was decided before the thermal finding
and has not been validated.**

Under a fixed power budget the sign is genuinely ambiguous: more units at lower clock can yield
more total throughput (better perf/watt at lower voltage), or can thrash the thermal limit for
nothing. This is directly measurable — time an identical Lean build at `max-jobs` 2 versus 4 and
compare wall-clock, not clock speed.

### 5c. Rejected: `platform_profile=performance`

`modules/system/power.nix:147-150` (udev) and `:234` (systemd) hardcode `balanced` on AC and
`low-power` on battery. `performance` is available and unused.

**Rejected on the data.** An early snapshot showed 80–81 °C and suggested headroom; that reading
was a lull between builds. Under load the part sits at 99 °C with 87% of intervals above 90 °C.
There is no thermal budget to spend, so added power becomes heat, not work.

Research may revisit this **only** paired with 5a — if heat removal improves materially, the
profile question reopens on new data.

### 5d. Rejected: undervolting

The textbook answer for a power-bound part, and the one option that could raise clock without
raising heat.

**Rejected on correctness grounds, not performance grounds.** An undervolt that is 99.9% stable
produces occasional bit-level computation errors. This host's dominant workload is Lean proof
elaboration and build-artifact caching, where a corrupted olean or a wrong elaboration result is
a *silent* failure that propagates into committed artifacts and cached builds. A crash would be
recoverable; a wrong proof that type-checks is not.

This rejection should be argued explicitly in the final rationale rather than inherited from this
report. If research disputes it, the burden is to show a validation method that would actually
catch rare miscompiles in Lean output — not merely that the system stayed up under stress tests.

## 6. Acceptable outcomes

A **measured no-change verdict is a legitimate result** and should be recorded in `docs/` rather
than left implicit. The data permits it: the machine is thermally capped by chassis design, CPU
stall is only 2.9%, and if agent workloads feel slow the bottleneck may be API latency or
serialization in tooling rather than this hardware. Establishing that would be a real finding.

What is **not** acceptable is landing a change whose effect was never measured. Each candidate in
§5 is measurable with the tooling already committed (`scripts/resource-sample.sh`,
`scripts/resource-report.sh`, documented in `docs/resource-sampling.md`).

## 7. Measurement cautions

- **One snapshot is not evidence.** The kernel's own `some avg10` CPU-pressure figure read 11.91
  and 0.51 within minutes on this machine. The 80–81 °C reading that initially suggested thermal
  headroom was wrong for exactly this reason, and it reversed a recommendation.
- **PSI `full`-stall counts need a threshold.** Those counters tick at microsecond granularity,
  so "any nonzero full stall" is satisfied by noise: `io_full` was nonzero in every single
  interval here at a mean of 0.04%. The reporter counts only intervals ≥1%.
- **A capture spanning a power-policy change is not a valid before/after.** Every row records
  `platform_profile` and `epp`, and the reporter warns when a window mixes values. Take a fresh
  capture per regime.
- **Host-specific settings belong in `hosts/hamsa/default.nix`.** Two separate leaks were caught
  during this session's work: an `OLLAMA_MODELS` path pointing at `/storage`, and 64 GB-sized
  `max-jobs`/`memoryPercent` values, both placed in shared modules that `home.nix` applies to
  every host. nandi and garuda are a different workstation and laptop. The shared modules now
  carry `lib.mkDefault` values sized for the smallest host.

## 8. Territory

Declared edit targets: `modules/system/power.nix`, `modules/system/nix.nix`,
`hosts/hamsa/default.nix`, plus a rationale document under `docs/`.

`modules/system/power.nix` is shared with task 117 (`laptop_lid_close_no_sleep_headless`,
`[PARTIAL]`), which is why this task carries a dependency edge on 117 — the intents are unrelated
(`semantic_score: 0`) but concurrent edits to that file would conflict.

`nix flake check` is the authoritative gate and runs `statix`, `deadnix`, `nixfmt` and
`shellcheck`. During this session a `nixos-rebuild build` plus per-file `statix` passed while
`nix flake check` failed on `statix`'s `repeated_keys` lint — run the full gate, not its parts.
