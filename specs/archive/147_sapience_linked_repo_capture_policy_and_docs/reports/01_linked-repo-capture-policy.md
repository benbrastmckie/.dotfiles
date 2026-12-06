# Research Report: Sapience Linked-Repo Capture Policy and Docs Correction

**Task**: 147 - Sapience linked repo capture policy and docs
**Started**: 2026-11-26T01:30:00Z
**Completed**: 2026-11-26T01:45:00Z
**Effort**: Medium (code/config inspection across three trees, no vendor-release dependency)
**Dependencies**: None
**Sources/Inputs**:
- `docs/sapience.md` (full read)
- `~/.sapience/config.json`, `~/.sapience/*.py` (installed vendor payload, 11 files, read/grepped directly)
- `/home/benjamin/.config/nvim/agent-system/extensions/sapience/settings-fragment.json` (source store, not the deployed mirror — per `source-store-deploy-boundary.md`)
- `/home/benjamin/.config/nvim/agent-system/extensions/sapience/context/project/sapience/domain/linked-repo-write-policy.md` and `per-repo-scoping.md`
- `modules/home/services/sapience.nix`, `packages/sapience-flake/modules/sapience.nix`, `packages/sapience-flake/lib/wrappers.nix`, `packages/sapience-flake/README.md`
- `~/Projects/Sapience/sf1-engine` (git remote, README; path and layout only, no content read beyond public README header)
**Artifacts**: this report
**Standards**: report-format.md, subagent-return.md

## Executive Summary

- The two-gate model the task's ruling describes is already fully implemented and already
  documented elsewhere in the extension's own context tree (`linked-repo-write-policy.md`
  Ruling 3, `per-repo-scoping.md`'s "Capture/Activation Reconciliation" and "The Repo-Link
  Mechanism") — `docs/sapience.md` is simply missing its own statement of it, scoped to this
  machine's install.
- The grant-count correction is unambiguous: `settings-fragment.json` (source store) grants
  exactly **seven** `mcp__sapience__*` tools, not eleven. `docs/sapience.md` says "eleven" in
  three places; all three are wrong and should read "seven."
- The payload-count correction runs the other way: **eleven** `.py` files are installed in
  `~/.sapience/`, matching `requiredPayload` (7) + `optionalPayload` (4, including
  `sapience_cli.py`) in `modules/home/services/sapience.nix`. `docs/sapience.md` says "ten" in
  three places; all three are wrong and should read "eleven." The module's own list is correct —
  nothing there needs changing.
- A **separate, real bug** surfaced while checking the above: `packages/sapience-flake`'s mirror
  (`packages/sapience-flake/lib/wrappers.nix`, consumed by `packages/sapience-flake/modules/sapience.nix`)
  carries only **three** entries in `optionalPayload` — it is missing `sapience_cli.py` — so it
  totals ten against the live module's eleven. This is drift, not an intentional difference: the
  live module's own comment explaining why `sapience_cli.py` must be seeded (absent from the
  vendor's `CLIENT_FILES` tuple) applies identically to the flake mirror. `packages/sapience-flake/README.md:325`
  also says "ten," consistently with its own (stale) list. This is outside `docs/sapience.md`'s
  scope but is handed to the planner as a related fix.
- `target: "personal"` is the only value this account can honestly set on any capture-map entry
  today, by account state, not by convention alone — `~/.sapience/config.json` carries no
  `company_token`/`company_project`/`company_org`, and no existing entry uses `company:<slug>`.
  The exact entry and CLI command for the new repository are handed to the owner in this
  report's Recommendations; neither has been applied to `~/.sapience/config.json`.
- The installed vendor client (`~/.sapience/*.py`) contains zero references to the repo-link
  concept (`project.json`, `project_cid`, `people/projects`) anywhere — the entire mechanism
  lives in the extension's own shell scripts, which call the server's REST API directly rather
  than through the vendor Python CLI. The vendor client's self-update is host-driven and
  unpinned by this module, so its absence there is fully explained by the server not yet serving
  that capability to the client, not by anything this module does.

## Context & Scope

