# Implementation Plan: Drop the local KO store and the local index

- **Task**: 151 - Drop the sf1-local-store service and run sf1-dev with no local KO store and no local index
- **Status**: [IMPLEMENTING]
- **Effort**: 4 hours
- **Dependencies**: None
- **Research Inputs**:
  - specs/151_sf1_local_store_missing_changes_endpoint/reports/01_seed-local-store-findings.md
  - specs/151_sf1_local_store_missing_changes_endpoint/reports/02_two-switches-live-state-verification.md
- **Artifacts**: plans/02_drop-local-store-and-index.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false

## Overview

`sf1-dev` is to run with no local KO store and no local index. Two independent switches control
that — `SF1_LOCAL_STORE_URL` (already defaulted to `off` and already live) and `SF1_LOCAL_INDEX`
(not yet set anywhere) — after which the `sf1-local-store` and `sf1-embed-models` systemd user
units, the embed-venv `home.file` entry, and the module that declares them come out, along with
the two orphaned `local_index.py --serve` processes that no unit supervises. Done means: the
built `sf1-dev` wrapper exports both switches `off`, no `sf1-local-store` unit exists, no
`local_index.py --serve` process survives, `nix flake check` passes, and
`docs/sf1-dev-memory.md` describes the arrangement that actually exists.

### Research Integration

Round 2's report is this plan's primary input and it changed three things the seed round and the
task description had assumed:

- The store-URL half of the work is **already live**, not merely committed: home-manager
  generation 300 picked up commit `11d5a67`, and the live `~/.nix-profile/bin/sf1-dev` carries
  both `SF1_LOCAL_STORE_URL` and `SF1_BRIEF` defaults. Only the `SF1_LOCAL_INDEX` half remains.
- The concrete index-spawn trigger for a `sf1-dev` session is
  `sf1-v2/sapience-mcp/sapience_pick.py`'s direct `_li.ensure_started()` call on the MCP
  memory-search path, **not** `bin/sf1.ts`'s `startLocalIndex()` helper, which is gated on
  `SF1_PROFILE_APPLIED === "daily"` and never fires for a dev-profile launch. Consequence:
  `sf1-dev doctor` cannot prove the index stays down, because doctor never reaches that path.
- Two files the task description's 5-step list does not name reference the units being removed:
  `home.nix`'s `services.sf1-local-memory.enable` stanza and `docs/sf1-dev-memory.md`. This plan
  adds a third, fourth and fifth: `modules/home/default.nix`'s import of the module file, and the
  header comments in `packages/sf1-engine-python.nix`, `packages/sf1-embed-python.nix`,
  `overlays/unstable-packages.nix` and `packages/sf1-dev.nix` that cite it.

The 4 KOs in the store were inspected in round 2 and need no export: all four are provisioning
facts about this arrangement already recorded, in more detail, in this repository's own code
comments and `docs/sf1-dev-memory.md`.

### Premise Re-Validation (measured at plan time, 2026-12-05)

Every figure below was re-measured in this dispatch rather than carried from the dispatch
description or from either report.

