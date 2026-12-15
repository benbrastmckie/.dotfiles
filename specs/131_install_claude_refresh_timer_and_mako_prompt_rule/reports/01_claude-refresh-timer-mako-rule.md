# Research Report: Install claude-refresh Hourly Timer and Mako Prompt Rule

- **Task**: Install claude-refresh hourly timer via home-manager and configure mako so its idle
  Lean LSP tree Kill/Keep prompts are actionable and do not auto-expire.
- **Started**: 2026-12-14T00:00:00Z
- **Completed**: 2026-12-14T00:00:00Z
- **Effort**: Small (one new home-manager module, one `mako.nix` edit, one import line)
- **Dependencies**: None blocking for (a)/(c)/(d); end-to-end acceptance of (b) depends on the
  nvim-side notification-prompt mechanism, which this research re-verified is already landed.
- **Sources/Inputs**:
  - `modules/home/services/claude-session-reaper.nix`, `hetzner-watchdog.nix`, `sapience.nix`
    (oneshot/timer and never-`failed` precedents)
  - `modules/home/desktop/mako.nix`
  - `modules/home/default.nix`
  - `~/.config/nvim/agent-system/extensions/core/scripts/claude-refresh.sh` (source store) and
    `~/.config/nvim/.claude/scripts/claude-refresh.sh` (deployed copy) — diffed, identical
  - `~/.config/nvim/agent-system/extensions/core/systemd/claude-refresh.{service,timer}`
    (generic, non-NixOS unit)
  - nixpkgs `home-manager` flake input, `modules/services/mako.nix` (the actual option
    implementation backing `services.mako.settings`)
  - Live host checks: `systemctl --user list-timers`, `show-environment`, `list-unit-files`,
    `man 5 mako`, a live `systemd-run --user` environment probe
- **Artifacts**: this report
- **Standards**: report-format.md, status-markers.md, artifact-management.md
- **Landing Target**: `kind: code`, `target: modules/home/services/claude-refresh.nix (new),
  modules/home/desktop/mako.nix, modules/home/default.nix` — the plan/implementation phases
  write the module and the mako criteria section directly; no further research obstruction.

## Executive Summary

- All three "FINDINGS ON THIS HOST" claims in the dispatch were re-verified live and still
  hold: `claude-refresh.timer` is absent from `systemctl --user list-timers`; the generic
  `claude-refresh.service` hard-codes `Environment=PATH=/usr/bin:/bin` and `User=%u` (both
  wrong for a home-manager unit); `modules/home/desktop/mako.nix` still sets
  `default-timeout = 5000` with no per-app criteria section.
- Two directly-reusable precedents already exist in this repo: `hetzner-watchdog.nix` already
  solves work item (b)'s DBus-gating problem (`[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]` guard
  around `notify-send`, non-fatal skip otherwise), and the nixpkgs home-manager `mako.nix`
  module's generator always emits every global setting line before any `[section]` block
  regardless of Nix attrset key order — so a new `"app-name=claude-refresh" = { ... };` entry in
  `services.mako.settings` is safe to add with no ordering workaround needed.
  `"criterias"`/`"criteria"` options were removed upstream in favor of `settings`.
- Live probe on this host: `systemctl --user show-environment` already contains
  `DBUS_SESSION_BUS_ADDRESS` and `WAYLAND_DISPLAY`, and a `systemd-run --user --unit=... --
  env | grep ...` test unit inherited both with zero extra plumbing — niri's systemd-user
  session integration already does this. Work item (b)'s dependency is satisfied on this host
  today; the module itself needs no explicit environment-import code, only the same
  `DBUS_SESSION_BUS_ADDRESS`-presence gate `hetzner-watchdog.nix` already uses (defense against
  a future headless/non-graphical systemd --user instance).
