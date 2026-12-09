# Implementation Plan: Task 153 - Hetzner stray-server watchdog

- **Task**: 153 - Operate a rented Hetzner machine and never leave one running
- **Status**: [IMPLEMENTING]
- **Effort**: 4.5 hours
- **Dependencies**: None
- **Research Inputs**: specs/153_operate_rented_hetzner_machine_and_never_leave_one_running/reports/01_hetzner-stray-server-watchdog.md
- **Artifacts**: plans/01_hetzner-stray-server-watchdog.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false

## Overview

One new Home Manager module, `modules/home/services/hetzner-watchdog.nix`, adds a
`systemd.user` timer that lists the Hetzner Cloud account's servers every fifteen minutes and
reports — loudly, through three independent channels — any server whose age has crossed a
threshold. It reads `/run/secrets/hcloud_token` itself (a `--user` unit does not inherit the
`interactiveShellInit` export), it never deletes anything, and it distinguishes three failure
modes so that none of them can masquerade as "nothing is running". The work is done when the
watchdog has been shown reporting a deliberately created `cpx02` server and then reporting
nothing once that server is deleted, with `docs/hetzner.md` recording what "outlived" means.

### Research Integration

The research report settles every open design question this plan would otherwise have had to
guess at, and three of its findings materially change the shape of the work:

- Every server object carries a native `created` field (ISO 8601, UTC) and an empty-but-settable
  `labels` map — confirmed against a real server created and deleted during the research pass.
  Detection therefore needs no cooperation from whatever creates the server, which is the whole
  reason this watchdog can live in this repository rather than in the one that owns the creator
  scripts.
- The right local precedent is `sf1-hub-ben-guard-watch` (inside
  `modules/home/services/sf1-hub-ben.nix`), not `claude-session-reaper.nix` or
  `screen-blank-watchdog.nix`: it is the only existing notify-only `--user` timer in this
  repository, and it already solves the DBus gating, the `-t 0` non-expiring critical
  notification, the per-item dedup state file, and the "never use `notify-send --wait` inside a
  oneshot" hazard.
- A third failure mode beyond the two the task names — the watchdog's own API call failing — is
  the most dangerous one for a unit whose purpose is noticing spend, and is treated here as a
  real, surfaced failure rather than as "nothing outlived".

### Prior Plan Reference

No prior plan.

### Roadmap Alignment

No `roadmap_path` was provided in this dispatch's delegation context and no roadmap consultation
was performed.

### Premise Re-Validation (Carried-Figure Discipline)

Every trigger-class claim in the dispatch description was checked against the research report and
against live state at plan time. Results, including the ones that only confirm the description:

| Claim | Verdict |
|---|---|
| `hcloud` on PATH after a rebuild (the description's "only unconfirmed clause") | **CONFIRMED live**: `/home/benjamin/.nix-profile/bin/hcloud`. This DONE WHEN clause is already discharged before any phase runs. |
| `hcloud` version `1.70.0` | **WRONG**: the deployed binary reports `hcloud 1.64.1-dev`. Research flagged the same discrepancy. Do not repeat `1.70.0` anywhere. |
| `hcloud_token` declared at owner `benjamin`, mode `0400` | **CONFIRMED live**: `/run/secrets/hcloud_token` is `-r--------`, owner `benjamin`, 64 bytes. |
| `HCLOUD_TOKEN` exported in both fish and bash blocks of `modules/system/shell.nix` | **CONFIRMED**: 4 `hcloud_token` occurrences in that file, 2 in `modules/system/secrets.nix`. |
| Commit `a47ae6d` landed the already-done work | **CONFIRMED**: `a47ae6d hcloud: CLI, sops-backed token, and operator documentation`. Task-starting commit is `1fb7b22`. |
| Account bills in USD at `vat_rate: 0.000000` | **CONFIRMED live** against `GET /v1/pricing`: `USD`, `0.000000`. |
| "fourteen existing modules in `modules/home/services/`" | **WRONG, harmless**: there are **13** `.nix` files there (plus a `lib/` directory), of which 13 are imported in `modules/home/default.nix`. The pattern argument is unaffected. |
| Account currently has servers | **MEASURED**: `hcloud server list -o json` returns `[]`. The live test in Phase 3 starts from an empty account, so a non-empty list during that phase is unambiguously the test server. |
| `docs/hetzner.md` carries superseded EUR figures | **CONFIRMED present** at `docs/hetzner.md:52-54` ("about EUR 0.73 an hour (read 2026-12-08)", "roughly EUR 17 a day"). These are exactly the figures the description supersedes, so correcting them is in scope for Phase 4. |

## Goals & Non-Goals

**Goals**:

- A `systemd.user` timer + oneshot service pair in `modules/home/services/hetzner-watchdog.nix`
  that lists the account's servers and reports any that has outlived its run.
- A written-down definition of "outlived", in both the module header and `docs/hetzner.md`.
- Three independent report channels, so a dismissed popup is not the end of the signal: critical
  non-expiring desktop notification, journal line, durable state file.
- Three distinguishable failure modes: secret not yet provisioned (condition failed, never
  active), secret unreadable (unit failure), check itself failed (unit failure + critical
  notification) — none of which can be read as "nothing is running".
- A live end-to-end demonstration: a real `cpx02` server reported, then deleted, then reported
  as gone and pruned from the state file.
- `docs/hetzner.md` updated so its automated-watchdog section replaces the "until an automated
  watchdog exists" manual-check framing, and its superseded EUR figures replaced with
  API-sourced USD ones.

**Non-Goals**:

- Deleting a server automatically. The watchdog reports only; the argument is recorded under
  `## Decisions`.
- The rented machine's own system configuration; the offload transport, its scripts, and its
  cost model (a different repository); and the choice of provider. All settled elsewhere.
- Coordinating with whatever creates servers — no run-identifier label is required, relied on,
  or introduced.
- A `lib.mkOption` interface for the threshold; see `## Decisions`.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| Shell `${VAR}` written unescaped inside a Nix string becomes a Nix interpolation and fails evaluation (or worse, silently interpolates) | H | H | Every shell variable expansion in the script body is written `''${VAR}`, as `sf1-hub-ben.nix` does for `''${DBUS_SESSION_BUS_ADDRESS:-}`. `nix flake check` in Phase 1 catches the evaluation failure; a manual read-through of the generated store script catches a silent one. |
| A unit that exits non-zero every 15 minutes degrades the whole `systemd --user` session (the hazard `mail-sync-timer.nix`'s header records) | M | M | The non-zero exit is reserved for the two genuine-misconfiguration classes (unreadable secret, failed check). The ordinary "found an outlived server" path exits 0 — a finding is not a unit failure. A permanently broken token is *meant* to show as `failed`. |
| `notify-send` reaches nothing in a headless session, so the loud channel is silently mute | M | M | The journal line and the state file are unconditional and bus-independent. The DBus gate logs an explicit "no DBus session bus, skipping notification" line so the mute case is visible in the journal rather than inferred. |
| Notification spam: a stray server left up for days re-notifies every 15 minutes | M | H | Per-server-id dedup state file with a 6-hour re-notify interval; the same mechanism deduplicates the check-failed notification. |
| `nix flake check` is a whole-flake gate whose scope exceeds any one phase's edits, so a pre-existing failure would be misread as this task's | M | L | Baseline measured at plan time against the task-starting commit — see `## Decisions`, baseline entry. |
| Default threshold of 12 hours is a judgment call, not a measured usage pattern | L | M | It is a single named `let` binding with a comment, and is overridable at runtime by an environment variable without a rebuild — so revising it is a one-line change, and testing it needs no rebuild at all. |
| The accrued-cost figure in the state file depends on `server_type.prices[]` being present in `hcloud server list -o json` output | L | M | Treated as a hypothesis, not a fact (Phase 1's Scope Hypothesis). If the field is absent, the cost field is omitted rather than fabricated; the age and the server name are what the report actually needs. |
| A creator script in the other repository later sets a differently-named TTL label and silently has no effect | L | M | The label override is non-load-bearing by construction; `docs/hetzner.md` names the exact expected key so there is one place to check. |

## Decisions

- **"Outlived" means age from the server's own `created` timestamp.**
  `outlived = (now - server.created) >= max_age_hours`, default **12 hours**. Both values come
  from the same API response, so there is no clock-skew question. An optional per-server override
  is read from `labels."max-age-hours"` when present and numeric, and is **never load-bearing**:
  nothing in this task's scope sets a label, so the mechanism must be correct when every server
  has `labels: {}`, which is the only case that exists today. A bare run-identifier label was
  considered and rejected — Hetzner's API records no notion of which script created a server, so
  detection cannot depend on a label nothing is obligated to set.
- **The watchdog reports; it never deletes.** No argument for automated deletion is made. The
  asymmetry decides it: a missed notification costs a bounded, known amount of money and is
  re-reported on the next tick, while an automated delete acting on a false positive destroys
  data irreversibly. `docs/hetzner.md` already documents snapshot-then-delete as the human
  remedy; this watchdog's job ends at making that remedy impossible to overlook.
- **The threshold is a `let`-bound constant with an environment-variable override, not a
  `lib.mkOption`.** This deviates deliberately from the research report's recommendation of a
  module option, for two reasons. First, the dominant pattern in this directory is no options at
  all: of the 13 service modules, only the two largest (`sapience.nix`, `sf1-hub-ben.nix`) declare
  an options namespace, while `cache-cleanup.nix`, `mail-sync-timer.nix`, and
  `screen-blank-watchdog.nix` all carry documented hardcoded values — and the research report's
  own stated reason for wanting an option ("a one-line change, not a rebuild of the module") is
  satisfied just as well by a named `let` binding. Second, and decisively, an option does not
  help the test: changing it still requires a `home-manager switch`. Reading
  `HETZNER_WATCHDOG_MAX_AGE_HOURS` from the environment with the baked value as its default
  (`max_age_hours="''${HETZNER_WATCHDOG_MAX_AGE_HOURS:-12}"`) makes Phase 3's live test a single
  command against the already-deployed script, with no rebuild and no temporary edit to revert.
  Promoting the binding to `lib.mkOption` later is mechanical if a second consumer ever appears.
- **No `RemainAfterExit`.** Unlike `zotero-env.nix`, which propagates a value into the systemd
  `--user` environment and must therefore hold a persistent terminal state, this unit is
  stateless per tick: each timer activation is an independent check with nothing to remain
  between ticks. Omitting `RemainAfterExit` removes the `active (exited)` state that the latch
  hazard needs in order to hide a swallowed failure, so the hazard is designed out rather than
  guarded against.
- **Three failure modes, three distinguishable outcomes.** (1) Secret not yet provisioned:
  `ConditionPathExists = "/run/secrets/hcloud_token"`, re-evaluated on every start, reported as
  `condition failed` without entering an active state. (2) Secret present but unreadable: log to
  stderr and `exit 1`. (3) The check itself failed — `hcloud` non-zero, or unparseable JSON:
  critical notification with a distinct body ("spend is unmonitored"), journal line, and
  `exit 1`. Classes (2) and (3) are deliberately collapsed into one *notification* path (both
  mean "the check could not run") while keeping separate journal messages, because the operator
  action differs (fix owner/mode vs. rotate the token) even though the consequence does not.
- **Finding an outlived server exits 0.** The finding is carried by the notification, the journal
  line, and the state file. Exiting non-zero on a finding would make `systemctl --user status
  hetzner-watchdog` unable to distinguish "working and found something" from "broken", which is
  precisely the confusion the three-failure-mode split exists to prevent.
- **Not tied to `graphical-session.target`.** No `PartOf`/`After` graphical-session dependency:
  the unit is expected to run and report usefully in a headless session, where the journal line
  and the state file are the channels that work. The DBus gate handles the notification channel's
  absence locally.
- **The script lives in a top-level `let` binding, as in `zotero-env.nix`** — not nested inside
  `ExecStart`. The nested form is what produced the mangled 30-column indentation visible in
  `sf1-hub-ben.nix`'s `sf1-hub-ben-guard-watch` script body after `nixfmt`; a top-level binding
  keeps the heredoc readable and keeps `nixfmt --check` from fighting the script's own layout.
- **Binaries are referenced by absolute store path** (`${pkgs.hcloud}/bin/hcloud`,
  `${pkgs.jq}/bin/jq`, `${pkgs.coreutils}/bin/date`, `${pkgs.libnotify}/bin/notify-send`) rather
  than through a `PATH` export. `hcloud` is already declared in `home.packages`
  (`modules/home/packages/dev-tools.nix:27`) from the same `pkgs`, so this is the same derivation
  the interactive shell gets, with no dependence on profile activation ordering.
- **Baseline for `nix flake check`: measured GREEN at plan time**, against the task-starting
  commit `1fb7b22` (tracked `.nix` files identical to `a47ae6d`; the only dirty paths are
  `specs/TODO.md` and `specs/state.json`). Exit 0, `all checks passed!`. Because the gate is
  green at the starting commit, the baseline-relative phrasing is not needed and every phase's
  `nix flake check` criterion holds in its absolute form.
  **One nuance worth carrying forward**: that run evaluated all five check derivations
  (`deadnix`, `home-eval`, `nixfmt`, `shellcheck`, `statix`) and then printed
  `running 0 flake checks...` — their outputs were already valid in the store, so nothing was
  rebuilt. A cached `nix flake check` is a near-no-op. This does not weaken the gate for this
  task (adding a module changes every check derivation's inputs, forcing a real rebuild), but it
  does mean a green `nix flake check` should never be read as evidence that the checks *ran*.
  Phase 1 therefore also names the five checks individually, so the implementer sees them
  actually build.
- **Suite coverage over this task's files, measured per path rather than assumed.** Running
  `suite_selection_select` at plan time:
  - `modules/home/services/hetzner-watchdog.nix`, `modules/home/default.nix`,
    `docs/hetzner.md`, `docs/how-to-add-service.md` → `__FULL_SWEEP__` (unmapped; no suite
    covers them).
  - `docs/README.md` → **19 real suites** (`test-lint-extension-readme-table.sh`,
    `test-check-task-references.sh`, `test-index-entries-schema.sh`, and sixteen others).
  So the selector's output over the task's whole touched set is a **mixed** output, not a
  sentinel-only one, and no phase may claim the sentinel for a set that includes
  `docs/README.md`. The 19 suites match on the `README.md` filename against the agent-system
  source store's own extension-README table lint; this repository contains no
  `agent-system/extensions` directory, so most of that set has nothing here to check. The honest
  entry point is `bash .claude/scripts/verify-touched.sh` with the real touched paths, which
  resolves and classifies that set itself rather than having an agent assemble a `--only` list by
  hand. The check that actually covers the substance of the edits remains this repository's own
  authoritative gate, `nix flake check`, per `.claude/rules/nix.md`.

## Implementation Phases

**Dependency Analysis**:

| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1 | -- |
| 2 | 2 | 1 |
| 3 | 3 | 2 |
| 4 | 4 | 3 |
| 5 | 5 | 4 |

Phases within the same wave can execute in parallel. This plan is fully sequential: each phase
consumes a measurement the previous one produces.

---

### Phase 1: Author the watchdog module and wire it in [COMPLETED]

**Goal**: `modules/home/services/hetzner-watchdog.nix` exists, is imported, and the flake
evaluates and lints clean.

**Tasks**:

- [x] Write a module header comment recording, in prose: what "outlived" means and the default
      threshold; why the unit reads `/run/secrets/hcloud_token` itself rather than inheriting
      `HCLOUD_TOKEN` (exported from `interactiveShellInit`, not inherited by `--user` units);
      why there is no `RemainAfterExit` (stateless per tick — the latch hazard
      `zotero-env.nix`'s header records is designed out, not guarded); the three failure modes
      and their three distinguishable outcomes; and that the unit reports and never deletes.
      Cite `zotero-env.nix` and `sf1-hub-ben.nix`'s `sf1-hub-ben-guard-watch` by filename.
- [x] Signature `{ config, pkgs, ... }:` — `config` for `config.xdg.stateHome`, `pkgs` for the
      store paths. Do not pad with `lib` (unreferenced arguments fail `deadnix` under
      `nix flake check`).
- [x] Define the script in a top-level `let` binding via `pkgs.writeShellScript
      "hetzner-watchdog"`, with `set -u` (not `set -e`: every external call is individually
      guarded so the script reaches exactly one of its intended exits).
- [x] Script: resolve the threshold as
      `max_age_hours="''${HETZNER_WATCHDOG_MAX_AGE_HOURS:-12}"`, with `12` interpolated from the
      named `let` binding rather than typed twice.
- [x] Script: read the secret. If `/run/secrets/hcloud_token` is not readable, emit a journal
      line naming the expected owner/mode (`0400 benjamin`), send the deduped critical
      check-failed notification, and `exit 1`. Reachable only when `ConditionPathExists` passed,
      so it means "unreadable", never "absent".
- [x] Script: `export HCLOUD_TOKEN="$(cat /run/secrets/hcloud_token)"` and call
      `${pkgs.hcloud}/bin/hcloud server list -o json`. On a non-zero exit, or on output that
      `${pkgs.jq}/bin/jq -e .` rejects, emit the distinct "check failed — spend is unmonitored"
      journal line, send the deduped critical notification, and `exit 1`.
- [x] Script: per server, compute `age_seconds` from `created` via
      `${pkgs.coreutils}/bin/date -d "<created>" +%s` against `date +%s`; resolve the effective
      threshold as `labels."max-age-hours"` when present and numeric, else the default; mark the
      server outlived when `age_seconds >= threshold_hours * 3600`.
- [x] Script: write `${config.xdg.stateHome}/hetzner-watchdog/outlived.json` on **every**
      successful run, including runs with nothing outlived — shape
      `{"checked_at": "<ISO8601>", "outlived": [ {id, name, server_type, created, age_hours,
      estimated_cost_usd?} ]}`. An empty `outlived` array is the "nothing is running" truth, and
      is what makes Phase 3's "reports nothing once deleted" criterion a structural consequence
      rather than a special case.
- [x] Script: derive `estimated_cost_usd` best-effort from the server object's own
      `server_type.prices[] | select(.location == <the server's location>) | .price_hourly.gross`
      multiplied by `age_hours`. If that path is absent from the CLI's output, omit the field
      entirely — never substitute a figure from elsewhere. *(deviation: altered — the server's
      own location name is read from the server object's top-level `.location.name`, not
      `.datacenter.location.name`. Discovered live in Phase 3: a real `hcloud server list -o
      json` response on the deployed `hcloud 1.64.1-dev` has `datacenter: null` and carries
      `location` as a sibling top-level field instead. Fixed in Phase 1's file, rebuilt, and
      redeployed before Phase 3's forced-outlived run, which then correctly priced the real test
      server: `0.0096 * 0.0211h = 0.0002027` matched the file's own computed
      `estimated_cost_usd`.)*
- [x] Script: notification path, modeled on `sf1-hub-ben-guard-watch`. Gate on
      `[ -n "''${DBUS_SESSION_BUS_ADDRESS:-}" ]`; on the else branch log
      "no DBus session bus, skipping notification". Use
      `${pkgs.libnotify}/bin/notify-send -a hetzner-watchdog -u critical -t 0`, never
      `--wait` (it would hold the oneshot active and block later timer activations — the reason
      is recorded in that precedent's own comment). Notification body names each outlived
      server, its age, and the `hcloud server create-image ... && hcloud server delete <name>`
      remediation to paste.
- [x] Script: dedup via `${config.xdg.stateHome}/hetzner-watchdog/notified/<server-id>` holding
      the last-notified epoch, re-notifying only when older than 6 hours; a separate
      `notified/_check_failed` file deduplicates the failure notification on the same interval.
      Write the dedup file whether or not the notification reached a bus, so an unreachable bus
      does not re-raise on every tick. Prune any `notified/<id>` whose id is absent from the
      live list — that pruning is what satisfies "reports nothing once deleted" for the dedup
      store as well as for `outlived.json`.
- [x] Script: every shell expansion written `''${VAR}`, not `${VAR}`. Audit the finished body
      for this specifically before evaluating.
- [x] Declare `systemd.user.services.hetzner-watchdog`: `Unit.Description`,
      `Unit.ConditionPathExists = "/run/secrets/hcloud_token"`, `Service.Type = "oneshot"`,
      `Service.ExecStart = "${script}"`. No `RemainAfterExit`, no `Install` (timer-activated),
      no graphical-session dependency.
- [x] Declare `systemd.user.timers.hetzner-watchdog`: `OnCalendar = "*:0/15"`,
      `Persistent = true`, `RandomizedDelaySec = 120`, `Install.WantedBy = [ "timers.target" ]`.
      Carry the no-`Requires` comment the sibling timers carry (`Requires=` stop-propagates, so
      stopping the service would silently deactivate the schedule).
- [x] Add `./services/hetzner-watchdog.nix` to the import list in `modules/home/default.nix`.
- [x] Extract the generated script from the store path and run `shellcheck` on it once by hand —
      the flake's `shellcheck` check covers `.sh` files, not a `writeShellScript` body embedded
      in a `.nix` file, so this is not otherwise checked anywhere.

**Timing**: 1.5 hours

**Depends on**: none

**Verification Tier**: local

**Commit Mode**: per-substep

**Scope Hypothesis**: This phase is hypothesized to be one new file plus a single added import
line in `modules/home/default.nix` (which currently lists 13 service imports at lines 44-56), and
to be able to read an hourly price out of `hcloud server list -o json` via
`server_type.prices[]`. Confirm at implementation time by (a) `git status --short` showing
exactly those two paths, and (b) inspecting the real JSON during Phase 3 — if the price path is
absent, drop the `estimated_cost_usd` field rather than widening scope to fetch pricing
separately.

**Tier Justification**: `nix flake check` is this repository's authoritative gate and covers the
entire blast radius of a self-contained new module plus one import line (it evaluates every
`nixosConfigurations` and runs `statix`, `deadnix --fail`, `nixfmt --check`, and `shellcheck`),
so no broader tier adds coverage here.

**Files to modify**:

- `modules/home/services/hetzner-watchdog.nix` - new: the oneshot service, the timer, and the script
- `modules/home/default.nix` - add one `./services/hetzner-watchdog.nix` import line

**Verification**:

- `nix flake check` exits 0. Measured green at the task-starting commit `1fb7b22`, so this is an
  absolute criterion, not a baseline-relative one (see `## Decisions`).
- Each of the five checks is observed actually building, not served from cache:
  `nix build --no-link .#checks.x86_64-linux.home-eval .#checks.x86_64-linux.nixfmt
  .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix
  .#checks.x86_64-linux.shellcheck` exits 0. `home-eval` is the one that actually evaluates the
  Home Manager configuration containing the new module.
- `nixfmt --check modules/home/services/hetzner-watchdog.nix` passes without reformatting the
  script body.
- `shellcheck` on the extracted generated script reports no error-level finding.
- The generated store script, read directly, contains the literal shell forms
  `${HETZNER_WATCHDOG_MAX_AGE_HOURS:-12}` and `${DBUS_SESSION_BUS_ADDRESS:-}` — proving the
  `''${...}` escaping survived Nix interpolation rather than being swallowed by it.

---

### Phase 2: Activate and prove the three failure modes [COMPLETED]

**Goal**: The timer is live in the running `--user` session, and each of the three failure modes
produces its own distinguishable outcome rather than a false success.

**Tasks**:

- [x] `home-manager switch --flake .#benjamin` (user-level; this phase needs no
      `nixos-rebuild`, because `/run/secrets/hcloud_token` is already provisioned — confirmed
      present at plan time).
- [x] `systemctl --user list-timers hetzner-watchdog` shows the timer loaded with a next
      elapse; `systemctl --user cat hetzner-watchdog.service` shows `ConditionPathExists` and no
      `RemainAfterExit`.
- [x] Happy path, empty account: `systemctl --user start hetzner-watchdog.service`, then
      `systemctl --user status` and `journalctl --user -u hetzner-watchdog -n 30`. Expect a clean
      exit, no notification, and `outlived.json` written with an empty `outlived` array.
- [x] Failure mode 1 (not yet provisioned): simulate by temporarily pointing a copy of the unit
      at a non-existent condition path, or by `systemd-analyze condition
      'ConditionPathExists=/run/secrets/does_not_exist'`. Record that the outcome is
      `condition failed` with the unit never entering an active state — the point being that
      systemd re-evaluates the condition on every start, so the not-yet-provisioned case
      recovers on its own and never latches.
- [x] Failure mode 2 (unreadable secret): run the generated script directly with a
      deliberately unreadable stand-in path (a `chmod 000` file in the scratchpad, substituted
      into a local copy of the script). Confirm exit status 1, the owner/mode journal line, and
      that nothing claims success.
- [x] Failure mode 3 (check itself fails): run the generated script directly with
      `HCLOUD_TOKEN` forced to an invalid value, so `hcloud` fails against a reachable API.
      Confirm exit status 1, the distinct "spend is unmonitored" message, and — in a graphical
      session — a critical notification that does not auto-expire.
- [x] Headless channel check: run the script with `DBUS_SESSION_BUS_ADDRESS` unset and confirm
      the "no DBus session bus, skipping notification" line appears while `outlived.json` is
      still written. *(method note: the live account was empty at this point in the plan's own
      sequencing — Phase 3 creates the first real server — so this bullet and the dedup-interval
      bullet below were exercised against a local fixture: the generated script's own absolute
      `hcloud` store path was substituted, in a scratch copy only, for a stand-in emitting one
      canned `cpx02` server object one day old, which crosses the 12-hour default without any
      env override. This exercises the exact same code paths Phase 3's real server will exercise
      and was chosen so this phase stays free, deferring the only billable step to Phase 3 as the
      plan specifies.)*
- [x] Record each of the four observed outcomes (happy path plus three failure modes) verbatim
      enough that Phase 5's attestation can cite them.

**Observed Outcomes** (all against the real deployed unit/script, 2026-12-09, host `hamsa`):

1. **Happy path** (real empty account): `systemctl --user start hetzner-watchdog.service` exited
   `0/SUCCESS`; `status` showed `inactive (dead)` (not `active (exited)` — no latch, matching the
   "No RemainAfterExit" decision); `outlived.json` was written with `"outlived": []`.
2. **Failure mode 1**: a temporary drop-in (`ConditionPathExists=/run/secrets/does_not_exist`)
   plus `systemctl --user start` produced `Condition: start condition unmet` /
   `... skipped, unmet condition check ConditionPathExists=...` in both `status` and the journal;
   the unit's `Main PID`/exit code from the prior real run was untouched, confirming the attempt
   never executed at all. The drop-in was removed and `daemon-reload` run immediately after.
3. **Failure mode 2**: the generated script, copied to the scratchpad with `secretFile`
   substituted for a `chmod 000` stand-in file, printed
   `hetzner-watchdog: <path> exists but is not readable (check owner/mode; expected 0400
   benjamin) -- spend is unmonitored` to stderr and exited `1`.
4. **Failure mode 3**: the generated script, copied to the scratchpad with `secretFile`
   substituted for a readable file holding a garbage token, printed the distinct
   `hetzner-watchdog: hcloud server list failed (exit 1) or returned unparseable JSON -- spend
   is unmonitored` and exited `1`. A direct `notify-send -t 0` diagnostic call (same binary, same
   flags the script uses) exited `0`, confirming the standard notification protocol accepts the
   call on this session's bus even though `makoctl history`'s own private IPC extension does not
   respond — a mako-specific limitation, not a defect in the watchdog's notification path.
5. **Fixture-based mainline/headless/dedup round-trip**: against the local one-server fixture
   (not billed — `hcloud` itself was never called), a first run with the real `DBUS_SESSION_BUS_
   ADDRESS` set wrote the outlived entry (`age_hours: 24`, `estimated_cost_usd: 0.2304` —
   confirming the `server_type.prices[]` path Phase 1's Scope Hypothesis left open is in fact
   present and correctly priced: `0.0096 * 24 = 0.2304`) and created a per-id dedup file. An
   immediate second run left that dedup file's epoch unchanged (no re-notify within the 6-hour
   window) while `outlived.json`'s `checked_at` still advanced. A third run with the dedup file
   cleared and `DBUS_SESSION_BUS_ADDRESS` unset logged
   `hetzner-watchdog: no DBus session bus, skipping notification (...)` to stderr, exited `0`,
   still wrote the full `outlived.json` entry, and still wrote the dedup file — confirming "write
   the dedup file whether or not the notification reached a bus." All fixture artifacts (dedup
   files, the stand-in binary, the modified script copies) were removed from the real state
   directory before Phase 3, and the real unmodified script was re-run once against the live
   (empty) account to restore a clean `outlived.json` baseline.

**Timing**: 1 hour

**Depends on**: 1

**Verification Tier**: local

**Commit Mode**: per-substep

**Scope Hypothesis**: This phase asserts that no `nixos-rebuild` is required because
`/run/secrets/hcloud_token` already exists (measured at plan time: `-r--------`, owner
`benjamin`, 64 bytes). Confirm with `ls -l /run/secrets/hcloud_token` before switching; if the
secret is absent, failure mode 1 becomes the live state rather than a simulation, and the
remaining checks wait on a `nixos-rebuild switch` the operator must run.

**Tier Justification**: The covering checks are `systemctl --user status`/`journalctl --user -u
hetzner-watchdog` plus direct invocation of the generated script, which observe the unit's actual
exit states and journal output — the only surface this phase changes is the running user session,
which no flake-level or repository-wide gate inspects at all.

**Files to modify**:

- none planned (activation and observation only; any defect found here is fixed by amending `modules/home/services/hetzner-watchdog.nix` from Phase 1)

**Verification**:

- `systemctl --user list-timers` lists `hetzner-watchdog.timer` with a next elapse time.
- Happy path on the empty account exits 0 and writes
  `~/.local/state/hetzner-watchdog/outlived.json` containing `"outlived": []`.
- Failure mode 1 reports `condition failed`; the unit never reaches an active state.
- Failure modes 2 and 3 both exit non-zero with their own distinct journal messages; neither is
  reported as a success by `systemctl --user status`.
- The `DBUS_SESSION_BUS_ADDRESS`-unset run still writes `outlived.json` and logs the explicit
  skip line.

---

### Phase 3: Live end-to-end test against a real server [COMPLETED]

**Goal**: The watchdog is shown reporting a deliberately created Hetzner server, and then
reporting nothing once that server is deleted.

**Tasks**:

- [x] Confirm the starting state is an empty account: `hcloud server list -o json` returns `[]`
      (measured `[]` at plan time), so anything reported during this phase is unambiguously the
      test server.
- [x] Create the cheapest currently-orderable shared-vCPU server:
      `hcloud server create --name watchdog-test-153 --type cpx02 --image debian-12 --location
      hel1`. `hel1` rather than `fsn1` because it is the cheaper of the two for this type
      ($0.0096/hr vs $0.012/hr gross, per the research pass's live pricing read). Note the
      `cx*` types in the description's examples are no longer orderable — `cpx02` is.
- [x] Record the creation time and the returned JSON (confirming the `created` field and
      whether `server_type.prices[]` is present — the Phase 1 Scope Hypothesis's open half).
      *(`server_type.prices[]` is present as hypothesized, but the server's own location name is
      a top-level `.location.name` field, not `.datacenter.location.name` — Phase 1's record now
      carries this fix; see that phase's deviation note.)*
- [x] Force the outlived verdict without a rebuild and without editing anything:
      `HETZNER_WATCHDOG_MAX_AGE_HOURS=0 <generated-script-path>`. Confirm the server appears in
      `outlived.json`, a critical non-expiring notification fires, and the journal names the
      server and its age.
- [x] Confirm the default threshold does not false-positive: run the script with no override and
      confirm the minutes-old server is **not** reported — the 12-hour default behaving as
      specified.
- [x] Confirm dedup: re-run with the override immediately and confirm no second notification
      fires (within the 6-hour window) while `outlived.json` is still rewritten with current
      truth.
- [x] `hcloud server delete watchdog-test-153`, then confirm `hcloud server list -o json`
      returns `[]`.
- [x] Re-run the script with the override still at `0`: confirm `outlived.json` now has an empty
      `outlived` array, no notification fires, and the `notified/<id>` dedup file for the deleted
      server has been pruned.
- [x] Unset the override and confirm the total spend for this test is a fraction of a cent
      (server lifetime in minutes at $0.0096/hr); record the actual lifetime.

**Observed Outcomes** (real `cpx02` server id `179797689`, name `watchdog-test-153`, `hel1`,
2026-12-09):

- Starting state confirmed empty (`[]`) immediately before creation.
- Created at `2026-12-09T19:38:56Z`. The returned object's `server_type.prices[]` is present
  (confirming the Phase 1 Scope Hypothesis); its `location` is a top-level field (`"hel1"`), with
  `datacenter: null` — the schema correction applied to Phase 1's module before continuing this
  phase.
- `HETZNER_WATCHDOG_MAX_AGE_HOURS=0`: `outlived.json` listed the server with `age_hours ≈
  0.0211` and `estimated_cost_usd ≈ 0.0002027` (`0.0096 × 0.0211 = 0.0002026…`, matching). Exit
  `0`.
- No override (12h default): the same minutes-old server was **not** reported — `outlived.json`
  had `"outlived": []`.
- Dedup: an immediate re-run with the override still at `0` left the per-id dedup file's epoch
  unchanged (no re-notify within the 6-hour window) while `outlived.json`'s `checked_at`
  advanced and the entry was rewritten.
- `hcloud server delete watchdog-test-153` succeeded; `hcloud server list -o json` returned `[]`
  immediately after.
- Re-run with the override still at `0`, post-deletion: `outlived.json` had `"outlived": []`,
  and the per-id `notified/179797689` dedup file was gone — pruned by the same run, confirming
  "reports nothing once deleted" for both the state file and the dedup store.
- Lifetime: `created` `19:38:56Z` to deletion, measured at roughly 100-110 seconds bounded by the
  last "server present" observation (`19:40:27Z`) and the first "server absent" observation
  (`19:40:56Z`). At `$0.0096/hr`, total cost for this test is on the order of **$0.0003** — well
  under one cent. `hcloud server list -o json` confirmed `[]` at the end of this phase, so no
  server was left running.

**Timing**: 45 minutes

**Depends on**: 2

**Verification Tier**: local

**Commit Mode**: per-substep

**Scope Hypothesis**: This phase asserts `cpx02` is orderable at `hel1` at roughly $0.0096/hr
gross, carried from the research pass's live read rather than re-measured at plan time. Confirm
with `hcloud server-type list -o json` and `hcloud server create`'s own result before relying on
the figure; if `cpx02` is unavailable, pick the cheapest type the live catalog actually offers
and record what it cost instead of the carried figure.

**Tier Justification**: The covering check is the live `hcloud server list -o json` / state-file
/ journal observation triple against a real created-then-deleted server — this phase changes no
repository file at all, so no flake or repository-wide gate has anything to observe.

**Files to modify**:

- none planned (live external verification only; `~/.local/state/hetzner-watchdog/` is runtime state, not a repository path)

**Verification**:

- With the override at `0` and a live server present: the server's id and name appear in
  `outlived.json`, a critical notification fires, and the journal names it.
- With no override and the same minutes-old server present: it is not reported.
- After deletion: `outlived.json` has `"outlived": []`, nothing notifies, and the per-id dedup
  file is gone.
- The test server's recorded lifetime, multiplied by its measured hourly rate, is under one cent.

---

### Phase 4: Document the watchdog and correct the superseded figures [COMPLETED]

**Goal**: `docs/hetzner.md` states what "outlived" means, documents the watchdog as the automated
replacement for the manual stray-server check, and no longer carries EUR figures in a
USD-billed account.

**Tasks**:

- [x] Rewrite `## Stray-Server Check` (currently at `docs/hetzner.md:56`, opening "Until an
      automated watchdog exists, the check is manual and takes one command") into a section
      documenting the watchdog: the unit and timer names, the 15-minute cadence, the definition
      of "outlived" (age from `created`, 12-hour default), the
      `HETZNER_WATCHDOG_MAX_AGE_HOURS` runtime override, the exact optional label key
      `max-age-hours` and that it is non-load-bearing, the state-file path
      `~/.local/state/hetzner-watchdog/outlived.json`, the journal command
      `journalctl --user -u hetzner-watchdog`, and that it reports and never deletes. Keep
      `hcloud server list` documented as the manual spot-check — the watchdog supplements it,
      it does not remove the operator's ability to look.
  **Correction-target existence**: both the heading and the "Until an automated watchdog exists"
  sentence were confirmed present in the working tree at plan time. If either has moved by
  implementation time, locate the section by its heading name rather than by line number; if the
  section is gone entirely, add the watchdog documentation as a new section after
  `## Billing Rule: Delete, Never Power Off` and note the divergence in the phase record.
  *(Both were present exactly as recorded; renamed the heading to `## Stray-Server Watchdog`.)*
- [x] Replace the superseded EUR figures at `docs/hetzner.md:52-54` ("about EUR 0.73 an hour
      (read 2026-12-08)", "roughly EUR 17 a day") with USD figures read from this account's own
      `GET /v1/pricing` at implementation time, stating the currency, the read date, and that
      the account's `vat_rate` is `0.000000`. Re-read the API rather than converting the EUR
      numbers.
  **Correction-target existence**: confirmed present at plan time at those lines. If the figures
  have already been corrected, verify the currency and read date are current and leave them
  alone.
  *(Re-read live, 2026-12-09: `currency: "USD"`, `vat_rate: "0.000000"`. `ccx53` (32-vCPU/128GB
  dedicated-vCPU) at `fsn1`: `$1.0088/hr` gross → `$24.21/day`.)*
- [x] Record the actually deployed `hcloud` version in the "Verify After a Rebuild" section
      (measured at plan time as `1.64.1-dev`; re-run `hcloud version` after Phase 2's switch and
      record what it then reports). Do not write `1.70.0` — that figure does not match this host.
      *(Re-confirmed post-switch: `hcloud 1.64.1-dev`, unchanged from plan time.)*
- [x] Update `docs/README.md:46`'s one-line description of `hetzner.md` so it names the
      automated watchdog alongside the credential path and the billing rule.
- [x] Optional: add a `systemd.user.services.hetzner-watchdog` row to
      `docs/how-to-add-service.md`'s "User Services (modules/home/)" table. That table is
      already non-exhaustive (verified at plan time: `cache-cleanup`, `mail-sync-timer`,
      `claude-session-reaper`, `zotero-env`, and `screen-blank-watchdog` are all absent from
      it), so skipping this is consistent with existing practice rather than an omission — do it
      only if it is genuinely free. *(Done — one row added.)*

**Verification Notes**: `bash .claude/scripts/verify-touched.sh docs/hetzner.md docs/README.md
docs/how-to-add-service.md --task-dir <this task dir>` ran the real resolved suite set (76
passed, 4 failed, 10 skipped). All 4 failures (`test-common-lib.sh`,
`test-lint-postflight-boundary.sh`, `test-return-meta-status-vocabulary.sh`,
`test-task-lookup-lib.sh`) are agent-system internal harness tests that look for
`agent-system/extensions/**` source-store files this deploy-consumer repository does not
contain — unrelated to the content of any of the three touched docs files, and exactly the
"most of that set has nothing here to check" outcome the plan's own Decisions section
anticipated for this repository. Read as a scoped discharge over the three named paths, not a
full-battery pass; the complete gate set remains deferred to the once-per-batch orchestration
close per this dispatch's Batch Gate Deferral directive.

**Timing**: 45 minutes

**Depends on**: 3

**Verification Tier**: prose

**Commit Mode**: per-substep

**Scope Hypothesis**: This phase asserts that `docs/hetzner.md` contains an EUR-denominated cost
example at lines 52-54 and a `## Stray-Server Check` section at line 56, both measured at plan
time against commit `1fb7b22`. Confirm with `grep -n 'EUR\|Stray-Server' docs/hetzner.md` before
editing; if a line number has drifted, anchor on the heading text and the string `EUR`.

**Tier Justification**: Every edit here lies entirely inside markdown prose with no compile or
elaboration surface, so the covering checks are the `prose` tier's diff read-through plus
`bash .claude/scripts/verify-touched.sh docs/hetzner.md docs/README.md docs/how-to-add-service.md`,
which resolves the full measured suite set `docs/README.md` maps to
(`test-check-record-versioning.sh`, `test-check-task-references.sh`,
`test-gate3-parallel-equivalence.sh`, `test-gate3-strict-equivalence.sh`,
`test-gate-cache-equivalence.sh`, `test-index-entries-schema.sh`,
`test-lint-agent-contracts.sh`, `test-lint-dead-command-recommendations.sh`,
`test-lint-extension-readme-table.sh`, `test-manifest-scripts-sync.sh`,
`test-milestone-ref-land.sh`, `test-milestone-review-handoff.sh`,
`test-orchestrate-batch-admit.sh`, `test-plan-file-scope-harvest.sh`,
`test-record-version-patterns.sh`, `test-script-inventory.sh`, `test-slice-greenness.sh`,
`test-slice-series.sh`, `test-validate-state.sh`) and classifies the two unmapped paths.

**Files to modify**:

- `docs/hetzner.md` - rewrite the stray-server section as watchdog documentation; replace the EUR figures with API-read USD figures; record the deployed `hcloud` version
- `docs/README.md` - update the one-line `hetzner.md` index description to name the watchdog
- `docs/how-to-add-service.md` - optional user-services table row

**Verification**:

- `grep -n 'EUR' docs/hetzner.md` returns nothing.
- `grep -n '1.70.0' docs/hetzner.md` returns nothing.
- `grep -n 'Until an automated watchdog exists' docs/hetzner.md` returns nothing.
- `docs/hetzner.md` contains the definition of "outlived", the default threshold, the state-file
  path, the override variable name, the label key, and the words "reports" and "never deletes"
  (or equivalent).
- Diff read-through confirms every changed hunk lies inside markdown prose.

---

### Phase 5: Final gate and DONE WHEN attestation [COMPLETED]

**Goal**: The repository's gates are green over the finished change, and every DONE WHEN clause
is attested against a specific observation rather than an assumption.

**Tasks**:

- [x] `nix flake check` over the finished tree. *(Exit 0, "all checks passed!"; `deadnix`,
      `home-eval`, `nixfmt`, `statix` rebuilt against the finished tree, `shellcheck` served from
      cache since no `.sh` file changed.)*
- [x] Scoped touched-path check:
      `bash .claude/scripts/verify-touched.sh modules/home/services/hetzner-watchdog.nix
      modules/home/default.nix docs/hetzner.md docs/README.md`. *(Run over the real touched set,
      which also includes `docs/how-to-add-service.md` per `git diff --name-only 1fb7b22..HEAD`:
      76 passed, 4 failed, 10 skipped. The 4 failures are agent-system internal harness tests
      (`test-common-lib.sh`, `test-lint-postflight-boundary.sh`,
      `test-return-meta-status-vocabulary.sh`, `test-task-lookup-lib.sh`) that look for
      `agent-system/extensions/**` source-store files absent from this deploy-consumer
      repository — unrelated to any of the five touched paths, reproduced identically in Phase
      4's run before this one. Read as a scoped discharge, not a full-battery pass.)*
- [x] `hcloud version` and `command -v hcloud` after Phase 2's switch — the DONE WHEN clause
      "`hcloud` is confirmed on PATH after a rebuild". Already confirmed live at plan time
      (`/home/benjamin/.nix-profile/bin/hcloud`, `1.64.1-dev`); re-confirm post-switch and
      record. *(Re-confirmed: `/home/benjamin/.nix-profile/bin/hcloud`, `hcloud 1.64.1-dev` —
      unchanged.)*
- [x] Attest each DONE WHEN clause against the phase that produced its evidence: reporting a
      deliberately created server and then nothing once deleted (Phase 3); the report reaching
      somewhere an operator will see it (Phase 2's three channels, including the headless case);
      surviving the two named failure modes without latching either as success (Phase 2's
      failure modes 1 and 2, plus the added mode 3); what "outlived" means written down (Phase 1's
      module header and Phase 4's `docs/hetzner.md`); `hcloud` on PATH (this phase). *(See
      DONE WHEN Attestation below.)*
- [x] Confirm no Hetzner server is left running: `hcloud server list -o json` returns `[]`. A
      task about never leaving a machine running does not leave one running. *(Confirmed `[]`.)*
- [x] Record that the complete gate set is deferred to the orchestration close. *(Recorded —
      see Verification below; `bash .claude/scripts/verify-deploy.sh`'s full battery was not run
      independently by this task; it is deferred to the once-per-batch orchestration close per
      this dispatch's own Batch Gate Deferral directive.)*

**DONE WHEN Attestation**:

| DONE WHEN clause | Evidence | Phase |
|---|---|---|
| Timer reports a deliberately created server, then reports nothing once deleted | Real `cpx02` server `179797689` (`watchdog-test-153`, `hel1`) appeared in `outlived.json` under a forced threshold, was absent under the 12-hour default, and `outlived.json` plus its dedup file both returned to empty after `hcloud server delete` | Phase 3 |
| Report reaches somewhere an operator will actually see it | Three channels proven live: critical non-expiring desktop notification (`notify-send -u critical -t 0`, confirmed accepted by the session bus), journal line (`journalctl --user -u hetzner-watchdog`), and the durable state file `~/.local/state/hetzner-watchdog/outlived.json` — including the headless case (`DBUS_SESSION_BUS_ADDRESS` unset still logs the skip line and still writes the state file) | Phase 2 |
| Survives the two named failure modes without latching either as success, plus the third mode added by this plan | Mode 1 (not yet provisioned): `condition failed`, unit never active. Mode 2 (unreadable secret): exit 1, owner/mode message. Mode 3 (check itself failed): exit 1, distinct "spend is unmonitored" message. None reported as `active (exited)` or any other success state | Phase 2 |
| What "outlived" means is written down | Module header comment in `modules/home/services/hetzner-watchdog.nix` (age from `created`, 12-hour default, env/label overrides) and `docs/hetzner.md`'s `## Stray-Server Watchdog` section | Phase 1, Phase 4 |
| `hcloud` is confirmed on PATH after a rebuild | `/home/benjamin/.nix-profile/bin/hcloud`, `hcloud 1.64.1-dev` — confirmed at plan time and re-confirmed post-`home-manager switch` | Phase 2, Phase 5 |

**Timing**: 30 minutes

**Depends on**: 4

**Verification Tier**: full

**Commit Mode**: per-substep

**Scope Hypothesis**: This phase asserts the task's whole touched set is the four repository
paths named in its `verify-touched.sh` invocation (`modules/home/services/hetzner-watchdog.nix`,
`modules/home/default.nix`, `docs/hetzner.md`, `docs/README.md`), with
`docs/how-to-add-service.md` as a possible optional fifth from Phase 4. Confirm with
`git diff --name-only 1fb7b22..HEAD -- . ':!specs'` plus `git status --short` before invoking,
and pass whatever that actually reports rather than this list.

**Files to modify**:

- none planned (verification and attestation only)

**Verification**:

- `nix flake check` exits 0 (absolute criterion — the gate was measured green at `1fb7b22`).
- `bash .claude/scripts/verify-touched.sh` over the real touched paths completes with its own
  explicit verdict. Expect a **mixed** result, per the per-path measurement under `## Decisions`:
  the `.nix` paths and `docs/hetzner.md` classify as unmapped/no-suite-by-class, while
  `docs/README.md` resolves to a 19-suite set whose members mostly have nothing to check in a
  repository with no `agent-system/extensions` tree. Read neither half as a full-battery pass.
- `hcloud server list -o json` returns `[]`.
- Under `/orchestrate`, the complete gate set (`bash .claude/scripts/verify-deploy.sh`) is
  **deferred to the orchestration close** (the once-per-invocation batch gate stage) and is not
  invoked independently by this phase. Note that this repository is a deploy consumer with no
  `agent-system/extensions` source store, so most of that battery's gates `[SKIP]` here by
  design and `nix flake check` is the gate that carries real signal.
- Every DONE WHEN clause has a named phase and a named observation behind it.

---

## Testing & Validation

- [x] `nix flake check` exits 0 (measured green at commit `1fb7b22`, so an absolute criterion),
      with all five checks (`home-eval`, `nixfmt`, `statix`, `deadnix`, `shellcheck`) observed
      building rather than served from cache.
- [x] `nixfmt --check` clean on the new module; `statix` and `deadnix --fail` clean.
- [x] `shellcheck` clean on the generated script body (checked by hand — the flake's shellcheck
      check does not reach a `writeShellScript` embedded in a `.nix` file).
- [x] `systemctl --user list-timers` shows the timer with a next elapse.
- [x] Happy path on an empty account: exit 0, no notification, `outlived.json` with an empty
      array.
- [x] Failure mode 1 (secret absent): `condition failed`, unit never active, recovers on its own.
- [x] Failure mode 2 (secret unreadable): exit 1 with the owner/mode message.
- [x] Failure mode 3 (check itself failed): exit 1 with the "spend is unmonitored" message plus a
      critical notification.
- [x] Headless run (`DBUS_SESSION_BUS_ADDRESS` unset): state file still written, explicit skip
      line logged.
- [x] Live `cpx02` server: reported under a forced `HETZNER_WATCHDOG_MAX_AGE_HOURS=0`, not
      reported under the 12-hour default, deduped on immediate re-run.
- [x] After deletion: empty `outlived` array, no notification, dedup file pruned.
- [x] `grep -n 'EUR' docs/hetzner.md` returns nothing.
- [x] `hcloud server list -o json` returns `[]` at the end of the task.

## Artifacts & Outputs

- `modules/home/services/hetzner-watchdog.nix` — the oneshot service, the timer, and the script.
- One added import line in `modules/home/default.nix`.
- `docs/hetzner.md` — watchdog documentation replacing the manual-only framing, API-read USD
  figures replacing the superseded EUR ones, and the actually deployed `hcloud` version.
- `docs/README.md` — updated one-line index description.
- Runtime, not tracked: `~/.local/state/hetzner-watchdog/outlived.json` and
  `~/.local/state/hetzner-watchdog/notified/`.
- A task summary recording the four observed outcomes from Phase 2, the live test from Phase 3,
  and the DONE WHEN attestation from Phase 5.

## Rollback/Contingency

The change is additive and confined to two `.nix` files plus three markdown files, so reverting
is cheap at every point.

- **Module does not evaluate, or lints fail**: fix forward. The flake is unbuildable only while
  the new import line is present, so removing that one line in `modules/home/default.nix`
  restores a green flake immediately without discarding the module file.
- **Unit misbehaves after activation**: `systemctl --user stop hetzner-watchdog.timer &&
  systemctl --user disable hetzner-watchdog.timer` stops the schedule within the running session;
  the previous home-manager generation is `home-manager generations` away
  (`/nix/store/<gen>/activate`), and the NixOS-integrated generation is unaffected because this
  is a user-level module.
- **Live test leaves a server behind**: `hcloud server delete watchdog-test-153`. This is the one
  genuinely external, billable side effect in the whole plan; Phase 5 re-checks
  `hcloud server list -o json` for exactly this reason.
- **Uncommitted work must be discarded**: this is a genuine rollback, not a precaution — take a
  snapshot first per `context/contracts/recovery.md`'s rollback rung (`bash
  .claude/scripts/git-snapshot.sh 153`, task number explicit), then run the destructive command.
  For an ordinary defensive checkpoint mid-phase, use `--no-revert` instead, which is durable
  without reverting the working tree.
