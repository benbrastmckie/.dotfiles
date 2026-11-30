# Implementation Plan: Task #149

- **Task**: 149 - Thermal-ceiling system optimization for hamsa
- **Status**: [IMPLEMENTING]
- **Effort**: 5 hours
- **Dependencies**: None recorded. Unrecorded file overlap with task 117 on `modules/system/power.nix` (see Risks and Phase 3).
- **Research Inputs**: specs/149_thermal_ceiling_optimization/reports/02_thermal-ceiling-research.md (primary); specs/149_thermal_ceiling_optimization/reports/01_thermal-ceiling-findings.md (seed, partly superseded)
- **Artifacts**: plans/02_thermal-ceiling-plan.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false

## Overview

The research report overturns the seed report's mechanism: under all-core load hamsa is held at a
25.0 W firmware power clamp by the `balanced` platform profile (stepping to 15.0 W under sustained
load), not limited by temperature; the 99 C readings belong to low-thread phases. The plan
therefore (1) extends the sampler so package power and per-core-class clock are recorded, (2) runs
one controlled `balanced` versus `performance` A/B as a decision gate, (3) changes hamsa's AC
platform profile only if the gate clears a 5% wall-clock threshold, and (4) records the mechanism,
the measured arms, the verdict and every rejected option in a new `docs/thermal-ceiling.md`. Done
means the document exists and is linked, the sampler carries the new columns, and either the Nix
change has landed behind a measured gain or a no-change verdict is stated explicitly.

### Research Integration

- Findings 1-4 (core topology, 25 W clamp, temperature highest at low thread counts, 15 W
  step-down) define the document's mechanism section and Phase 1's new columns.
- Finding 6 reopens `platform_profile=performance` as a measurement; Recommendation 3 supplies the
  5% adoption threshold used by Phase 2's gate.
- Finding 7 (undervolting) and Finding 5 (fan curve, repaste, lower limit) are recorded as
  rejections in Phase 4; none is measured or implemented.
- Finding 8: `nix.settings.max-jobs` does not govern the Lean workload; `modules/system/nix.nix`
  and the `max-jobs` line in `hosts/hamsa/default.nix` are deliberately left unchanged.
- Finding 9: the rationale goes in a new file, not `docs/ryzen-ai-300.md`.
- Figures the research marks `CARRIED-UNVERIFIED` (mean load 8.58, 2.9% CPU stall, min
  `MemAvailable` 39.5 GiB) may be quoted in the document only if recomputed from
  `reports/capture-20261130.csv` by the implementer.

### Prior Plan Reference

No prior plan.

### Roadmap Alignment

No roadmap path was supplied with this dispatch; roadmap context not consulted.

## Goals & Non-Goals

**Goals**:
- Sampler and reporter record package power, fan speed, and busy-thread clock per core class, and
  report time at the 25 W and 15 W plateaus.
- One measured comparison of `balanced` against `performance` on AC, or an explicit record that it
  could not be run and why.
- `docs/thermal-ceiling.md` stating the corrected mechanism, the verdict, and each rejected option
  on its merits, linked from `docs/README.md`.
- If and only if the gate passes: hamsa-only AC profile `performance`, with the shared module
  default staying `balanced`.

**Non-Goals**:
- Undervolting, in any form, including measuring it.
- A custom fan curve (`hardware.fw-fanctrl`), repasting, or any hardware purchase.
- Changing `nix.settings.max-jobs` or `cores`.
- Reconciling the generic advice in `docs/ryzen-ai-300.md` with the live configuration.
- `nixos-rebuild switch`, BIOS updates, or any action needing root beyond what the gate phase
  finds available unprivileged.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| The A/B cannot be run by the implementer (profile switch needs privileges, machine not quiet, no suitable pinned Lean project) | M | H | Phase 2 has stated preconditions; if any fails the gate is recorded as not run, Phase 3 is closed by exclusion, and Phase 4 records a no-change verdict naming the profile measurement as the one untested lever |
