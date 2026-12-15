# Implementation Plan: Install claude-refresh Hourly Timer and Mako Prompt Rule

- **Task**: 131 - Install claude-refresh hourly timer via home-manager and configure mako so its
  idle Lean LSP tree Kill/Keep prompts are actionable and do not auto-expire
- **Status**: [IMPLEMENTING]
- **Effort**: 1.75 hours
- **Dependencies**: None blocking for the Nix-side work; end-to-end prompt acceptance depends on
  the nvim-side notification-prompt mechanism, which the research round re-verified is already
  landed in `claude-refresh.sh`
- **Research Inputs**: specs/131_install_claude_refresh_timer_and_mako_prompt_rule/reports/01_claude-refresh-timer-mako-rule.md
- **Artifacts**: plans/01_claude-refresh-timer-mako-rule.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false
- **Plan Tier**: light

## Overview

Add one new home-manager module (`modules/home/services/claude-refresh.nix`) that runs
`~/.config/nvim/.claude/scripts/claude-refresh.sh --dry-run` as an hourly oneshot+timer pair, wire
its import into `modules/home/default.nix`, and add a `app-name=claude-refresh` criteria section to
`modules/home/desktop/mako.nix` with `default-timeout = 0` so the Kill/Keep prompt never
auto-dismisses. Research established that work items (b) (DBus/Wayland reachability) and (d) (prompt
unit never matching `claude-*.scope`) are already satisfied on this host and in `claude-refresh.sh`
itself, so neither needs new code — only confirmation. Done when the home configuration evaluates
clean, the timer appears in `systemctl --user list-timers`, a manual service start logs the Lean LSP
pass report, and a real `notify-send -a claude-refresh` round trip survives past 5 s with the default
action printing on click.

### Research Integration

- Model on `claude-session-reaper.nix` / `sapience.nix` / `hetzner-watchdog.nix`, **not** the
  `gmail-oauth2.nix` the task description cites — that module was deleted from this repo (commit
  `1b12429`); the never-`failed` idiom survives in the three modules above.
- `services.mako.settings` is the only supported criteria mechanism (`criterias`/`criteria` were
  removed upstream); a nested attrset value emits a `[section]` block, and the generator always
  writes global lines before section lines, so no ordering workaround is needed.
- `on-button-left = invoke-default-action` / `on-button-right = dismiss` are mako's own defaults,
  and the module's `onChange` hook already runs `makoctl reload || true` on switch.
- A live probe confirmed `DBUS_SESSION_BUS_ADDRESS` and `WAYLAND_DISPLAY` already reach a
  `systemd-run --user` transient unit on this host under niri — item (b) needs only the presence
  guard `claude-refresh.sh` already carries.

### Prior Plan Reference

No prior plan.

### Roadmap Alignment

No `roadmap_path` supplied to this dispatch; no roadmap consultation performed.

## Goals & Non-Goals

**Goals**:
- `claude-refresh.timer` installed and scheduled hourly via home-manager, never reaching a `failed`
  unit state.
- A mako criteria section that makes the `claude-refresh` prompt persistent and actionable.
- Explicit, recorded confirmation that work items (b) and (d) need no code change.

**Non-Goals**:
- Any change to `claude-refresh.sh` itself (PSS accounting, idle tracking, the `systemd-run` prompt
  launch) — that lives in the nvim source store and is out of this task's edit scope.
- A dmenu-style `makoctl menu` launcher — the default action plus right-click dismiss covers the
  Kill/Keep requirement.
- Documentation edits to the `/refresh` docs; installing the timer makes their "hourly cadence"
  claim true rather than requiring a rewrite.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| Service ends up `failed`, degrading the systemd --user session | M | M | No `set -e`; guard every external call; always `exit 0`; `ConditionPathExists` on the script path |
| Click/dismiss round trip unverified (mako was not running during research) | M | H | Phase 3 runs it manually in the real graphical session before the task closes |
| A future `claude-refresh.sh` change adds `--scope`, reintroducing the reaper collision | L | L | Out of edit scope; the reaper's `--type=scope` filter is an independent second defense |

## Implementation Phases

**Dependency Analysis**:

| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1, 2 | -- |
| 2 | 3 | 1, 2 |

