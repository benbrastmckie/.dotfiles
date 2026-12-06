# Implementation Summary: Drop the local KO store and the local index

- **Task**: 151 - Drop the sf1-local-store service and run sf1-dev with no local KO store and no local index
- **Status**: [COMPLETED]
- **Started**: 2026-12-06T03:33:54Z
- **Completed**: 2026-12-06T03:57:40Z
- **Effort**: ~45 minutes
- **Dependencies**: None
- **Artifacts**:
  - plans/02_drop-local-store-and-index.md
  - reports/01_seed-local-store-findings.md
  - reports/02_two-switches-live-state-verification.md
- **Standards**: summary-format.md, status-markers.md, artifact-management.md, tasks.md

## Overview

`sf1-dev` now runs with no local KO store and no local index: both `SF1_LOCAL_STORE_URL` and
`SF1_LOCAL_INDEX` default to `off` in `packages/sf1-dev.nix`, the `sf1-local-store` and
`sf1-embed-models` systemd user units and the module that declared them are gone from the
configuration and from the live generation, the two orphaned `local_index.py --serve` processes
were killed, and `docs/sf1-dev-memory.md` describes the arrangement that now exists. All five
phases of the plan completed; `nix flake check` and `home-manager switch --flake .#benjamin`
both pass on the final tree.

## What Changed

- `packages/sf1-dev.nix` — exports `SF1_LOCAL_INDEX` defaulting to `off` (alongside the
  already-live `SF1_LOCAL_STORE_URL=off`), with the header's override list and rationale
  updated, and the stale `checkout` module cross-reference reworded.
- `modules/home/services/sf1-local-memory.nix` — deleted outright (`git rm`): both systemd units,
  the embed-venv `home.file` entry, and the four options (`enable`, `checkout`, `port`,
  `embedHome`) whose only consumers were those units.
- `modules/home/default.nix` — the deleted module's import removed from the service-modules list.
- `home.nix` — the `services.sf1-local-memory.enable = true;` stanza and its preceding comment
  block removed.
- `packages/sf1-engine-python.nix`, `packages/sf1-embed-python.nix`,
  `overlays/unstable-packages.nix` — header/trailing comments reworded to describe the one
  remaining consumer of each environment, rather than citing the deleted module.
- `docs/sf1-dev-memory.md` — rewritten: the configuration table, the Python-environment section,
  a new "Why both switches are off, and what that costs" section (replacing the removed store/
  embedder section), the broken-engram-version section (engram gap and plugin-suite figures kept
  unchanged, DEGRADED-prediction sentences dropped), the morning-brief correction, and the
  standing-constraints/durability sections all now describe the current, unit-free arrangement.

## Decisions

- `modules/home/services/sf1-local-memory.nix` is deleted outright rather than trimmed to zero
  units: its single `.override { inherit (cfg) checkout; }` call site fed only the store unit's
  `ExecStart`, while `packages/sf1-dev.nix` resolves `sf1-engine-python` through the overlay's
  plain `callPackage ... { }` with no override, so deleting the module cannot affect
  `SF1_ENGINE_PY`.
- `packages/sf1-embed-python.nix` and its overlay registration stay, with comments reworded: the
  torch-free embedder environment remains buildable for a future re-provisioning, at zero runtime
  cost once nothing references it.
- The index-off behavior is verified by a direct spawn-gate probe (`local_index.disabled()`)
  plus sustained process absence, not by an interactive launch, which an agent dispatch cannot
  drive.
- The leftover on-disk state (below) is not deleted by this implementation; the user decided to
  keep it for now and run the listed commands themselves when ready.

## Plan Deviations

- `local_index.disabled()` returns a reason STRING (`'SF1_LOCAL_INDEX is not on'` under `off`,
  `''` under `on`), not a literal Python boolean. `bool(disabled())` matches the plan's intended
  discrimination exactly (`True` under `off`, `False` under `on`); recorded rather than silently
  reporting a literal `True`/`False` the function never returns.