- Work item (d) is already true by construction in `claude-refresh.sh` itself (not something
  this task's Nix module needs to add): the script's own comment at the `systemd-run` call site
  states the prompt unit is a `.service` (no `--scope`), named
  `claude-refresh-prompt-<rootpid>-<starttime>`, which never matches `claude-*.scope` — and
  `claude-session-reaper.nix`'s reaper only ever lists `--type=scope` units, so the mismatch is
  double-enforced independent of naming.
- The literal `gmail-oauth2.nix` precedent the dispatch description names was deleted entirely
  from this repo in commit `1b12429` (after being disabled in `5d443a4` when mbsync moved to an
  app password) — its "never end up `failed`" idiom survives unchanged in
  `claude-session-reaper.nix` and `sapience.nix`, which are the modules to model this task's
  module on instead.
- One verification gap: `mako.service` is not currently running in this dispatch's session
  (`systemctl --user status mako.service` shows `inactive (dead)`), so the live
  click-prints-default / dismiss-prints-nothing notify-send round trip called for by work item
  (c) and the task's ACCEPTANCE criteria could not be executed from here and must be confirmed
  manually in the real graphical session during/after implementation.

## Context & Scope

Scope: produce the Nix-side home-manager wiring only — a new oneshot+timer module for
`claude-refresh.sh --dry-run`, a mako criteria section so its notification prompt is actionable
and non-expiring, and confirmation that neither regresses `claude-session-reaper` or the memory
monitor units. The notification-prompt *launching* logic itself (PSS accounting, idle tracking,
the `systemd-run`/`notify-send` call) is out of scope — it already lives in
`claude-refresh.sh` on the nvim side and was independently re-verified present (PSS
`Pss_Anon`/`SwapPss` accounting via `smaps_rollup`, `LEAN_LSP_IDLE_THRESHOLD_MIN=240`,
`LEAN_LSP_MEM_FLOOR_MB`, `lean-trees.json` state file, and the `systemd-run --user --unit=...`
call with `notify-send -a claude-refresh -u critical -t 0 -A default=Kill --wait`).

## Findings

### (a) Home-manager module — `claude-refresh.nix`

- `claude-session-reaper.nix` is the right shape to model on: `systemd.user.services.<name>` as
  `Type = "oneshot"` with `ExecStart = "${script}"` from a `pkgs.writeShellScript`, no
  `RemainAfterExit`, and a sibling `systemd.user.timers.<name>` with `Install.WantedBy =
  [ "timers.target" ]` and a comment explaining why no `Requires =
  [ "<name>.service" ]` is added (it stop-propagates and would silently kill the schedule).
  `sapience.nix` documents the same oneshot+timer+PATH-export shape and explicitly calls out
  "every external call guarded so a transient ... failure cannot leave the unit `failed`".
- `hetzner-watchdog.nix` additionally shows the `ConditionPathExists` pattern already used by
  the generic `claude-refresh.service` for the exact same purpose (skip cleanly, never fail,
  when the target script/secret is absent) — `Unit.ConditionPathExists` is re-evaluated on every
  start, so it recovers automatically once the path appears.
- PATH requirement: the script invokes `jq`, `awk`/`gawk`, `dbus-send`, `free`, `kill`,
  `notify-send`, `ps`, `systemd-run`, `timeout` (grepped from
  `~/.config/nvim/agent-system/extensions/core/scripts/claude-refresh.sh`). On this host, `jq`
  and `notify-send` resolve under `~/.nix-profile/bin`; the rest resolve under
  `/run/current-system/sw/bin`. `claude-session-reaper.nix`'s existing export —
  `export PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH"` — already
  covers exactly this split and is the pattern to reuse verbatim (`config.home.profileDirectory`
  resolves to the home-manager profile directory, i.e. `~/.nix-profile` on this host).
- `ExecStart` target: the dispatch's cited path, `%h/.config/nvim/.claude/scripts/claude-refresh.sh
  --dry-run`, was confirmed live — this deployed copy is byte-identical (`diff -q` empty) to the
  source-store script at `~/.config/nvim/agent-system/extensions/core/scripts/claude-refresh.sh`
  and was modified the same day as this research, so it is not stale. Guard it the same way the
  generic unit already does, via `ConditionPathExists` on that same literal path.
- The `gmail-oauth2.nix` module the dispatch cites as the "never-`failed`" precedent no longer
  exists: `git log --diff-filter=D -- modules/home/services/gmail-oauth2.nix` shows it deleted in
  `1b12429` ("home: delete the dead gmail-oauth2 module and refresh script"), after being
  disabled in `5d443a4` once mbsync moved to an app password. The idiom itself is intact and
  live in `claude-session-reaper.nix`/`sapience.nix`/`hetzner-watchdog.nix`; cite one of those
  three going forward rather than the removed module.
- Import line: `modules/home/default.nix`'s `# Service modules` block lists every
  `./services/*.nix` module currently in `modules/home/services/`; the new module's import line
  belongs there, alongside `./services/hetzner-watchdog.nix` (last entry in that block today).

### (b) Graphical-session DBus/Wayland reachability for the transient prompt unit

- Live probe, this host, this session: `systemctl --user show-environment` already contains
  `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus` and `WAYLAND_DISPLAY=wayland-0`.
- Live probe, this host, this session: `systemd-run --user --unit=claude-refresh-research-probe
  --collect -- bash -c 'env | grep -E "DBUS_SESSION_BUS_ADDRESS|WAYLAND_DISPLAY"'` printed both
  variables from inside the spawned transient unit, with no explicit import step taken by this
  research dispatch. This confirms a `systemd-run --user` transient unit inherits the systemd
  --user manager's own environment by default, and that environment already carries both
  variables under niri on this host (`services.niri.enable = true` in
  `modules/system/desktop.nix`, GDM session). No `modules/system/power.nix`/niri-config grep
  turned up an explicit `import-environment`/`dbus-update-activation-environment` call in this
  repo, so the propagation is niri's/GDM's own session-startup behavior, not something this
  repo's Nix currently wires — and it does not need to, since the live probe above shows it
  already works.
- Because this is already true, work item (b) needs no module code beyond defense against the
  case where it *isn't* true (a headless `systemd --user` instance, or a future session type
  that doesn't import these vars) — exactly the guard `hetzner-watchdog.nix` already uses around
  its own `notify-send` call: `if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then notify-send ...;
  else echo "... no DBus session bus, skipping notification ..." >&2; fi`. The claude-refresh
  oneshot service itself never calls `notify-send` directly — that only happens inside the
  detached `claude-refresh-prompt-*` unit that `claude-refresh.sh` spawns via `systemd-run`, and
  that script already gates on a `have_dbus_session` check (`claude-refresh.sh:1500`) before
  attempting the prompt at all. No change to the script is proposed or needed here; this is
  purely the "verify, don't assume" item (b) asked for.

### (c) Mako criteria section — `app-name=claude-refresh`

- `services.mako.settings` is `attrsOf (oneOf [iniAtom (attrsOf iniAtom)])` — a nested attrset
  value becomes a `[section-name]` block (confirmed by reading
  `modules/services/mako.nix` in the home-manager flake input, not merely inferred from option
  docs). The option's own example shows exactly this shape: `"actionable=true" = { anchor =
  "top-left"; };`. The removed `services.mako.criterias`/`criteria` options point users at
  `settings` for this same purpose, confirming there is no other supported mechanism.
- Ordering is NOT a hazard here: `generateConfig` in that module computes `globalSettings`
  (non-attrset values) and `sectionSettings` (attrset values) via `lib.filterAttrs`, and always
  concatenates `globalLines` before `sectionLines` in the generated file — independent of the
  Nix attrset's own (alphabetical) key order. A new `"app-name=claude-refresh" = { ... };`
  entry therefore cannot accidentally reorder ahead of the existing global keys
  (`background-color`, `default-timeout`, etc.) in the emitted `~/.config/mako/config`.
- `on-button-left` defaults to `invoke-default-action` and `on-button-right` defaults to
  `dismiss` per `man 5 mako` on this host — the dispatch's "keeping left-click =
  invoke-default-action and right-click = dismiss" is mako's own unmodified default; the
  criteria section needs no `on-button-*` lines unless a later change wants to deviate from
  mako's defaults.
- The home-manager mako module writes `xdg.configFile."mako/config"` with an `onChange` hook
  that runs `makoctl reload || true` automatically — a `home-manager switch` picking up the new
  criteria section reloads mako without a manual step.
- `claude-refresh.sh` already calls `notify-send -a claude-refresh -u critical -t 0 -A
  default=Kill --wait ...` (confirmed at `claude-refresh.sh:1544`), so `app-name=claude-refresh`
  is exactly the right selector value for the new `services.mako.settings."app-name=claude-refresh"`
  section; no script-side change is implied.
- **Verification gap**: `mako.service` is reported `inactive (dead)` by `systemctl --user
  status` in this research dispatch's session, and `pgrep -a mako` found no running process, so
  a live `notify-send`/`makoctl` round trip (confirming the action name prints on click and
  nothing prints on dismiss, and that the notification survives past 5 s under the new
  criteria) could not be executed here. The one `notify-send -a claude-refresh ... --wait`
  attempted in this session produced no output and the backgrounded process had to be killed
  (exit 144), consistent with no mako daemon being reachable right now. This check is explicit
  in the task's own ACCEPTANCE criteria and should be run manually, in the real graphical
  session, once the module and mako edit are applied.

### (d) Prompt unit never matches `claude-*.scope`

- Already true by construction in `claude-refresh.sh`, not something this Nix task needs to add:
  the `systemd-run` call site (`claude-refresh.sh:1537-1543`) carries its own comment stating the
  unit name (`claude-refresh-prompt-<rootpid>-<starttime>`) is a `.service`, never a `.scope`
  (no `--scope` flag is passed to `systemd-run`), so it cannot match the glob `claude-*.scope`.
- Independently double-enforced on the reaper side: `claude-session-reaper.nix`'s script only
  ever runs `systemctl --user list-units --type=scope --all --no-legend --plain 'claude-*.scope'`
  — a `.service` unit is excluded by the `--type=scope` filter regardless of its name.
- No action item for this task beyond citing this as confirmed; nothing to change.

## Decisions

- Model the new module on `claude-session-reaper.nix` (oneshot + timer + exported PATH), not on
  the deleted `gmail-oauth2.nix`, since the latter no longer exists in this repository.
- Reuse `config.home.profileDirectory` + `/run/current-system/sw/bin` for `PATH`, matching the
  exact binaries (`jq`, `awk`, `dbus-send`, `free`, `notify-send`, `ps`, `systemd-run`,
  `timeout`) `claude-refresh.sh` actually invokes.
- Add the mako criteria section as a nested attrset under `services.mako.settings` (the only
  supported mechanism; `criterias`/`criteria` are removed upstream), not via `extraConfig`,
  since `extraConfig`'s own doc comment reserves it for cases needing explicit line ordering,
  which this does not.
- Do not add any `have_dbus_session`/environment-import code inside the new module's script
  itself for item (b) beyond mirroring `hetzner-watchdog.nix`'s `DBUS_SESSION_BUS_ADDRESS`
  presence guard — the live probe shows the variable is already present in the systemd --user
  environment the oneshot/timer and any `systemd-run`-spawned child inherit from it.

## Recommendations

1. Create `modules/home/services/claude-refresh.nix`: oneshot service (`Type = "oneshot"`, no
   `RemainAfterExit`) with `Unit.ConditionPathExists =
   "%h/.config/nvim/.claude/scripts/claude-refresh.sh"`, `ExecStart` running that script with
   `--dry-run` from a `pkgs.writeShellScript` that exports
   `PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH"` first; a
   sibling timer with `OnCalendar = "hourly"`, `RandomizedDelaySec = 300`, `Persistent = true`,
   `Install.WantedBy = [ "timers.target" ]`, and the standard no-`Requires=` comment.