| `performance` holds Tctl near 99 C for the whole arm | M | M | Abort rule in Phase 2 (thermal event in the journal, or Tctl at or above 100 C for 3 consecutive samples); profile restored to `balanced` on every exit path |
| A hamsa value leaks to nandi and garuda through the shared module | H | L | Value is an option defaulting to `balanced`; Phase 3 verifies the other hosts' rendered udev rule is unchanged |
| Concurrent edits to `modules/system/power.nix` by task 117 (status `partial`, file in its scope; no dependency edge recorded) | M | M | Phase 3 keeps the diff in that file to the two profile strings plus one argument, declares the option in a separate new file, and checks `git status`/`git log` on the file before editing |
| New CSV columns break reading of existing captures | M | M | Columns are appended, never inserted; the reporter treats absent columns as "not recorded" and Phase 1 verifies it against `reports/capture-20261130.csv` |
| The amdgpu `power1_average` hwmon path or label differs after a kernel update | L | L | Sampler locates the sensor by hwmon `name`, writes an empty field when absent, never fails the row |
| Live evidence for the 15 W step is thin (about 5 minutes) | M | M | Phase 1 turns it into a recorded column before any verdict rests on it; the document states how much capture time backs each claim |
| statix `repeated_keys` on `hosts/hamsa/default.nix` | L | L | Phase 3 runs the statix check derivation, not per-file statix |

## Decisions

- **Gate threshold**: adopt `performance` on AC for hamsa only if median wall-clock over three
  repetitions improves by 5% or more against `balanced`, with no abort. Ground: research
  Recommendation 3; the estimated upper bound is about +5%, so a smaller gain is not worth holding
  the chassis at its thermal control point.
- **Who runs the A/B**: the implementer attempts it only through an unprivileged route
  (`powerprofilesctl`, which is installed and whose daemon is enabled in `power.nix`), confirmed by
  reading `/sys/firmware/acpi/platform_profile` back. No `sudo`. The research phase's sudo probe
  was denied, so a privileged route is treated as unavailable. This is not raised as a user
  decision: the fallback (documented procedure plus an honest "not measured" verdict) is complete
  and reversible, and the task description accepts a no-change outcome.
- **Arms**: `balanced` and `performance` only. `low-power` is dropped from the agent-run set to
  keep the gate inside one phase's time; the elevated-chassis arm needs a physical action and is
  documented as an untested, zero-cost trial for the user.
- **Option placement**: the AC profile value is declared in a new small module file rather than in
  `power.nix` itself. Declaring `options` inside `power.nix` would force wrapping its whole body in
  `config = { ... }`, a re-indent of a file another open task also edits. Reading `config` from it
  needs only one added argument.
- **`modules/system/nix.nix`**: no edit. The task description names it as a landing site for
  concurrency tuning; research Finding 8 shows that knob does not reach the workload. The
  no-change is recorded in the document.
- **Gate baseline**: `nix flake check` was run at plan time against commit `bfbaa58` (working tree
  additionally carrying an uncommitted `flake.lock` change) and reported "all checks passed", exit
  0, about 3 minutes wall. The four lint derivations (`statix`, `deadnix`, `nixfmt`, `shellcheck`)
  also built green. Criteria below are therefore absolute.

## Implementation Phases

**Dependency Analysis**:
| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1 | -- |
| 2 | 2 | 1 |
| 3 | 3 | 2 |
| 4 | 4 | 1, 2, 3 |

Phases within the same wave can execute in parallel. Phase 2 is a decision gate: if it fails or
cannot be run, Phase 3 is closed `[COMPLETED WITH EXCLUSIONS]` with a `#### Reasoned Exclusions`
record citing Phase 2's measurement record, and Phase 4 proceeds.

### Phase 1: Extend the sampler and reporter with power and per-class clock [COMPLETED]

**Goal**: Every future capture can answer "how long at 25 W, how long at 15 W, and how fast were
the busy cores of each class".

**Tasks**:
- [x] In `scripts/resource-sample.sh`, append columns strictly after the existing last column
  (`top_proc`), never between existing ones: package power in watts from the hwmon device named `amdgpu`
  (`power1_average`, microwatts), fan RPM from the `cros_ec` hwmon (`fan1_input`), and mean
  `scaling_cur_freq` of busy threads split by core class.
