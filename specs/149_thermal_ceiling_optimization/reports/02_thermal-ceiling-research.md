# Research Report: Task #149

- **Task**: 149 - Thermal-ceiling system optimization for hamsa
- **Started**: 2026-11-30T22:44:00Z
- **Completed**: 2026-11-30T22:54:22Z
- **Effort**: ~35 minutes research; implementation estimated 2-3 hours plus user-run measurement time
- **Dependencies**: None recorded in `specs/state.json` (see Finding 9 on the task-117 overlap)
- **Sources/Inputs**:
  - Local config: `modules/system/power.nix`, `modules/system/nix.nix`, `hosts/hamsa/default.nix`, `docs/resource-sampling.md`, `docs/ryzen-ai-300.md`, `scripts/resource-sample.sh`
  - Evidence: `reports/01_thermal-ceiling-findings.md` (seed), `reports/capture-20261130.csv` (re-analysed here)
  - Live host: unprivileged sysfs/procfs reads on hamsa (three samples, ~5 minutes total, this session)
  - MCP-NixOS (available): `hardware.fw-fanctrl.*` options, `ryzenadj`, `fw-ectool` packages
  - Web: Framework community forum threads, Notebookcheck (listed in Appendix)
- **Artifacts**: `specs/149_thermal_ceiling_optimization/reports/02_thermal-ceiling-research.md`
- **Standards**: report-format.md, return-metadata-file.md, artifact-formats.md
- **Landing Target**: a document section — a new `docs/thermal-ceiling.md` (linked from `docs/README.md`) recording the verdict and rationale; plus, only if the measurement in Recommendation 2 clears its threshold, the AC platform-profile value in `modules/system/power.nix` / `hosts/hamsa/default.nix`.

## Executive Summary

