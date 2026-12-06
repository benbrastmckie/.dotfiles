# Phase 1 Handoff: Default SF1_LOCAL_INDEX to off in the sf1-dev wrapper

**Immediate Next Action**: Phase 2 — re-identify the live `local_index.py --serve` processes,
probe `local_index.disabled()` under `SF1_LOCAL_INDEX=off`/`=on`, kill the processes once, and
confirm the per-minute 404 stops.

**Current State**: Phase 1 completed. Plan file is current (`[COMPLETED]` heading, all checklist
items annotated). `packages/sf1-dev.nix` now exports `SF1_LOCAL_INDEX` defaulting to `off`, with
the header's override list and a new rationale paragraph. `nix flake check` passes (`all checks
passed!`), `home-manager switch --flake .#benjamin` succeeded, the live wrapper
(`~/.nix-profile/bin/sf1-dev`) carries exactly one `export SF1_LOCAL_INDEX=` line (line 29), and
`sf1-dev doctor` shows `local KO store: off`, `embedder + index: not used`, and zero occurrences
of `MEMORY DEGRADED`.

**Key Decisions Made**: Added the `SF1_LOCAL_INDEX` rationale as its own new paragraph in the
header comment rather than extending the existing `SF1_LOCAL_STORE_URL` paragraph — keeps each
switch's rationale independently readable, matching the plan's "two switches, not one" framing.

**Deviations from Plan**: None of substance — one presentational choice (separate paragraph vs.
extending the existing one) is annotated inline on the corresponding checklist item.

**What NOT to Try**: `sf1-dev doctor` does not exercise the index spawn path (it never calls
`sapience_pick.py`'s `ensure_started()`), so its output is not evidence the index stays down —
Phase 2's direct `disabled()` probe and process-absence checks are the actual evidence for that
half.

**References**: Plan path `specs/151_sf1_local_store_missing_changes_endpoint/plans/02_drop-local-store-and-index.md`,
current phase: 1 (completed), next phase: 2.
