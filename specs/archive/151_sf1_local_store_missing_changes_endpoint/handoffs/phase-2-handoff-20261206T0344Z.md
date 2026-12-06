# Phase 2 Handoff: Prove the spawn gate is closed and clear the orphaned index servers

**Immediate Next Action**: Phase 3 — delete `modules/home/services/sf1-local-memory.nix`, drop
its import from `modules/home/default.nix` and its enable stanza from `home.nix`, reword the
comments in `packages/sf1-engine-python.nix`, `packages/sf1-embed-python.nix`,
`overlays/unstable-packages.nix` and `packages/sf1-dev.nix` that cite the removed module, then
`nix flake check` and `home-manager switch --flake .#benjamin`.

**Current State**: Phase 2 completed. Plan file is current (`[COMPLETED]` heading, all checklist
items annotated). No repository files were touched this phase (process/journal state only, per
plan). Both orphaned `local_index.py --serve` processes (PIDs 2106602, 2106703) were killed
cleanly on SIGTERM; zero such processes run now and stayed at zero through a subsequent `sf1-dev
doctor` call. The per-minute 404 against `/changes` has stopped in both the journal
(`sf1-local-store` unit) and both per-model `index.log` files.

**Key Decisions Made**: None beyond the Phase 2 Tier Justification already in the plan.

**Deviations from Plan**: One, annotated inline on the checklist — `local_index.disabled()`
returns a reason STRING (`'SF1_LOCAL_INDEX is not on'` under `=off`, `''` under `=on`), not a
literal Python `True`/`False`. `bool(disabled())` matches the plan's intended discrimination
(`True` under `=off`, `False` under `=on`) exactly; recorded via `issue-record.sh` (class: "plan
premise correction", severity: minor) rather than silently reporting a literal `True`/`False`
the function never actually returns.

**What NOT to Try**: Do not treat `sf1-dev doctor`'s clean output as evidence the index spawn
path stays closed under real use — doctor never calls `sapience_pick.py`'s `ensure_started()`.
The decisive evidence is the `disabled()` probe plus the sustained zero process count, both
already captured this phase.

**References**: Plan path `specs/151_sf1_local_store_missing_changes_endpoint/plans/02_drop-local-store-and-index.md`,
current phase: 2 (completed), next phase: 3.
