# Implementation Summary: Task #149

**Completed**: 2026-11-30
**Duration**: about 19 minutes

## Overview

The sampler and reporter now record package power, fan speed and busy-thread clock per core
class, and `docs/thermal-ceiling.md` records the mechanism, the evidence and a no-change verdict.
The `balanced` versus `performance` A/B gate was **not run** (the machine was not quiet), so
no Nix configuration was changed and `performance` is documented as untested, not rejected.

## What Changed

- `scripts/resource-sample.sh` — four columns appended after `top_proc`: `pkg_power_w`, `fan_rpm`, `busy_freq_hi_khz`, `busy_freq_lo_khz`; sensors found by hwmon name; core class derived from `cpuinfo_max_freq`; empty fields when a sensor is absent
- `scripts/resource-report.sh` — new columns read by header name ("not recorded in this capture" when absent); per-class ceilings from sysfs replace the hardcoded 5.16 GHz; time-at-plateau shares (25 W / 15 W, overridable with `PLATEAUS_W`)
- `docs/resource-sampling.md` — column reference, core-class and plateau sections; the 99 C / 87% passage restated as a measurement with a pointer to the mechanism
- `docs/thermal-ceiling.md` — new: mechanism, evidence spans, verdict, comparison procedure, options not taken
- `docs/README.md` — link to the new document
- `specs/149_thermal_ceiling_optimization/reports/ab-measurement.md` — gate record (NOT RUN), plus `capture-uncontrolled.csv` (8.6 min) and `capture-sampler-verify.csv` (60 s)
- No `.nix` file changed: `modules/system/power.nix`, `modules/system/nix.nix`, `hosts/hamsa/default.nix` are untouched

## Decisions

- Gate recorded NOT RUN on precondition (c): `load1` 34.8 with other sessions' Lean and Rust builds running. Phase 3 closed `[COMPLETED WITH EXCLUSIONS]`.
- Core classes are named `hi`/`lo` by frequency ceiling rather than by microarchitecture, so the scripts stay correct on a host with one class.
- An 8.6-minute capture of the uncontrolled workload was kept as supplementary evidence for the 25 W and 15 W plateaus; it is explicitly not an A/B arm.

## Findings worth carrying forward

- `powerprofilesctl set performance` works without root but also moves EPP from `balance_performance` to `performance`; the Nix udev rule writes only `platform_profile`. An A/B through `powerprofilesctl` is not the treatment a config change would apply.
- 15 W episodes (57 s and 52 s) each began right after the temperature reached 95-96 C at 25 W and ended at 81-82 C: consistent with a temperature-triggered step-down, on three episodes of evidence.
- Seed-report figures recomputed from `capture-20261130.csv` and confirmed: mean load 8.58, CPU stall 2.9%, minimum `MemAvailable` 39.5 GiB, 498/575 samples (87%) at or above 90 C.

## Plan Deviations

- **Phase 1** altered: a second hardcoded "5.16 GHz max" label existed in `scripts/resource-sample.sh`'s `--summary` path (the scope hypothesis named only the reporter); relabelled.
- **Phase 2** altered: arms not run; precondition (d) not assessed because timing a build needs the quiet machine (c) denied.
- **Phase 3** skipped by design: every edit item excluded with a Reasoned Exclusions record.
- **Phase 4** skipped item: the `power.nix` comment check, conditional on Phase 3 having edited that file.

## Verification

- `nix build --no-link .#checks.x86_64-linux.shellcheck`: exit 0 (after Phase 1 and again at the end)
- `statix`, `deadnix` check derivations: exit 0
- `nixfmt` check derivation: **exit 1** — sole finding `./overlays/gradio-pillow.nix: not formatted`, a file staged and mid-edit by another live session; not touched by this task, which changed no `.nix` file
- `verify-touched.sh` scoped to the three `docs/` paths: **exit 1** on both runs. The `docs/` paths have no map row (recorded OWED in `records/full-sweep-owed.jsonl`, deferred to the batch close); the fallback set reported agent-system suites under `.claude/scripts/tests/` failing, which do not exercise anything this task touched. Reported, not waived.
- `nix flake check`: **not run** — deferred to the orchestration close per the dispatch. Expect it red on `nixfmt` while the other session's overlay file is unformatted.
- Sampler: fresh 60 s capture carries the new header and non-empty power in every row. Reporter: exit 0 on the fresh capture and on `capture-20261130.csv`; output on the latter differs from the starting revision only in the clock-denominator line and the added "not recorded" lines (diffed).
- `grep -n '5.16' scripts/resource-report.sh`: no hit. Wording grep over the documents: no hit. Relative links resolve.
- `/sys/firmware/acpi/platform_profile` reads `balanced` at the end.

## Notes

- User follow-up: run the profile comparison on a quiet machine using the procedure in `docs/thermal-ceiling.md`; adopt `performance` for hamsa only on a 5% or better median gain.
- The live profile was switched to `performance` for about 4 seconds during the precondition check and restored.
- Nothing ran `nixos-rebuild`; no running-system state was changed.
