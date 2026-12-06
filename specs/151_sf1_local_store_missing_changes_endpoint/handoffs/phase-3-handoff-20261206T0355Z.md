# Phase 3 Handoff: Remove the units, the module, and every reference to it

**Immediate Next Action**: Phase 4 — rewrite `docs/sf1-dev-memory.md` to describe the current
arrangement (no `services.sf1-local-memory.*`, no local KO store, no index, keyword-only
search), checked against `.claude/rules/no-record-versioning-in-deliverables.md` and
`.claude/rules/no-task-references-in-deliverables.md`.

**Current State**: Phase 3 completed. Plan file is current (`[COMPLETED]` heading, all checklist
items annotated). `modules/home/services/sf1-local-memory.nix` is deleted (`git rm`); its import
is gone from `modules/home/default.nix`; its enable stanza and comment block are gone from
`home.nix`; `packages/sf1-engine-python.nix`, `packages/sf1-embed-python.nix`,
`overlays/unstable-packages.nix` and `packages/sf1-dev.nix` no longer cite the deleted module.
`nix flake check` passes (`all checks passed!`). `home-manager switch --flake .#benjamin`
succeeded, and its own activation log printed `Stopping units: sf1-embed-models.service,
sf1-local-store.service`. Post-switch: `systemctl --user is-active sf1-local-store` is
`inactive`, `systemctl --user cat sf1-local-store` reports no such unit, no unit symlink remains
under `~/.config/systemd/user/default.target.wants/`, `~/.sapience/sf1/embed-venv/bin/python`
does not exist, and `curl -sS -m 2 http://127.0.0.1:8741/v1/list` fails to connect.

**Key Decisions Made**: Reworded BOTH overlay registration comments in
`overlays/unstable-packages.nix` (`sf1-engine-python` and `sf1-embed-python`), not only the one
the plan's task list named for that file, since both cited the now-deleted module.

**Deviations from Plan**: One, annotated inline — the `overlays/unstable-packages.nix` task
named only the `sf1-engine-python` registration comment, but the neighboring
`sf1-embed-python` registration comment also cited the deleted module, so both were reworded to
satisfy the phase's own "no reference survives" verification criterion.

**What NOT to Try**: `docs/sf1-dev-memory.md` still names `sf1-local-store` (deliberately
deferred per the plan's own Phase 3 task list) — do not treat that as a Phase 3 regression; it
is Phase 4's own scope.

**References**: Plan path `specs/151_sf1_local_store_missing_changes_endpoint/plans/02_drop-local-store-and-index.md`,
current phase: 3 (completed), next phase: 4.
