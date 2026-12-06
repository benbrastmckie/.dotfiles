# Phase 4 Handoff: Bring docs/sf1-dev-memory.md onto the arrangement that exists

**Immediate Next Action**: Phase 5 — run `nix flake check` and `home-manager switch` on the
final tree, confirm all end-state assertions hold together in one pass, record the measured
memory reclaim, write the user-run cleanup block and the unperformed-interactive-launch note
into the task summary.

**Current State**: Phase 4 completed. Plan file is current (`[COMPLETED]` heading, all checklist
items annotated). `docs/sf1-dev-memory.md` is fully rewritten: no reference to
`sf1-local-store`/`sf1-embed-models`/`services.sf1-local-memory` survives, no record-versioning
language (`no longer`/`previously`/`formerly`/`used to`/`superseded`) is present, and no task
numbers appear. The engram version gap and the plugin-suite test-count breakdown (876/846/3/27,
and the 19/7/1 sub-breakdown) are carried over unchanged — confirmed via `git diff` read-through,
which shows every changed hunk is prose and those figures sit outside any hunk.
`bash .claude/scripts/verify-deploy.sh --skip-slow --only-gate 4 /home/benjamin/.dotfiles` passes
gate 4 (task-reference lint). `nix flake check` still passes (docs changes do not touch any nix
check surface).

**Key Decisions Made**: Kept the `## Two Python environments, one checkout` section heading
rather than renaming it — the section genuinely still covers both the engine and embedder
environments, so the heading remains accurate; only the "serves two roles" framing inside the
section was dropped.

**Deviations from Plan**: None of substance — the heading-retitle task item was satisfied by
confirming the existing heading is still accurate rather than by picking a new one; annotated
inline.

**What NOT to Try**: Do not re-add anything describing `sf1-local-store`/`sf1-embed-models` to
this document going forward — Phase 3 already removed both units and the module that declared
them, so nothing in the live configuration would back such a description.

**References**: Plan path `specs/151_sf1_local_store_missing_changes_endpoint/plans/02_drop-local-store-and-index.md`,
current phase: 4 (completed), next phase: 5 (final).
