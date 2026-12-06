# Research Report: Task #151 (round 2)

**Task**: 151 - Drop the sf1-local-store service and run sf1-dev with no local KO store
**Started**: 2026-12-06T03:07:25Z
**Completed**: 2026-12-06T03:35:00Z
**Effort**: small (one more wrapper edit, one module edit, one doc edit, one rebuild+switch)
**Dependencies**: None
**Sources/Inputs**:
  - Prior seed report: `specs/151_sf1_local_store_missing_changes_endpoint/reports/01_seed-local-store-findings.md`
  - Live `packages/sf1-dev.nix`, `modules/home/services/sf1-local-memory.nix`, `home.nix` (lines
    164-169), `docs/sf1-dev-memory.md` in this repository
  - Live `sf1-v2/sapience-mcp/local_index.py` and `sf1-v2/bin/sf1.ts` in the sf1-engine checkout
    (`~/Projects/Sapience/sf1-engine`, the `SF1_DEV_CHECKOUT` default)
  - `sf1-v2/sapience-mcp/sapience_pick.py` (new to this pass)
  - Live `sf1-dev doctor` run against the current `~/.nix-profile` wrapper
  - `home-manager generations`, `ps`, `systemctl --user status sf1-local-store`, `journalctl
    --user -u sf1-local-store`, per-model `index.log` files, `curl` against the running store's
    `/v1/list`
  - `nix flake check` run fresh in this pass
**Artifacts**: this report
**Standards**: report-format.md, artifact-formats.md
**Landing Target**: `packages/sf1-dev.nix` (add the `SF1_LOCAL_INDEX` default),
`modules/home/services/sf1-local-memory.nix` and `home.nix` (unit/enable-stanza removal),
`docs/sf1-dev-memory.md` (removal-matching doc update)

## Executive Summary

- Step (1)'s store-URL half is DONE and now VERIFIED LIVE, not merely built: a home-manager
  switch (generation 300, 2026-12-05 18:54:15 -0800) already picked up commit `11d5a67`, and
  `sf1-dev doctor` run against the real `~/.nix-profile` wrapper right now shows `local KO
  store: off (SF1_LOCAL_STORE_URL=off)` / `embedder + index: not used`, with no degraded line.
  This corrects the dispatch's own "STATE ON DISK" note, which said the profile wrapper "still
  carries no SF1_LOCAL_STORE_URL" — that premise is now stale (see Carried-Figure
  Re-Validation below).
- Step (1)'s `SF1_LOCAL_INDEX` half is NOT done: confirmed absent from both the committed
  `packages/sf1-dev.nix` and the live profile wrapper. The "two switches, not one" mechanism the
  dispatch names is confirmed against the live sf1-engine checkout, and this pass found a more
  direct, more frequent spawn trigger than the one the dispatch cites: `sapience_pick.py`'s MCP
  memory-search tool calls `local_index.ensure_started()` directly on every pick, independent of
  `bin/sf1.ts`'s own `startLocalIndex()` helper (which only fires when `SF1_PROFILE_APPLIED ===
  "daily"`, not for `sf1-dev`'s dev-profile launches). `sapience_pick.py` inherits the launch env
  `sf1.ts` builds, where `SF1_LOCAL_INDEX` defaults to `"on"` — so an explicit `off` export in
  `packages/sf1-dev.nix` is required, not optional, and `sf1-dev doctor` alone will not prove the
  index stays down (doctor never calls the pick path).
- The two `local_index.py --serve` processes the dispatch measured are still running now, past
  the idle timeout, confirming they must be killed by hand; a third possible process (for the
  third provisioned embedding model) is not running, so "one per model" is a ceiling, not a
  guaranteed count.
- The store's 4 KOs are confirmed exactly 4, and all four are self-referential provisioning
  facts about this very task's own prior work, already duplicated in this repository's own code
  comments and `docs/sf1-dev-memory.md` — nothing needs separate export before removal.
- `docs/sf1-dev-memory.md` and `home.nix`'s `services.sf1-local-memory.enable = true;` stanza
  both reference the units the dispatch's step (4) would remove; neither is named in the
  dispatch's 5-step list, and both need a matching edit in the same change.
- Baseline `nix flake check` passes cleanly on the current tree (measured fresh in this pass).

## Context & Scope

This is a second research pass on the same task, dispatched specifically to re-validate the
description's own carried figures against live state before planning proceeds (Premise
Re-Validation obligation). The seed report (round 1) already made the drop-vs-keep decision and
is not revisited here. This pass's scope: (a) check whether the description's numbered claims
(the store-URL switch's "not live" claim, the two-switches mechanism, the running-process
measurements) still hold against the live sf1-engine checkout and this host's current process
and systemd state; (b) carry out the dispatch's own step (2) (inspect the 4 KOs); (c) surface any
removal-adjacent file this pass's reading turned up that the dispatch's 5-step list does not
name. Out of scope, unchanged from round 1: the engine guard, doctor's engine-python check, and
the startup banner/footer, all sf1-engine-repository work tracked there as the engram
route-contract task.

## Findings

### Carried-Figure Re-Validation (against the dispatch's `## Description`)

