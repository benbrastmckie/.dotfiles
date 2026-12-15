# Implementation Summary: Install claude-refresh Hourly Timer and Mako Prompt Rule

**Completed**: 2026-12-15
**Duration**: ~45 minutes

## Overview

Added an hourly home-manager oneshot+timer pair that runs `claude-refresh.sh --dry-run` against
idle Lean LSP process trees, and a mako `app-name=claude-refresh` criteria section so the
script's eventual Kill/Keep desktop-notification prompt never auto-dismisses. Both changes
applied cleanly via `home-manager switch` on this host, with no regression to
`claude-session-reaper` or the memory-monitor units.

## What Changed

- `modules/home/services/claude-refresh.nix` (new) — `systemd.user.services.claude-refresh`
  (oneshot, `ConditionPathExists` on the nvim-source-store script path, PATH-exporting wrapper,
  `starting`/`done` brackets, every external call guarded, always `exit 0`) and
  `systemd.user.timers.claude-refresh` (`OnCalendar = "hourly"`, `RandomizedDelaySec = 300`,
  `Persistent = true`, no `Requires=` on the timer).
- `modules/home/default.nix` — one import line (`./services/claude-refresh.nix`) in the
  `# Service modules` block, after `./services/hetzner-watchdog.nix`.
- `modules/home/desktop/mako.nix` — added `"app-name=claude-refresh" = { default-timeout = 0;
  border-color = "#bf616a"; };` as a nested `settings` attrset, leaving every global setting
  (including the existing `default-timeout = 5000`) untouched; no `on-button-*` overrides needed,
  since `invoke-default-action`/`dismiss` are already mako's own left/right-click defaults.

## Decisions

- Applied the configuration via `home-manager switch --flake .#benjamin` directly rather than the
  repo's full `scripts/update.sh` path (which also runs `sudo nixos-rebuild switch`
  system-wide) — these edits are confined to `modules/home/**`, so the narrower, non-sudo path
  activates them fully without the broader, harder-to-reverse system rebuild.
- Declined to start `mako.service` to force the live interactive notify-send round trip: this
  host's currently-active graphical session is GNOME (`gdm-wayland-session`/`gnome-session`),
  not niri, and `gnome-shell` already owns `org.freedesktop.Notifications`
  (`busctl --user status` confirmed the owning PID) — contesting that D-Bus name against the
  live, actively-in-use desktop session (the user and several concurrent Claude Code agent
  sessions present) was judged too disruptive to attempt autonomously. Verified the generated
  mako config structurally instead, via the `hm_makoconfig` derivation's `text` attribute in
  `nix build .#homeConfigurations.benjamin.activationPackage`.
- Items (b) (DBus/Wayland reachability for the spawned notification) and (d) (the transient
  prompt unit name never matching `claude-*.scope`) needed no code change, confirming the
  research round's finding: the prompt-launching unit is a `.service`, which cannot match the
  reaper's `claude-*.scope` glob (doubly enforced by the reaper's own `--type=scope` filter), and
  the DBus/Wayland variables question is a property of `claude-refresh.sh`'s own
  `systemd-run --user` invocation, out of this task's edit scope.

## Plan Deviations

- **Phase 3** altered: ran `home-manager switch` standalone instead of the full
  `scripts/update.sh` (sudo `nixos-rebuild switch` + `home-manager switch`) — scope-appropriate
  given the edits are home-manager-only.
- **Phase 3** excluded: the live interactive notify-send round trip (click prints `default`,
  dismiss prints nothing) could not be run because this host's active graphical session is GNOME,
  not niri — see the plan's Phase 3 `#### Reasoned Exclusions` table for the full reasoning and
  evidence. Left for the user to confirm next time a niri session is active.

## Verification

- `nix flake check`: clean (all 4 checks pass — `nixfmt`, `statix`, `deadnix`, `home-eval`) after
  each of Phase 1 and Phase 2's edits.
- `nix eval .#homeConfigurations.benjamin.config.systemd.user.timers.claude-refresh.Timer.OnCalendar`
  → `"hourly"`.