- [x] Derive core class from each CPU's `cpuinfo_max_freq` at start-up (highest value = Zen 5,
  the rest = Zen 5c); do not hardcode CPU numbers. "Busy" is per-CPU utilisation over the interval
  from `/proc/stat` deltas at or above 50%; write an empty field for a class with no busy thread.
- [x] Every new sensor read degrades to an empty field when the path is missing; the script keeps
  working on a host without these sensors.
- [x] In `scripts/resource-report.sh`, replace the hardcoded `5.16 GHz` denominator (line 93 at
  the starting commit) with per-class ceilings read from sysfs, report busy-thread clock per class
  as a fraction of that class's ceiling, and add time-at-plateau lines: share of samples with
  package power within 0.5 W of 25 W, within 0.5 W of 15 W, and elsewhere. *(deviation: altered — the scope
  hypothesis missed a second hardcoded "5.16 GHz max" label at `scripts/resource-sample.sh:73`
  in the `--summary` path; relabelled there too. Plateau wattages are overridable via
  `PLATEAUS_W`, defaulting to 25 and 15.)*
- [x] Reporter reads columns by header name and prints "not recorded" for the new lines when a
  capture lacks them.
- [x] Update `docs/resource-sampling.md`'s column description for the new columns and the
  per-class clock reporting. Leave its thermal-headroom narrative for Phase 4.
- [x] Run the sampler for at least 60 seconds at a short interval into a scratch file and run the
  reporter on it and on `specs/149_thermal_ceiling_optimization/reports/capture-20261130.csv`.

**Timing**: 1.5 hours

**Depends on**: none

**Verification Tier**: local

**Scope Hypothesis**: the sensors are reachable unprivileged at hwmon devices named `amdgpu`
(`power1_average`), `k10temp` and `cros_ec` (`fan1_input`), and line 93 is the only place the
5.16 GHz figure is hardcoded in the two scripts. Confirm with `grep -n '5.16\|5157895' scripts/`
and by listing `/sys/class/hwmon/*/name` before editing.

**Tier Justification**: both scripts are standalone, referenced by no `.nix` file, so
`nix build --no-link .#checks.x86_64-linux.shellcheck` plus a live run of each script covers the edit.

**Files to modify**:
- `scripts/resource-sample.sh` - new columns, core-class detection, graceful sensor absence
- `scripts/resource-report.sh` - per-class ceilings, plateau shares, header-name column lookup
- `docs/resource-sampling.md` - column documentation

**Verification**:
- `nix build --no-link .#checks.x86_64-linux.shellcheck` exits 0.
- A fresh 60-second capture has a header containing the new column names and at least one row
  with a non-empty package-power value.
- The reporter exits 0 on the fresh capture and on `capture-20261130.csv`; on the latter it prints
  the "not recorded" form for the new lines and its existing figures are unchanged apart from the
  clock denominator.
- `grep -n '5.16' scripts/resource-report.sh` returns nothing.

---

### Phase 2: Decision gate - balanced versus performance A/B [COMPLETED]

**Goal**: A measured median wall-clock for each profile on a fixed Lean build, or a recorded
reason the measurement was not run.

