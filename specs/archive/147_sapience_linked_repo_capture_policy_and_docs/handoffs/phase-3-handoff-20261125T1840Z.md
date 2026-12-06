# Phase 3 Handoff — Task 147

**Immediate Next Action**: Begin Phase 4 (write the owner-facing sf1-engine capture-map handover
record).

**Current State**: Phase 3 completed (atomic-batch, one commit). Plan file is current.

**Key Decisions Made**:
- `sapience_cli.py`'s seeding rationale in `wrappers.nix` is adapted to the flake's own portable
  voice, dropping the live module's repo-specific `hooks`-enforced-key detail (irrelevant to a
  standalone, shareable flake).

**Deviations from Plan**:
- The bare `grep -c "\.py\"" packages/sapience-flake/lib/wrappers.nix` verification bullet
  returns 40 over the whole file (many unrelated quoted `.py` references in shell script bodies),
  not 11. Scoped the count to each payload array's own line range instead, which correctly
  returns 7 + 4 = 11. Annotated in the plan file.
- `bash .claude/scripts/verify-touched.sh packages/sapience-flake/lib/wrappers.nix
  packages/sapience-flake/README.md` surfaced 2 failing suites unrelated to this phase's files
  (`test-common-lib.sh`, `test-deploy-baseline-lib.sh` — pre-existing deploy-staleness and
  gate-cache noise, neither referencing sapience or nix files). Logged via `issue-record.sh` and
  deferred to the batch-level full gate.

**What NOT to Try**: Do not attempt to fix `test-common-lib.sh`'s deploy-staleness finding from
within this task — that is a `.claude/` redeploy concern, out of this task's scope and file_scope.

**References**: Plan path
`specs/147_sapience_linked_repo_capture_policy_and_docs/plans/01_linked-repo-capture-policy-docs.md`;
completed phase: 3; next phase: 4.
