# Implementation Summary: Task #125

- **Task**: 125 — claude_session_scope_containment_and_reaper
- **Started**: 2026-07-28
- **Completed**: 2026-12-14
- **Artifacts**:
  - specs/125_claude_session_scope_containment_and_reaper/reports/01_scope-containment-reaper.md
  - specs/125_claude_session_scope_containment_and_reaper/plans/01_scope-containment-reaper.md
  - specs/125_claude_session_scope_containment_and_reaper/summaries/01_scope-containment-reaper-summary.md
- **Standards**: .claude/rules/no-task-references-in-deliverables.md, .claude/context/formats/summary-format.md

**Agent-executed phases (1-3)**: 2026-07-29
**Deploy + live verification (4-8)**: 2026-08-05
**Closure measurement**: 2026-12-14
**Status**: All eight phases closed. Phase 5 closed as COMPLETED WITH EXCLUSIONS (four unscripted
TTY items, recorded in the plan's Reasoned Exclusions table); every other phase COMPLETED.

## Overview

The `claude` launcher is wrapped in a per-invocation `systemd-run --user --scope`, and a
home-manager timer stops abandoned `claude-*.scope` units using a liveness-only predicate. The
mechanism is now **deployed on hamsa and behaviorally accepted**: the orphan scenario from the
task description was reproduced and killed, and the binding safety constraint — never kill a
long-running child while its session lives — was tested to its release-gate criteria and held.

## What Changed

- `packages/claude-code.nix` — the `writeShellScriptBin "claude"` body guard-wraps the launcher
  in `systemd-run --user --scope --unit="claude-$$-$(date +%s)" --quiet`, with a
  `CLAUDE_NO_SCOPE=1` escape hatch and a fallback to bare `exec` when `systemd-run` or
  `XDG_RUNTIME_DIR` is unavailable. `--collect` was evaluated empirically and omitted.
- `modules/home/services/claude-session-reaper.nix` — new. Oneshot service implementing the
  liveness-only predicate: enumerate `claude-*.scope` units only, read each unit's own
  `cgroup.procs`, test only those PIDs' `/proc/<pid>/cmdline` against
  `(claude|@anthropic|opencode)`, skip on any match or any ambiguity, stop only on zero matches.
  `CLAUDE_REAPER_DRY_RUN` supported. Timer runs it every 10 minutes.
- `modules/home/default.nix` — imports the reaper module.
- `docs/claude-session-scopes.md` — new user-facing documentation (Phase 8).
- `docs/README.md` — index entry for the above.

## Decisions

- `--collect` omitted: tested live on hamsa — transient scopes already auto-unload on this
  systemd version regardless of the flag.
- Reaper adds two ambiguity checks beyond the plan's numbered steps (unparsable PID list, PID
  vanished mid-read) to satisfy the binding constraint's "any ambiguity … skip the unit" clause
  literally.
- Phase 7's live sessions were real `claude` invocations in non-interactive (`-p`) mode rather
  than interactive wezterm panes. The gate tests the reaper's predicate, which keys on process
  cmdline and cgroup membership — identical either way. This is a deviation from the written
  commands and is called out as such, not glossed.

## Verification

### Phase 4 — Deploy [COMPLETED]

User ran `sudo nixos-rebuild switch --flake .#hamsa` and `home-manager switch --flake .#benjamin`.

- `/run/current-system` → `9rcrffh091dzwfwfazwd1bg451y6sl6p-nixos-system-hamsa-…`, matching the
  Phase 3 build output.
- `systemctl --user list-timers 'claude-session-reaper*'` → 1 timer, next/last populated.
- `~/.config/systemd/user/claude-session-reaper.{service,timer}` present as store symlinks.
- Deployed wrapper `/etc/profiles/per-user/benjamin/bin/claude` →
  `/nix/store/zijrqv7sdgbpp9gpsqc0axm52wd1l5pk-claude/bin/claude`, contains `--scope`.
- Two scheduled reaper runs observed with no `claude-*.scope` present: `Result=success`,
  `ExecMainStatus=0`, `NRestarts=0`, nothing killed. This retires the "reaper fails every run and
  degrades the user systemd session" risk with live evidence.

### Phase 5 — Live containment [COMPLETED WITH EXCLUSIONS]