**Tasks**:
- [x] Check preconditions and record each result in the measurement record:
  (a) on AC (`/sys/class/power_supply/ACAD/online` is 1);
  (b) `powerprofilesctl set performance` succeeds without privileges and
  `/sys/firmware/acpi/platform_profile` then reads `performance`; restore `balanced` immediately
  and confirm the read-back;
  (c) no other `lean`/`lake` process is running and `load1` is below 2;
  (d) a Lean project is present on the host at a clean, pinned commit whose own modules rebuild in
  roughly 2 to 8 minutes with dependencies already built. *(deviation: altered — (a) PASS, (b) PASS with an EPP confound, (c) FAIL (`load1` 34.8, other sessions' builds), (d) not assessed because timing a build needs the quiet machine (c) denies)*
- [x] If any precondition fails: write the measurement record stating which and why, include the
  full user-run procedure (arms, repetitions, sampler invocation, abort rule, the direct sysfs
  write for a root shell), mark the gate "not run", and stop this phase there. *(completed — gate recorded NOT RUN in `reports/ab-measurement.md`)*
- [ ] Otherwise build in a copy or separate worktree of the project so the user's own build
  directory is untouched. For each arm (`balanced`, then `performance`): set the profile, confirm
  by read-back, run one unrecorded warm-up build to heat-soak, then three recorded repetitions,
  each a rebuild of the project's own modules from a removed build directory, timed with wall
  clock, with `scripts/resource-sample.sh` writing one capture file per arm. *(deviation: skipped — gate not run, precondition (c) failed)*
- [ ] Abort an arm, restore `balanced`, and record the abort if the journal shows a thermal event
  or Tctl reads 100 C or more for 3 consecutive samples. Restore `balanced` on every exit path,
  including interruption. *(deviation: skipped — gate not run, precondition (c) failed)*
- [ ] Run `scripts/resource-report.sh` on each capture; record per arm: the three wall-clock
  times, the median, share of samples at 25 W and at 15 W, peak and mean temperature, and
  busy-thread clock per class. *(deviation: skipped — gate not run, precondition (c) failed)*
- [x] State the gate result: PASS if the `performance` median is at least 5% lower than the
  `balanced` median with no abort; otherwise FAIL. *(deviation: altered — result stated as NOT RUN rather than PASS/FAIL)*

**Timing**: 1.5 hours

**Depends on**: 1

**Verification Tier**: prose

**Scope Hypothesis**: a suitable Lean project exists on this host and a recorded repetition takes
2 to 8 minutes, so two arms of one warm-up plus three repetitions fit in about an hour. Confirm by
timing the first warm-up build; if it exceeds 8 minutes, pick a smaller build target within the
same project or, failing that, treat precondition (d) as failed. Unprivileged profile switching
through `powerprofilesctl` is likewise a hypothesis, confirmed by precondition (b).

**Tier Justification**: this phase edits no code or configuration and writes only evidence files
under `specs/`, so a read-through of the measurement record against the capture files covers it.

**Files to modify**:
- `specs/149_thermal_ceiling_optimization/reports/ab-measurement.md` - preconditions, procedure, per-arm results, gate result
- `specs/149_thermal_ceiling_optimization/reports/ab-balanced.csv` - sampler capture, baseline arm (only if run)
- `specs/149_thermal_ceiling_optimization/reports/ab-performance.csv` - sampler capture, performance arm (only if run)

**Verification**:
- `ab-measurement.md` exists and states exactly one of: PASS, FAIL, or NOT RUN with the failed
  precondition named.
- If run: each capture's `platform_profile` column holds a single value matching its arm, and the
  medians in the record match the recorded times.
- `/sys/firmware/acpi/platform_profile` reads `balanced` at phase end.

---

### Phase 3: CONDITIONAL - hamsa AC platform profile to performance [COMPLETED WITH EXCLUSIONS]

**Goal**: Only when Phase 2's gate is PASS: hamsa uses `performance` on AC; every other host is
unchanged.

**Tasks**:
- [x] If Phase 2's result is FAIL or NOT RUN, make no edit; close this phase
  `[COMPLETED WITH EXCLUSIONS]` with a `#### Reasoned Exclusions` table whose Evidence column cites
  `reports/ab-measurement.md`. *(completed — gate result is NOT RUN; no edit made)*
- [ ] Before editing `modules/system/power.nix`, check `git status --short` and
  `git log -3 --oneline` for that file; if it carries uncommitted changes from another session,
  stop and report rather than editing over them. *(deviation: skipped — conditional on a PASS gate; gate NOT RUN)*
- [ ] Add a new module declaring one option for the AC platform profile, typed as an enum of
  `low-power`, `balanced`, `performance`, default `balanced`, with a description pointing at
  `docs/thermal-ceiling.md`; import it from `modules/system/default.nix`. *(deviation: skipped — conditional on a PASS gate; gate NOT RUN)*
- [ ] In `modules/system/power.nix`, add `config` to the module arguments and replace the literal
  `balanced` in the AC udev rule (line 150 at the starting commit) and in the AC branch of
  `init-power-profile`'s `ExecStart` (line 234) with the option value. Leave the battery branch
  (`low-power`) and all GPU lines untouched. *(deviation: skipped — conditional on a PASS gate; gate NOT RUN)*
- [ ] In `hosts/hamsa/default.nix`, set the option to `performance` with a comment giving the
  measured medians and pointing at `docs/thermal-ceiling.md`. No task number in the comment. *(deviation: skipped — conditional on a PASS gate; gate NOT RUN)*
- [ ] Run the checks below. *(deviation: skipped — conditional on a PASS gate; gate NOT RUN)*

#### Reasoned Exclusions

| Item | Reason | Evidence |
|------|--------|----------|
| Pre-edit `git status`/`git log` check on `modules/system/power.nix` as a gate for editing it | No edit to the file is made, so there is nothing to protect; the check was still run for the record | `git status --short -- modules/ hosts/` empty at phase time; `reports/ab-measurement.md` gate result NOT RUN |
| New module declaring the AC platform-profile option, imported from `modules/system/default.nix` | Phase goal applies "only when Phase 2's gate is PASS"; the gate was not run | `reports/ab-measurement.md`: "Gate result: NOT RUN", precondition (c) FAIL (`load1` 34.82) |
| Replace the two literal `balanced` AC sites in `modules/system/power.nix` with the option value | Same condition; an unmeasured `performance` default is exactly what the plan's 5% rule forbids | `reports/ab-measurement.md` gate result NOT RUN |
| Set the option to `performance` in `hosts/hamsa/default.nix` with the measured medians | No medians exist to cite; no arm was built | `reports/ab-measurement.md`: no wall-clock time recorded |
| Run the phase's Nix checks (`statix`/`deadnix`/`nixfmt` builds, per-host `udev.extraRules` evaluation, `nixos-rebuild build --flake .#hamsa`) | They verify an edit that was not made; no `.nix` file is touched by this phase | `git diff --stat HEAD -- modules/ hosts/` empty |

**Timing**: 0.75 hours

**Depends on**: 2

**Verification Tier**: interface

**Scope Hypothesis**: the string `balanced` selects the AC profile in exactly two places in
`modules/system/power.nix` (lines 150 and 234 at commit `bfbaa58`), and `power.nix` is imported
only from `modules/system/default.nix`. Confirm with
`grep -n 'balanced' modules/system/power.nix` and `grep -rn 'power.nix' --include='*.nix' .`
before editing. The host list (hamsa, nandi, garuda) comes from the research report; confirm with
`nix eval .#nixosConfigurations --apply builtins.attrNames`.

**Tier Justification**: the shared module's dependents are the host configurations, covered by
evaluating each host's `config.services.udev.extraRules` plus `nix build --no-link` of the
`statix`, `deadnix` and `nixfmt` check derivations.

**Files to modify**:
- `modules/system/power-profile.nix` - new: option declaration for the AC platform profile
- `modules/system/default.nix` - import the new module
- `modules/system/power.nix` - read the option at the two AC profile sites
- `hosts/hamsa/default.nix` - set the option to `performance`

**Verification**:
- `nix build --no-link .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix .#checks.x86_64-linux.nixfmt` exits 0.
- `nix eval --raw .#nixosConfigurations.hamsa.config.services.udev.extraRules` contains
  `echo performance > /sys/firmware/acpi/platform_profile` on the AC rule and still contains
  `echo low-power` on the battery rule.
- The same evaluation for each other host contains `echo balanced` on the AC rule and no
  `performance`.
- `nixos-rebuild build --flake .#hamsa` exits 0.
- Not verifiable in this phase: the value after `nixos-rebuild switch`, which needs root. The
  summary must list it as a user follow-up (read the sysfs node on AC and on battery).

---

### Phase 4: Record the verdict in docs/thermal-ceiling.md [COMPLETED]

**Goal**: The rationale, the measurements and the verdict are stated in `docs/`, consistent with
whatever Phases 2 and 3 actually produced.

**Tasks**:
- [x] Write `docs/thermal-ceiling.md` with these sections: the mechanism (two core classes and
  their ceilings; the 25 W clamp; the 15 W step-down; temperature highest at low thread counts),
  each with the evidence behind it and how much capture time that evidence spans; the measured
  arms from `reports/ab-measurement.md` (figures copied into the document, not referenced by
  `specs/` path); the verdict; and one subsection per option not taken.
- [x] Options not taken, each argued on its own merits: custom fan curve; repaste; a lower
  sustained limit; `nix.settings.max-jobs` 2 versus 4; undervolting. The undervolting subsection
  must carry the full argument: availability on this board, the silent-wrong-result failure shape,
  why trusted build caches and `.olean` artifacts make that undetectable, what adequate validation
  would cost, and bounded payoff against unbounded downside. Statements about lake and Lean
  internals that the research did not verify against source are worded as such.
- [x] Verdict wording follows the gate: PASS states the adopted setting and the measured gain;
  FAIL states that `performance` was measured and not adopted, with the figures; NOT RUN states a
  no-change verdict, names the profile comparison as the one untested lever, includes the
  procedure to run it, and does not claim `performance` was rejected on data.
- [x] Include the elevated-chassis trial as an untested zero-cost option with how to measure it.
- [x] Add a link to `docs/thermal-ceiling.md` in `docs/README.md` next to the existing
  `ryzen-ai-300.md` entry (line 47 at the starting commit).
- [x] In `docs/resource-sampling.md`, correct the passage that reads the 99 C / 87% figure as an
  all-load thermal conclusion: state the figure as measured and point to `docs/thermal-ceiling.md`
  for the mechanism. State the current understanding only; no "previously" or "no longer" wording.
- [ ] If Phase 3 landed an edit, check the comment block above the udev rules in
  `modules/system/power.nix` (line 134 at the starting commit, "can draw 45W+") against the
  measured 25 W and correct it only if this plan's measurements contradict it; otherwise leave the
  file alone. *(deviation: skipped — conditional on Phase 3 editing `modules/system/power.nix`; it did not)*
- [x] Check all three documents for task numbers, `specs/` paths, and draft-history wording.

**Timing**: 1.25 hours

**Depends on**: 1, 2, 3

**Verification Tier**: full

**Scope Hypothesis**: the thermal-headroom framing to correct sits in `docs/resource-sampling.md`
(line 19 at the starting commit) and, per the research report, in comments of the two sampler
scripts. Confirm with `grep -rn '87%\|99 °C\|99C' docs/ scripts/`; any hit in the scripts is
corrected here and the script added to this phase's touched files in the summary.

**Files to modify**:
- `docs/thermal-ceiling.md` - new: mechanism, measurements, verdict, options not taken
- `docs/README.md` - link to the new document
- `docs/resource-sampling.md` - corrected reading of the temperature figure
- `modules/system/power.nix` - comment correction only, and only if Phase 3 edited the file and the measurement contradicts the comment

**Verification**:
- `docs/thermal-ceiling.md` exists; `grep -n 'thermal-ceiling.md' docs/README.md` returns a hit;
  every relative link in the three touched documents resolves to an existing file.
- `grep -niE 'task [0-9]+|specs/|previously|no longer|formerly|supersed' docs/thermal-ceiling.md docs/resource-sampling.md`
  returns nothing attributable to this phase's edits.
- The document's verdict matches the result stated in `reports/ab-measurement.md`, and every
  figure in the document is traceable to a capture file or a command the implementer ran.
- In-dispatch scoped check: `nix build --no-link` of the `nixfmt`, `statix`, `deadnix` and
  `shellcheck` check derivations exits 0 if any `.nix` or `.sh` file was touched in any phase.
- The complete gate, `nix flake check` (green at commit `bfbaa58`, measured at plan time), is
  deferred to the orchestration close under `/orchestrate`; in a standalone run, execute it here
  and require exit 0.

**Verification notes (this dispatch)**:
- Full tier deferred to the batch stage per the dispatch's Batch Gate Deferral; `nix flake check`
  was NOT run here.
- Scoped discharge: `verify-touched.sh --task-dir ... docs/thermal-ceiling.md docs/README.md
  docs/resource-sampling.md` ran twice and exited 1 both times. No map or class row reaches the
  `docs/` paths (recorded OWED in `records/full-sweep-owed.jsonl`, deferred to the once-per-batch
  close, not forgiven); the fallback set it ran reported agent-system suites failing (run 1 tail:
  `test-common-lib.sh`, `test-lint-postflight-boundary.sh`,
  `test-return-meta-status-vocabulary.sh`, `test-task-lookup-lib.sh`; `test-check-task-references.sh`,
  `test-check-record-versioning.sh` and `test-record-version-patterns.sh` passed). Those suites
  exercise `.claude/scripts/**`, which this task does not touch; they are reported, not waived.
- `nix build --no-link` of `shellcheck`, `statix`, `deadnix`: exit 0 each. `nixfmt`: exit 1, sole
  log line `./overlays/gradio-pillow.nix: not formatted` — a file another live session has staged
  and is editing (`AM` in `git status`), outside this task's files. This task touched no `.nix`
  file. *(deviation: the phase criterion "nixfmt exits 0" is not met on the shared tree for a
  reason outside this task's territory)*
- Wording grep over the two documents: no hit. Relative links resolve. Document verdict (no
  change; profile comparison not run) matches `reports/ab-measurement.md` (NOT RUN).

## Testing & Validation

- [ ] `nix flake check` exits 0 at the end of the task (orchestration close, or Phase 4 if standalone). *(deferred to the orchestration close; not run in this dispatch)*
- [x] Sampler produces the new columns on hamsa; reporter handles both new and existing captures.
- [x] `reports/ab-measurement.md` states PASS, FAIL or NOT RUN, and the document's verdict agrees.
- [ ] If Phase 3 ran: hamsa's rendered udev rules select `performance` on AC, other hosts still
  select `balanced`, and `nixos-rebuild build --flake .#hamsa` succeeds. *(not applicable — Phase 3 closed with exclusions)*
- [x] `/sys/firmware/acpi/platform_profile` reads `balanced` when the task's measurement work ends.
- [x] No task numbers or draft-history wording in `docs/`, `scripts/`, `modules/` or `hosts/` edits.

## Artifacts & Outputs

- `docs/thermal-ceiling.md` (new), `docs/README.md`, `docs/resource-sampling.md`
- `scripts/resource-sample.sh`, `scripts/resource-report.sh`
- `specs/149_thermal_ceiling_optimization/reports/ab-measurement.md`, plus `ab-balanced.csv` and
  `ab-performance.csv` if the A/B ran
- Conditional on the gate: `modules/system/power-profile.nix` (new), `modules/system/default.nix`,
  `modules/system/power.nix`, `hosts/hamsa/default.nix`
- `specs/149_thermal_ceiling_optimization/summaries/02_thermal-ceiling-summary.md`, listing the
  post-switch sysfs check as a user follow-up if Phase 3 ran

## Rollback/Contingency

- Each phase is its own commit; reverting Phase 3's commit restores `balanced` on AC for hamsa at
  the next rebuild. Nothing in this plan runs `nixos-rebuild switch`, so no running-system state
  needs undoing beyond the live platform profile, which Phase 2 restores to `balanced` itself
  (`powerprofilesctl set balanced`, or replugging AC, which re-fires the udev rule).
- If the extended sampler misbehaves, revert Phase 1's commit; existing captures are unaffected
  because columns are only appended.
- If Phase 2 cannot run, the plan's own contingency applies: Phase 3 closed by exclusion, Phase 4
  records the no-change verdict and the user-run procedure.
- If `modules/system/power.nix` is found carrying another session's uncommitted changes, Phase 3
  stops and reports; Phase 4 then records the gate result with the configuration change pending.