| Claim | Plan-time measurement | Verdict |
|-------|----------------------|---------|
| Starting commit | `git rev-parse --short HEAD` -> `dd2eb8a`; working tree dirty only in `specs/TODO.md`, `specs/state.json` | recorded |
| `nix flake check` baseline | `all checks passed!`, exit 0 | GREEN at `dd2eb8a` |
| Live wrapper carries the store switch | `grep -c 'SF1_LOCAL_STORE_URL\|SF1_BRIEF' ~/.nix-profile/bin/sf1-dev` -> 2 | confirms round 2; dispatch's "NOT live" sub-claim is STALE |
| Live wrapper carries the index switch | `grep SF1_LOCAL_INDEX ~/.nix-profile/bin/sf1-dev` -> no match; absent from `packages/sf1-dev.nix` too | confirmed absent, work remains |
| Two `local_index.py --serve` processes | PIDs 2106602, 2106703 still live, `etime` 02:07:43 (~128 min, up from round 2's ~112 min) | CONFIRMED, stronger |
| Index-server resident memory | `rss` 41340 KiB and 37740 KiB (~40 MiB / ~37 MiB) | **MATERIALLY LOWER** than round 2's 212180/180332 KiB |
| Store unit resident memory | `MemoryCurrent=95735808` (~91 MiB), `MemoryPeak=718340096` (~685 MiB) | current snapshot far below the description's "520-700 MB"; the peak matches |
| The per-minute 404 | `journalctl --user -u sf1-local-store --since -10min \| grep -c changes` -> 20 (2/min) | CONFIRMED at exactly 2 per minute, one per live index server |
| `sf1-local-store` unit | `systemctl --user is-active` -> `active` | confirmed |
| Leftover on-disk footprint | `local-index` 64K, `embed-models` 79M, `embed-venv` 12K, `ko-memory.db` 200K | **~79 MB total, not hundreds** |

Two consequences the implementer must carry forward rather than re-deriving:

1. **The description's "roughly 900 MB of resident processes" is a peak-time figure, not a
   current one.** Right now the three processes together hold ~168 MiB (91 + 40 + 37). The
   ~900 MB-to-1 GB figure is reachable — the store's own recorded peak alone is ~685 MiB — but a
   post-change memory comparison taken against the current snapshot will show a ~168 MiB
   reclaim, not ~900 MB, and that is not a failure of the change.
2. **The `nix flake check` baseline is green, so every verification criterion in this plan is
   phrased absolutely rather than baseline-relative.** One caveat: the plan-time run printed
   `running 0 flake checks...`, meaning the check derivations were already realized in the store.
   The post-edit runs will do real work, so a post-edit run that is markedly slower than the
   baseline run is expected, not a symptom.

### Prior Plan Reference

No prior plan. Effort calibration is taken instead from the most recent completed work in this
same area (`specs/150_provision_sf1_dev_local_memory/`), whose phases each landed at roughly one
hour including a `home-manager switch`, and whose summary records that a `switch` plus unit
verification is the dominant per-phase cost.

### Roadmap Alignment

No `roadmap_path` was provided in this dispatch and no ROADMAP.md was consulted.

## Goals & Non-Goals

**Goals**:
- `packages/sf1-dev.nix` exports `SF1_LOCAL_INDEX` defaulting to `off`, overridable by an
  explicit value, with the header comment's override list naming it.
- No `local_index.py --serve` process runs, and none respawns from the launch path that actually
  spawns it (`sapience_pick.py`'s `ensure_started()`).
- The `sf1-local-store` and `sf1-embed-models` units and the embed-venv `home.file` entry are
  gone from the configuration and from the live generation.
- `nix flake check` passes, and the `home-manager switch` that applies the removal succeeds.
- `docs/sf1-dev-memory.md` and every in-repo comment describe the arrangement that exists.

**Non-Goals**:
- Any change inside the sf1-engine checkout. The engine guard, `doctor`'s engine-python check,
  the startup banner and the TUI footer belong to that repository and are tracked there as the
  engram route-contract work.
- Upgrading engram, or obtaining the 6.7.6 wheel. The drop-versus-upgrade decision is settled in
  the seed report and is not reopened here.
- Deleting `packages/sf1-engine-python.nix` or its overlay registration: `SF1_ENGINE_PY` still
  needs it.
- Deleting the leftover on-disk directories or the KO database. That is a user-gated step
  (see Decisions below), recorded for the user to run, not performed by implementation.
- Restoring semantic search. Search is already keyword-only, and stays so.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| The index servers are killed before the `SF1_LOCAL_INDEX=off` switch is live, and the next memory-search call respawns them | M | H if ordered wrong | Phase 2 depends on Phase 1; the kill happens only after the built wrapper is verified to carry the export |
| The store unit is removed while the index servers still poll it, turning a 404 log into a connection-refused log | L | M | Phase 3 depends on Phase 2, so the pollers are already gone |
| `sf1-dev doctor` is mistaken for proof the index stays down | M | M | Phase 2's criteria use a direct `disabled()` probe and process-absence checks; doctor is explicitly not accepted as evidence for the index half |
| An interactive TUI launch cannot be driven from an agent dispatch, so the one end-to-end confirmation stays unperformed | M | H (structural) | Phase 5 records it as a user-run confirmation with the exact commands and the exact expected output; no phase claims it was performed |
| Removing the module leaves `home.nix` setting an option that no longer exists, failing evaluation | H | M | Phase 3 edits `home.nix`, `modules/home/default.nix` and the module in the same phase, with `nix flake check` as the phase's own gate |
| `SF1_ENGINE_PY` breaks when the module's `.override { inherit (cfg) checkout; }` wiring is deleted | H | L | Verified at plan time: `packages/sf1-dev.nix` takes `sf1-engine-python` as a plain `callPackage` argument resolved from `overlays/unstable-packages.nix`, which calls the package with no override. The module's override fed only the store unit's `ExecStart` |
| A comment in a `.nix` header is mistaken for a real export by a grep-based wrapper check | L | M | Phase 1's criterion greps the built wrapper (`writeShellApplication` output contains only the `text` attribute, never the Nix header comments) for the literal `export SF1_LOCAL_INDEX=`, not for the bare variable name |

## Decisions

1. **Delete `modules/home/services/sf1-local-memory.nix` outright rather than trim it to zero
   units.** Round 2 left this open. The module's entire content is the two systemd units, the
   embed-venv `home.file` entry, the `embedModels`/`embedAllowPatterns`/`embedModelsFetchScript`
   let-bindings that feed the oneshot, and four options (`enable`, `checkout`, `port`,
   `embedHome`) whose only consumers are those units. Measured at plan time: the single
   `pkgs.sf1-engine-python.override { inherit (cfg) checkout; }` call site feeds the store unit's
   `ExecStart` and nothing else, while `packages/sf1-dev.nix` resolves `sf1-engine-python` through
   `overlays/unstable-packages.nix`'s plain `final.callPackage ../packages/sf1-engine-python.nix
   { }`. Deleting the module therefore cannot affect `SF1_ENGINE_PY`, and trimming it would leave
   four options and a `port` default that nothing reads.
2. **Keep `packages/sf1-embed-python.nix` and its overlay registration, with their comments
   reworded.** The torch-free embedder environment stays buildable for any future
   re-provisioning, at zero runtime cost once nothing references it; `deadnix` reports unused
   `let`/function bindings, not an unconsumed attribute in an overlay's output set, so this
   leaves `nix flake check` green. Deleting it is a separable cleanup, not part of turning the
   store off.
3. **The index-off behavior is verified by a direct spawn-gate probe plus process absence, not by
   an interactive launch.** An agent dispatch cannot drive the OpenCode TUI, and `doctor` never
   reaches the spawn path. The mechanical substitute is decisive about the gate itself:
   `disabled()` reads `SF1_LOCAL_INDEX` and nothing else, so evaluating it under the built
   wrapper's own environment settles whether a pick call could spawn a server. The end-to-end
   interactive launch is recorded for the user in Phase 5.
4. **The leftover on-disk directories and the KO database are not deleted by implementation.**
   They total ~79 MB (`embed-models` 79M, `local-index` 64K, `embed-venv` 12K, `ko-memory.db`
   200K), so the reclaim is small and reversing a deletion means a multi-hundred-megabyte
   re-download. Phase 5 records the exact commands for the user to run instead. This is carried
   on this dispatch's `.return-meta.json` as a non-blocking `user_decision`.

## Implementation Phases

**Dependency Analysis**:
| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1 | -- |
| 2 | 2 | 1 |
| 3 | 3 | 2 |
| 4 | 4 | 3 |
| 5 | 5 | 4 |

Phases within the same wave can execute in parallel. This plan is fully sequential: each phase's
verification depends on the previous phase's switch already being live on this host.

---

### Phase 1: Default SF1_LOCAL_INDEX to off in the sf1-dev wrapper [COMPLETED]

**Goal**: The built and switched `sf1-dev` wrapper exports `SF1_LOCAL_INDEX="${SF1_LOCAL_INDEX:-off}"`,
so nothing downstream falls through to `bin/sf1.ts`'s own `"on"` default.

**Tasks**:
- [x] In `packages/sf1-dev.nix`, add `export SF1_LOCAL_INDEX="''${SF1_LOCAL_INDEX:-off}"`
      immediately after the existing `SF1_LOCAL_STORE_URL` export, keeping the same
      `''${VAR:-default}` escaping the neighbouring lines use. *(completed)*
- [x] Add `SF1_LOCAL_INDEX` to the header comment's `Overrides (all optional)` list, alongside
      `SF1_LOCAL_STORE_URL` and `SF1_BRIEF`. *(completed)*
- [x] Extend the header's existing `SF1_LOCAL_STORE_URL` paragraph (or add one beside it) stating
      why the index is off independently of the store: the index server's spawn gate reads only
      `SF1_LOCAL_INDEX`, and the MCP memory-search path calls `ensure_started()` directly, so an
      unset value would spawn a server that polls a store that is off. *(completed — added as a
      separate paragraph rather than extending the existing one, for readability)*
- [x] Run `nix flake check` and confirm it passes (nixfmt/statix/deadnix cover the edited file).
      *(completed — `all checks passed!`)*
- [x] Run `home-manager switch --flake .#benjamin`. *(completed — succeeded, exit 0)*
- [x] Confirm the live wrapper carries the export:
      `grep -n 'export SF1_LOCAL_INDEX=' "$(readlink -f ~/.nix-profile/bin/sf1-dev)"` returns
      exactly one line. *(completed — line 29, exactly one match)*
- [x] Run `sf1-dev doctor` and confirm `local KO store: off` and `embedder + index: not used`
      with no `MEMORY DEGRADED` line — recorded as a no-regression check on the store half, NOT
      as evidence about the index half. *(completed — both lines present, 0 occurrences of
      `MEMORY DEGRADED`)*

**Timing**: 1 hour (the `switch` dominates)

**Depends on**: none

**Verification Tier**: local

**Commit Mode**: per-substep

**Tier Justification**: `nix flake check` is this repository's authoritative gate (per
`.claude/rules/nix.md`) and its `nixfmt`/`statix`/`deadnix`/`shellcheck` checks cover the single
edited file; `bash .claude/scripts/lib/suite-selection-lib.sh`'s `suite_selection_select` returns
`__FULL_SWEEP__` for this path, so no shell suite covers it and none is claimed.

**Files to modify**:
- `packages/sf1-dev.nix` - add the `SF1_LOCAL_INDEX` export and name it in the header's override list

**Verification**:
- `nix flake check` exits 0 and prints `all checks passed!`.
- `home-manager switch --flake .#benjamin` succeeds.
- `grep -c 'export SF1_LOCAL_INDEX=' "$(readlink -f ~/.nix-profile/bin/sf1-dev)"` is `1`.
- `sf1-dev doctor` prints `local KO store: off` and contains no `MEMORY DEGRADED`.

---

### Phase 2: Prove the spawn gate is closed and clear the orphaned index servers [COMPLETED]

**Goal**: No `local_index.py --serve` process runs, and the gate that would respawn one is
demonstrably closed under the wrapper's own environment.

**Tasks**:
- [x] Re-identify the live index servers by command line and lock file rather than by the PIDs
      recorded in this plan (they will have changed):
      `ps -eo pid,etime,rss,args | grep '[l]ocal_index.py'`, cross-checked against
      `ls ~/.sapience/sf1/local-index/*/server.lock`. *(completed — PIDs 2106602/2106703,
      matching the two lock files `all-MiniLM-L6-v2` and `bge-small-en-v1.5`; the third
      provisioned model, `ms-marco-MiniLM-L-6-v2`, had no live server and no lock file, matching
      the Scope Hypothesis's "ceiling, not a contradiction" note)*
- [x] Probe the spawn gate directly, under `SF1_LOCAL_INDEX=off`: run the engine python with
      `-I`, inserting `$HOME/Projects/Sapience/sf1-engine/sf1-v2/sapience-mcp` on `sys.path`,
      import `local_index` and print `local_index.disabled()`. Expect `True`. Then repeat with
      `SF1_LOCAL_INDEX=on` and expect `False`, so the probe is shown to discriminate rather than
      returning `True` for an unrelated reason (an import failure, a stale module). *(completed
      with a correction: `disabled()` returns a reason STRING, not a literal boolean —
      `'SF1_LOCAL_INDEX is not on'` under `=off`, `''` under `=on`. `bool(disabled())` is `True`
      under `=off` and `False` under `=on`, which is the discrimination the plan actually needs;
      recorded here rather than silently reporting literal `True`/`False` that the function
      never returns)*
- [x] Kill the identified processes once (`kill <pid>`, escalating to `kill -9` only if a process
      survives 10 seconds), then confirm `ps -eo args | grep -c '[l]ocal_index.py'` is `0`.
      *(completed — both exited on plain `kill`/SIGTERM within 3 s; no `kill -9` needed)*
- [x] Confirm the per-minute 404 stops: wait past two minute boundaries, then
      `journalctl --user -u sf1-local-store --since "-2 min" | grep -c changes` is `0`, and no
      `~/.sapience/sf1/local-index/*/index.log` has gained a new `refresh failed` line (compare
      each file's last line timestamp before and after the kill). *(completed — journal count
      was 4 in the 2 min before the kill, 0 in the 2 min after a 125 s wait; both index.log
      files' last line stayed at `19:36:43`, unchanged)*
- [x] Run `sf1-dev doctor` once more and re-confirm `ps -eo args | grep -c '[l]ocal_index.py'`
      is still `0` — a weak check (doctor does not reach the pick path) recorded as such.
      *(completed — doctor ran clean, process count stayed `0` afterward)*

**Timing**: 0.5 hours

**Depends on**: 1

**Verification Tier**: local

**Tier Justification**: this phase edits no file, so the covering check is the phase's own
process- and journal-state assertions (`ps -eo args | grep -c '[l]ocal_index.py'` is `0`, and
the `disabled()` probe returning `True`/`False` under the two switch values); the
`suite_selection_select` sentinel case does not arise because there are no touched paths.

**Scope Hypothesis**: exactly two `local_index.py --serve` processes are live and must be killed,
one per embedding model with a `server.lock`, with the third provisioned model (`ms-marco-MiniLM-L-6-v2`)
having no live server. Confirm at implementation time with the `ps`/`server.lock` cross-check in
the first task above; "one per model" is a ceiling the running count can fall short of, so treat
a count of one or three as a measurement to record, not a contradiction.

**Files to modify**:
- none planned (process and journal state only; no repository file changes)

**Verification**:
- The `disabled()` probe prints `True` under `SF1_LOCAL_INDEX=off` and `False` under
  `SF1_LOCAL_INDEX=on`.
- `ps -eo args | grep -c '[l]ocal_index.py'` is `0` after the kill and stays `0` across a
  subsequent `sf1-dev doctor` run.
- `journalctl --user -u sf1-local-store --since "-2 min" | grep -c changes` is `0`.

---

### Phase 3: Remove the units, the module, and every reference to it [COMPLETED]

**Goal**: The configuration declares no `sf1-local-store` unit, no `sf1-embed-models` unit and no
embed-venv `home.file` entry, and no file in the repository names the deleted module.

**Tasks**:
- [x] Delete `modules/home/services/sf1-local-memory.nix` (`git rm`). *(completed)*
- [x] Remove `./services/sf1-local-memory.nix` from `modules/home/default.nix`'s import list.
      *(completed)*
- [x] Remove the `services.sf1-local-memory = { enable = true; };` stanza from `home.nix`,
      together with its preceding explanatory comment block. *(completed)*
- [x] Reword `packages/sf1-engine-python.nix`'s header sentence that names the module's
      `sf1-local-store` unit as a consumer, so it describes its one remaining consumer: the lab
      engine python `packages/sf1-dev.nix` exports as `SF1_ENGINE_PY`. *(completed)*
- [x] Reword `packages/sf1-embed-python.nix`'s header sentence that names the module's
      model-download oneshot, so it describes the environment on its own terms (a torch-free
      embedder environment, available for provisioning an embedder, with no current consumer).
      *(completed)*
- [x] Reword `overlays/unstable-packages.nix`'s trailing comment on the `sf1-engine-python`
      registration, which cites the deleted module. *(completed — reworded both the
      `sf1-engine-python` and `sf1-embed-python` registration comments, since both cited the
      deleted module)*
- [x] Reword `packages/sf1-dev.nix`'s header note that offers the module's `checkout` option as
      an alternative way to point the engine environment at a moved checkout; a rebuild of
      `sf1-engine-python` is now the only route. *(completed)*
- [x] Confirm no reference survives:
      `grep -rn 'sf1-local-memory\|sf1-local-store\|sf1-embed-models' --include='*.nix' .`
      returns nothing, and `grep -rn 'sf1-local-store' docs/` is left for Phase 4. *(completed —
      zero `.nix` matches; `docs/sf1-dev-memory.md` still has matches, correctly deferred)*
- [x] Run `nix flake check` and confirm it passes. *(completed — `all checks passed!`)*
- [x] Run `home-manager switch --flake .#benjamin`. *(completed — succeeded, exit 0; activation
      log itself printed `Stopping units: sf1-embed-models.service, sf1-local-store.service`)*
- [x] Confirm the units are gone: `systemctl --user is-active sf1-local-store` reports
      `inactive` or `unknown`, `systemctl --user cat sf1-local-store` fails with no such unit,
      and no `sf1-local-store.service`/`sf1-embed-models.service` symlink remains under
      `~/.config/systemd/user/default.target.wants/`. *(completed — `is-active` returned
      `inactive`, `cat` reported "No files found for sf1-local-store.service", no symlink in
      `default.target.wants/`)*
- [x] Confirm the embedder symlink is gone: `~/.sapience/sf1/embed-venv/bin/python` no longer
      exists (home-manager removes the managed file on switch). *(completed — confirmed absent)*
- [x] Confirm nothing is listening on the store port: `curl -sS -m 2 http://127.0.0.1:8741/v1/list`
      fails to connect. *(completed — `curl: (7) Failed to connect`)*

**Timing**: 1.25 hours

**Depends on**: 2

**Verification Tier**: interface

**Tier Justification**: removing `options.services.sf1-local-memory` changes an option whose
consumers span `home.nix` and `modules/home/default.nix`, and `nix flake check`'s `home-eval`
check evaluates the whole home-manager configuration, covering every dependent of the removed
option in one pass; `suite_selection_select` returns `__FULL_SWEEP__` for all of these paths, so
no shell suite is claimed.

**Scope Hypothesis**: the complete set of files naming the deleted module is the seven listed
below, derived at plan time from
`grep -rn 'sf1-local-memory\|sf1-local-store\|sf1-embed-models\|embed-venv\|sf1-embed-python' --include='*.nix' --include='*.md' --include='*.sh'`
over the repository excluding `specs/`, `.claude/` and `.git/`, with `docs/sf1-dev-memory.md`
deliberately deferred to Phase 4. Confirm by re-running that grep after the edits; `specs/**`
hits are prior-task artifacts and are correctly left untouched.

**Files to modify**:
- `modules/home/services/sf1-local-memory.nix` - deleted outright (see Decisions, item 1)
- `modules/home/default.nix` - drop the module from the import list
- `home.nix` - drop the `services.sf1-local-memory` enable stanza and its comment block
- `packages/sf1-engine-python.nix` - header comment: name the one remaining consumer
- `packages/sf1-embed-python.nix` - header comment: describe the environment without the removed oneshot
- `overlays/unstable-packages.nix` - trailing comment on the `sf1-engine-python` registration
- `packages/sf1-dev.nix` - header note that offered the module's `checkout` option as an alternative

**Verification**:
- `grep -rn 'sf1-local-memory\|sf1-local-store\|sf1-embed-models' --include='*.nix' .` returns no
  matches.
- `nix flake check` exits 0 and prints `all checks passed!`.
- `home-manager switch --flake .#benjamin` succeeds.
- `systemctl --user cat sf1-local-store` reports no such unit; no unit symlink remains under
  `default.target.wants/`.
- `~/.sapience/sf1/embed-venv/bin/python` does not exist.
- `curl -sS -m 2 http://127.0.0.1:8741/v1/list` fails to connect.

---

### Phase 4: Bring docs/sf1-dev-memory.md onto the arrangement that exists [COMPLETED]

**Goal**: The document describes `sf1-dev`'s current memory configuration — one Python
environment serving `SF1_ENGINE_PY`, no local KO store, no index, keyword-only search — with no
section describing a unit that is not declared.

**Tasks**:
- [x] Rewrite the opening paragraph and the `How this machine is configured` table: the four
      `services.sf1-local-memory.*` rows go, leaving `packages/sf1-dev.nix`'s own exports
      (`SF1_ENGINE_PY`, `SF1_LOCAL_STORE_URL`, `SF1_LOCAL_INDEX`, `SF1_BRIEF`) as the settings
      this machine actually carries. *(completed)*
- [x] Keep and retitle the engine-python material (the `site-packages` symlink, why `PYTHONPATH`
      cannot do the job under `-I`, the `passthru` mechanism, the doubled-`lib/` trap): it still
      describes `packages/sf1-engine-python.nix`, which stays. Drop its "serves two roles"
      framing, leaving the one role that remains. *(completed — the `## Two Python environments,
      one checkout` heading is kept as still accurate, rather than renamed, since the section
      genuinely still covers both environments)*
- [x] Replace the `The local KO store and the embedder's models` section with a section stating
      why both switches are off and what that costs: the vendored engram implements no `/changes`
      route, which the index's only live-row source calls unconditionally, so an index can never
      reach `hybrid` here; search is keyword-only; typed-decision write-back to a local store does
      not happen. *(completed — new `## Why both switches are off, and what that costs` section)*
- [x] Record the two-switch mechanism explicitly, since it is the document's most load-bearing
      non-obvious fact: the spawn gate reads only `SF1_LOCAL_INDEX`, the MCP memory-search path
      calls `ensure_started()` directly (so the launcher's daily-profile-only helper is not the
      relevant trigger), and `doctor` does not exercise that path. *(completed, in the same new
      section)*
- [x] Rewrite `What stays broken, and why` to keep the engram version gap and the plugin-suite
      figures (these are facts about the checkout, unchanged by this work) and drop the sentences
      that predict a `DEGRADED` doctor line and a `memory DEGRADED` footer, which the current
      configuration does not produce. *(completed — engram version gap and the 876/846/3/27 and
      19/7/1 test-figure breakdown are byte-for-byte unchanged; only the DEGRADED-prediction
      paragraph was dropped)*
- [x] Correct `The morning brief`'s closing sentence, which states that `SF1_BRIEF`'s forced
      `off` default is absent from `packages/sf1-dev.nix`. The wrapper carries
      `SF1_BRIEF="''${SF1_BRIEF:-off}"`; state the default and the `SF1_BRIEF=on` override.
      *(completed)*
- [x] Replace `Standing constraints`' loopback/credential bullet about the removed unit, and
      replace the `Durability` section (which is entirely about the two units' `WantedBy`
      behavior) with what durability now means: nothing is started at login, and the switches
      live in the wrapper, so a rebuild is what changes them. *(completed)*
- [x] Re-read the result against `.claude/rules/no-record-versioning-in-deliverables.md`: the
      document states the current design only. No "no longer", "previously", "formerly", "used
      to", "removed in favor of", and no supersession narrative. Rejected alternatives
      (keep-and-upgrade) may be stated on their own merits. *(completed —
      `grep -nE 'no longer|previously|formerly|used to|superseded' docs/sf1-dev-memory.md` exits
      1, no matches; no rejected-alternatives narrative added, since the document carried none to
      begin with)*
- [x] Re-read against `.claude/rules/no-task-references-in-deliverables.md`: no task numbers
      anywhere in the document. *(completed — no task-number references present)*

**Timing**: 1 hour

**Depends on**: 3

**Verification Tier**: prose

**Tier Justification**: the edit is confined to markdown with no compile or elaboration surface,
and the covering checks are the `prose` row's diff read-through plus
`bash .claude/scripts/verify-deploy.sh --skip-slow --only-gate 4 /home/benjamin/.dotfiles`
(task-reference lint, which runs unconditionally in a deploy-consumer repo), since
`suite_selection_select` returns `__FULL_SWEEP__` for `docs/sf1-dev-memory.md` and no shell suite
covers it.

**Files to modify**:
- `docs/sf1-dev-memory.md` - rewrite the store/embedder/durability sections; correct the SF1_BRIEF sentence

**Verification**:
- `grep -n 'sf1-local-store\|sf1-embed-models\|services.sf1-local-memory' docs/sf1-dev-memory.md`
  returns no matches.
- `grep -nE 'no longer|previously|formerly|used to|superseded' docs/sf1-dev-memory.md` returns no
  matches.
- `bash .claude/scripts/verify-deploy.sh --skip-slow --only-gate 4 /home/benjamin/.dotfiles`
  passes gate 4.
- Diff read-through confirms every changed hunk is prose, and that each surviving claim about the
  checkout (the engram version gap, the plugin-suite totals) was not altered.

---

### Phase 5: Final verification and the user-gated on-disk cleanup record [COMPLETED]

**Goal**: The whole change is verified green together on one tree, and the leftover on-disk
state is recorded for the user with exact commands rather than deleted.

**Tasks**:
- [x] Run `nix flake check` on the final tree and confirm `all checks passed!`. *(completed)*
- [x] Re-run `home-manager switch --flake .#benjamin` from the final tree and confirm it
      succeeds and is idempotent (no unit re-appears). *(completed — succeeded, exit 0, no
      "Stopping units"/"Starting units" line naming any sf1 unit this time, since none remain to
      stop)*
- [x] Confirm, in one pass, every end-state assertion: no `sf1-local-store` unit; no
      `local_index.py --serve` process; nothing listening on 127.0.0.1:8741; no
      `~/.sapience/sf1/embed-venv/bin/python`; `sf1-dev doctor` showing `local KO store: off`,
      `embedder + index: not used`, and no `MEMORY DEGRADED`. *(completed — all five confirmed
      together: `systemctl --user list-units --all | grep -i sf1` shows no `sf1-local-store`/
      `sf1-embed-models` entry at all (not even inactive); `ps -eo args | grep -c
      '[l]ocal_index.py'` is `0`; `curl` to 127.0.0.1:8741 fails to connect; the embed-venv path
      does not exist; doctor shows both lines with zero `MEMORY DEGRADED` occurrences)*
- [x] Confirm the journal is quiet over a window that would have shown the old rate: with the
      unit gone, `journalctl --user -u sf1-local-store --since "-15 min"` has no `changes` line
      (the plan-time rate was exactly 2 per minute, so a 15-minute window would have held ~30).
      *(completed — `0`; additionally confirmed against an explicit since-stop timestamp
      (`--since "19:43:03"`, the second after the unit's own "Stopped" journal line), also `0`,
      and the unit's complete journal history contains no entry whatsoever after that Stopped
      line)*
- [x] Record the current resident-memory figure for the summary, measured not carried: the
      store's unit is gone and the index servers are gone, so the reclaim is whatever
      `MemoryCurrent` plus the two `rss` values were at the time of the change. State the
      measured figure and note that the task description's "roughly 900 MB" is a peak-time
      figure (the store's own recorded peak was ~685 MiB). *(completed — see summary; the
      store unit's own final systemd accounting line reports "685M memory peak, 307.3M memory
      swap peak", matching the Premise Re-Validation's ~685 MiB peak figure exactly)*
- [x] Write the user-run cleanup block into the task summary, verbatim and unexecuted, naming
      each path with its plan-time size: `~/.sapience/sf1/local-index` (64K),
      `~/.sapience/sf1/embed-models` (79M), `~/.sapience/sf1/embed-venv` (12K), and
      `~/.local/share/sf1-local-memory/ko-memory.db` (200K, holding the 4 KOs round 2 confirmed
      are already documented in this repository). State that re-provisioning means re-downloading
      the models. *(completed, with a correction recorded in the summary: `embed-venv` no longer
      exists on disk at all — home-manager's own "Cleaning up orphan links" activation step
      removed the `home.file`-managed symlink and its now-empty parent directory as a side effect
      of Phase 3's switch, not of any `rm` the user runs. The remaining three paths are listed
      with their current measured sizes)*
- [x] Record the one confirmation this dispatch structurally cannot perform, with the exact
      commands for the user: launch `sf1-dev` interactively, make at least one MCP memory-search
      call, then check `ps -eo args | grep -c '[l]ocal_index.py'` is `0` and the TUI footer shows
      no degraded line. State plainly that it was not performed here and why. *(completed, in the
      summary)*
- [x] Scoped touched-path check for this phase's own in-dispatch obligation:
      `bash .claude/scripts/verify-deploy.sh --skip-slow --only-gate 4 /home/benjamin/.dotfiles`,
      with the complete gate set explicitly deferred to the orchestration close
      (`context/contracts/batch-gate-stage.md`'s once-per-invocation batch gate), not run
      independently here. *(completed — gate 4 passes; full gate set deferred to the batch
      close per this dispatch's own Batch Gate Deferral directive)*

**Timing**: 0.5 hours

**Depends on**: 4

**Verification Tier**: full

**Commit Mode**: per-substep

**Files to modify**:
- none planned (verification and summary authoring only; the summary artifact itself is written at postflight)

**Verification**:
- `nix flake check` exits 0 and prints `all checks passed!`.
- `home-manager switch --flake .#benjamin` succeeds from the final tree with no unit re-appearing.
- All five end-state assertions in the third task hold simultaneously.
- `journalctl --user -u sf1-local-store --since "-15 min"` has no `changes` line.
- `bash .claude/scripts/verify-deploy.sh --skip-slow --only-gate 4 /home/benjamin/.dotfiles`
  passes gate 4, and the complete gate set is deferred to the orchestration close rather than run
  as this phase's own criterion.
- The summary carries the user-run cleanup block and the unperformed-interactive-launch note,
  both stated as not-yet-done rather than as results.

---

## Testing & Validation

- [ ] `nix flake check` passes at the end of Phases 1, 3 and 5 (green at `dd2eb8a` before any
      edit, so any failure is attributable to the change).
- [ ] `home-manager switch --flake .#benjamin` succeeds at the end of Phases 1, 3 and 5.
- [ ] The built wrapper carries exactly one `export SF1_LOCAL_INDEX=` line and one
      `export SF1_LOCAL_STORE_URL=` line.
- [ ] `local_index.disabled()` is `True` under `SF1_LOCAL_INDEX=off` and `False` under
      `SF1_LOCAL_INDEX=on`.
- [ ] No `local_index.py --serve` process runs at the end of Phases 2, 3 and 5.
- [ ] No `sf1-local-store` unit exists and nothing listens on 127.0.0.1:8741 after Phase 3.
- [ ] No `changes` line appears in `journalctl --user -u sf1-local-store` over a 15-minute
      window after Phase 3 (plan-time rate: 2 per minute).
- [ ] `sf1-dev doctor` reads `local KO store: off` / `embedder + index: not used` with no
      `MEMORY DEGRADED` line.
- [ ] `docs/sf1-dev-memory.md` names no removed unit and no removed option, and carries no
      record-versioning language and no task numbers.
- [ ] Gate 4 (task-reference lint) passes over the repository after Phase 4.
- [ ] NOT COVERED, user-run: an interactive `sf1-dev` TUI launch exercising at least one MCP
      memory-search call, confirming no index server spawns and the footer shows no degraded
      line. No phase of this plan claims this.

## Artifacts & Outputs

- `packages/sf1-dev.nix` - carries `SF1_LOCAL_INDEX` defaulting to `off`, with the header's
  override list and rationale updated
- `modules/home/services/sf1-local-memory.nix` - deleted
- `modules/home/default.nix` - import removed
- `home.nix` - enable stanza and comment block removed
- `packages/sf1-engine-python.nix`, `packages/sf1-embed-python.nix`,
  `overlays/unstable-packages.nix` - header/trailing comments reworded
- `docs/sf1-dev-memory.md` - describes the current arrangement
- `specs/151_sf1_local_store_missing_changes_endpoint/summaries/02_{short-slug}-summary.md` -
  carries the measured memory reclaim, the user-run cleanup block, and the unperformed
  interactive-launch note

## Rollback/Contingency

Each phase commits on its own verified-green sub-steps, so reverting is a matter of reverting
commits rather than discarding working-tree state:

- Phase 1 alone is reverted by dropping the `SF1_LOCAL_INDEX` export and running
  `home-manager switch --flake .#benjamin` again; the index servers then respawn on the next
  memory-search call, which is the pre-change behavior.
- Phase 3 is reverted by restoring `modules/home/services/sf1-local-memory.nix`, its import, and
  the `home.nix` enable stanza, then switching. The store's database at
  `~/.local/share/sf1-local-memory/ko-memory.db` is deliberately not deleted by this plan, so a
  restored unit comes back with its 4 KOs intact — which is the main reason Decision 4 defers
  the on-disk cleanup.
- `home-manager generations` plus `/nix/var/nix/profiles/per-user/benjamin/home-manager-*-link/activate`
  rolls the whole live generation back without touching the repository.
- If a rollback ever needs to discard uncommitted working-tree changes, take a snapshot first per
  `context/contracts/recovery.md`'s rollback rung (the explicit `git-snapshot.sh <task-number>`
  form, with its out-of-scope override flag where the revert must reach beyond the task's
  declared `file_scope`) before running any destructive git command.