Phases within the same wave can execute in parallel.

### Phase 1: claude-refresh Home-Manager Module and Import [COMPLETED]

**Goal**: A new oneshot+timer module exists and is imported by the home configuration.

**Tasks**:
- [x] Create `modules/home/services/claude-refresh.nix` with a header comment stating the unit's
      purpose, the dry-run-only posture, and the failure discipline (every external call guarded,
      script always `exit 0`, so the unit can never end up `failed`).
- [x] `systemd.user.services.claude-refresh`: `Unit.Description`, `Unit.ConditionPathExists =
      "%h/.config/nvim/.claude/scripts/claude-refresh.sh"`, `Service.Type = "oneshot"` (no
      `RemainAfterExit`), `ExecStart` = a `pkgs.writeShellScript` that first runs
      `export PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH"`, echoes a
      `starting`/`done` bracket, invokes the script with `--dry-run` guarded by `|| true`, and ends
      with `exit 0`.
- [x] `systemd.user.timers.claude-refresh`: `OnCalendar = "hourly"`, `RandomizedDelaySec = 300`,
      `Persistent = true`, `Install.WantedBy = [ "timers.target" ]`, plus the standard comment
      explaining why no `Requires = [ "claude-refresh.service" ]` is added (it stop-propagates and
      would silently end the schedule) — copy the wording shape from
      `modules/home/services/claude-session-reaper.nix`.
- [x] Add `./services/claude-refresh.nix` to the `# Service modules` block in
      `modules/home/default.nix`, after `./services/hetzner-watchdog.nix`.
- [x] Match this repo's Nix style: 2-space indent, declare only the module arguments actually
      referenced (`{ config, pkgs, ... }:` here, since both are used), `nixfmt`-clean.

**Timing**: 0.75 hours

**Depends on**: none

**Verification Tier**: interface

**Tier Justification**: `suite_selection_select modules/home/services/claude-refresh.nix
modules/home/default.nix` returns `__FULL_SWEEP__` only (no shell suite covers either path), so the
covering check is the home-manager evaluation of this exact changed-module-plus-its-one-importer
graph via `nix flake check`, together with `bash .claude/scripts/verify-deploy.sh --only-gate 4
/home/benjamin/.dotfiles` (task-reference lint, the one gate that is real in this deploy-consumer
repo per the sentinel sub-case (c) rule).

**Scope Hypothesis**: exactly two files change in this phase, one new and one one-line import
addition; confirm by `git status --short` showing only those two paths before committing, and
re-derive the `# Service modules` block's current last entry at HEAD rather than trusting
`./services/hetzner-watchdog.nix` to still be it.

**Files to modify**:
- `modules/home/services/claude-refresh.nix` - new oneshot service + hourly calendar timer
- `modules/home/default.nix` - one import line in the `# Service modules` block

**Verification**:
- `nix flake check` passes. Measure it at HEAD **before** editing and record the result: if it is
  not clean at the starting commit, the criterion is "no new failure attributable to these two
  paths" rather than an absolute clean pass.
- `nix eval .#homeConfigurations.<user>.config.systemd.user.timers.claude-refresh.Timer.OnCalendar`
  (or the equivalent `home-manager build`) resolves without error and yields `hourly`.
- `bash .claude/scripts/verify-deploy.sh --only-gate 4 /home/benjamin/.dotfiles` passes.

---

### Phase 2: Mako `app-name=claude-refresh` Criteria Section [COMPLETED]

**Goal**: A `claude-refresh` notification never auto-expires and is visually distinct.

**Tasks**:
- [x] In `modules/home/desktop/mako.nix`, add `"app-name=claude-refresh" = { default-timeout = 0;
      border-color = "#bf616a"; };` as a nested attrset inside the existing `settings` block,
      leaving every current global setting (including `default-timeout = 5000`) untouched.
- [x] Add no `on-button-left`/`on-button-right` lines — `invoke-default-action` and `dismiss` are
      already mako's defaults; a comment in the section records why they are deliberately absent.
- [x] Note in a comment that this section exists so the idle Lean LSP Kill/Keep prompt stays on
      screen until acted on, and cite `docs/` or the module header rather than any task number.
- [x] Keep the module's `_:` argument pattern unless a new argument is genuinely referenced.

