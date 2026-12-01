# Thermal and Power Ceiling on hamsa

What limits hamsa under sustained build load, what was measured, and why the power
configuration is left as it is.

**Verdict: no configuration change.** `modules/system/power.nix` keeps the `balanced` platform
profile on AC, and `nix.settings.max-jobs` and `cores` stay as set in `hosts/hamsa/default.nix`
and `modules/system/nix.nix`.

The binding cost under real load is the 15 W step-down described below. Across 85 samples of an
uncontrolled multi-agent workload, the package sat within 0.5 W of 15 W for 29% of wall time,
pulling mean package power to 21.98 W — 88% of the 25 W clamp it is otherwise held to. The step
is entered after a peak of 95 to 96 °C and released at 84 to 86 °C.

Two levers bear on that step, and neither is settled by an instrumented comparison:

- `performance` on AC. An operator trial on this host reported the machine overheating, which is
  the direction the mechanism predicts: lifting the clamp reaches the step-down threshold sooner,
  not later. That is an operator observation rather than a timed comparison;
  [the procedure](#running-the-profile-comparison) for one is recorded below.
- `nix.settings.max-jobs`. The concurrency product does bound the daemon builds that heat the
  machine, so reducing it is a plausible lever against the step. It has not been measured, and
  the setting is left as configured.

The machine is a Framework Laptop 13 (AMD Ryzen AI 300 Series) with a Ryzen AI 9 HX 370,
BIOS 03.04, kernel 7.2.6. The measurements come from `scripts/resource-sample.sh`; see
[resource-sampling.md](resource-sampling.md) for what each column means.

## The mechanism

Under sustained load the package is held to a firmware power limit, and temperature decides
which limit applies. It is not one ceiling but three regimes.

### Two core classes, two frequency ceilings

`cpuinfo_max_freq` reports 5.16 GHz for 8 of the 24 threads and 3.29 GHz for the other 16. The
mean ceiling across all threads is 3.91 GHz. "Fraction of 5.16 GHz" therefore misstates
two-thirds of the machine: an all-CPU mean of 2.56 GHz is 66% of the all-thread ceiling, not 50%
of the fastest core's.

The all-CPU mean is also weak evidence by itself, because it averages idle cores at whatever
clock they last ran. The sampler records the clock of busy threads per class for that reason.

*Evidence: a sysfs read on the host; the 2.56 GHz mean is over a 97-minute capture (575
samples).*

### A 25 W clamp under the `balanced` profile

With the machine loaded, package power sits at 25 W to within a few hundredths of a watt across
different load shapes. In a 60-second capture with `load1` between 24 and 29, eight consecutive
samples read 24.99 to 25.01 W at 91 to 92 °C, with busy threads at 3.00 to 3.17 GHz in the fast
class (about 59% of its ceiling) and 2.31 to 2.45 GHz in the slow class (about 71%). In an
8.6-minute capture, 31 of 99 samples were within 0.5 W of 25 W, at 87 to 96 °C.

A value pinned that precisely while load and temperature vary is a limit, not a level of demand.
At this limit the part is below its hottest readings: more cooling would not raise the clock
here, and more power would.

*Evidence: 16.6 minutes of capture with a power column (196 samples), all under `balanced` with
EPP `balance_performance`, on workloads that were not controlled.*

### A step down to 15 W

The package also holds at 15 W, to the same precision (14.90 to 15.27 W). In the 8.6-minute
capture this accounted for 23 of 99 samples, in two episodes of 57 and 52 seconds. Each episode
began immediately after the temperature reached 95 to 96 °C at 25 W, and each ended with a
return to 25 W once it had fallen to 81 to 82 °C. The 60-second capture caught a third: eight
samples at 25 W, then four at 15 W.

Busy-thread clock in the 15 W samples averaged 2.64 GHz (fast class) and 2.03 GHz (slow class),
against 3.30 and 2.51 GHz in the 25 W samples of the same capture — roughly a fifth lower,
though the load shape differed between the two sets.

A seven-minute capture of an uncontrolled multi-agent workload (85 samples, `load1` mean 16.9,
peak 19 build processes) puts a figure on the share. Of 85 samples, 25 fell within 0.5 W of 15 W
and 59 within 0.5 W of 25 W: 29% of wall time on the lower plateau against 69% on the upper, and
mean package power of 21.98 W. Busy-thread clock averaged 2.46 GHz in the fast class and
1.89 GHz in the slow class at 15 W, against 2.96 and 2.34 GHz at 25 W. Mean temperature was
81.5 °C at 15 W and 91.1 °C at 25 W. Two episodes appear in that capture, entered after peaks of
96 and 95 °C and released at 84 and 86 °C.

The hysteresis is what makes the step expensive. The threshold is crossed within seconds of
climbing out of the high 80s, and the lower plateau then holds for about a minute before power is
restored, so a brief overshoot buys a long penalty.

Five episodes across these captures fit a temperature-triggered step-down lasting about a
minute. They do not
establish the trigger: the `amd-pmf` driver is bound on this host and could be acting on APU
temperature, on the embedded controller's board sensors, or on a time budget. This is the one
place where removing heat could plausibly buy throughput, by delaying or shortening the step.

*Evidence: five episodes across 16.6 minutes of capture, under `balanced` throughout, on
workloads that were not controlled. Any capture's plateau shares are reproduced with
`./scripts/resource-report.sh --all --csv <file>`. The share of wall time at 15 W is measured for one
multi-agent workload and is not a figure for a build running alone; the trigger itself remains
uninstrumented.*

### Temperature is highest when few threads are busy

The hottest readings belong to light phases, not all-core ones. In the 97-minute capture, mean
temperature by number of runnable tasks was:

| Runnable tasks | Samples | Mean temperature |
|---|---|---|
| 0–3 | 172 | 98.4 °C |
| 4–7 | 198 | 96.8 °C |
| 8–11 | 83 | 91.7 °C |
| 12–15 | 43 | 90.4 °C |
| 16–19 | 28 | 88.0 °C |
| 20 or more | 51 | 89.1 °C |

The correlation between `load1` and temperature over that capture is −0.62; between `load1` and
all-CPU mean clock it is 0.01. The 8.6-minute capture agrees: all six samples at 98 to 99 °C had
one to four runnable tasks and drew 18.5 to 22.7 W, below the clamp.

The reading: a few busy threads concentrate the budget in the fast cores, giving high power
density and a hot spot at the control point; many busy threads spread the same watts across the
die and run cooler. 370 of the 575 samples (64%) had fewer than eight runnable tasks, so the hot
regime is where this workload spends most of its time. Chassis heat soak over the capture is
partly confounded with this effect; the within-capture correlation says the effect is real, not
how large it is.

*Evidence: 97 minutes, 575 samples, one power policy throughout. That capture has no power
column.*

### What the same capture rules out

Over those 97 minutes, with a peak of 99 °C and 87% of samples at or above 90 °C:

- memory was not a constraint — stalled 0.0001% of wall time, minimum `MemAvailable` 39.5 GiB;
- IO was not a constraint — stalled 0.06% of wall time;
- CPU contention was small — some task stalled on CPU 2.9% of wall time, at a mean load of 8.58
  on 24 threads.

## The profile comparison

Not run as a timed comparison. It needs a quiet machine, and at the time `load1` was 34.8 from
other builds, with a mean of 21.2 over the following nine minutes. No build was timed under
either profile, so there is no wall-clock figure for `performance`.

There is one operator report: a trial of `performance` on this host was abandoned because the
machine overheated. That is a direct observation of the chassis, not an instrumented arm — no
capture accompanies it, so it yields no plateau share and no clock figure. It is consistent with
the mechanism above, which predicts that raising the package ceiling reaches the 95 to 96 °C
step-down threshold sooner and therefore spends more of a build on the 15 W plateau, not less.
On that basis `balanced` is retained, and the timed comparison below is what would be needed to
put a number on the difference.

Two things were established while checking whether the comparison could be run:

- The profile can be switched without root: `powerprofilesctl set performance` succeeds and
  `/sys/firmware/acpi/platform_profile` reads back `performance`.
- That command changes two settings. It also moves `energy_performance_preference` from
  `balance_performance` to `performance`, and `set balanced` moves both back. The udev rule and
  the `init-power-profile` unit in `modules/system/power.nix` write only the platform profile.
  A comparison driven through `powerprofilesctl` therefore measures a different treatment from
  the one a configuration change would apply.

What is known about `performance` on this board is a prediction. If 25 W produces about 90 °C,
the 99 °C control point is reached near 28 to 29 W, and clock scales roughly with the cube root
of power, so the upper bound is about +5% all-core clock, before heat soak. In light phases,
already near 99 °C, the expected gain is nil unless the profile also changes the 15 W
step-down. The sustained limit the profile sets on this chassis is not published by Framework.

### Adoption rule

Adopt `performance` on AC, for hamsa only, if the median wall-clock of three repetitions
improves by 5% or more against `balanced` with no abort. A smaller gain does not justify holding
the chassis at its thermal control point. If adopted, the value belongs in
`hosts/hamsa/default.nix` behind an option whose default stays `balanced`, because
`modules/system/power.nix` is shared by every host; both the AC udev rule and the AC branch of
`init-power-profile` must read it.

### Running the profile comparison

On AC, with other builds and agents stopped (`load1` below 2, no `lean` or `lake` process):

1. Make a clean copy of a Lean project at a pinned commit with its dependencies built — a
   `git worktree` at that commit followed by one `lake build`. Choose a target whose own modules
   rebuild in 2 to 8 minutes.
2. For each profile, `balanced` then `performance`:
   - Set it. In a root shell, `echo performance > /sys/firmware/acpi/platform_profile` applies
     exactly what the configuration would. `powerprofilesctl set performance` needs no root but
     also changes EPP; say which was used.
   - Read back `/sys/firmware/acpi/platform_profile` and
     `/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference`.
   - Start a capture: `./scripts/resource-sample.sh 5 ab-<profile>.csv &`
   - Run one unrecorded warm-up build to heat-soak, then three timed repetitions, each after
     removing the project's own build output: `time lake build`.
   - Stop the sampler and run `./scripts/resource-report.sh --all --csv ab-<profile>.csv`. If
     `performance` settles at another wattage, name it: `PLATEAUS_W="<watts> 25 15"`.
3. Abort and restore `balanced` if `journalctl -k` shows a thermal event, or the temperature
   reads 100 °C or more for three consecutive samples.
4. Restore `balanced` on every exit path: `powerprofilesctl set balanced`, or replug AC, which
   re-fires the udev rule.
5. Compare the medians, and the share of samples at each plateau.

## Options not taken

### Elevating the chassis (untested, free)

Raising the rear of the laptop to open the intake costs nothing and needs no configuration. It
cannot lift the 25 W clamp. It can help only where temperature is the limiter: the light, hot
phases, and the 15 W step-down if that is temperature-triggered — which the five observed
episodes suggest, each entered within a few degrees of the same threshold.

It is the only thermal lever with any headroom left. The fan is held at its commanded ceiling in
every sample taken, so airflow cannot be bought by driving it harder, and the step-down costs a
measured 29% of wall time at a fifth to a sixth lower busy clock. To measure elevation, run the
timed builds above under `balanced`, flat and then elevated, and compare the median and the share
of samples at 15 W. No hardware purchase is supported by the current evidence; opening the intake
by propping the chassis needs no purchase.

### Custom fan curve

`hardware.fw-fanctrl` exists in nixpkgs and would let the curve be set. It would not help. The
fan read 6182 to 6383 RPM in every one of 196 samples, including at 7 W and 79 °C, against an
embedded-controller target of 6200 RPM: under this workload the fan is already held at its
commanded ceiling, so a curve can only reach that ceiling sooner after an idle spell. Whether
6200 RPM is the fan's full duty needs a root query of the embedded controller and was not
checked.

### Repaste

Framework lists a phase-change thermal interface for this mainboard. At 25 W the package runs
87 to 96 °C in a 13-inch chassis, which is not a sign of a failed interface. Community reports
of a relapped heatsink with fresh material describe results within the margin of error (not
verified here). Invasive, with low expected value, and not warranted without a defect signal.

### A lower sustained limit

Setting `low-power` on AC, or a lower limit through `ryzenadj`, would trade throughput for
temperature. The firmware already enforces a limit, and the 15 W samples show what a lower one
costs: busy-thread clock about a fifth below the 25 W samples. Under all-core load temperature
is not what binds, so there is no mechanism by which less power yields more work. It would
reduce heat in the light phases, at the price of the fast cores' boost, which is what those
phases depend on.

### `nix.settings.max-jobs` 2 versus 4

Left as configured — an open lever, not a closed question.

No Lean benchmark can distinguish 2 from 4. Lean builds run as `lean` processes started by `lake`
from the user's `~/.elan` toolchain, inside a user `app.slice` scope, and `max-jobs` and `cores`
govern only derivations built by the Nix daemon. Lean's own concurrency is whatever `lake` and
the number of simultaneous sessions produce; no `.nix` file in this repository sets
`LEAN_NUM_THREADS` or a `LAKE_*` variable, though the interactive environment on this host
exports `LEAN_NUM_THREADS=8`.

The setting does, however, bound the work that heats the machine. In the seven-minute capture the
processes holding the package at its clamp were five `clang++` and one `rustc` under
`/nix/store`, whose parents trace through nested `make` and `bash` to `nix-daemon` — sandbox
children of the daemon, which `max-jobs` and `cores` bound directly. Lean contributed only idle
language-server workers (`lean --worker`, `lake serve`). hamsa's `max-jobs = 4` with `cores = 6`
permits 24 concurrent compile units, sized against the thread count and against memory, which is
unconstrained.

Against a fixed 25 W package budget, that product is not sized against the limit that binds.
Reducing it is a plausible lever: the step-down is entered on temperature, and fewer active cores
raise temperature more slowly, so the prize is the 29% of wall time measured on the lower
plateau. The counter-argument is equally unmeasured — spreading a fixed budget across more
threads at a lower clock is the efficient direction under a clamp, and is the reason the product
was raised to match the thread count.

Nothing here settles it, and no measurement was taken. The comparison to run is the one under
[the procedure](#running-the-profile-comparison), with `max-jobs` in place of the profile as the
treatment and the share of samples at 15 W as the primary measure — that share is more sensitive
than wall-clock and, unlike the profile comparison, does not require a quiet machine, since both
arms can be measured under ordinary load.

### Undervolting

Rejected, and not to be measured.

**Availability.** No firmware curve-optimizer setting is reported for this board. The remaining
route is `ryzenadj --set-coall` through the out-of-tree `ryzen_smu` kernel module or raw
`/dev/mem` access, which community sources describe as unsupported on this processor
generation. The setting does not survive suspend or reboot, so it would need a root service
re-issuing an undocumented management-unit command on every resume. (Reported by others; not
tested here.)

**How it fails.** A curve-optimizer offset shifts the whole voltage/frequency curve. A marginal
offset does not announce itself with a crash first. It produces a rare wrong result in
particular combinations of instruction and frequency, typically at light load and high clock —
the low-thread boost regime in which this workload spends 64% of its samples. Nothing in the
processor reports such an error.

**Why this workload cannot detect it.** Build systems trust their outputs. `lake` decides
whether to rebuild from traces of its inputs, and the Nix store is addressed by inputs: an
output computed wrongly is cached and reused indefinitely, and nothing recomputes it. A
corrupted `.olean` can crash on load, which is harmless, or be rejected by the kernel on import,
which is harmless and loud — or it can carry an altered datum that is never proof-checked, such
as a literal, a definition body, or generated C, and load cleanly. The kernel check that should
catch a bad proof runs on the same marginal processor. The host's ext4 filesystems carry no data
checksums, and artifacts flow onward into commits and shared caches. (The statements about
`lake` and `.olean` handling are from general knowledge of those tools and were not verified
against their source.)

**What adequate validation would cost.** Surviving a stress test shows only that no error
occurred in that instruction mix during those hours. Adequate validation is independent
recomputation on unmodified hardware — rebuilding from source elsewhere and comparing artifact
hashes, or replaying every `.olean` through an external checker — for every artifact,
continuously. That costs at least the compute the undervolt was meant to save, and still leaves
every other computation on the machine uncovered.

**Payoff against downside.** At a fixed power limit, a stable offset typically buys a
low-single-digit percentage of clock (a general expectation, unmeasured here). The gain is small
and bounded; the loss is silent and unbounded, on a machine whose main product is checked
proofs. That holds whatever the profile comparison shows.