The task asks for four things, scoped entirely to `docs/sapience.md` plus one owner-facing
hand-off (never a `~/.sapience/config.json` edit):

1. Document the two-gate ruling (link file vs. capture map) and the enable procedure.
2. Determine and hand over the capture-map entry for a Sapience-related repository currently
   absent from the capture map, with its `target` value justified from the client source.
3. Correct the "eleven tool grants" claim (three locations) against the real grant count.
4. Correct the "ten Python files" claim (three locations) against the real installed/module
   count, checking both `modules/home/services/sapience.nix` and its
   `packages/sapience-flake/modules/sapience.nix` mirror.
5. Record why the installed vendor client lacks the repo-link resolver, grounded in the module's
   own unpinned-payload design.

This is a research-phase dispatch: findings and exact recommended text/values are reported here
for the plan/implement phases to apply to `docs/sapience.md` (and, for the mirror-drift finding,
optionally to `packages/sapience-flake/`). No file outside this report was modified. Per the
task's own constraint, no new machine-specific path (the pending repository's absolute path) is
written into `docs/sapience.md` — it is confined to this report and the owner hand-off below.

## Findings

### 1. The two gates are independent, and both already exist

- **Gate 1 — the link file** (`.sapience/project.json`, written only by
  `sapience-project-bind.sh`, part of the Claude-Code-side extension, not the vendor payload):
  decides which hosted *project* a confirmed, bounded, project-tagged write
  (`sapience-remember.sh`, via `scripts/postflight-sapience-notes.sh`) is tagged with. It has
  **no read-side effect on passive transcript capture at all**.
