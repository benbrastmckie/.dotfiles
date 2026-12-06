# Seed Report: Task #151

**Task**: 151 - Drop the sf1-local-store service and run sf1-dev with no local KO store
**Started**: 2026-12-05T17:30:00Z
**Completed**: 2026-12-05T18:05:00Z
**Effort**: small (one wrapper edit, one module removal, one rebuild, one doctor re-run)
**Dependencies**: None
**Sources/Inputs**:
  - Live `sf1-dev doctor`, `systemctl --user status`, and `journalctl --user -u sf1-local-store` on this host, 2026-12-05
  - `sf1-v2/sapience-mcp/health.py` run directly under the Nix engine python, with and without `SF1_LOCAL_STORE_URL=off`
  - `classifyHealth` in `sf1-v2/opencode-plugin/src/continuity.ts`, run on the three observed health payloads
  - `sf1-v2/sapience-mcp/local_index.py` (the `/changes` reads), `docs/engram.md`, `docs/memory-store.md`
  - The prior provisioning report and summary for the sf1-dev local memory (task 150)
  - `packages/sf1-dev.nix`, `packages/sf1-engine-python.nix`, `modules/home/services/sf1-local-memory.nix`
**Artifacts**: this report
**Standards**: report-format.md, artifact-formats.md
**Landing Target**: `packages/sf1-dev.nix` (the `SF1_LOCAL_STORE_URL` default) and `modules/home/services/sf1-local-memory.nix` (unit removal)

## Executive Summary

- The `sf1-local-store` service (engram REST on 127.0.0.1:8741, about 660 MB resident, up since 2026-12-04) answers requests but holds 4 KOs and serves nothing the plugin uses; the plugin's own store is the separate lab store at `~/.sapience/lab/sf1-daily`.
- It logs `GET /v1/changes` 404 every minute. The vendored engram 5.6.0 has no such route, and the SF-1 index (`local_index.py`) builds its vectors from `/changes`, so the index can never start. That is the whole cause of `MEMORY DEGRADED: keyword only (store not readable (LocalStoreError))` at startup and in the footer.
- The provisioning summary already recorded that 5.6.0 has no `/changes` route; it expected the doctor to read ok once the store answered. The store answers, but the index cannot use it.
- With `SF1_LOCAL_STORE_URL=off`, `classifyHealth` returns level ok ("memory ok: SF-1 store only (no local KO store configured)"). This is a supported configuration, handled explicitly in `continuity.ts`, not a workaround. `sf1-dev doctor` run with it set shows `local KO store: off` and `embedder + index: not used`, with no degraded line.
- "Keep and upgrade" is not realistic: the engram 6.7.6 wheel is external and not obtainable on this host, and adding a `/changes` route to the vendored 5.6.0 engine is an sf1-engine change that duplicates what 6.7.6 ships.
- A different fault remains and is not this task's: the doctor's receipt line reads `memory UNKNOWN (the SF-1 store did not answer: error)`, which is the lab store refusing under the `ko_write` guard on 5.6.0. That belongs to the sf1-engine guard task.

## Context & Scope

sf1-dev runs the SF-1 checkout under development through a Nix wrapper, with the engine python from a Nix environment whose engram code is read live from the checkout through a site-packages symlink. A user-level systemd unit runs the engram REST API on that engine as "the person's local KO store", and a second unit fetches the embedder models.

In the intended design (`docs/engram.md`) this store is the person's own live Engram store, read over REST as memory source number one. On this host no such store exists (`~/.claude/ko-memory.db` is absent); the service created a fresh database with 4 KOs. Normal Sapience keeps the person's KOs in the hosted vault, which `sf1 doctor` reports as not found for SF-1 dev.

In scope: the sf1-dev wrapper default and the home-manager module that defines the units. Out of scope: the engine guard, the doctor's engine-python check, and the startup banner and footer content, all of which are sf1-engine work.

## Findings

### The service answers but the index cannot use it
- `systemctl --user status sf1-local-store`: active since 2026-12-04 23:20, 664 MB, with a `BrokenPipeError` trace in its log.
- `journalctl`: `GET /v1/changes?since=1970-01-01T00:00:00&limit=500000` returns 404 once a minute from 00:25 to 17:17 on 2026-12-05; searches return 200.
- `local_index.py` reads live KOs with `store.get("/changes", ...)` and then increments from the last cursor; there is no fallback to `/list`.
- `health.py` with the default URL: `local_store: ok, 4 KOs` and `index: down, store not readable (LocalStoreError)`.