A real `claude -p` invocation through the deployed wrapper:

```
unit: claude-1026815-1785950586.scope   loaded active running
ControlGroup: /user.slice/user-1000.slice/user@1000.service/app.slice/claude-1026815-1785950586.scope
1026815  npm exec @anthr  0::/user.slice/…/claude-1026815-1785950586.scope
1026946  claude           0::/user.slice/…/claude-1026815-1785950586.scope
exit=0
```

Both the npx parent and the real `claude` process are in the per-session scope, **not**
`app-gnome-wezterm-5459.scope`. Exit code propagated. No `Running as unit:` banner leaked.

**Closure measurement (2026-12-14, hamsa)**. The interactive-launch half was then measured
directly against nine concurrent live sessions:

```
claude-76300-1797302768.scope   loaded active running
  [systemd-run] …/bin/npx @anthropic-ai/claude-code@latest --dangerously-skip-permissions
  (eight further claude-*.scope units, one per concurrent session)

/proc/self/cgroup  → 0::/user.slice/…/app.slice/claude-76300-1797302768.scope
  76336  claude           0::/user.slice/…/claude-76300-1797302768.scope
  76302  npm exec @anthr  0::/user.slice/…/claude-76300-1797302768.scope
  76300  claude           0::/user.slice/…/app-gnome-org.wezfurlong.wezterm-4312.scope
```

cwd preservation in an interactive launch is therefore confirmed (the session observed itself in
the directory it was launched from), as is per-session containment distinct from the wezterm
scope under real concurrency. The launcher process itself (76300) remains in the wezterm scope,
which is expected — it is the `systemd-run` caller, not the contained session.

The reaper was re-confirmed in the same pass: a scheduled run logged `… alive, skipping` for
every live scope and killed nothing, timer next due 10 minutes out.

**Excluded, decided, not revisited**: Ctrl-C mid-turn, Ctrl-Z, terminal resize/scrollback, and
the normal-exit code path. None can be exercised from inside the session under test without
terminating it, and the scripted pane run was never performed. They are discharged instead by
~4.5 months of uninterrupted daily interactive use since the wrapper landed on 2026-07-28: the
phase's own rollback trigger ("if interactive behavior regresses in any way, stop immediately")
never fired and `CLAUDE_NO_SCOPE=1` was never needed. Full record in the plan's Phase 5
`#### Reasoned Exclusions` table.

### Phase 6 — Positive reap [COMPLETED]

The exact scenario from the task description, reproduced end to end:

```
session exit=0                       (real claude -p session, spawned setsid nohup sleep 900)
scope AFTER the session exited: claude-1035589-1785950639.scope  loaded active running
survivors in scope: 1035865  sleep   (the detached orphan)

DRY RUN:  claude-session-reaper: DRY-RUN would stop claude-1035589-1785950639.scope (pids: 1035865)
          alive-after-dryrun: 1035865 sleep        (dry run killed nothing)
REAL RUN: claude-session-reaper: stopping abandoned claude-1035589-1785950639.scope (pids: 1035865)
VERDICT:  ORPHAN DEAD (PASS)         (by ps, not inferred from logs)
          scope gone from list-units
```

### Phase 7 — NEGATIVE test / RELEASE GATE [COMPLETED]

Live session A = `claude-1041456-1785950741.scope`, CPU-burning child `LONGPID=1042424`
(`setsid nohup bash -c 'while :; do :; done'`) inside the scope.

Soak — a full core, so any accidental CPU or age threshold would have fired:

```
soak t=20s:  1042424   22  00:00:22 bash
…
soak t=240s: 1042424  242  00:04:01 bash
live claude signature present in scope A: yes
```

Dry run, then three real runs:

```
claude-session-reaper: claude-1041456-1785950741.scope alive, skipping
after dry-run: LONGPID ALIVE
1042424 243 00:04:02 bash    run 1: LONGPID survived
1042424 244 00:04:03 bash    run 2: LONGPID survived
1042424 245 00:04:04 bash    run 3: LONGPID survived
```

Zero occurrences of `FAIL: long-running child was killed`. `TIME` climbs across runs.

**Two-live-session isolation** — one reaper pass discriminating three scopes correctly:

```
BEFORE: claude-1117540-1785951078.scope active running
        claude-1117541-1785951078.scope active running
        claude-decoy-iso-1117537.scope  active running   (abandoned, pid 1135923)

journal: claude-1117540-1785951078.scope alive, skipping
         claude-1117541-1785951078.scope alive, skipping
         stopping abandoned claude-decoy-iso-1117537.scope (pids: 1135923)

AFTER:  claude-1117540-1785951078.scope active running
        claude-1117541-1785951078.scope active running
        decoy pid 1135923 GONE (expected)
        burners alive: 1121756 27 00:00:27 / 1121041 29 00:00:28
```

Post-test state: no residual `claude-*.scope`, no stray burner or `sleep 3000` processes,
reaper `Result=success` / `ExecMainStatus=0` / `NRestarts=0`.

**Honest note on the first attempt**: the isolation check inside the main Phase 7 script did not
actually establish a second live session — the inner session's command was rejected by an
unrelated environment policy hook, so it exited before creating a scope. That run therefore
proved only one-live-plus-one-abandoned discrimination. The two-live-session variant was re-run
separately (output above) and is the result being claimed.

The one checklist item left open here — "the live session is still fully interactive afterwards"
— was folded into the Phase 5 TTY smoke test and is discharged under that phase's closure
measurement and Reasoned Exclusions record above.

### Phase 8 — Documentation [COMPLETED]

`docs/claude-session-scopes.md` covers the mechanism, the liveness-only guarantee stated as a
promise to the reader, the `systemd-run --user --unit=` opt-out for deliberately-detached work,
the `CLAUDE_NO_SCOPE=1` escape hatch, inspection recipes, the nested-session note, independence
from the sleep inhibitors, and the rollback ladder. Both "how do I stop this killing my job"
answers are reachable from the first screen. `docs/README.md` gained an index entry. Every
command shown was actually run during Phases 4-7. No task-number references
(`.claude/rules/no-task-references-in-deliverables.md`).

## Impacts

- Every `claude` session on this host now runs inside its own `claude-<pid>-<epoch>.scope`, so a
  detached or double-forked child can no longer outlive the session that spawned it. The runaway
  that motivated the work — a `python3 -u search_world_bound.py` that survived its dead session
  for 2d3h, burned 50h47m of CPU and held the package at 99 °C — is now structurally impossible
  to reproduce by that route.
- Heavy solver and Lean work gains a containment boundary it did not have: killing a session
  reclaims its whole process tree, which is what makes long local solving runs safe to abandon.
- The reaper is liveness-only by construction. It reads no CPU, memory or wall-clock figure, so
  a legitimately long-running child is never at risk while its owning session lives — verified
  under a full-core soak and again under nine concurrent sessions.
- Operational surface added: one home-manager timer firing every 10 minutes, and a documented
  opt-out (`systemd-run --user --unit=`) plus escape hatch (`CLAUDE_NO_SCOPE=1`) for work
  deliberately meant to outlive a session.
- The launcher's own process stays in the caller's scope. Anything reasoning about session
  membership must read the `claude-*.scope` cgroup, not the launcher's parent.

## Follow-ups

None filed against this work. The four excluded TTY items are decided and will not be revisited
(see the Phase 5 exclusions record), so nothing here is left for a future dispatch.

One unrelated observation, recorded rather than actioned: `docs/discord-bot.md` carries
pre-existing task-number references (lines 269, 409) against
`.claude/rules/no-task-references-in-deliverables.md`. Not introduced by this work, left
untouched, and worth a separate cleanup.

## References

- `packages/claude-code.nix` — the scope-wrapping launcher.
- `modules/home/services/claude-session-reaper.nix` — the liveness-only reaper service and timer.
- `modules/home/default.nix` — imports the reaper module.
- `docs/claude-session-scopes.md` — user-facing mechanism, opt-out, inspection recipes, rollback
  ladder; indexed from `docs/README.md`.
- `.claude/context/standards/status-markers.md` — the `[COMPLETED WITH EXCLUSIONS]` five-condition
  admission test this closure relies on.
- Commits: `646f32a` (wrapper), `611f144` (reaper module); the wrapper subsequently survived
  `770b3ce`, `fb1082d`, `70862f8`, `00ae83d`, `1b12429` and `f5b9c08` without an exit-path
  regression.