- `bash .claude/scripts/verify-deploy.sh --only-gate 4 /home/benjamin/.dotfiles`: PASS
  (task-reference lint).
- `nix build .#homeConfigurations.benjamin.activationPackage`: succeeds; inspected the
  `hm_makoconfig` derivation's generated config text directly (globals unchanged, correct
  `[app-name=claude-refresh]` section after them).
- Host acceptance: `home-manager switch --flake .#benjamin` applied cleanly (all
  `claude-refresh`/`mako`-unrelated degraded units pre-existing); `systemctl --user list-timers`
  lists `claude-refresh.timer` alongside `claude-session-reaper.timer`; manual
  `systemctl --user start claude-refresh.service` exited 0, journal contains the full Lean LSP
  pass report (`No Lean LSP process trees found` — correct, none idle right now) and the
  `starting`/`done` brackets; `systemctl --user is-failed claude-refresh.service` → `inactive`,
  never `failed`; `claude-session-reaper.timer`, `memory-monitor.service`, and
  `process-memory-tracker.service` all remained `active` with no regression; the live
  `claude-*.scope` enumeration surface showed only real Claude session scopes, confirming the
  prompt unit (a `.service`) can never match it.
- `bash .claude/scripts/verify-touched.sh --task-dir ... modules/home/desktop/mako.nix
  modules/home/services/claude-refresh.nix modules/home/default.nix` (scoped per the batch-gate
  deferral directive): 76 passed, 1 failed (NEW only because no cached baseline exists for this
  suite), 13 skipped. The 1 failure (`test-common-lib.sh`, on its deployed-vs-source-store drift
  check over `.claude/commands/*.md`) is a pre-existing gap wholly unrelated to the three Nix
  paths this phase touched — confirmed by re-running the suite directly and matching it against
  the dispatch's own pre-loaded memory-context finding on this exact suite. The complete gate set
  is deferred to the batch orchestration close, per the dispatch's Batch Gate Deferral directive;
  the three touched paths were recorded OWED in `records/full-sweep-owed.jsonl` (no map/class
  row for any of them under `verify-touched.sh`'s selection data).

## Notes

- No regression to `claude-session-reaper` or memory-monitor units was observed at any point.
- The research round's `gmail-oauth2.nix` precedent reference was already stale (that module was
  deleted from this repo); the never-`failed` idiom was instead modeled on
  `claude-session-reaper.nix` / `hetzner-watchdog.nix`, as the plan directed.

## Impacts

- The `/refresh` documentation's "hourly cadence" claim is now actually true on this host, where
  previously `claude-refresh.timer` was not installed at all.
- A future idle-tree Kill/Keep desktop notification from `claude-refresh.sh` will stay on screen
  indefinitely (under mako) rather than auto-dismissing after 5 s, once a niri/mako session is
  active.

## Follow-ups

- Run the live interactive notify-send round trip (`notify-send -a claude-refresh -u critical -t
  0 -A default=Kill "test" "click or dismiss"`) the next time a niri (not GNOME) session is
  active on this host, to confirm clicking prints the default action and dismissing prints
  nothing under the real mako instance.
- The prompt-launching logic itself (PSS accounting, idle tracking, the `systemd-run` prompt
  launch) lands in the nvim source store's own notification-prompt work, out of this task's edit
  scope; end-to-end acceptance of DBus/Wayland reachability (item (b)) ultimately depends on that
  landing, though a live probe during research already confirmed the variables reach a
  `systemd-run --user` transient unit on this host under niri.

## References

- `specs/131_install_claude_refresh_timer_and_mako_prompt_rule/reports/01_claude-refresh-timer-mako-rule.md`
- `specs/131_install_claude_refresh_timer_and_mako_prompt_rule/plans/01_claude-refresh-timer-mako-rule.md`
- `modules/home/services/claude-refresh.nix`
- `modules/home/default.nix`
- `modules/home/desktop/mako.nix`