### The store-off path is supported and clean
- `health.py` with `SF1_LOCAL_STORE_URL=off`: `local_store: off`.
- `classifyHealth` on the three observed payloads: default gives degraded; store off with the index on gives ok; store off with the index off gives ok. In `continuity.ts` the case `ls.state === "off"` skips the index entirely ("the index only serves the local KO store").
- `sf1-dev doctor` with the variable set: `local KO store: off (SF1_LOCAL_STORE_URL=off)`, `embedder + index: not used (no local KO store; SF-1 searches its own store)`.
- The launcher's write-back line also has an explicit off branch ("write-back: off (no local store route)").

### What turning the store off costs
- Typed-decision write-back to the local store stops (it is on by default).
- No semantic index. Search is already keyword-only today, so nothing observable is lost.
- The 4 KOs in the service's database were not inspected.

### Not verified
- No interactive TUI launch was run with the store off; only the doctor and the health classifier were.
- `local_index.py` and `archive_index.py` background processes are running now; whether they exit when the store is off was not checked.
- Whether removing the units leaves the embed-venv file or `~/.sapience/sf1/` directories needing manual cleanup was not checked.

## Decisions

- Outcome (a), drop, is chosen. Outcome (b), keep and upgrade, is rejected for the reasons in the summary above.
- The change lands in two steps in this repository: first the wrapper default (reversible, needs only a rebuild), then the unit removal.
- The doctor, guard, banner and footer work stays in the sf1-engine repository and is not folded in here.

## Recommendations

1. In `packages/sf1-dev.nix`, export `SF1_LOCAL_STORE_URL` defaulting to `off`, keeping the existing "an explicit value wins" convention. Rebuild, then run `sf1-dev doctor` and confirm no degraded line and `local KO store: off`.
2. Before removing anything, inspect the 4 KOs in the service's store and keep or export any that matter.
3. In `modules/home/services/sf1-local-memory.nix`, remove the `sf1-local-store` unit, the `sf1-embed-models` unit and the embed-venv file; keep `packages/sf1-engine-python.nix`, which the wrapper's `SF1_ENGINE_PY` still needs.
4. Confirm the two background index processes exit, and remove the leftover `~/.sapience/sf1/local-index`, `embed-venv` and `embed-models` directories only after the user agrees.
5. Verify with a real launch: no per-minute 404 in the journal, no `sf1-local-store` unit, and the startup banner has no degraded lines. Run `nix flake check`.

## Risks & Mitigations

- Write-back to the local store stops: acceptable, since the store holds 4 KOs and is not the plugin's working store; mention it in the task's summary.
- A later move to a real local store (the person's own Engram database with engram 6.7.6): set `SF1_LOCAL_STORE_URL` back to the store's URL and re-add the units; nothing here blocks that.
- Unit removal is less reversible than the wrapper default: do step 1 and verify before step 3.

## Appendix

- Remaining startup-banner lines (rerank, note-taker, ripgrep, no-Chinese-labs, main conversation) and the footer and brief content are printed by sf1-engine's launcher and plugin, not by this service; a separate sf1-engine task covers them.
- Related sf1-engine work: the lab MCP guard that still blocks memory tools and the doctor's engine-python check.

## Progress Note

Step 1 of the recommendations is done in the working tree and committed, but not switched in: `packages/sf1-dev.nix` now exports `SF1_LOCAL_STORE_URL` defaulting to off. Built with `nix build .#homeConfigurations.benjamin.pkgs.sf1-dev` (no switch); the built wrapper's doctor, run with the variable unset, shows `local KO store: off` and `embedder + index: not used`. A shell that already exports the variable (a running sf1-dev session does) keeps its value, because an explicit value wins. The same edit also defaults `SF1_BRIEF` to off, which stops the morning-brief card, the launcher's brief print, and the detached brief build; `SF1_BRIEF=on` restores it. Steps 2 to 4 are still open, and the switch to the new wrapper has not been run.