**Timing**: 0.25 hours

**Depends on**: none

**Verification Tier**: local

**Tier Justification**: `suite_selection_select modules/home/desktop/mako.nix` returns
`__FULL_SWEEP__` only, so no shell suite covers this path; the covering check is the single-module
home-manager evaluation of `services.mako.settings` plus a read of the generated
`~/.config/mako/config`, which is exactly the `local` row's "build or lint of that single module".

**Files to modify**:
- `modules/home/desktop/mako.nix` - new `"app-name=claude-refresh"` criteria section

**Verification**:
- `nix flake check` passes (same baseline-relative phrasing as Phase 1: measure at HEAD first).
- After a switch, `~/.config/mako/config` contains a `[app-name=claude-refresh]` block with
  `default-timeout=0`, positioned **after** all global lines, and the global `default-timeout=5000`
  is unchanged.
- `makoctl reload` reports no parse error (the module's `onChange` hook runs it automatically).

---

### Phase 3: Host Acceptance and Items (b)/(d) Confirmation [COMPLETED WITH EXCLUSIONS]

#### Reasoned Exclusions

| Item | Reason | Evidence |
|------|--------|----------|
| Live interactive notify-send round trip (click prints `default`, dismiss prints nothing) in the real graphical session | This host's currently-active graphical session is GNOME (`gdm-wayland-session`/`gnome-session` on tty2/seat0), not niri; `mako.service` is correctly `inactive (dead)` under it, same as the research round found, because `gnome-shell` already owns `org.freedesktop.Notifications`. Starting `mako.service` to contest that D-Bus name would disrupt the live, actively-in-use desktop session (the user and several concurrent Claude Code agent sessions present) — out of safe scope for an autonomous agent to risk. | `busctl --user status org.freedesktop.Notifications` shows PID 3326 (`gnome-shell`) as owner; `systemctl --user status mako.service` shows `disabled`/`inactive (dead)`; structural equivalent confirmed instead via `nix build .#homeConfigurations.benjamin.activationPackage`'s `hm_makoconfig` derivation `text` attribute, which contains the exact expected generated config (globals unchanged, `[app-name=claude-refresh]` section with `border-color=#bf616a` and `default-timeout=0` after them); recorded via `issue-record.sh` (class `environment-mismatch`, severity `costly`). |

**Goal**: The timer, the service run, and the prompt round trip all behave as the task's ACCEPTANCE
section requires on this host, with no regression to sibling units.

**Tasks**:
- [x] Apply the configuration (`home-manager switch` via this repo's usual switch path) and confirm
      the switch emits no new unit warnings. *(deviation: altered — ran `home-manager switch
      --flake .#benjamin` directly rather than the full `scripts/update.sh` path, which also runs
      `sudo nixos-rebuild switch` system-wide; this task's edits are confined to
      `modules/home/**`, so the standalone home-manager path alone applies and activates them
      without the broader, sudo-gated, harder-to-reverse system rebuild. The switch's
      `reloadSystemd` step reported the user systemd session "degraded", but every named failed
      unit was pre-existing/unrelated — `home-manager-auto-expire.service` and ~190
      landrun-sandboxed `run-p*-i*.service` transients from concurrent sibling sessions — none
      referencing `claude-refresh` or `mako`.)*
- [x] `systemctl --user list-timers --all | grep claude` shows `claude-refresh.timer` alongside
      `claude-session-reaper.timer`.
- [x] `systemctl --user start claude-refresh.service` exits 0; `journalctl --user -u
      claude-refresh.service -n 50` contains the Lean LSP pass report and the `done` bracket; a
      follow-up `systemctl --user is-failed claude-refresh.service` reports `inactive`, never
      `failed`.
- [ ] Run the live prompt round trip in the real graphical session (the check research could not
      execute, because `mako.service` was `inactive (dead)` there): `notify-send -a claude-refresh
      -u critical -t 0 -A default=Kill "test" "click or dismiss"` — confirm it survives well past
      5 s, that clicking prints `default`, and that dismissing prints nothing. *(deviation:
      skipped — this host's currently-active graphical session is GNOME
      (`gdm-wayland-session`/`gnome-session` on tty2/seat0), not niri; `org.freedesktop.Notifications`
      is owned by `gnome-shell` (confirmed via `busctl --user status`), so `mako.service` is
      correctly inactive under this session, same as research found. Starting `mako.service` here
      would contest that D-Bus name against the live, actively-in-use GNOME session (the user and
      several concurrent Claude Code agent sessions present) — too disruptive to risk
      autonomously. Verified structurally instead: `nix build
      .#homeConfigurations.benjamin.activationPackage`'s `hm_makoconfig` derivation `text`
      attribute shows the exact expected generated `~/.config/mako/config` content — globals
      unchanged (`default-timeout=5000` intact) followed by `[app-name=claude-refresh]` with
      `border-color=#bf616a` and `default-timeout=0`. The live interactive click/dismiss round
      trip needs a real niri session and is left for the user to run next time one is active;
      recorded via `issue-record.sh`.)*
- [x] Confirm no regression: `systemctl --user is-active claude-session-reaper.timer` and the
      memory-monitor units are unchanged, and `systemctl --user list-units --type=scope
      'claude-*.scope'` shows the reaper's enumeration surface is untouched.
- [x] Record, in the implementation summary, the confirmed findings for items (b) and (d) — DBus and
      Wayland variables already reach a `systemd-run --user` transient unit on this host, and the
      prompt unit is a `.service` that cannot match `claude-*.scope`, doubly enforced by the
      reaper's `--type=scope` filter — as confirmation, not new work.

**Timing**: 0.75 hours

**Depends on**: 1, 2

**Verification Tier**: full

**Scope Hypothesis**: this phase is expected to change **zero** files — its two declared paths are
contingency-only repair targets, taken only if the acceptance checks fail (a mako section needing an
explicit `on-button-*` or a different selector; a unit definition needing a guard or PATH fix).
Confirm by `git status --short` being empty for both paths at phase close; if either was touched,
re-run that path's own phase verification before closing.

**Files to modify**:
- `modules/home/desktop/mako.nix` - contingency only, if the live round trip shows the criteria
  section does not match or does not persist
- `modules/home/services/claude-refresh.nix` - contingency only, if the manual service start fails
  or reaches a `failed` state

**Verification**:
- In-dispatch obligation under `/orchestrate`: `bash .claude/scripts/verify-touched.sh
  modules/home/desktop/mako.nix modules/home/services/claude-refresh.nix modules/home/default.nix`
  (the scoped touched-path check) plus `nix flake check` over the whole configuration. The complete
  gate set is **deferred to the orchestration close** (`context/contracts/batch-gate-stage.md`), not
  run independently by this phase.
- Every ACCEPTANCE bullet in the task description observed green on this host, including the live
  notify-send round trip.

## Testing & Validation

- [ ] `nix flake check` clean (or no new failure relative to the HEAD baseline measured at
      implementation start).
- [ ] `systemctl --user list-timers` lists `claude-refresh.timer`.
- [ ] A manual `systemctl --user start claude-refresh.service` succeeds and journals the Lean LSP
      pass report; the unit never reaches `failed`.
- [ ] A `notify-send -a claude-refresh` notification persists past 5 s; click prints the default
      action, dismiss prints nothing.
- [ ] `claude-session-reaper` and the memory-monitor units show no regression.
- [ ] `bash .claude/scripts/verify-deploy.sh --only-gate 4 /home/benjamin/.dotfiles` passes.

## Artifacts & Outputs

- `modules/home/services/claude-refresh.nix` (new)
- `modules/home/default.nix` (one import line)
- `modules/home/desktop/mako.nix` (one criteria section)
- `specs/131_install_claude_refresh_timer_and_mako_prompt_rule/summaries/01_claude-refresh-timer-mako-rule-summary.md`

## Rollback/Contingency

All three edits are additive and independently revertible: drop the import line from
`modules/home/default.nix`, delete the new module, and remove the mako criteria section, then switch
again — `systemctl --user list-timers` returning to a `claude-refresh`-free state is the confirmation.
If uncommitted work must be discarded to reach that state, follow
`context/contracts/recovery.md`'s rollback rung for the snapshot-then-rollback invocation shape
(including its out-of-scope override flag) rather than running a bare destructive git command.