- `overlays/unstable-packages.nix`'s Phase 3 task named only the `sf1-engine-python` registration
  comment; the neighboring `sf1-embed-python` registration comment also cited the deleted module,
  so both were reworded to satisfy the phase's own "no reference survives" criterion.
- `docs/sf1-dev-memory.md`'s "retitle the engine-python material" task item was satisfied by
  confirming the existing `## Two Python environments, one checkout` heading is still accurate
  (the section genuinely covers both environments) rather than by picking a new heading.
- `ps -eo args | grep -c '[l]ocal_index.py'` twice transiently reported `2` during Phases 2 and 5
  even though no such process existed (confirmed immediately by `ps aux | grep -i local_index.py`
  returning nothing, and by an immediate repeat of the identical command returning `0`). Not a
  respawn; recorded as a measurement artifact (`issue-record.sh`, class "measurement artifact",
  severity minor) so a future run does not mistake a transient count for a real respawn.

## Impacts

- Search is keyword-only against SF-1's own hosted store; no local, typed-decision write-back
  happens. This is an accepted cost, not a regression — the vendored engram 5.6.0 implements no
  `/changes` route, so an index here could never have reached `hybrid` regardless.
- Measured memory reclaim: the store unit's own final systemd accounting line recorded
  `685M memory peak, 307.3M memory swap peak` (matching the plan's carried-forward ~685 MiB peak
  figure); the two index-server processes held `rss` of ~40 MiB and ~37 MiB immediately before
  being killed. The task description's "roughly 900 MB" is a peak-time figure, not a
  simultaneous-snapshot one; the actual reclaim is whatever fraction of that peak was resident at
  the moment of the change, confirmed now at zero (no store, no index servers, no port listener).
- The per-minute `/changes` 404 is gone: the `sf1-local-store` unit's complete journal history
  now ends at its own "Stopped" line, with zero further entries of any kind.
- `nix flake check` and `home-manager switch --flake .#benjamin` both pass on the final tree, and
  the switch is idempotent (no unit re-appears on a repeat run).

## Follow-ups

**User-run on-disk cleanup** (not executed by this implementation; the user decided to keep
these for now):

```bash
rm -rf ~/.sapience/sf1/local-index       # 64K
rm -rf ~/.sapience/sf1/embed-models      # 79M
rm -f  ~/.local/share/sf1-local-memory/ko-memory.db   # 204K, holds the 4 already-documented KOs
```

Note: `~/.sapience/sf1/embed-venv` (previously ~12K) is already gone — home-manager's own
"Cleaning up orphan links" activation step removed the `home.file`-managed symlink and its empty
parent directory as a side effect of the Phase 3 switch, not of a user-run command. No command is
needed for that path. Re-provisioning any of the remaining three paths later means re-downloading
the ONNX models (`embed-models`) and re-seeding the KO database.

**Unperformed interactive confirmation** (structurally cannot be performed from an agent
dispatch, which cannot drive the OpenCode TUI): launch `sf1-dev` interactively, make at least one
MCP memory-search call, then confirm `ps -eo args | grep -c '[l]ocal_index.py'` stays `0` and the
TUI footer shows no degraded line. Not performed here; the mechanical substitute used instead
(the `local_index.disabled()` spawn-gate probe plus sustained process absence) is recorded in
Phase 2's verification.

**Out of scope, tracked elsewhere**: the engram 5.6.0-vs-6.7.6 version gap, the missing
`/changes` route, and the engine guard/doctor/startup-banner/TUI-footer code all belong to the
sf1-engine repository, tracked there as the engram route-contract work.

## References

- `specs/151_sf1_local_store_missing_changes_endpoint/plans/02_drop-local-store-and-index.md`
- `specs/151_sf1_local_store_missing_changes_endpoint/reports/01_seed-local-store-findings.md`
- `specs/151_sf1_local_store_missing_changes_endpoint/reports/02_two-switches-live-state-verification.md`
- `docs/sf1-dev-memory.md`
