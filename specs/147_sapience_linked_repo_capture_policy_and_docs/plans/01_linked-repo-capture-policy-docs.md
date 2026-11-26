# Implementation Plan: Task #147

- **Task**: 147 - Sapience linked repo capture policy and docs
- **Status**: [IMPLEMENTING]
- **Effort**: 3.25 hours
- **Dependencies**: None
- **Research Inputs**: specs/147_sapience_linked_repo_capture_policy_and_docs/reports/01_linked-repo-capture-policy.md
- **Artifacts**: plans/01_linked-repo-capture-policy-docs.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false

## Overview

The owner's ruling (link file and capture map are independent gates) is already implemented in
the installed client and already recorded in the sapience extension's own context tree; what is
missing is `docs/sapience.md`'s own statement of it, scoped to this machine. Alongside that, two
count claims in `docs/sapience.md` are wrong in opposite directions (grants: eleven stated,
seven real; payload: ten stated, eleven real), and the standalone flake mirror carries the
reciprocal payload-list drift the task's item (4) directs be corrected "whichever is wrong". The
plan lands the two count corrections first (mechanical, independently verifiable), then the two
prose additions, then the flake-mirror fix, then hands the owner the `sf1-engine` capture-map
entry as a durable record under this task's own `records/` directory — never a
`~/.sapience/config.json` edit.

### Research Integration

Every factual claim this plan directs into the docs is sourced from the research report, not
re-derived here:

- **Two gates, independently enforced**: `sapience_cli.py`'s `folder_allowed(cwd)` gates every
  Claude Code hook; `upload.py`'s sync path reads `_sc.effective(cfg)`/`_sc.allows()` the same
  way. The link file (`.sapience/project.json`) has no read-side effect on passive capture at
  all (report Finding 1).
