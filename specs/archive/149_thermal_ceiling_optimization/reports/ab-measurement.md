# A/B measurement record: `balanced` versus `performance` on AC (task 149, phase 2)

**Gate result: NOT RUN** — precondition (c), a quiet machine, failed. No arm was built, no
wall-clock time was recorded, and nothing here supports adopting or rejecting `performance`.

Checked 2026-11-30 between 15:07:21 and 15:07:38 PST on hamsa (kernel 7.2.6, BIOS 03.04).

## Preconditions

| | Precondition | Result | Evidence |
|---|---|---|---|
| (a) | On AC | PASS | `/sys/class/power_supply/ACAD/online` = `1` |
| (b) | Unprivileged profile switch with read-back | PASS, with a confound (below) | `powerprofilesctl set performance` exit 0; `/sys/firmware/acpi/platform_profile` read `performance`; `powerprofilesctl set balanced` exit 0; read-back `balanced` |
| (c) | No other `lean`/`lake` process and `load1` < 2 | **FAIL** | `load1` 34.82 at 15:07:21 and 32.17 at 15:07:38; three `lean`/`lake` processes alive (a `lake serve`, a `lean --server`, a `lean --worker` for `~/Projects/BimodalLogic`); several `rustc` and Python processes each above 100% CPU, belonging to other sessions |
| (d) | A Lean project at a clean pinned commit rebuilding in 2 to 8 minutes | NOT ASSESSED | Candidates exist (`~/Projects/cslib` at `3bdf16d9f`, `~/Projects/BimodalLogic` at `9f0c94510`, both on `leanprover/lean4:v4.33.0-rc1`), but both working trees are dirty (7 and 9 changed paths) and timing a rebuild needs the quiet machine (c) denies. A worktree at the pinned commit would give the clean copy. |

The load on the machine is other concurrent sessions' builds. It did not clear during this phase:
an 8.6-minute capture taken immediately afterwards has mean `load1` 21.2.

### Confound found by precondition (b)

`powerprofilesctl set performance` changed two things, not one:

| | `platform_profile` | `energy_performance_preference` (cpu0) |
|---|---|---|
| before | `balanced` | `balance_performance` |
| after `set performance` | `performance` | `performance` |
| after `set balanced` | `balanced` | `balance_performance` |

The AC udev rule and the `init-power-profile` unit in `modules/system/power.nix` write only
`/sys/firmware/acpi/platform_profile`. So an A/B driven through `powerprofilesctl` measures
"platform profile plus EPP", which is not the treatment the configuration change in phase 3 would
apply. A valid gate for that change needs the bare sysfs write (root), or it must be reported as
a measurement of the combined setting. Whether power-profiles-daemon reacts to a bare sysfs write
by also moving EPP was not determined (needs root). The sampler's `epp` column records which
happened in any capture.

The profile was held at `performance` for about 4 seconds under the uncontrolled load. Three
power readings in that window (26.72, 24.38, 23.09 W at Tctl 95.0, 94.5, 94.0 C) are a transition
under someone else's workload and are not evidence about the profile's sustained limit.

State at the end of the phase: `/sys/firmware/acpi/platform_profile` = `balanced`, EPP
`balance_performance`.

## Supplementary capture (not an arm of the A/B)

`capture-uncontrolled.csv`: 99 samples at a 5-second interval, 15:08:07 to 15:16:40 PST
(8.6 minutes), `balanced` / `balance_performance` throughout, workload uncontrolled (other
sessions' Lean and Rust builds), taken with the extended sampler. It is the first capture with a
power column. `capture-sampler-verify.csv` is phase 1's 60-second verification capture (12
samples: 8 at 25 W, then 4 at 15 W).

Reporter output, whole capture: mean load 21.23; package power mean 20.11 W, peak 25.59 W; 31.3%
of samples within 0.5 W of 25 W (31/99), 23.2% within 0.5 W of 15 W (23/99), 45.5% elsewhere
(45/99); temperature peak 99 C, 45/99 samples at or above 90 C, 9/99 at or above 95 C; busy-thread
clock 2.89 GHz for the `hi` class (56% of 5.16 GHz) and 2.08 GHz for the `lo` class (63% of
3.29 GHz); fan mean 6304 RPM, peak 6383 RPM.

By power band (computed from the CSV):

| Package power | Samples | Mean temp (C) | Max temp (C) | Mean `running` | Busy `hi` clock (GHz) | Busy `lo` clock (GHz) |
|---|---|---|---|---|---|---|
| within 0.5 W of 25 W | 31 | 90.5 | 96 | 18.0 | 3.30 | 2.51 |
| 15.5 to 24.5 W | 35 | 91.1 | 99 | 26.9 | 2.67 | 1.66 |
| within 0.5 W of 15 W | 23 | 82.7 | 87 | 9.7 | 2.64 | 2.03 |
| below 14.5 W | 9 | 81.6 | 90 | 3.0 | none busy | none busy |
| above 25.5 W | 1 | 90.0 | 90 | 4.0 | none busy | none busy |

What the sequence shows:

- Two long 15 W episodes, 57 s and 52 s (plus two single-sample touches). Each began right after
  Tctl reached 95 to 96 C at 25 W, and each ended with a return to 25 W once Tctl had fallen to
  81 to 82 C. Two episodes are consistent with a temperature-triggered step-down of roughly a
  minute; they do not establish the trigger.
- The first 100 seconds sat at 21 to 23 W with Tctl held at 92 to 93 C and `load1` above 26: a
  band below the 25 W clamp in which power, not temperature, was varying.
- All six samples at 98 to 99 C had 1 to 4 running tasks and 18.5 to 22.7 W, below the clamp.

## Procedure to run the gate (user, quiet machine, on AC)

1. Stop other builds and agents. Confirm `load1` below 2 and no `lean`/`lake` process.
2. Make a clean copy of a Lean project at a pinned commit with dependencies built, for example
   `git -C ~/Projects/cslib worktree add /tmp/ab-cslib <commit>` followed by one `lake build`.
   Pick a target whose own modules rebuild in 2 to 8 minutes.
3. For each arm, `balanced` then `performance`:
   - Set the profile. To measure exactly what the Nix change would apply, in a root shell:
     `echo performance > /sys/firmware/acpi/platform_profile` (and `echo balanced > ...` for the
     baseline). Unprivileged alternative: `powerprofilesctl set performance`, which also moves
     EPP to `performance`; say so in the result.
   - Read back `/sys/firmware/acpi/platform_profile` and
     `/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference`.
   - Start a capture for the arm:
     `./scripts/resource-sample.sh 5 ab-<arm>.csv &`
   - One unrecorded warm-up build to heat-soak, then three recorded repetitions. Each repetition:
     remove the project's own build output (not its dependencies'), then `time lake build`.
   - Stop the sampler; run `./scripts/resource-report.sh --all --csv ab-<arm>.csv`. If
     `performance` settles at a different wattage, pass it: `PLATEAUS_W="<watts> 25 15"`.
4. Abort the arm and restore `balanced` if `journalctl -k` shows a thermal event or Tctl reads
   100 C or more for 3 consecutive samples.
5. Restore `balanced` on every exit path (`powerprofilesctl set balanced`, or replug AC, which
   re-fires the udev rule).
6. Record per arm: the three times, the median, share of samples at each plateau, peak and mean
   temperature, busy-thread clock per class. PASS if the `performance` median is at least 5%
   lower than the `balanced` median with no abort; otherwise FAIL.