1. **Line 1 claim** (drop decision; store answers with 4 KOs; `SF1_LOCAL_STORE_URL=off` reads ok;
   doctor shows `local KO store: off` / `embedder + index: not used`): CONFIRMED, and now
   confirmed against the live, switched profile rather than only a one-off build. Running
   `sf1-dev doctor` against `/home/benjamin/.nix-profile/bin/sf1-dev` (which resolves to
   `/nix/store/26n2kn4mmps0f8i92hjr56z7brkzl9rp-sf1-dev/bin/sf1-dev`, carrying `export
   SF1_LOCAL_STORE_URL="${SF1_LOCAL_STORE_URL:-off}"` and `export SF1_BRIEF="${SF1_BRIEF:-off}"`)
   printed `ok       local KO store: off (SF1_LOCAL_STORE_URL=off)` and `OFF
   embedder + index: not used (no local KO store; SF-1 searches its own store)`, with no
   `MEMORY DEGRADED` line anywhere in the output.
   One sub-claim is now STALE: the dispatch's "STATE ON DISK" note asserts "it is NOT live: no
   switch has run, and the profile wrapper still carries no SF1_LOCAL_STORE_URL." `home-manager
   generations` shows generation 300 (`2026-12-05 18:54` -0800, current) superseding generation
   299 (`2026-12-04 23:46`) — a switch ran about 49 minutes after the seed report's own
   `Completed` timestamp (`2026-12-05T18:05:00Z`), and the live wrapper at
   `~/.nix-profile/bin/sf1-dev` already carries the new exports. The store-URL half of step (1)
   is therefore complete and live now, not merely built-but-unswitched.
3. **Line 3 claim** ("two switches, not one"; `disabled()` in `local_index.py` around line 94
   reads only `SF1_LOCAL_INDEX`; `sf1.ts` defaults it to `"on"` at two sites around lines 531 and
   862): CONFIRMED by reading the live checkout. `disabled()` (lines 90-95 in
   `sf1-v2/sapience-mcp/local_index.py`) tests `os.environ.get("SF1_LOCAL_INDEX", "").strip().lower()
   != "on"` and nothing else — no reference to `SF1_LOCAL_STORE_URL` anywhere in that function.
   `sf1-v2/bin/sf1.ts` line 531 (`healthCheck`'s spawned-subprocess env) and line 862 (the
   launch-env builder `out` object consumed as `childEnvFinal`) both read `SF1_LOCAL_INDEX:
   env.SF1_LOCAL_INDEX ?? "on"` / `process.env.SF1_LOCAL_INDEX ?? "on"` respectively — confirmed
   at those exact two sites.
   This pass adds one mechanism the dispatch does not name: `sf1-v2/sapience-mcp/sapience_pick.py`
   line 1562 calls `_li.ensure_started()` (the local-index client) directly, inside the MCP
   memory-search ("pick") tool path — the thing an interactive session actually calls on every
   search. `bin/sf1.ts`'s own `startLocalIndex()` helper (the function the dispatch's
   description implicitly points at) is gated on `childEnvFinal.SF1_PROFILE_APPLIED === "daily"`
   (confirmed at the call site around line 1183) and so is NOT invoked for `sf1-dev`'s own
   dev-profile launches at all. The spawn risk the dispatch describes ("spawning on every
   launch") is therefore more precisely "spawning on the first memory-search tool call of a
   launch" for `sf1-dev` specifically — `sapience_pick.py` inherits whatever `childEnvFinal` set
   `SF1_LOCAL_INDEX` to (the line-862 `"on"` default, absent an explicit export), independent of
   the daily-profile-only helper. This sharpens, but does not weaken, the dispatch's own
   conclusion that `packages/sf1-dev.nix` must export `SF1_LOCAL_INDEX` defaulting to `off`.
7. **Line 7 claim** (one index server per embedding model; two live at ~212 MB / ~180 MB beside
   the store's 520-700 MB; still polling 95 minutes past the 3600s idle default; `start_new_
   session=True` so nothing supervises them): CONFIRMED in substance, with two refinements.
   - Two `local_index.py --serve` processes are running right now (PIDs 2106602 and 2106703),
     each holding its own `server.lock` under `~/.sapience/sf1/local-index/<model>/` for
     `all-MiniLM-L6-v2` and `bge-small-en-v1.5` respectively. The module provisions three models
     (`modules/home/services/sf1-local-memory.nix`'s `embedModels` list has exactly three
     entries, confirmed by reading the file), and all three are present under
     `~/.sapience/sf1/embed-models/`, but only two currently have a live server/lock for
     `ms-marco-MiniLM-L-6-v2` — "one server per model" is a ceiling the running count can fall
     short of, not a guaranteed count.
   - `ps -eo rss` reports 212180 KiB and 180332 KiB for the two processes. Divided by 1024 that
     is ~207 MiB and ~176 MiB, not quite the dispatch's stated 212 MB / 180 MB — the stated
     figures read like the raw KiB number re-labeled MB without the `/1024` conversion. This is a
     minor unit-rounding discrepancy, not a material change: the processes are the same two, at
     the same order of magnitude.
   - Elapsed time (`ps -eo etime`) is now ~112 minutes for both, already past the dispatch's own
     95-minute mark and well past the 3600s (60-minute) `SF1_LOCAL_INDEX_IDLE_S` default —
     stronger, not weaker, confirmation that they do not self-exit.
   - The seed report's own open item ("whether `archive_index.py` background processes...exit
     when the store is off was not checked") is now resolved by direct measurement: no
     `archive_index.py` process is running at all right now.
   - `sf1-local-store`'s own resident memory is 391.6M now (`systemctl --user status`), with a
     recorded peak of 685M — within the dispatch's stated "520-700MB (it varies)" range only at
     its peak; the current snapshot is lower, consistent with "it varies" rather than
     contradicting it.
   - `journalctl --user -u sf1-local-store` over the last 30 minutes shows 60 `/v1/changes` 404
     lines (2 per minute), matching "one per minute per server" once attributed per index
     server: both `~/.sapience/sf1/local-index/all-MiniLM-L6-v2/index.log` and
     `.../bge-small-en-v1.5/index.log` independently log one `refresh failed: LocalStoreError:
     local store HTTP 404 on /changes` line per minute, each at :43 past the minute.

### The 4 KOs (dispatch step 2)

`curl http://127.0.0.1:8741/v1/list` returns exactly 4 results, confirming the seed report's
count. All four are themselves provisioning facts about this task's own prior work:
- engram 5.6.0-vs-6.7.6 version pin (provenance `mcp-ko-server/pyproject.toml`)
- `-I`/`-E` blocking `PYTHONPATH` for engram consumers (provenance `packages/sf1-engine-python.nix`)
- the embedder environment's shape (provenance `modules/home/services/sf1-local-memory.nix`)
- the `sf1-local-store` service's own shape (provenance `modules/home/services/sf1-local-memory.nix`)

