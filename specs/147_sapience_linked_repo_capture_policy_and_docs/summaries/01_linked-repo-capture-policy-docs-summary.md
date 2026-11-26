# Implementation Summary: Sapience linked-repo capture policy and docs

**Completed**: 2026-11-25
**Duration**: ~1 hour

## Overview

Corrected two wrong count claims in `docs/sapience.md` against installed state, added a new
section stating the owner's two-gate capture ruling (a repository link file does not imply
capture) together with the enable procedure and the no-Nix-option rationale, recorded why the
installed client carries no repo-link resolver, reconciled the standalone flake mirror's payload
list and README count against the live module, and handed the owner a durable record for
enabling Sapience capture on the `sf1-engine` repository without touching
`~/.sapience/config.json` directly.

## What Changed

- `docs/sapience.md` — six count claims corrected (three grant: eleven → seven; three payload:
  ten/10 → eleven/11), a new `### Linked repositories and the capture map` subsection under
  `## Design decisions`, and a new bold-lead paragraph under `## Known gaps` on the resolver's
  absence.
- `packages/sapience-flake/lib/wrappers.nix` — `optionalPayload` extended with
  `"sapience_cli.py"` (now 4 entries, matching the live module's 7+4=11).
- `packages/sapience-flake/README.md` — license-evidence count corrected to eleven files, with
  `sapience_cli.py` inserted into the alphabetical filename enumeration.
- `specs/147_sapience_linked_repo_capture_policy_and_docs/records/01_owner-handover-capture-map-entry.md` —
  new owner-facing handover: the exact `sapience projects on <path>` command, the equivalent
  config entry, the `target: "personal"` justification sourced from `sapience_capture.py`, the
  lock-timing cross-reference, and the content-profile implication.

## Decisions

- Phase 3's `sapience_cli.py` seeding-rationale comment in the flake mirror drops the live
  module's repo-specific `hooks`-enforced-key detail, since the standalone flake is meant to be
  portable and shareable independent of this repository's own settings wiring.
- The Phase 4 handover states `target: "personal"` as an account-state fact (no
  `company_token`/`company_project`/`company_org` key exists, and `_TARGET_RE`/`targets_for()`
  in the client source admit no other value without one), not a convention choice — holding even
  though `sf1-engine` is linked to a project shared with other people.
- No `programs.sapience.*` Nix option was added for `capture.projects`; the new docs subsection
  states explicitly why (`~/.sapience/config.json` is vendor/app-written mutable state under a
  two-way sync with no stable declarative convergence point).

## Plan Deviations

- **Phase 1** verification bullet `grep -c -i "eleven" docs/sapience.md` → 0 contradicted the
  phase's own Tasks list (which deliberately leaves the word "eleven" at two payload-count
  sites). Corrected in the plan; actual result is 2, which is the intended outcome, confirmed
  instead by the more specific grant-count greps.
- **Phase 3** verification bullet `grep -c "\.py\"" packages/sapience-flake/lib/wrappers.nix` →
  11 instead returns 40 over the whole file (many unrelated quoted `.py` references in shell
  script bodies). Scoped the count to each payload array's own line range instead (7 + 4 = 11).
- **Phase 3 and Phase 5**: `bash .claude/scripts/verify-touched.sh` on this task's touched files
  surfaced 2 pre-existing, unrelated failing suites (`test-common-lib.sh`,
  `test-deploy-baseline-lib.sh`) — traced to a known deploy-staleness symptom and an unrelated
  gate-cache control-test, neither referencing sapience or this task's files. Logged via
  `issue-record.sh` and deferred to the batch-level full gate rather than treated as a scope
  regression.
- **Phase 4**: the plan's "four existing entries" phrasing for `~/.sapience/config.json`'s
  `capture.projects` conflated the *enabled* subset (4) with the total entry count (12); the
  handover record states both numbers precisely.
- **Phase 4**: the plan's Risk table misattributed a "grant-count fix" and the capture-policy
  dependency to held sibling task 148's item 4 / item 2. Checked `specs/TODO.md` directly: the
  grant-count item is task 145's (148's EXPANDED parent), and the capture-policy dependency is
  148's item 4, not item 2. The handover record carries the corrected attribution.
- **Phase 5**: the count-sweep regex as literally written also matched the now-correct "eleven
  `.py` files" payload statement (its backtick alternation branch); narrowed to target only the
  grant-count claim, which returns clean. The `sf1-engine` sweep also hit `docs/sf1-hub.md`,
  confirmed pre-existing and untouched by this task via `git diff` against the pre-task commit.

None of these deviations required a route around a blocker — all are plan-precision corrections
confirmed against live state and logged non-fatally via `issue-record.sh`.

## Verification

- `nix flake check` equivalent: `bash scripts/pre-push-checks.sh` exits 0 (statix, deadnix,
  nixfmt, shellcheck clean) for the `wrappers.nix` change.
- Grant count: 7, matching the source-store `settings-fragment.json` and all three corrected
  docs sites.
- Payload count: 11 (`ls ~/.sapience/*.py`), matching docs, `modules/home/services/sapience.nix`,
  and `packages/sapience-flake/lib/wrappers.nix` (7 required + 4 optional in each).
- License-evidence grep over all eleven installed `.py` files: zero matches, confirming the
  restated README claim.
- `~/.sapience/config.json`'s `capture.projects` confirmed unchanged throughout (twelve entries,
  four enabled, no `sf1-engine`).
- Gate 4 (task-reference lint): PASS, re-confirmed after each docs phase.
- Scoped `verify-touched.sh` over the full touched set: 74 passed / 2 failed (pre-existing,
  unrelated) / 10 skipped — deferred per this dispatch's Batch Gate Deferral directive; the
  complete gate set (`verify-deploy.sh` full) is deferred to the orchestration close.

## Notes

The two pre-existing `verify-touched.sh` suite failures (`test-common-lib.sh`,
`test-deploy-baseline-lib.sh`) are unrelated to this task's files and were logged via
`issue-record.sh` rather than fixed here, since remedying the deploy-staleness symptom
`test-common-lib.sh` reports requires a `.claude/` redeploy, which is out of this task's scope.
A non-blocking `user_decision` on `.return-meta.json` surfaces the `sf1-engine` capture
enablement choice for the owner's review; the recommended option is to leave it
linked-but-un-enabled, consistent with this task's own non-goal of not applying the entry itself.