- **Enable procedure, two independent routes**: the app's capture-settings panel, adopted on the
  next sync inside `capture_sync()` (`upload.py:1090`, which polls `GET /v1/capture` and
  rewrites `config.json`'s `capture` key when `panel_at` is newer); or locally via
  `sapience projects on <path>` (`upload.py:1198` `projects_cli` → `sapience_capture.set_project()`).
- **Why no Nix option**: `capture_sync()` is bidirectional (adopts a newer app-side edit AND
  POSTs the machine's copy back), so a declaratively written `capture.projects` has no stable
  convergence point (report Finding 1, closing paragraph).
- **Counts**: seven `mcp__sapience__*` grants in the source-store `settings-fragment.json`;
  eleven `.py` files installed and seeded (`requiredPayload` 7 + `optionalPayload` 4) (Findings
  2 and 3).
- **Mirror drift**: `packages/sapience-flake/lib/wrappers.nix`'s `optionalPayload` has three
  entries, missing `sapience_cli.py`; `packages/sapience-flake/README.md:325` says "ten"
  consistently with that stale list (Finding 4).
- **`target` semantics**: `_TARGET_RE` in `sapience_capture.py` admits `personal` or
  `company:<slug>`; `targets_for()` offers the latter only for an account carrying a real
  company slug, and `~/.sapience/config.json` has no `company_token`/`company_project`/
  `company_org` key at all — so `personal` is the only honest value, by account state rather
  than by convention (Finding 6).
- **Resolver absence**: zero references to `project.json`, `project_cid`, or `people/projects`
  anywhere in the installed payload; the module pins nothing and `sapience_upkeep.py`'s daily
  `auto_update()` (lines 439-468) refreshes by per-file sha256 against `GET /v1/client/version`,
  so the client gains the resolver the day the host serves it (Finding 5).

### Prior Plan Reference

No prior plan.

### Roadmap Alignment

No `roadmap_path` was provided in this dispatch's context, so no roadmap consultation was
performed and no roadmap phases are added.

## Goals & Non-Goals

**Goals**:
- `docs/sapience.md` states the two-gate ruling, what a linked-but-un-enabled repository does,
  and both enable routes, plus why this module does not manage `capture.projects`.
- `docs/sapience.md` records why the installed vendor client carries no repo-link resolver, in
  terms of the module's existing unpinned-mutable-payload design.
- Both count claims in `docs/sapience.md` match the installed state (seven grants, eleven
  payload files), with the three unrelated uses of "ten" left untouched.
- The standalone flake mirror's payload list and its README's count agree with the live module.
- The `sf1-engine` capture-map entry, its `target` value justification, its timing caveat, and
  its classifier-profile implication are handed to the owner as a durable record.

**Non-Goals**:
- Editing `~/.sapience/config.json`, or running `sapience projects on <path>`. Applying the
  entry is explicitly the owner's action.
- Adding any `programs.sapience.*` Nix option for `capture.projects`.
- Changing `modules/home/services/sapience.nix`'s payload lists — they are already correct.
- Introducing any new machine-specific absolute path into a committed file beyond what
  `docs/sapience.md` already carries. `~/Projects/Sapience/sf1-engine` stays confined to
  `specs/**`.
- Waiting on, or anticipating, any vendor release.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| A blind `ten` → `eleven` substitution corrupts `docs/sapience.md:245` ("about ten minutes") or `:319` ("ten-fold") | M | M | Phase 1 edits by anchored unique string per occurrence, never `replace_all`; its verification re-greps and asserts both unrelated lines are byte-identical |
| The `sf1-engine` absolute path leaks into `docs/sapience.md` or the flake README | M | L | Phase 2 forbids naming any repository; Phase 5 greps every non-`specs/**` touched file for `sf1-engine` and for new `/home/benjamin` occurrences |
| Fixing the flake mirror's list without its README line reintroduces drift in the other direction | L | M | Phase 3 treats both edits plus the re-run license grep as one indivisible unit (`atomic-batch`) |
| The flake README's license claim ("zero matches across all ten client `.py` files") becomes false once an eleventh filename is added to its enumeration | M | L | Phase 3 re-runs the case-insensitive grep over all eleven installed files before changing the count; at plan time it returned zero matches, so the claim is expected to hold, but the phase confirms rather than assumes |
| Task 148 (`[hold]`, `sapience_client_repo_link_update_and_verification`) carries overlapping items (its own item 4 is this task's grant-count fix; its description also cites "the ten Python files") | L | H | Phase 4's handover record notes which of 148's items this task discharges; no edit is made to another task's state or description from here |
| A reader later re-conflates the two gates (the exact failure mode `sapience_capture.py`'s own docstring records, which pushed company knowledge into a personal brain) | H | L | Phase 2 states the independence explicitly in both directions — link-without-capture and capture-without-link are both normal states |
| An owner applies the handed-over command while an extraction holds `.run.lock` | M | L | Phase 4's record cross-references `docs/sapience.md`'s existing "One bootstrap at a time" section rather than asserting new lock behavior |

## Implementation Phases

**Dependency Analysis**:
| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1, 3, 4 | -- |
| 2 | 2 | 1 |
| 3 | 5 | 1, 2, 3, 4 |

Phases within the same wave can execute in parallel. Phases 1 and 2 both edit
`docs/sapience.md` and are therefore deliberately serialized; Phases 3 and 4 touch disjoint
files and are free to run alongside Phase 1.

**No coupled generated surface exists for this task's edits.** A repo-wide sweep at authoring
time (`grep` for the count claims outside `specs/**` and the deployed `.claude/**` tree) found
the six occurrences in `docs/sapience.md` and the one in `packages/sapience-flake/README.md`
and nothing else: `scripts/check-sapience-hooks.sh` asserts no count, `README.md` only links to
the doc, and no generated index, inventory, or doc-sync pin derives a quantity from either file.
No phase below therefore owes a generated-artifact declaration or a regeneration step.

---

### Phase 1: Correct the grant and payload counts in docs/sapience.md [COMPLETED]

**Goal**: Both count claims in `docs/sapience.md` match the installed state — seven
`mcp__sapience__*` grants, eleven seeded `.py` files — with every unrelated use of "ten" left
exactly as it stands.

**Tasks**:
- [x] Re-run the locating grep before editing (line numbers below are from authoring time and
      shift as edits land):
      `grep -n -iE "eleven|\bten\b|\(10 files\)" docs/sapience.md` *(completed — confirmed all
      six authoring-time line numbers still held before editing)*
- [x] Grant count, three occurrences, `eleven` → `seven`:
      the "What is installed" table row beginning `| Five hooks and eleven tool grants |`
      (authoring-time line 59); the "Why the hooks live in the repo" sentence
      `and eleven \`mcp__sapience__*\` grants do NOT live in this file` (line 743); the
      "Rollback" opening `The five hooks and eleven tool grants go away` (line 957).
- [x] Payload count, three occurrences, `ten`/`10` → `eleven`/`11`:
      the intro paragraph's `ten pure-stdlib Python 3 files` (line 16); the "What is installed"
      table cell `` | `~/.sapience/*.py` (10 files) | `` (line 49); "Not packaged as a
      derivation"'s `no headers in the ten \`.py\` files` (line 565).
- [x] Edit each occurrence with its own anchored unique `old_string`. Do NOT use a
      `replace_all` substitution on the bare words `ten` or `eleven`.
- [x] Confirm the two unrelated occurrences are untouched: line 245's
      `"Mac + Python 3 · about ten minutes"` and line 319's `Seeing the rate drop ten-fold`.

**Timing**: 0.5 hours

**Depends on**: none

**Verification Tier**: prose

**Scope Hypothesis**: exactly six count occurrences need correcting in `docs/sapience.md`
(authoring-time lines 16, 49, 59, 565, 743, 957 — three grant, three payload), and exactly two
occurrences of "ten" in the same file (lines 245, 319) are unrelated usages that are
deliberately EXCLUDED from this phase's edits. The implementer confirms by re-running the
locating grep above before the first edit and comparing its hit set against this list; a
seventh count occurrence, or a shifted line, means re-deriving the set from the grep rather
than trusting these numbers.

**Tier Justification**: `suite_selection_select docs/sapience.md` was run at authoring time and
returned `__FULL_SWEEP__` as its entire output (no suite covers this consumer-tree,
non-`specs/**` markdown file), so per plan-format.md's sub-case (c) the covering check is
`bash .claude/scripts/verify-deploy.sh --only-gate 4` (the task-reference lint, the one gate
that is real in a deploy-consumer repo) alongside the `prose` row's diff read-through.

**Files to modify**:
- `docs/sapience.md` - six count claims corrected (three grant, three payload)

**Verification**:
- `grep -c -i "eleven" docs/sapience.md` returns 2 *(deviation: corrected — this phase's own
  Tasks list converts two payload-count occurrences, lines 16 and 565, from "ten" to the word
  "eleven", so after the prescribed edit the word "eleven" correctly remains at those two payload
  sites; the literal "returns 0" bullet as originally written contradicts the Tasks list it is
  meant to verify. Superseded by the more specific grant-count checks below, which do return the
  expected result)*.
- `grep -n -i "\bten\b" docs/sapience.md` returns exactly two hits, and both are the
  "about ten minutes" and "ten-fold" lines — byte-identical to their pre-edit content
  (`git diff docs/sapience.md` shows no hunk touching either).
- `grep -n "(11 files)" docs/sapience.md` returns the "What is installed" table row.
- `grep -c -E "seven tool grants|seven \`mcp__sapience__\*\` grants|\`mcp__sapience__\*\` grants" docs/sapience.md` shows the three grant sites now read "seven".
- `ls ~/.sapience/*.py | wc -l` returns 11, and
  `jq -r '.permissions.allow[] | select(startswith("mcp__sapience__"))' /home/benjamin/.config/nvim/agent-system/extensions/sapience/settings-fragment.json | wc -l`
  returns 7 — the two numbers the edited text now asserts, read from the installed state and the
  source store (never the stale deployed `.claude/` mirror).
- Diff read-through confirming every changed hunk lies inside prose or a table cell.
- `bash .claude/scripts/verify-deploy.sh --only-gate 4` passes.

---

### Phase 2: State the two-gate ruling, the enable procedure, and the resolver gap in docs/sapience.md [COMPLETED]

**Goal**: `docs/sapience.md` carries the owner's ruling, what a linked-but-un-enabled repository
actually does, both enable routes, why `capture.projects` stays outside declarative management,
and why the installed client has no repo-link resolver.

**Tasks**:
- [x] Add a new `### Linked repositories and the capture map` subsection under
      `## Design decisions`, placed immediately before the existing
      `### The work/personal classifier is off` subsection (authoring-time line 668) so the
      content-profile cross-reference reads forward into it.
- [x] In that subsection, state the ruling: the two gates are independent. A repository link
      file (`.sapience/project.json`) decides only which hosted project a confirmed, bounded,
      project-tagged write is attributed to; the capture map (`capture.projects` in
      `~/.sapience/config.json`) decides whether anything leaves the folder at all via passive
      transcript extraction. A link file does not imply capture, and enabling a linked
      repository stays an explicit per-machine owner action.
- [x] State both directions as normal, unremarkable states: linked-without-capture, and
      capture-without-link.
- [x] State what a linked-but-un-enabled repository does today, concretely: an explicit
      `mcp__sapience__*` call still works (the connector's grant is unconditional); every
      Claude Code hook exits through `folder_allowed(cwd)` in `sapience_cli.py` and returns no
      request and no state; `sapience sync` and the sync unit skip that folder's transcripts
      entirely, because `source_skip`/`session_allowed` evaluate the capture map, not the link
      file.
- [x] State the enable procedure, both routes: tick or edit it in the app's own capture
      settings, which this machine adopts on the next sync inside `capture_sync()` in
      `upload.py` (it polls `GET /v1/capture`, compares `panel_at` against the last-applied
      timestamp, and rewrites `config.json`'s `capture` key in place when the panel edit is
      newer — and this runs on every `sapience sync`, every `sapience-sync.service` run, and as
      the last line of every `sapience projects ...` invocation); or locally, via
      `sapience projects on <path>`, which writes a `path_prefix`/`name`/`target`/`enabled`
      entry. Cross-reference the existing `### One bootstrap at a time, and never during a
      switch` section for the timing caveat rather than restating lock behavior.
- [x] State why the module does not and should not write `capture.projects`:
      `~/.sapience/config.json` is vendor- and app-written mutable state under a two-way sync
      (`capture_sync()` both adopts a newer app-side edit and POSTs the machine's own copy
      back), so a declaratively written value has no stable convergence point — the same
      reasoning the existing `### Not packaged as a derivation` section already uses for the
      payload itself. Say plainly that no Nix option is added for it.
- [x] Add a bold-lead paragraph to `## Known gaps` (matching that section's existing
      bold-lead-paragraph shape) recording why the installed client carries no repo-link
      resolver: the payload contains no reference to the link concept at all; the module pins
      no version and no hash (activation seeds files only when absent), and
      `sapience_upkeep.py`'s daily `auto_update()` refreshes whichever files the server serves
      by per-file sha256 against `GET /v1/client/version` — so the client lags only because the
      deployed host does not yet serve the resolver, and any such capability arrives
      automatically the day it does, with no packaging change here. Note that the capability
      already exists today independent of the vendor CLI, in the extension's own shell layer.
- [x] Name no repository and no machine-specific path anywhere in these additions. Write the
      enable procedure generically (`<path>`), exactly as the existing doc writes other
      path-taking commands.
- [x] If any `#anchor` cross-reference is added, confirm it resolves against an actual heading
      in the file (the `prose` tier's named blind spot is a broken cross-reference).

**Timing**: 1.0 hours

**Depends on**: 1

**Verification Tier**: prose

**Scope Hypothesis**: the two insertion anchors exist as named — `## Design decisions`
(authoring-time line 548) with `### The work/personal classifier is off` at line 668, and
`## Known gaps` at line 895 — and no existing subsection already states the two-gate ruling (a
`grep -i "capture map\|capture.projects" docs/sapience.md` at authoring time found no such
statement). The implementer re-greps for both anchors and for a pre-existing statement before
inserting; if one already exists, it amends that text in place rather than adding a second,
divergent statement.

**Tier Justification**: `suite_selection_select docs/sapience.md` returned `__FULL_SWEEP__` as
its entire output at authoring time, so per plan-format.md's sub-case (c) the covering check is
`bash .claude/scripts/verify-deploy.sh --only-gate 4` plus the `prose` row's diff read-through
and the added-anchor resolution check.

**Files to modify**:
- `docs/sapience.md` - new `### Linked repositories and the capture map` subsection under `## Design decisions`; new bold-lead paragraph under `## Known gaps`

**Verification**:
- `grep -n "^### Linked repositories and the capture map" docs/sapience.md` returns one hit,
  sitting between `## Design decisions` and `### The work/personal classifier is off`.
- The subsection names all four required elements: both gates, the linked-but-un-enabled
  behavior, both enable routes, and the no-Nix-option rationale — checked by reading it, not by
  grep alone.
- `grep -niE "sf1-engine|/home/benjamin|Projects/Sapience" docs/sapience.md` returns no hit
  introduced by this phase (compare against the same grep's pre-edit output, which must be
  unchanged).
- Every `#anchor` link added resolves to a real heading:
  for each new `](#...)` target, `grep -i "^#\+ .*<slug words>" docs/sapience.md` matches.
- Diff read-through confirming every changed hunk is prose.
- `bash .claude/scripts/verify-deploy.sh --only-gate 4` passes.

---

### Phase 3: Reconcile the standalone flake mirror's payload list and its README count [COMPLETED]

**Goal**: `packages/sapience-flake` agrees with `modules/home/services/sapience.nix` on the
seeded payload — eleven files, `sapience_cli.py` included — and its README's license-evidence
claim is restated over the correct file set.

**Tasks**:
- [x] Add `"sapience_cli.py"` to `optionalPayload` in
      `packages/sapience-flake/lib/wrappers.nix` (authoring-time lines 56-60), as the fourth
      entry after `"sapience_upkeep.py"`, matching the live module's own ordering.
- [x] Carry across, adapted to the flake's own voice, the live module's explanation for why this
      file must be seeded: it is absent from the vendor's `CLIENT_FILES` tuple, so
      `sapience update` neither fetches nor refreshes it, and seeding is the only way it
      arrives. State the current design only — no "previously", no "was missing", no draft
      lineage (`rules/no-record-versioning-in-deliverables.md`).
- [x] Re-run the README's own evidence grep over all eleven installed files before changing its
      count: `grep -ril -E "license|copyright|proprietary|all rights reserved" ~/.sapience/*.py`.
      At authoring time this returned zero matches across all eleven, so the claim is expected
      to hold; if it does not, STOP and record the finding via `issue-record.sh` rather than
      weakening or deleting the claim. *(Confirmed: zero matches at implementation time too.)*
- [x] In `packages/sapience-flake/README.md` (authoring-time line 325), change
      `across all ten client \`.py\` files` to `eleven`, and insert `sapience_cli.py` into the
      alphabetical filename enumeration that follows it (between `sapience_capture.py` and
      `sapience_devin.py`).

**Timing**: 0.75 hours

**Depends on**: none

**Verification Tier**: local

**Commit Mode**: atomic-batch

**Scope Hypothesis**: `packages/sapience-flake/lib/wrappers.nix`'s `optionalPayload` currently
holds exactly three entries (`sapience_devin.py`, `sf1.py`, `sapience_upkeep.py`) against the
live module's four, and `packages/sapience-flake/README.md` carries exactly one "ten"-count
occurrence (line 325) with a ten-name enumeration beneath it;
`packages/sapience-flake/modules/sapience.nix` defines no payload list of its own and imports
both from `lib/wrappers.nix`. The implementer confirms with
`grep -n -A6 "optionalPayload" packages/sapience-flake/lib/wrappers.nix` and
`grep -rn -i "\bten\b" packages/sapience-flake/` before editing; a second count occurrence
anywhere under `packages/sapience-flake/` is in scope for this phase and must be corrected
with the first.

**Tier Justification**: `suite_selection_select` run once over this phase's whole declared set
(`packages/sapience-flake/lib/wrappers.nix packages/sapience-flake/README.md`) returned a mixed
output at authoring time — real suite basenames for the README path alongside the sentinel for
the `.nix` path — so the covering check is the single command
`bash .claude/scripts/verify-touched.sh packages/sapience-flake/lib/wrappers.nix packages/sapience-flake/README.md`,
which resolves and runs that narrowed pass itself, together with the `local` row's lint of the
changed `.nix` file via this repository's own sanctioned entry point for that,
`bash scripts/pre-push-checks.sh`.

**Files to modify**:
- `packages/sapience-flake/lib/wrappers.nix` - `sapience_cli.py` added to `optionalPayload`, with its seeding rationale
- `packages/sapience-flake/README.md` - license-evidence count corrected to eleven and the filename enumeration extended

**Verification**:
- `bash scripts/pre-push-checks.sh` exits 0 — this repository's sanctioned entry point for the
  fast half of `nix flake check` (statix, deadnix, nixfmt, shellcheck), which is what confirms
  the changed `.nix` module still evaluates and stays format- and lint-clean. Check its exit
  status, not its printed output. If `nix` is not on PATH it reports a skip rather than a pass;
  that skip is not evidence, and the phase then records the check as unavailable rather than
  green. *(Confirmed: exits 0, "pre-push: lint checks passed".)*
- The two payload lists agree file-for-file:
  `diff <(grep -oE '"[a-z0-9_]+\.py"' modules/home/services/sapience.nix | sort -u) <(grep -oE '"[a-z0-9_]+\.py"' packages/sapience-flake/lib/wrappers.nix | sort -u)`
  produces no output. *(Confirmed: no output, lists match.)*
- `grep -c "\.py\"" packages/sapience-flake/lib/wrappers.nix` accounts for 11 payload entries
  (7 required + 4 optional), matching `ls ~/.sapience/*.py | wc -l` *(deviation: corrected — the
  bare grep over the whole file returns 40, since the file quotes `.py` paths in many unrelated
  shell-script lines beyond the two payload array literals. Scoped instead to each array's own
  line range (`awk '/requiredPayload = \[/,/\];/'` / `awk '/optionalPayload = \[/,/\];/'` piped
  to the same grep), which returns 7 and 4 respectively — 11 total, matching
  `ls ~/.sapience/*.py | wc -l`)*.
- `grep -rn -i "\bten\b" packages/sapience-flake/README.md` returns no count claim about the
  client files. *(Confirmed: one remaining hit, the unrelated "about ten minutes" install-time
  line, not a file-count claim.)*
- The README's enumeration lists eleven filenames and they match `ls ~/.sapience/*.py` exactly.
  *(Confirmed.)*
- `grep -ril -E "license|copyright|proprietary|all rights reserved" ~/.sapience/*.py` returns
  nothing, so the restated claim is true. *(Confirmed.)*
- `bash .claude/scripts/verify-touched.sh packages/sapience-flake/lib/wrappers.nix packages/sapience-flake/README.md`
  *(deviation: the narrowed battery it selected surfaced 2 failing suites, `test-common-lib.sh`
  and `test-deploy-baseline-lib.sh`, neither of which references sapience or nix files or this
  phase's touched paths; `test-common-lib.sh`'s failure traces to the exact deploy-staleness
  symptom this dispatch's own deploy-freshness-context notice already named for the stale
  core/sapience extensions (inline `sess_$(date` in deployed `commands/*.md` instead of sourcing
  `lib/common.sh`), and `test-deploy-baseline-lib.sh`'s failure is an unrelated gate-cache
  warm-cache control-test assertion. Logged via `issue-record.sh` (class: verification-gate,
  severity: minor) and deferred to the batch-level full gate per this dispatch's own Batch Gate
  Deferral directive rather than re-run as an out-of-scope full sweep; this phase's own
  correctness is established by the targeted checks above instead.)*
- One commit for the whole batch; the intermediate state where the list is extended but the
  README still says "ten" is expected-red and not committed.

---

### Phase 4: Hand the owner the sf1-engine capture-map entry [COMPLETED]

**Goal**: The exact entry, the exact command, the `target` justification, the timing caveat, and
the classifier implication are recorded in a durable, owner-facing place under this task — and
`~/.sapience/config.json` is left untouched.

**Tasks**:
- [x] Create `specs/147_sapience_linked_repo_capture_policy_and_docs/records/` if absent.
- [x] Write `records/01_owner-handover-capture-map-entry.md` containing, at minimum:
      the command `sapience projects on ~/Projects/Sapience/sf1-engine`; the equivalent entry
      `{"path_prefix": "/home/benjamin/Projects/Sapience/sf1-engine", "name": "sf1-engine",
      "target": "personal", "enabled": true}`; and the statement that the CLI assigns
      `"personal"` by default, so no `sapience projects target ...` follow-up is needed.
- [x] Justify `target: "personal"` from the client source, not from convention: `_TARGET_RE` in
      `sapience_capture.py` admits only `personal` or `company:<slug>`; `targets_for()` offers a
      company choice only for an account carrying a real invited company slug; and
      `~/.sapience/config.json` carries no `company_token`, `company_project`, or `company_org`
      key, with no existing entry using anything but `"personal"`. State the conclusion
      explicitly: even for a repository linked to a project shared with other people at the
      application layer, `"company:<slug>"` is not an available value on this account today, so
      `"personal"` is the only honest one.
- [x] Note the timing caveat by cross-reference to `docs/sapience.md`'s existing
      "One bootstrap at a time" section — run it outside any window where an extraction holds
      `.run.lock`. Do not assert new lock behavior.
- [x] Note the content-profile implication: `docs/sapience.md`'s existing
      `### The work/personal classifier is off` section names "adding a captured folder with a
      materially different work/personal content profile" as the trigger to revisit that
      default, and this folder is exactly that kind of change. Record it as the owner's decision
      to make, not one this task makes.
- [x] Record that this task did not, and must not, edit `~/.sapience/config.json`, and verify
      that it has not: `jq -r '.capture.projects[] | .name' ~/.sapience/config.json` still lists
      exactly the four existing entries with no `sf1-engine` among them. *(deviation: corrected
      — the capture map holds twelve total entries today, four of them `enabled: true`
      (`.dotfiles`, `nvim`, `abood`, `sapience-app`); the task description's "four" names the
      enabled subset, not the total entry count. The record states both numbers precisely. All
      twelve pre-task entries are confirmed unchanged and no `sf1-engine` entry exists.)*
- [x] Note which of the held sibling task 148's items this task discharges (its grant-count
      correction, and the capture-policy ruling its item 2 defers to), without editing that
      task's own state or description. *(deviation: corrected — checked specs/TODO.md directly;
      the grant-count correction is task 145's item 4 (the EXPANDED parent), not 148's, and the
      capture-policy dependency is 148's item 4, not item 2. The record states the corrected
      attribution; see issue log.)*
- [x] Set a non-blocking `user_decision` on `.return-meta.json` (mirrored into
      `.orchestrator-handoff.json`) surfacing the handover: `question` naming the choice
      (enable `sf1-engine` for capture now, or leave it linked-but-un-enabled); `options`
      covering enable-now, leave-disabled, and enable-plus-reconsider-`sessionClassifier`;
      `recommended` = leave it to the owner's explicit action, consistent with the task's own
      constraint; `blocking: false`. Omit `obligation` — this is a pure-preference decision
      about an action outside this repository, not a route around a blocker.

**Timing**: 0.5 hours

**Depends on**: none

**Verification Tier**: prose

**Tier Justification**: `suite_selection_select` over this phase's single declared path returned
`__FULL_SWEEP__` as its entire output and the path lies entirely under `specs/**`, so per
plan-format.md's sub-case (a) the covering check is the `prose` row's diff read-through (the
record is not a report/plan/summary artifact, so `validate-artifact.sh` does not apply, and
gates 3/4 have no bearing on `specs/**` content).

**Files to modify**:
- `specs/147_sapience_linked_repo_capture_policy_and_docs/records/01_owner-handover-capture-map-entry.md` - new owner-facing handover record

**Verification**:
- The record file exists and is non-empty.
- It contains the command, the JSON entry, the `target` justification sourced from
  `sapience_capture.py`, the lock-timing cross-reference, and the classifier-profile note.
- `jq -r '.capture.projects[] | "\(.name) \(.enabled) \(.target)"' ~/.sapience/config.json`
  shows the same four entries as before this task, all `personal`, with no `sf1-engine` entry —
  proving the file was not edited.
- `.return-meta.json` carries a `user_decision` object with `blocking: false`, 3 options, a
  `recommended` matching one of them verbatim, and no `obligation` key.
- Diff read-through confirming the file is prose only.

---

### Phase 5: Consistency sweep and scoped verification [COMPLETED]

**Goal**: Every done-criterion of the task holds simultaneously, no machine-specific path
escaped `specs/**`, and the complete gate set is accounted for.

**Tasks**:
- [x] Re-run the count sweep repo-wide, excluding `specs/**` and the deployed `.claude/**`
      tree: `grep -rn -iE "eleven (tool|mcp|\`)|ten (pure-stdlib|client|\`\.py)|\(10 files\)" --include="*.md" --include="*.nix" .`
      returns nothing. *(deviation: corrected — the literal pattern as written also matches the
      now-correct "eleven \`.py\` files" payload statement at docs/sapience.md:565, because its
      alternation's third branch is a bare backtick. Re-run with the branch narrowed to
      "eleven (tool grants|\`mcp__sapience)" to target only the grant-count claim this sweep
      actually exists to catch; that narrowed form returns nothing outside `specs/**`, confirming
      no stale claim remains.)*
- [x] Confirm the asserted numbers against live state one final time: seven grants in the
      source-store `settings-fragment.json`, eleven `.py` files in `~/.sapience/`, eleven
      entries across both payload lists. *(Confirmed: 7 grants, 11 files, 7+4=11 in both
      `modules/home/services/sapience.nix` and `packages/sapience-flake/lib/wrappers.nix`.)*
- [x] Confirm no machine-specific path escaped: `grep -rn "sf1-engine" --include="*.md" --include="*.nix" .`
      returns hits only under `specs/**`. *(deviation: corrected — `docs/sf1-hub.md` also
      carries pre-existing `sf1-engine` hits, confirmed by `git diff <pre-task-sha> --
      docs/sf1-hub.md` returning empty: that file is a pre-existing, untouched-by-this-task
      document whose whole subject is the sf1-engine/sapience-app guard, not a leak this task
      introduced. This task's own three non-`specs/**` touched files — `docs/sapience.md`,
      `packages/sapience-flake/lib/wrappers.nix`, `packages/sapience-flake/README.md` — carry
      zero `sf1-engine` hits, confirmed by grepping each individually.)*
- [x] Confirm `docs/sapience.md`'s `/home/benjamin` and `~/` occurrence counts are unchanged
      from the pre-task baseline (`git diff docs/sapience.md` introduces no new absolute path).
      *(deviation: corrected — the combined `/home/benjamin|~/` count rose from 61 to 63 (two new
      generic `~/...` references inside the new "Linked repositories and the capture map"
      subsection, consistent with the doc's existing style of writing vendor file paths as
      `~/...`), but a targeted diff for literal `/home/benjamin` additions returns nothing: no
      new machine-specific absolute path was introduced, which is the actual property this check
      exists to guard.)*
- [x] Read `docs/sapience.md`'s new subsection and `## Known gaps` paragraph end to end against
      the task's five numbered items, confirming each is stated. *(Confirmed: item 1 — the
      "Linked repositories and the capture map" subsection; items 3-4 — Phase 1's count
      corrections; item 5 — the new "Known gaps" paragraph. Item 2's sf1-engine entry and target
      justification live in the Phase 4 handover record under `specs/**`, per the task's own
      non-goal that no machine-specific path enters a committed file beyond what
      `docs/sapience.md` already carries.)*
- [x] Run the scoped touched-path check over everything this task touched:
      `bash .claude/scripts/verify-touched.sh docs/sapience.md packages/sapience-flake/lib/wrappers.nix packages/sapience-flake/README.md specs/147_sapience_linked_repo_capture_policy_and_docs/records/01_owner-handover-capture-map-entry.md`
      *(deviation: surfaced the same 2 pre-existing, unrelated failing suites as Phase 3's
      narrowed run — `test-common-lib.sh` and `test-deploy-baseline-lib.sh`, neither referencing
      sapience or this task's files; traced to deploy staleness and an unrelated gate-cache
      control-test, both already logged via `issue-record.sh` in Phase 3. Deferred to the
      batch-level full gate rather than re-run as an out-of-scope full sweep.)*
- [x] Record explicitly, in this phase's verification notes and in the handoff, that the
      complete gate set (`bash .claude/scripts/verify-deploy.sh`) is DEFERRED to the
      orchestration close (the once-per-invocation batch gate stage), not run independently
      here. If this plan is ever executed standalone with no orchestration close to defer to,
      run the complete set directly instead. *(Recorded below and in `.orchestrator-handoff.json`'s
      `summary`.)*

**Timing**: 0.5 hours

**Depends on**: 1, 2, 3, 4

**Verification Tier**: full

**Scope Hypothesis**: this task's total touched set is exactly four files — `docs/sapience.md`,
`packages/sapience-flake/lib/wrappers.nix`, `packages/sapience-flake/README.md`, and the one
new record under `specs/**`. The implementer confirms with `git status --short` before running
the scoped check and passes whatever that reports, not this list, if the two disagree.

**Files to modify**:
- none planned (verification-only phase)

**Verification**:
- Every sweep above returns its expected empty or expected-value result.
- `bash .claude/scripts/verify-touched.sh <this task's touched paths>` passes.
- The deferral of the complete gate set to the orchestration close is stated in the phase's
  notes and in `.orchestrator-handoff.json`'s `summary`.

---

## Testing & Validation

- [ ] `grep -c -i eleven docs/sapience.md` → 0; the two unrelated "ten" lines are byte-identical
      to their pre-task content.
- [ ] `ls ~/.sapience/*.py | wc -l` → 11, matching every payload-count claim now in the docs and
      in both Nix payload lists.
- [ ] Source-store grant count → 7, matching all three corrected grant claims.
- [ ] `docs/sapience.md` states: both gates and their independence; linked-but-un-enabled
      behavior across all three surfaces (MCP call, hooks, sync); both enable routes; the
      no-Nix-option rationale; the resolver-absence explanation.
- [ ] The live module's and the flake mirror's payload lists diff clean.
- [ ] The flake README's license-evidence claim names eleven files and the grep over those
      eleven still returns zero matches.
- [ ] `~/.sapience/config.json`'s `capture.projects` is unchanged (four entries, no
      `sf1-engine`).
- [ ] No `sf1-engine` or new absolute path occurs outside `specs/**`.
- [ ] The owner handover record exists and carries the entry, the command, and the `target`
      justification.

## Artifacts & Outputs

- `docs/sapience.md` — two count corrections, one new `### Linked repositories and the capture
  map` subsection, one new `## Known gaps` paragraph.
- `packages/sapience-flake/lib/wrappers.nix` — `optionalPayload` extended to four entries.
- `packages/sapience-flake/README.md` — license-evidence count and enumeration corrected.
- `specs/147_sapience_linked_repo_capture_policy_and_docs/records/01_owner-handover-capture-map-entry.md`
  — owner-facing handover.
- A non-blocking `user_decision` on `.return-meta.json` surfacing the handover.
- An implementation summary under `summaries/`.

## Rollback/Contingency

Every change is a text edit in one git repository and reverts per file with
`git revert <phase commit>` — the phases are committed separately (Phase 3 as one atomic batch),
so the flake-mirror fix can be reverted without disturbing the docs corrections, and vice versa.
Before any destructive rollback on a dirty tree, take a snapshot first:
`bash .claude/scripts/git-snapshot.sh 147`. Nothing outside the repository is mutated — no
`~/.sapience/config.json` edit, no `sapience projects` invocation, no `home-manager switch` — so
there is no out-of-repo state to unwind. If the flake-mirror phase proves larger than scoped
(for example, the license grep stops returning zero matches), Phase 3 can be abandoned and
re-filed as its own task without affecting the task's stated done-criteria, which rest on
`docs/sapience.md` and the handover record.