Each of these four is already duplicated, in more detail, in this repository's own committed
code comments and in `docs/sf1-dev-memory.md`. Nothing in the store needs separate export or
preservation before the service is removed.

### Removal-adjacent files the dispatch's 5-step list does not name

- `docs/sf1-dev-memory.md` documents `sf1-local-store`, `sf1-embed-models`, and the embed-venv
  `home.file` entry at multiple points (its own lines 39, 54, 68, 72, 79, 149, 161, 163, by
  direct grep of the live file). Removing the units per step (4) without touching this file
  leaves it describing a removed service as live and enabled.
- `home.nix` lines 164-169 set `services.sf1-local-memory.enable = true;` with an explanatory
  comment pointing at `modules/home/services/sf1-local-memory.nix` and
  `docs/sf1-dev-memory.md`. `modules/home/services/sf1-local-memory.nix`'s `checkout`/`port`/
  `embedHome` options and its `pkgs.sf1-engine-python.override { inherit (cfg) checkout; }`
  wiring are the mechanism that makes `packages/sf1-engine-python.nix`'s checkout path
  configurable; `packages/sf1-dev.nix` consumes `sf1-engine-python` as a plain `callPackage`
  argument for `SF1_ENGINE_PY`, not through this module's option, so removing the module
  entirely (rather than trimming it to zero systemd units) would need that wiring moved or
  re-pointed at the package's own default. The dispatch's step (4) says to keep
  `packages/sf1-engine-python.nix`; it does not say whether
  `modules/home/services/sf1-local-memory.nix` itself survives trimmed-down or is deleted, and
  either choice needs a matching edit to `home.nix`'s enable stanza.

### Baseline gate

`nix flake check`, run fresh in this pass (not carried from any prior record), passes:
`all checks passed!`, exit 0, with only a "Git tree is dirty" warning from the unrelated
`specs/TODO.md`/`specs/state.json` working-tree changes and this task's own new
`.return-meta.json`. This establishes a clean starting point for the plan/implement phases.

## Decisions

- The seed report's drop-vs-keep-and-upgrade decision stands; nothing in this pass's
  re-verification contradicts it.