2. Import the new module from `modules/home/default.nix`'s service-modules block (next to
   `./services/hetzner-watchdog.nix`).
3. In `modules/home/desktop/mako.nix`, add
   `settings."app-name=claude-refresh" = { default-timeout = 0; /* optional: border-color =
   "#bf616a"; */ };` alongside the existing top-level settings — no `on-button-*` overrides
   needed since mako's left-click/right-click defaults already match the requirement.
4. After implementation, run the host-side acceptance checks from the task description by hand
   in the real graphical session (`home-manager switch`; `systemctl --user list-timers`;
   `systemctl --user start claude-refresh.service` and inspect the journal for the Lean LSP pass
   report; a real `notify-send -a claude-refresh -A default=Kill` round trip observing the
   printed action on click and silence on dismiss) — this could not be executed from the
   research dispatch's own session because `mako.service` was not running there.
5. No code change is needed for work items (b) or (d); carry the findings above into the plan as
   confirmation rather than as new work.

## Risks & Mitigations

- **Risk**: a future change to `claude-refresh.sh`'s `systemd-run` call adds `--scope` or
  renames the prompt unit to something matching `claude-*.scope`, silently reintroducing the
  reaper collision item (d) rules out today. **Mitigation**: this is owned by the nvim-side
  script, out of this task's edit scope; the `claude-session-reaper.nix` reaper's `--type=scope`
  filter is an independent second line of defense regardless.