- **The seed report's headline is wrong in its mechanism.** Under all-core load the package is clamped at exactly **25.0 W** by the firmware's `balanced` policy while Tctl sits at 85-93 C — below the ~99 C peak. The binding constraint there is a power limit, not temperature. The 99 C readings come from *low*-thread phases (measured: temperature falls as thread count rises, r = -0.62 in the seed's own CSV).
- **A second, lower clamp exists that the seed never saw.** Twice in ~5 minutes of live sampling the package dropped from 25.0 W to exactly **15.0 W** while load persisted, after Tctl had been at 92-95 C. What triggers it and how much build time is spent there is unmeasured — the sampler records no power column. This is the largest open question and the one place where heat removal could plausibly buy throughput.
- **"50% of the 5.16 GHz ceiling" uses the wrong denominator.** 16 of 24 threads are Zen 5c capped at 3.29 GHz; the all-thread mean ceiling is 3.91 GHz, so 2.56 GHz is 65%. The metric also averages idle cores, so its constancy across load is weak evidence.
- **`nix.settings.max-jobs` does not touch the Lean workload.** `lean`/`lake` run from `~/.elan` in a user scope, not under nix-daemon. The proposed "Lean build at max-jobs 2 vs 4" would measure nothing. No change to `max-jobs` is supported by any evidence.
- **The rejection of `platform_profile=performance` rests on a false premise and should be reopened as a measurement**, with a small prior (rough bound: about +5% all-core clock). Undervolting stays rejected, on grounds argued in Finding 7.
- **Recommended outcome**: land the rationale document, ideally after one user-run A/B measurement (needs root); change Nix config only if `performance` on AC shows a wall-clock gain of 5% or more. A recorded no-change verdict remains the most likely result.

## Context & Scope

Evaluated: thermal remediation (fan curve, repaste, stand, sustained power limit), concurrency tuning, `platform_profile=performance`, and undervolting, for hamsa (Framework Laptop 13, Ryzen AI 9 HX 370, BIOS 03.04, kernel 7.2.6, NixOS 26.05, `amd-pstate-epp` active, `powersave` governor, EPP `balance_performance`, `platform_profile=balanced` on AC).

Constraints on this research:

- No root was used. Nothing on the host was changed. No platform profile other than `balanced` was observed, so every statement about `performance` or `low-power` behaviour is a prediction.
- Live samples total about 5 minutes over an uncontrolled workload (other agents' Lean builds). They establish that the 25 W and 15 W clamps exist; they do not establish how often each applies.
- Figures quoted from the seed report that were not recomputed here are marked `CARRIED-UNVERIFIED`.

## Findings

### 1. Core topology: the frequency ceiling is not 5.16 GHz for most threads

- Measured this session from `cpuinfo_max_freq`: 8 threads (4 Zen 5 cores, cpus 0-3 and 12-15) top out at 5.158 GHz; 16 threads (8 Zen 5c cores) top out at 3.289 GHz.
- All-thread mean ceiling: (8 x 5.158 + 16 x 3.289) / 24 = **3.91 GHz**. The capture's 2.56 GHz mean (recomputed: 2.564) is 65.5% of that, not 50%.
- `scripts/resource-sample.sh:133` averages `scaling_cur_freq` over every CPU, idle ones included. Idle cores in the live sample reported 2.9-3.7 GHz. The capture's maximum interval mean was 3.62 GHz. The metric cannot distinguish "busy cores are slow" from "the mix of busy and idle cores changed", so the seed's "load fell 30% and the clock did not move" does not carry the weight placed on it.
- `scripts/resource-report.sh:73` hardcodes "(5.16 GHz max)" in its output.

### 2. All-core load is power-clamped at 25.0 W, not temperature-limited

Measured this session (amdgpu `power1_average` labelled PPT, k10temp Tctl, cros_ec fan):

- With all 24 threads at ~100% utilisation: PPT held at 24.99-25.00 W for every sample; Zen 5 cores at 3.00-3.07 GHz (58-60% of their ceiling), Zen 5c at 2.28-2.34 GHz (70%); Tctl 85.6 rising to 92.9 C over ~40 s; fan 6220-6340 RPM (EC target 6200).
- With ~7 threads' worth of utilisation and one saturated Zen 5 core: PPT still 25.0 W; that core at 3.6-3.8 GHz (about 72% of ceiling); Tctl climbing 91.9 to 95.3 C. So the 25 W clamp binds in lighter phases too, and a single busy big core does not get near 5.16 GHz while the small cores are also working.
- A value pinned at 25.00 W to four significant figures across different load shapes is a limit, not a coincidence of demand.

### 3. Temperature is highest at low thread counts (re-analysis of the seed CSV)

Recomputed from `capture-20261130.csv` (575 rows, single policy `balanced`/`balance_performance` throughout):

| `running` tasks | n | mean temp (C) | mean all-CPU freq (GHz) |
|---|---|---|---|
| 0-3 | 172 | 98.4 | 2.30 |
| 4-7 | 198 | 96.8 | 2.81 |
| 8-11 | 83 | 91.7 | 2.74 |
| 12-15 | 43 | 90.4 | 2.54 |
| 16-19 | 28 | 88.0 | 2.45 |
| 20+ | 51 | 88.5-89.3 | 2.26-2.38 |

- Correlation of `load1` with temperature: -0.62 over the whole capture; -0.55 in the first 144 rows and -0.60 in the remaining 431, so it is not only a heat-soak artefact of the later, lighter window.
- Correlation of `load1` with mean frequency: 0.01.
- Reading: few busy threads concentrate the power budget in the Zen 5 cores (high power density, hot spot near the control point); many busy threads spread 25 W across the die and run cooler. 64% of samples (370 of 575) had fewer than 8 running tasks — the hot regime dominates this workload's wall time.
- Caveat: the 10-minute timeline also shows a slow upward drift (91.9 C in the first block to 96-97 C in the last two) while load fell, so chassis heat soak and thread count are partly confounded. The within-window correlations argue the thread-count effect is real; its size is not cleanly separated.

### 4. A 15.0 W step-down occurs under sustained load

- Observed twice. In one sample PPT went 25.0 W (Tctl 95.4 C) to 15.0 W (Tctl 86 C) with load average still above 16. In another, after ~90 s at 25.0 W and 92-93 C, PPT stepped 25.0 to 21.3 to 15.3 to 15.0 W and held at 15.0 for the remaining 20+ s with 10-19 threads still above 50% utilisation; Zen 5c cores fell to 1.6-2.2 GHz.
- 15.0 W held to the same precision as 25.0 W: a second firmware limit. The `amd-pmf` driver is bound on this host (`AMDI0103:00`), which is the usual carrier of such dynamic limits; whether the trigger is APU temperature, the EC's board sensors (`local_f75303`, `ddr_f75303`), or a time-based budget was not determined.
- Unknown and decisive: the fraction of build time spent at 15 W. If large, anything that delays the step-down (more airflow, a stand, a different profile) raises throughput; if small, it does not matter.
- The seed's statement that the signature is "a fixed sustained power budget being redistributed" is right in spirit; what it missed is that the budget is readable, has two levels, and is set by profile policy rather than by the heatsink reaching saturation.

### 5. Thermal remediation options

- **Fan curve** (`hardware.fw-fanctrl`): the option set exists in the pinned nixpkgs (verified by `nix eval` against this flake: `hardware.fw-fanctrl.enable` present, default false; MCP lists 14 options including `settings.strategies.<name>.speedCurve`). But the fan read 6220-6340 RPM in every one of ~100 live samples, including at 10 W and 75 C, against an EC target of 6200. Under this workload the fan is already held at its commanded ceiling; a custom curve can only make it reach that ceiling sooner after an idle period. Whether 6200 is the fan's 100% duty needs `framework_tool`/`ectool` as root — not verified. Expected throughput effect for sustained builds: none. Not recommended.
- **Repaste**: Framework lists PTM7958 phase-change material on this mainboard; one forum tester who relapped the heatsink and applied fresh PTM7950 reported results within margin of error (community reports, not verified). At 25 W the package runs 85-93 C, which gives no evidence of a defective interface on a 13-inch chassis. Invasive, low expected value. Not recommended absent a defect signal.
- **Cooling stand / elevated intake**: free to try, no configuration. It can only help where temperature is the limiter — the low-thread regime (Finding 3) and, if the 15 W step is thermally triggered, by delaying it (Finding 4). It cannot lift the 25 W clamp. Worth one measured trial; outcome belongs in the rationale document, not in Nix.
- **Explicit lower sustained limit** (`low-power` profile, or ryzenadj): the firmware already enforces one. Lowering it reduces all-core throughput — clock scales roughly with the cube root of power in this range, so a 15 W limit costs on the order of 15% clock for 40% less power (estimate, not measured; the live 15 W samples show a larger drop, 2.3 to ~2.0 GHz on Zen 5c at partial load). The seed's hypothesis that `low-power` might *raise* throughput has no mechanism at all-core load, where temperature is not the limiter. It is cheap to include as a fourth arm of the measurement, mainly as an energy-per-build data point.

### 6. `platform_profile=performance`: the rejection's premise does not hold

- The seed rejects it because "under load the part sits at 99 C ... there is no thermal budget to spend". At all-core load the part sits at 85-93 C with a 25 W clamp (Findings 2-3). There is some budget in exactly the regime where more power converts to work.
- What `performance` sets on this machine is not documented anywhere found: a forum user states "35 W max sustained" for the HX 370 in this chassis; Notebookcheck lists the chip's generic 28 W sustained / 46 W burst. Neither is a Framework-published per-profile figure. Unverified.
- Rough bound: 25 W produces ~90 C, about 2.6 K/W over a 25 C ambient; the ~99 C control point is then reached near 28-29 W, and (29/25)^(1/3) is about +5% clock. That is an upper-bound estimate from a 40-second warm-up, and heat soak will push it down. In the low-thread regime, already at 97-98 C, expected gain is zero unless `performance` also changes the 15 W step-down behaviour.
- Costs: fan pinned high (it already is), Tctl held nearer 99 C continuously, more wall power.
- Conclusion: neither adoption nor rejection is supported yet. It is a one-line, instantly reversible sysfs write, so measure it.
- If adopted, the edit sites are the AC udev rule and the `init-power-profile` unit in `modules/system/power.nix` (the string `balanced` appears in both). That module is shared by every host; the hamsa-specific value belongs in `hosts/hamsa/default.nix`, which implies introducing a small option or let-binding with a `lib.mkDefault "balanced"` in the shared module.

### 7. Undervolting: rejected, argued on its own merits

- **Availability.** No BIOS curve-optimizer control is reported for this board (forum, unconfirmed). The only route is `ryzenadj --set-coall` (nixpkgs `ryzenadj` 0.19.0 exists) through the out-of-tree `ryzen_smu` kernel module or raw `/dev/mem` access. Community sources describe Strix Point curve-optimizer support as unsupported territory, with one positive anecdote that gives no offsets and no numbers. The setting does not persist across suspend or reboot, so it would need a root service re-applying an undocumented SMU command on every resume.
- **Failure shape.** A curve-optimizer offset moves the whole voltage/frequency curve. A marginal offset does not fail as a crash first; it fails as a rare wrong result in particular instruction and frequency combinations, often at light load and high clock — precisely the low-thread boost regime this workload spends 64% of its time in. Nothing in the CPU reports such an error.
- **Why this workload is exposed.** (a) Build systems trust outputs: lake decides whether to rebuild from input traces, and the Nix store is input-addressed — a wrongly computed output is cached and reused indefinitely, and nothing recomputes it. (b) A corrupted `.olean` has three outcomes: a crash on load (harmless), a kernel rejection on import (harmless, loud), or an altered datum that is not proof-checked — a literal, a definition body, generated C, an `.ilean` — which loads cleanly. (c) The kernel check that should catch bad proofs runs on the same marginal CPU. (d) The host's ext4 filesystems carry no data checksums, and artifacts flow onward into commits and shared caches. (Points (a)-(c) describe Lean/lake behaviour from general knowledge; not re-verified against Lean source in this session.)
- **What validation would have to look like.** Not "survived a stress test": that shows no error in that instruction mix for those hours. Adequate validation is an independent recomputation on unmodified hardware — rebuild from source elsewhere and compare artifact hashes, or replay every `.olean` through an external kernel checker — for every artifact, continuously. That costs at least the compute the undervolt was meant to save, and still leaves every non-Lean computation on the machine (Nix builds, git, scripts) uncovered.
- **Payoff.** Bounded: at a fixed 25 W, a stable offset typically buys low-single-digit percent clock (general expectation, unmeasured here). The downside is unbounded and silent. Bounded small gain against an undetectable integrity loss on a machine whose main product is checked proofs: reject. This holds regardless of what the profile measurement shows.

### 8. Concurrency: `max-jobs` is the wrong knob for this workload

- Verified this session: running `lean` processes are children of `lake`, executing `~/.elan/toolchains/leanprover--lean4---v4.33.0-rc1/bin/lean` inside a user `app.slice` scope. `nix.settings.max-jobs`/`cores` govern only derivations built by nix-daemon. `nix eval` confirms hamsa's effective `max-jobs` is 4.
- No `LEAN_NUM_THREADS` or `LAKE_*` setting exists in any `.nix` file in the repository; Lean concurrency is whatever lake and the number of simultaneous agents produce.
- The seed's "adding parallelism has no idle capacity to claim" is contradicted by its own figures: mean load 8.58 of 24 threads, 2.9% CPU stall (`CARRIED-UNVERIFIED`, seed report section 2). Two thirds of the threads are idle on average, and Finding 3 shows wider loads run cooler at the same 25 W. Under a power clamp, more threads at lower clock is the efficient direction. Whether the Lean workload *offers* more parallelism is a property of its dependency graph, outside this repository's Nix configuration.
- For Nix builds proper, `max-jobs = 4` x `cores = 6` = 24 matches the thread count and was sized on memory, which is unconstrained (min `MemAvailable` 39.5 GiB, `CARRIED-UNVERIFIED`, from a capture that contained no heavy Nix build). There is no evidence for or against 2 versus 4 on throughput, and no Lean benchmark can provide any. Leave it.

### 9. Repository and process facts the plan needs

- `docs/ryzen-ai-300.md` contains generic advice that contradicts the live configuration (for example `powerManagement.cpuFreqGovernor = "performance"` at line 107, where `power.nix` deliberately leaves the governor to power-profiles-daemon). A new thermal document should not be appended there without reconciling it; a separate `docs/thermal-ceiling.md` is cleaner.
- `docs/resource-sampling.md` and the committed scripts repeat the 99 C / 87% framing as a thermal-headroom conclusion and the 5.16 GHz denominator. The new document should state the corrected mechanism; whether to amend those is a scope question for the plan.
- The seed report says this task carries a dependency edge on task 117 because both edit `modules/system/power.nix`. `specs/state.json` shows `dependencies: []` for 149 and `file_scope: null`; task 117 is `partial` with `power.nix` in its file scope. The overlap is real; the edge is not recorded.
- BIOS is 03.04 (2025-06-10). A 3.05 stable release exists for this board; its published highlights (UCSI 2.0, PD firmware, dbx key, EC update) mention no fan or thermal change. Not a lever.
- Gate: `nix flake check` (statix, deadnix, nixfmt, shellcheck) — `CARRIED-UNVERIFIED` from the seed report section 8, including its warning that `repeated_keys` fails the full gate while per-file statix passes. `hosts/hamsa/default.nix` already sets `nix.settings.max-jobs`, `zramSwap.memoryPercent`, `imports`, `programs.voxcpm.enable` and `security.pki...` as separate dotted keys, so any new top-level key there should be checked against that lint.
- Deliverables under `docs/` must not cite task numbers or narrate draft history (repository rules); the rationale must state rejected alternatives on their merits.

## Decisions

- Treat the seed report's "thermally bound" headline as superseded by "bound by the `balanced` profile's firmware power policy (25 W, stepping to 15 W), with Tctl near its control point in low-thread phases".
- Undervolting: rejected (Finding 7). Not to be measured.
- Repaste and custom fan curve: not recommended; no measurement proposed.
- `nix.settings.max-jobs`: no change; the Lean A/B the seed proposed is dropped as invalid.
- `platform_profile=performance` on AC: reopened as a measurement with an explicit adoption threshold, not adopted and not rejected.
- The rationale lands in a new `docs/thermal-ceiling.md`, not in `docs/ryzen-ai-300.md`.
- No hardware purchase is recommended on current evidence.

## Recommendations

1. **Extend the sampler before measuring anything else** (`scripts/resource-sample.sh`, `scripts/resource-report.sh`, `docs/resource-sampling.md` — outside the declared three Nix files; the plan should add them to scope). Add columns: package power (amdgpu `power1_average`), fan RPM, and mean frequency of *busy* Zen 5 and Zen 5c threads separately. Report time-at-25-W versus time-at-15-W and replace the hardcoded 5.16 GHz denominator. Without a power column the 15 W question (Finding 4) cannot be answered.
2. **Run one controlled A/B, user-executed because profile writes need root.** Fixed workload: a clean `lake build` of one pinned Lean project, three repetitions per arm, started heat-soaked, no other agents running, sampler recording. Arms: `balanced` (baseline), `performance`, optionally `low-power` and `balanced` with the laptop elevated. Compare median wall-clock and time-at-15-W. A fresh capture per arm (the reporter already warns on mixed policy).
3. **Adoption rule.** Change the AC profile to `performance` for hamsa only if median wall-clock improves by 5% or more with no thermal shutdown or new throttling state; implement via a `lib.mkDefault "balanced"` value in `modules/system/power.nix` overridden in `hosts/hamsa/default.nix`, covering both the udev rule and `init-power-profile`. Otherwise change no Nix file.
4. **Write `docs/thermal-ceiling.md` in either case** and link it from `docs/README.md`: the corrected mechanism (Findings 1-4), the measured arms, the verdict, and each rejected option with its reason (fan curve, repaste, lower limit, undervolting, `max-jobs`). If the user does not run the A/B, the document records a no-change verdict and names the profile measurement as the one untested lever — it must not claim `performance` was rejected on data.
5. **Coordinate `modules/system/power.nix` with task 117** if recommendation 3 triggers an edit: record the dependency edge or sequence the two.
6. Verification for any Nix edit: full `nix flake check`, then `nixos-rebuild build --flake .#hamsa`; confirm after switch that `/sys/firmware/acpi/platform_profile` reads the intended value on AC and `low-power` on battery.

## Risks & Mitigations

- **Live evidence is thin** (~5 minutes, uncontrolled load). Mitigation: recommendation 1 turns the 25 W / 15 W observation into a column in every future capture before any decision rests on it.
- **`performance` may run the chassis at ~99 C continuously** for a few percent. Mitigation: the 5% threshold; AC-only; battery path unchanged.
- **The A/B needs root and a quiet machine**, which an implementation agent may not have. Mitigation: ship the measurement as a documented procedure; the document's verdict is conditional on whether it was run (recommendation 4).
- **Shared-module leak**: a hamsa value written into `modules/system/power.nix` would apply to nandi and garuda. Mitigation: `mkDefault` in the module, override in the host file.
- **PPT sensor meaning**: amdgpu's PPT is taken here as package power. Its exact 25.00/15.00 plateaus make the limit interpretation robust even if the absolute calibration is off.
- **Concurrent edits to `power.nix`** with task 117. Mitigation: recommendation 5.

## Context Extension Recommendations

- **Topic**: Heterogeneous-core frequency reporting on Zen 5 / Zen 5c parts
- **Gap**: `.claude/context/project/nix/` and `docs/resource-sampling.md` have no note that `cpuinfo_max_freq` differs per core class, which makes any "fraction of max clock" figure misleading.
- **Recommendation**: cover it in the new `docs/thermal-ceiling.md`; no agent-context file needed.

## Appendix

### Commands used (all unprivileged)

- Per-CPU `cpufreq/cpuinfo_max_freq`, `scaling_cur_freq`; `/proc/stat` deltas for per-CPU utilisation
- `/sys/class/hwmon/*`: `amdgpu` `power1_average` (PPT), `k10temp` `temp1_input`, `cros_ec` `fan1_input`/`fan1_target`/`temp*`
- `/sys/firmware/acpi/platform_profile{,_choices}` (choices: low-power, balanced, performance)
- `nix eval .#nixosConfigurations.hamsa.config.nix.settings.max-jobs` (4); `...options.hardware.fw-fanctrl.enable.default` (false)
- Python re-analysis of `capture-20261130.csv` (binning by `running` and `load1`, Pearson correlations, 10-minute blocks)

### Not done

- No root reads (RAPL `energy_uj` is root-only; EC fan duty; SMU power-limit table). No profile switch. No benchmark. `fwupdmgr get-updates` not queried.
- MCP-NixOS was available and used for option/package lookup; `ryzen_smu` packaging in nixpkgs was not checked because the option it serves is rejected.

### References

- Framework community, "Ryzen HX 370 TDP": https://community.frame.work/t/ryzen-hx-370-tdp/67808
- Framework community, "Undervolting Ryzen 9 AI HX 370": https://community.frame.work/t/undervolting-ryzen-9-ai-hx-370/70436
- Framework community, "AI 300 heatsink on 7x40u?": https://community.frame.work/t/ai-300-heatsink-on-7x40u/70133
- Framework community, "AMD FW13 fan behaviour and ramp-up times": https://community.frame.work/t/amd-fw13-fan-behaviour-and-ramp-up-times/50096
- Framework community, "Framework Laptop 13 Ryzen AI300 BIOS 3.05 Release": https://community.frame.work/t/framework-laptop-13-ryzen-ai300-bios-3-05-release-stable/77778
- Notebookcheck, Framework Laptop 13.5 Ryzen AI 9 HX 370 review: https://www.notebookcheck.net/Framework-Laptop-13-5-Ryzen-AI-9-review-Skip-the-Intel-version-for-better-performance.997363.0.html
- RyzenAdj: https://github.com/FlyGoat/RyzenAdj
- fw-fanctrl configuration: https://github.com/TamtamHero/fw-fanctrl/blob/main/doc/configuration.md
- ArchWiki, Framework Laptop 13: https://wiki.archlinux.org/title/Framework_Laptop_13