- `packages/sf1-dev.nix` needs its own explicit `SF1_LOCAL_INDEX` export defaulting to `off`,
  not merely an unset/inherited value — confirmed necessary because `sf1-v2/bin/sf1.ts`'s own
  `"on"` default (line 862) is what an inherited-unset value would fall through to, and
  `sapience_pick.py`'s direct `ensure_started()` call (not gated by the daily-profile-only
  `startLocalIndex()` helper) is the concrete trigger that would re-spawn the index servers in
  an ordinary `sf1-dev` session.
- The 4 KOs need no export step before the store is removed; they are confirmed redundant with
  already-committed documentation.
- `docs/sf1-dev-memory.md` and `home.nix`'s enable stanza are now explicitly in scope for the
  plan phase, alongside the dispatch's own 5 steps, since both reference the units being removed.

## Recommendations

1. In `packages/sf1-dev.nix`, add `export SF1_LOCAL_INDEX="${SF1_LOCAL_INDEX:-off}"` next to the
   existing `SF1_LOCAL_STORE_URL`/`SF1_BRIEF` exports, and extend the header comment's override
   list to name it. Rebuild and run `home-manager switch --flake .#benjamin` again — the
   generation-300 switch already covers the store-URL half, but not this one.
2. After that switch, verify with a real interactive `sf1-dev` launch that exercises at least one
   MCP memory-search ("pick") call, not `sf1-dev doctor` alone — `doctor` never reaches
   `sapience_pick.py`'s `ensure_started()` call, so a clean doctor run does not by itself prove
   the index stays down under this change.
3. Kill the two running `local_index.py --serve` processes (currently PIDs 2106602 and 2106703;
   re-identify by the same `~/.sapience/sf1/local-index/<model>/server.lock` + `--serve` command
   line at execution time, since PIDs will differ by then) by hand, once, AFTER the rebuild and
   switch from recommendation 1 — doing it before would just let the next pick call respawn them
   under the still-"on" default.
4. Decide `modules/home/services/sf1-local-memory.nix`'s own post-removal shape before editing
   it: either trim it to zero systemd units and `home.file` entries while preserving the
   `checkout`/`port`/`embedHome` options and the `sf1-engine-python.override` wiring
   `packages/sf1-engine-python.nix` depends on, or delete the file outright and move that
   override wiring to a direct default (and update `home.nix`'s `services.sf1-local-memory.enable`
   stanza and comment to match whichever choice is made).
5. In the same change, update `docs/sf1-dev-memory.md`'s description of `sf1-local-store`,
   `sf1-embed-models`, and the embed-venv `home.file` entry so it does not describe a removed
   service as live.
6. Re-run `nix flake check` after the edits (the baseline measured in this pass is already
   green, so a regression is attributable to the change) and confirm `journalctl --user -u
   sf1-local-store` stops existing as a unit and emits no further 404s.
7. Remove `~/.sapience/sf1/local-index`, `embed-venv`, and `embed-models` only after the user
   agrees, per the dispatch's own step (5); nothing in this pass changes that ordering.

## Risks & Mitigations

- Carried over from the seed report: write-back of typed decisions to the local store stops
  (acceptable; the store holds only the 4 self-referential KOs above); no semantic index (search
  is already keyword-only).
- New: killing the two live `local_index.py --serve` processes before the `SF1_LOCAL_INDEX=off`
  switch is live would not fix anything — the next `sapience_pick.py` call in the same or a new
  session would simply respawn them under the still-"on" inherited default. Mitigate by
  sequencing recommendation 3 strictly after recommendation 1's switch, as stated above.
- New: editing `modules/home/services/sf1-local-memory.nix` without a corresponding edit to
  `home.nix`'s enable stanza or to `docs/sf1-dev-memory.md` would leave an enabled option
  pointing at a module with no systemd units (harmless but confusing) and a doc describing a
  removed service as live (actively misleading to a future reader). Mitigate by folding both
  into the same implementation phase as the unit removal, not a follow-up.

## Appendix

- Live profile wrapper resolved path at verification time:
  `/nix/store/26n2kn4mmps0f8i92hjr56z7brkzl9rp-sf1-dev/bin/sf1-dev`, from home-manager generation
  300 (`2026-12-05 18:54:15 -0800`), carrying commit `11d5a67`.
- `sapience_pick.py`'s `_li.ensure_started()` call site: `sf1-v2/sapience-mcp/sapience_pick.py:1562`
  in the sf1-engine checkout. `startLocalIndex()`'s daily-profile gate:
  `sf1-v2/bin/sf1.ts` around line 1183 (`if (childEnvFinal.SF1_PROFILE_APPLIED === "daily")
  startLocalIndex(p, childEnvFinal)`).
- `docs/sf1-dev-memory.md` grep hits for the units being removed: lines 39, 54, 68, 72, 79, 149,
  161, 163 (this repository).
- `home.nix` enable stanza: lines 164-169 (this repository).