- **Gate 2 — the capture map** (`~/.sapience/config.json`'s `capture.projects[]`, owned
  exclusively by `~/.dotfiles` / the user's own `sapience projects on|off` calls): decides
  whether a folder's interactive-session transcripts are read and extracted at all. This is
  enforced at two independent points in the installed vendor client:
  - `sapience_cli.py:198 folder_allowed(cwd)` — gates every Claude Code hook
    (`UserPromptSubmit`, `PreToolUse`, `SessionEnd`, `Stop`) via
    `sapience_capture.session_allowed()`; an unmapped or disabled folder returns no request and
    no state (`sapience_cli.py:777`).
  - `upload.py`'s sync path reads `_sc.effective(cfg)` / `_sc.allows()` the same way, so
    `sapience sync` / `sapience-sync.service` skip an unmapped or disabled folder's transcripts
    entirely.
- **Confirmed empirically**: `linked-repo-write-policy.md`'s Ruling 3 states this exact
  independence as settled design ("Creating a project binding must not silently flip on a
  second, much larger exposure as a side effect... The capture-map entry continues to be written
  only by its existing owner — never by `sapience-project-bind.sh`"), and its own Check clause
  (`sapience-project-bind.sh` greppable for zero references to `~/.sapience/config.json` or
  `capture.projects`) is a standing, re-runnable verification, not a one-time claim.
- **What a linked-but-un-enabled repository does today**, concretely:
  - An explicit `mcp__sapience__*` MCP call still works — the connector's grant is unconditional.
  - Every Claude Code hook calls `folder_allowed(cwd)` first and exits silently/no-op when it
    returns false, regardless of link state.
  - `sapience sync` / the sync unit skip that folder's transcripts entirely (`source_skip`/
    `session_allowed` both evaluate the capture map, not the link file).
- **The enable procedure** (two independent ways, per `sapience_cli.py`/`upload.py` source):
  1. In the app's own capture settings (the Settings > capture map panel). The machine does not
     see this immediately — it is adopted on the next sync, specifically inside `capture_sync()`
     (`upload.py:1090`), which polls `GET /v1/capture`, compares `panel_at` against the machine's
     last-applied timestamp, and rewrites `config.json`'s `capture` key in place when the panel
     edit is newer. This runs on every `sapience sync`, every `sapience-sync.service` run, and
     every `sapience projects ...` CLI invocation (it is the last line of `projects_cli()`).
  2. Locally, via `sapience projects on <path>` (`upload.py:1198` `projects_cli`, dispatching to
     `sapience_capture.set_project()`), which adds or edits a `path_prefix`/`name`/`target`/
     `enabled` entry directly in `config.json` — bootstrap's own lock discipline
     (`docs/sapience.md`'s existing "One bootstrap at a time" section) already covers safe
     timing: the CLI write itself does not take `.run.lock`, but running it while an extraction
     holds that lock should still be avoided, matching the existing doc's own guidance for
     config-mutating operations.
- **Why the module does not, and should not, write `capture.projects`**: `~/.sapience/config.json`
  is vendor- and app-written mutable state under a two-way sync (`capture_sync()`, bidirectional:
  it both adopts a newer app-side edit and POSTs the machine's own copy back). A Nix option
  writing into this key would either be silently overwritten by the next `sapience sync` (if the
  app's `panel_at` were ever newer) or would fight the sync's own POST-back, with no stable
  convergence point — the same category of reasoning `docs/sapience.md` already uses to justify
  not packaging the payload as a pinned derivation ("Not packaged as a derivation"). No new Nix
  option is warranted.

### 2. Grant count: docs say eleven, source store says seven

`agent-system/extensions/sapience/settings-fragment.json` (read from the source store per
`source-store-deploy-boundary.md` — the deployed `.claude/` mirror in this repo is flagged stale
for the sapience extension and must not be read as authoritative) grants exactly these seven
tools under `permissions.allow`:

```
mcp__sapience__sapience
mcp__sapience__sapience_search
mcp__sapience__sapience_briefing
mcp__sapience__sapience_context
mcp__sapience__sapience_ask
mcp__sapience__sapience_outstanding
mcp__sapience__sapience_papers
```

`linked-repo-write-policy.md`'s Ruling 1 independently confirms this as "the seven read-shaped
tools," and names the four withheld write tools (`sapience_remember`, `sapience_wrapup`,
`sapience_handoff`, `sapience_adddoc`) and why (the connector hardcodes `provenance` with no
injectable repo marker, so no MCP-tool argument can produce a tagged write).

The five hooks (`SessionStart`, `UserPromptSubmit`, `PreToolUse`, `SessionEnd`, `Stop`) in the
same file are correctly counted in the docs already — only the grant count is wrong.

`docs/sapience.md` says "eleven" in exactly three places, all needing correction to "seven":
- The "What is installed" table: `"Five hooks and eleven tool grants"`.
- "Why the hooks live in the repo": `"the five Sapience hooks and eleven mcp__sapience__* grants"`.
- "Rollback": `"The five hooks and eleven tool grants go away by unloading..."`.

### 3. Payload count: docs say ten, installed/module count is eleven

`~/.sapience/` holds exactly these 11 `.py` files today (directory listing, read directly):

```
extract_local.py  mcp.py  sapience_adddir.py  sapience_capture.py  sapience_cli.py
sapience_devin.py sapience_filter.py sapience_redact.py sapience_upkeep.py sf1.py upload.py
```

`modules/home/services/sapience.nix` seeds exactly this same set via:

```nix
requiredPayload = [ "upload.py" "extract_local.py" "sapience_redact.py" "sapience_filter.py"
                     "sapience_capture.py" "sapience_adddir.py" "mcp.py" ];               # 7
optionalPayload = [ "sapience_devin.py" "sf1.py" "sapience_upkeep.py" "sapience_cli.py" ]; # 4
```

7 + 4 = 11, matching the installed count exactly. **The live module's list is correct; it is
`docs/sapience.md` that is wrong.** `docs/sapience.md` says "ten" in three places, all needing
correction to "eleven":
- The introductory paragraph: `"ten pure-stdlib Python 3 files, no third-party imports"`.
- The "What is installed" table: `` "`~/.sapience/*.py` (10 files)" ``.
- "Not packaged as a derivation": `"no headers in the ten .py files"`.

### 4. A separate drift bug in the flake mirror (outside docs/sapience.md's scope, flagged for the planner)

`packages/sapience-flake/modules/sapience.nix` does not define its own payload lists — it
imports `requiredPayload`/`optionalPayload` from `packages/sapience-flake/lib/wrappers.nix`
(shared with that flake's standalone `packages.<system>.*` outputs). That file's lists are:

```nix
requiredPayload = [ "upload.py" "extract_local.py" "sapience_redact.py" "sapience_filter.py"
                     "sapience_capture.py" "sapience_adddir.py" "mcp.py" ];      # 7, matches
optionalPayload = [ "sapience_devin.py" "sf1.py" "sapience_upkeep.py" ];        # 3, missing sapience_cli.py
```

This totals 10, not 11 — a real inconsistency with the live `modules/home/services/sapience.nix`
(which has the comment explaining precisely why `sapience_cli.py` must be seeded: "absent from
the vendor's own `CLIENT_FILES` tuple, so `sapience update` neither fetches nor refreshes it;
seeding it here is the only way it arrives"). That reasoning is about the vendor's own update
mechanism, not about anything specific to the home-manager module, so it applies equally to the
flake mirror. `docs/sapience.md`'s own "Not packaged as a derivation" section already states that
the two copies are "not kept in sync" and must be diffed by hand when changing either — this is
exactly the kind of drift that note anticipates, not a design disagreement. `packages/sapience-flake/README.md:325`
("across all ten client `.py` files") is consistent with the mirror's own (currently wrong)
count, so fixing the mirror's `optionalPayload` list would also require a one-line README count
fix there. This is one file (`packages/sapience-flake/lib/wrappers.nix`) plus one doc line
(`packages/sapience-flake/README.md:325`), entirely outside `docs/sapience.md` — recorded here as
a related finding for the planner to size as an additional, optional phase, not folded into this
task's own docs correction.

### 5. Why the installed vendor client has no repo-link resolver

Grepped the full installed payload (`mcp.py`, `sapience_cli.py`, `upload.py`,
`sapience_capture.py`, `sapience_adddir.py`, `sapience_devin.py`, `sapience_redact.py`,
`sapience_filter.py`, `sapience_upkeep.py`, `sf1.py`) for `project.json`, `project_cid`, and
`people/projects`: zero matches anywhere. The entire repo-link mechanism — `.sapience/project.json`,
`POST /v1/people/projects/<cid>/link`, `GET /v1/people/projects` — is implemented exclusively in
the extension's own shell layer (`sapience-project-bind.sh`, `sapience_project_link_read` in
`scripts/lib/sapience-api-lib.sh`), which talks to the server's REST API directly via `curl`,
never through the vendor Python CLI.

`docs/sapience.md`'s existing "Not packaged as a derivation" section already states the relevant
mechanism: the payload is deliberately mutable (`activation seeds files only when absent and
never overwrites them`), and `sapience_upkeep.py`'s daily `auto_update()` (confirmed at
`sapience_upkeep.py:439-468`) refreshes whichever files the server currently serves, by
per-file sha256 digest against `GET /v1/client/version`. Nothing in this module pins a version or
a hash, so the daily auto-update (or a manual `sapience update`) would pick up any repo-link
capability the vendor chose to ship in the Python CLI the moment the server started serving it —
there is no local staleness or packaging gap to fix. The client's absence of this feature today
is therefore fully explained by server-side readiness, not by anything this module does or
should do differently; the extension's own shell-script implementation already provides the
capability independently of whether the vendor CLI ever grows one.

### 6. The `target` field: semantics and the pending repository's correct value

From `sapience_capture.py`'s own module docstring and `_TARGET_RE`
(`^(?:personal|company:[a-z0-9][a-z0-9_-]{0,40})$`): a capture-map entry's `target` is either
`"personal"` (routes extracted knowledge objects to the account's own personal brain) or
`"company:<slug>"` (routes them to a shared company store via the hosted
`brain_server.capture_route_ko`, a member-connector mechanism distinct from, and sharing only the
word "company" with, `mcp.py`'s separate `SAPIENCE_COMPANY_TOKEN`/`COMPANY_PROJECT` routing for
the `sapience_remember` MCP tool). `targets_for(company=...)` only ever offers a `company:<slug>`
choice when the caller's account carries an actual invited company slug; `~/.sapience/config.json`
(read directly) has no `company_token`, `company_project`, or `company_org` key at all, and no
existing `capture.projects[]` entry uses anything but `"personal"`.

**Conclusion**: regardless of whether the pending repository is linked to a project shared with
other people at the application layer, this account currently has no company store configured,
so `"company:<slug>"` is not an available value today — attempting to set it would either be
silently coerced back to `"personal"` by `project_entry()`'s own `_TARGET_RE` validation (which
requires a real slug matching the pattern) or would simply not correspond to any routable company
store server-side. `"personal"` is therefore the only honest value, matching every existing entry
— not a convenience default, but the only value this account's state supports.

**The content-profile warning applies, and is worth carrying forward.** `docs/sapience.md`'s
existing "The work/personal classifier is off" section states the trigger for revisiting that
default explicitly: "Adding a captured folder with a materially different work/personal content
profile — one where personal and work sessions are genuinely mixed, unlike this machine's four —
is the trigger to revisit this default." The pending repository is a software engineering project
(an agent/CLI product with its own test suites, specs, and docs tree) with a content profile
unlike the four currently-enabled folders' measured series (which fired the personal-session
filter exactly once across the whole series). Enabling it is exactly the kind of profile change
that section already names as the signal to reconsider `sessionClassifier`, independent of the
`target` question.

## Decisions

- `docs/sapience.md`'s "eleven" grant-count claims (three locations) are corrected to "seven,"
  sourced from the source-store `settings-fragment.json`, not the deployed (stale) mirror.
- `docs/sapience.md`'s "ten" payload-count claims (three locations) are corrected to "eleven,"
  sourced from both the live installed directory listing and
  `modules/home/services/sapience.nix`'s `requiredPayload ++ optionalPayload`. No change is
  needed to `modules/home/services/sapience.nix` itself — its list is already correct.
- The `packages/sapience-flake/lib/wrappers.nix` / `packages/sapience-flake/README.md:325`
  ten-vs-eleven drift is a real but separate bug, out of `docs/sapience.md`'s stated scope; it is
  handed to the plan phase as an optional additional fix rather than folded into this task.
- The capture-map entry for the pending repository uses `target: "personal"`, justified by
  account state (no company store configured) rather than by following existing convention
  alone; this value is not being applied to `~/.sapience/config.json` by this task, per the
  task's own constraint.
- No new `programs.sapience.*` Nix option is proposed for `capture.projects` — the existing
  two-way-sync reasoning in "Not packaged as a derivation" already covers why this key must stay
  outside declarative management.

## Recommendations

1. **Add a new `docs/sapience.md` subsection** (suggested anchor: "Linked repositories and the
   capture map," placed near "Why the hooks live in the repo" or as a new subsection under
   "Design decisions") stating, in terms generic to any repository (no new machine-specific path):
   - The two gates are independent: a repository link file governs only whether a confirmed,
     bounded write is *tagged* with a hosted project; the capture map governs whether *anything
     leaves the folder at all* via passive transcript extraction.
   - A linked-but-not-capture-enabled repository: explicit MCP calls still work; every Claude
     Code hook still exits through `folder_allowed`; `sapience sync` and the sync unit still skip
     its transcripts entirely.
   - The enable procedure: either tick/edit it in the app's capture settings (picked up on the
     next `capture_sync()` call), or run `sapience projects on <path>` locally.
   - Why this module does not and should not manage `capture.projects` declaratively: it is
     vendor- and app-written mutable state under the same two-way `capture_sync()` sync that
     already justifies the payload's own unpinned-mutable-state treatment.
2. **Fix the three "eleven" occurrences** (grant count) to "seven" at: the "What is installed"
   table row beginning `"Five hooks and eleven tool grants"`; the "Why the hooks live in the
   repo" sentence `"...and eleven mcp__sapience__* grants do NOT live in this file..."`; and the
   "Rollback" section's opening sentence `"The five hooks and eleven tool grants go away..."`.
3. **Fix the three "ten" occurrences** (payload count) to "eleven" at: the introductory
   paragraph's `"ten pure-stdlib Python 3 files"`; the "What is installed" table's
   `` "`~/.sapience/*.py` (10 files)" ``; and "Not packaged as a derivation"'s `"no headers in the
   ten .py files"`.
4. **Add a short note explaining the repo-link resolver's absence from the installed client**,
   near "Not packaged as a derivation" or as part of the new subsection in recommendation 1:
   state that the vendor client's daily self-update is host-driven and unpinned by this module,
   so any repo-link capability the vendor adds to the Python CLI arrives automatically the day
   the server starts serving it, with no packaging change needed here — and that the capability
   already exists today, independent of the vendor CLI, in the extension's own shell-script
   implementation.
5. **Hand the owner this exact capture-map entry and command** (not to be applied by this task;
   kept out of `docs/sapience.md` per the task's machine-specific-path constraint):
   ```bash
   sapience projects on ~/Projects/Sapience/sf1-engine
   ```
   This creates (via `sapience_capture.set_project()`) an entry equivalent to
   `{"path_prefix": "/home/benjamin/Projects/Sapience/sf1-engine", "name": "sf1-engine",
   "target": "personal", "enabled": true}` — the default target the CLI assigns needs no
   `sapience projects target sf1-engine personal` follow-up, since `"personal"` is already the
   entry's default and the only value this account's state supports (Finding 6). Run it only
   outside any window where a `sapience sync`/`sapience-bootstrap` extraction holds `.run.lock`,
   consistent with the existing "One bootstrap at a time" guidance already in `docs/sapience.md`.
   Mention to the owner, separately from the docs edit, that enabling this folder is also the
   kind of content-profile change `docs/sapience.md`'s existing classifier section names as the
   trigger to reconsider `sessionClassifier = true` — a decision this report does not make on the
   owner's behalf.
6. **File the flake-mirror drift as a related, optional fix** for the plan phase to size
   separately: add `"sapience_cli.py"` to `packages/sapience-flake/lib/wrappers.nix`'s
   `optionalPayload`, and correct `packages/sapience-flake/README.md:325`'s "ten" to "eleven" to
   match. Neither file is `docs/sapience.md`, so this can be deferred or declined without
   blocking this task's own done-criteria.

## Risks & Mitigations

- **Risk**: a future reader conflates the two gates again (the exact failure mode KO 7b72044e /
  fef6c2bd already names in `sapience_capture.py`'s own module docstring, which pushed 97K
  company-knowledge rows into a personal brain). **Mitigation**: the new docs subsection states
  the independence explicitly and names both failure directions (link-without-capture,
  capture-without-link are both normal, unremarkable states).
- **Risk**: fixing only the flake mirror's `optionalPayload` list without also touching its
  README line would reintroduce a drift in the other direction. **Mitigation**: recommendation 6
  pairs both edits explicitly; the plan phase should treat them as one unit if it takes this on.
- **Risk**: an owner applies `sapience projects on <path>` while an extraction holds
  `.run.lock`. **Mitigation**: recommendation 5 explicitly cross-references the existing "One
  bootstrap at a time" section rather than asserting new lock behavior.

## Appendix

- `settings-fragment.json` read from
  `/home/benjamin/.config/nvim/agent-system/extensions/sapience/settings-fragment.json` (source
  store), per the deploy-freshness warning that this repository's deployed `.claude/` tree is
  stale for the `sapience` extension.
- Installed payload directory listing: `ls -la ~/.sapience/*.py` (11 files, timestamps 2026-11-03
  through 2026-11-22).
- `~/.sapience/config.json`'s `capture` key (token/api_key redacted) lists four enabled projects
  today (`.dotfiles`, `~/.config/nvim`, `abood`, `sapience-app`), all `"target": "personal"`.
- Cross-referenced design docs (not modified, cited for grounding only):
  `agent-system/extensions/sapience/context/project/sapience/domain/linked-repo-write-policy.md`
  (all five rulings), `.../per-repo-scoping.md` ("Capture/Activation Reconciliation," "The
  Repo-Link Mechanism," "The Three-Key File and Its Serializer").
- `~/Projects/Sapience/sf1-engine`'s git remote (`git@github.com:coretxinc/sf1-engine.git`) and
  README header were read only to confirm the repository exists and is a real, non-empty project
  root (for `is_project_root`/`deny_reason` purposes) — no further content was read.