- **Risk**: on a session type where `DBUS_SESSION_BUS_ADDRESS`/`WAYLAND_DISPLAY` are not
  imported into the systemd --user manager's environment (unlike this host today), the prompt
  would silently never show. **Mitigation**: `claude-refresh.sh` already logs
  `"no DBus session bus available -- prompt path is log-only, never a kill"` in that case
  (`claude-refresh.sh:1501`) rather than failing; this is a silent-degrade, not a crash, and is
  unchanged by this task.
- **Risk**: the mako round-trip verification gap above (mako not running in this dispatch's
  session) means the ACCEPTANCE criterion "click prints the default action, dismiss prints
  nothing" is unverified by this research round. **Mitigation**: flagged explicitly above and
  via `issue-record.sh`; the implementation/verification phase must run it manually in the real
  session before the task is marked complete.

## Appendix

- `git log --oneline --all -- modules/home/services/gmail-oauth2.nix`:
  `1b12429 home: delete the dead gmail-oauth2 module and refresh script`,
  `5d443a4 disable obsolete gmail-oauth2-refresh unit (mbsync now on app password)`.
- Live checks run this session: `systemctl --user list-timers --all | grep -i claude`,
  `systemctl --user show-environment | grep -iE 'DBUS_SESSION_BUS_ADDRESS|WAYLAND_DISPLAY|XDG_RUNTIME_DIR'`,
  `systemctl --user list-unit-files | grep -i claude`, `systemctl --user status mako.service`,
  `man 5 mako` (`on-button-left`/`on-button-right`/`default-timeout` sections),
  `diff -q ~/.config/nvim/.claude/scripts/claude-refresh.sh
  ~/.config/nvim/agent-system/extensions/core/scripts/claude-refresh.sh` (empty — identical).
- home-manager flake input evaluated via `nix eval --impure --expr
  '(builtins.getFlake "github:nix-community/home-manager").outPath'`, commit
  `e07373d2912055ee814b53067971ab098ac153d6`; module read at
  `modules/services/mako.nix` under that store path.
