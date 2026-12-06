# Implementation Plan: Task #152

- **Task**: 152 - Package an sf1-room command and turn on room tools in sf1-dev
- **Status**: [COMPLETED]
- **Effort**: 2.5 hours
- **Dependencies**: None
- **Research Inputs**: specs/152_sf1_room_command_and_sf1_dev_room_tools/reports/01_sf1-room-seed.md
- **Artifacts**: plans/01_sf1-room-packaging.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false
- **Starting commit**: 0ebd75a0c6ec62b45864d2c526c48a894401731e

## Overview

Two independent, small Nix changes plus their install wiring: a new `packages/sf1-room.nix`
(`writeShellApplication` over the sf1-engine checkout's `hub/room-terminal/sf1_room.py`, with
`SF1_ROOM_ME` defaulting to `benjamin` and `SF1_ROOM_NO_NOTIFY` to `1`), and three new default
exports in `packages/sf1-dev.nix` (`SF1_ROOM=on`, `SF1_ROOM_ME=benjamin`,
`SF1_ROOM_NO_NOTIFY=1`) that make the launcher add its opt-in `room` bridge server. Both are
verified cheaply per-derivation with `nix build` before any activation, then activated together
through a sudo-free standalone `home-manager switch` and verified live against the real room and
the regenerated `~/.sf1/opencode/opencode.jsonc`. Nothing in the sf1-engine repository is
touched, so Oliver's defaults (`SF1_ROOM_ME=oliver`, room server off) are unchanged.

### Research Integration

The seed report's recommended shape is adopted unchanged: a separate package rather than folding
the room client into `sf1-dev` (one command per package, and the room view must work without
starting sf1-dev). Its hazard list drives this plan's Risks table. Three of its items were
re-measured at plan time and are carried forward with corrections:

- The report's step 4 ("launch sf1-dev fresh") is replaced by a non-interactive equivalent:
  `sf1-dev --dry-run` calls `writeConfig()` (sf1-v2/bin/sf1.ts:886) and then returns at its
  dry-run early exit (sf1.ts:970) before starting the TUI, so the regenerated
  `~/.sf1/opencode/opencode.jsonc` can be inspected without an interactive session.
- The report's "AS BENJAMIN" check is made mechanical by driving the bridge's own stdio MCP
  server (`sf1_room.py mcp`) with an `initialize` + `tools/list` pair and grepping the result.
- The report leaves the commit mechanics as "`git add -p`"; interactive git is unavailable in
  this environment, which forces the narrower commit scope recorded under Decisions below.

### Premise Re-Validation (Carried-Figure Discipline)

Every trigger-class claim in the dispatch description was checked against live state at plan
time. All confirmed; two refinements recorded.

| Claim in the description | Result |
|---|---|
| sf1-engine checkout carries `SF1_ROOM` support in `sf1-v2/bin/sf1.ts` | CONFIRMED. `grep -c roomScript sf1-v2/bin/sf1.ts` = 4, exactly the report's expected value. Branch is `sf1-task-engine-1205`. |
| `sf1_room.py` is `SF1_ROOM_ME`-aware | CONFIRMED. `hub/room-terminal/sf1_room.py` exists (52476 bytes); 4 `SF1_ROOM_ME` references; `Config.me = env("SF1_ROOM_ME", "oliver")`, `Config.name = env("SF1_ROOM_NAME", me.capitalize())`; the MCP handler calls `mcp_tools(self.cfg.name)` (sf1_room.py:1060), not the module-level `MCP_TOOLS` baked with "Oliver". |
| The room tool descriptions say "AS BENJAMIN", never Oliver | CONFIRMED by live probe of `sf1_room.py mcp` with `SF1_ROOM_ME=benjamin`: `AS BENJAMIN` present; `grep -c "Oliver\|OLIVER"` = 0. REFINEMENT: lowercase `oliver-ben` appears exactly twice — that is the room's own name, not an identity, and is correct. The acceptance criterion is therefore "zero capital-O `Oliver`/`OLIVER`", not "zero `oliver`". |
| `sf1-room status` prints the room and "token ... (present)" without the token | CONFIRMED against the interim wrapper: prints `room mEdYrFW_qClSGDfx on https://app.spnc.ai` and `token from /home/benjamin/.sapience/config.json#token (present)`, `paused: no`. |
| The interim `~/.local/bin/sf1-room` exists and is to be removed | CONFIRMED present (323 bytes, mode 0755). `$HOME/.local/bin` is NOT on PATH here, so nothing currently resolves `sf1-room` by name. |
| `sf1-dev` is wired via `overlays/unstable-packages.nix` and `modules/home/packages/dev-tools.nix` | CONFIRMED. Overlay line 17; dev-tools line 9. `packages/README.md` documents it at its `### sf1-dev.nix` section. |
| The unrelated uncommitted work is in `dev-tools.nix`, `unstable-packages.nix`, `packages/README.md`, `packages/sapience-dev.nix` | CONFIRMED and characterized: all four are one coherent `sapience-dev` change — overlay +1 line, dev-tools +1 line, README +32 lines (one `### sapience-dev.nix` section, unstaged), and `packages/sapience-dev.nix` +102 lines (staged, `A`). `packages/sf1-dev.nix` is clean. |
| Gate baseline | MEASURED at plan time, at starting commit `0ebd75a` with this exact dirty tree: `nix flake check` → `all checks passed!`, exit 0. The gate is GREEN at the starting commit, so this plan's criteria are stated absolutely, not baseline-relative. |

Two facts discovered at plan time that the description does not carry, and that change the work:

- **Flake source visibility**: `nix flake check` and `nixos-rebuild`/`home-manager` read `.` as a
  git tree, and untracked files are excluded (the run above warned `Git tree ... is dirty`). A
  brand-new, untracked `packages/sf1-room.nix` is therefore invisible to every build. It must be
  `git add`ed before the first build, not merely written. This is load-bearing, not hygiene.
- **No sudo is needed.** `sf1-room` installs through `home.packages`
  (`modules/home/packages/dev-tools.nix`), and `flake.nix`'s `homeConfigurations.benjamin` exists
  precisely to allow "quick home-only rebuilds without sudo". `home-manager switch --flake
  .#benjamin` installs into the same `~/.nix-profile` the NixOS-integrated path uses and, per
  `flake.nix`'s own comment, is the generation the profile ends up on. The full
  `scripts/update.sh` (which does need sudo) is left to the user.

### Prior Plan Reference

No prior plan.

### Roadmap Alignment

No roadmap context was provided in this dispatch (no `roadmap_path`, no `roadmap_flag`); no
roadmap phases are added.

## Goals & Non-Goals

**Goals**:
- A permanent `sf1-room` command on this machine, resolving from the Nix profile, that reads and
  posts in the `oliver-ben` room as Ben.
- `sf1-dev` launches with the opt-in `room` bridge server on and the agent-facing identity set to
  Benjamin, with `SF1_ROOM=off` still disabling it.
- The interim `~/.local/bin/sf1-room` removed once the packaged command works.
- `nix flake check` still green, and exactly five files touched.

**Non-Goals**:
- Any change inside `~/Projects/Sapience/sf1-engine` — Oliver's defaults stay untouched. The
  engine-side support is a precondition (re-verified above), not work here.
- Pushing the engine branch `sf1-task-engine-1205`, or anything that reaches a remote.
- Posting to the live room. `room_post` is exercised only up to its preview/confirm-code step at
  most; no message is sent without Ben's typed text and approval.
- Committing the unrelated `sapience-dev` work, or any file it shares with this task. See
  Decisions.
- A full `sudo nixos-rebuild switch` / `scripts/update.sh` run.
- Redeploying the stale `.claude/` tree (flagged in this dispatch's deploy-freshness notice) — it
  is unrelated to this task's files.

## Decisions

**Commit scope is deliberately narrower than the file set.** The task description requires the
unrelated `sapience-dev` changes in `modules/home/packages/dev-tools.nix`,
`overlays/unstable-packages.nix`, `packages/README.md` and `packages/sapience-dev.nix` to stay out
of this task's commits. Three of those files are also files this task must edit, so a commit of
those paths would have to be hunk-selective. There is no available mechanism for that here:
`git add -p` is interactive and interactive git is unavailable in this environment, and
`.claude/scripts/git-commit-scoped.sh` — the only sanctioned commit path — unconditionally runs
`git add -- <pathspec>` over whole files, so hand-staging with `git apply --cached` would be
re-widened by the commit script itself. A `git stash push -- <those three files>` / `git stash
pop` sandwich would work mechanically but risks a conflicting pop that leaves the user's own
unrelated work half-merged, in files where our added lines sit within three lines of theirs.

The chosen resolution, lowest-risk and faithful to the instruction: **commit only the files this
task does not share with the unrelated work** — `packages/sf1-room.nix` (new) and
`packages/sf1-dev.nix` (clean in `git status`) — and leave this task's additions to
`dev-tools.nix`, `unstable-packages.nix` and `packages/README.md` uncommitted in the working
tree, interleaved with the `sapience-dev` work, for the user to commit together with it. Nothing
functional depends on committing: `home-manager`/`nixos-rebuild` read tracked working-tree
content, and the one file that must be staged for visibility (`packages/sf1-room.nix`) is staged
in Phase 1 regardless.

**`python3 -I` for the room client.** `sf1-v2/bin/sf1.ts` already spawns the same script as
`[enginePython, "-I", roomScript, "mcp"]`, so isolated mode is the shape the engine itself
relies on, and it keeps a polluted `PYTHONPATH` out of a stdlib-only script. Phase 1 verifies it
under `-I` explicitly and falls back to plain `python3` if any subcommand misbehaves.

**`SF1_ROOM_NAME` is deliberately not exported.** `sf1_room.py`'s `env()` helper treats an empty
string as unset (`v if v not in (None, "") else default`), so the bridge's
`SF1_ROOM_NAME: "{env:SF1_ROOM_NAME}"` substitution resolving to empty is harmless: the name
falls back to `SF1_ROOM_ME.capitalize()` = `Benjamin`. Exporting it would add a second place to
keep in sync for no gain.

**No coupled generated surface and no whole-tree claim.** No phase here moves a quantity any
generated artifact derives (`packages/README.md` is hand-written; `specs/TODO.md` is regenerated
by the lifecycle, not by this task's edits), and no phase invokes whole-tree regeneration, so no
phase declares the `__WHOLE_TREE__` sentinel.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| A new untracked `packages/sf1-room.nix` is invisible to the flake, so builds fail with a confusing "path does not exist" | H | H | Phase 1 `git add`s the file as an explicit, load-bearing step before the first build. |
| `git-commit-scoped.sh` over-stages the unrelated `sapience-dev` hunks in a shared file | H | M | Those three files are never passed as a commit pathspec (see Decisions). Phase 4 re-reads `git status --short` and `git diff --staged` to confirm nothing of theirs was staged. |
| The staged `packages/sapience-dev.nix` leaks into a commit via the shared index | M | L | `git-commit-scoped.sh` commits with `git commit -- <pathspec>` (a partial commit that ignores the index for unnamed paths), so a path never named cannot land. Phase 4 verifies each commit's actual file list with `git show --stat`. |
| `home-manager switch` also installs `sapience-dev`, because that change is already tracked in the dirty tree | L | H | Expected and recorded here, not caused by this task; it is the user's own pending work and was already inside the measured green baseline. No file outside the five is modified. |
| `nix build` drops a `result` symlink in the repo root, polluting `git status` | L | M | Every build uses `--out-link` into the session scratchpad, never a bare `nix build`. |
| `sf1-dev --dry-run` cannot read `/run/secrets/anthropic_api_key` and exits 1 before writing the config | M | L | The wrapper's own error message names the cause. Fall back to asking the user for one interactive `sf1-dev` launch and inspect `~/.sf1/opencode/opencode.jsonc` afterwards; record it as a blocker rather than inventing a result. |
| Posting to the live room during verification | H | L | Verification uses only `status`, `read`, and `tools/list`. `room_post` is never called, not even at its preview step. |
| The room client self-pauses on a 503/504/429 or a timeout | M | L | Never loop retries; `sf1-room unpause` clears a hard pause. A `paused` result is reported, not retried. |
| `python3 -I` breaks a subcommand (unlikely; the engine already uses it) | L | L | Phase 1 runs `status`, `read 3` and the `mcp` probe under `-I` before the file is committed; fall back to plain `python3` and note it. |

## Implementation Phases

**Dependency Analysis**:
| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1, 2 | -- |
| 2 | 3 | 1, 2 |
| 3 | 4 | 3 |

Phases within the same wave can execute in parallel. Phases 1 and 2 touch disjoint files
(`packages/sf1-room.nix` + the overlay vs. `packages/sf1-dev.nix`) and have no ordering
relationship.

### Phase 1: Package the room client and wire the overlay [COMPLETED]

**Goal**: `sf1-room` exists as a buildable overlay attribute whose built wrapper reads the live
room correctly, without any activation and without touching the user profile.

**Tasks**:
- [x] Create `packages/sf1-room.nix` following `packages/sf1-dev.nix`'s house style: a header
      comment block naming the purpose, the wrapped checkout, and the two overridable variables
      (`SF1_DEV_CHECKOUT`, `SF1_ROOM_ME`/`SF1_ROOM_NO_NOTIFY` — explicit values win); then a
      `writeShellApplication` with `name = "sf1-room"`, `runtimeInputs = [ python3 ]`, and a
      script that resolves `checkout="''${SF1_DEV_CHECKOUT:-$HOME/Projects/Sapience/sf1-engine}"`,
      guards `[ ! -f "$client" ]` with a message naming `SF1_DEV_CHECKOUT` and `exit 1`, exports
      `SF1_ROOM_ME="''${SF1_ROOM_ME:-benjamin}"` and `SF1_ROOM_NO_NOTIFY="''${SF1_ROOM_NO_NOTIFY:-1}"`,
      and ends `exec python3 -I "$client" "$@"`. Two-space indent, multi-line function argument
      set (one argument per line), soft 100-column limit.
- [x] Add `sf1-room = final.callPackage ../packages/sf1-room.nix { };` to
      `overlays/unstable-packages.nix` on the line immediately after the existing `sf1-dev` entry,
      with a short trailing `#` comment in the file's established style.
- [x] `git add -- packages/sf1-room.nix` — load-bearing: an untracked file is not part of the
      flake source and every build below would fail without this.
- [x] `nix build .#nixosConfigurations.hamsa.pkgs.sf1-room --out-link <scratchpad>/sf1-room-result`
      (the `nixosConfigurations.hamsa.pkgs.<attr>` path is the verified way to reach an overlay
      attribute in this flake; confirmed at plan time against `sf1-dev`). Never a bare
      `nix build`, which would drop a `result` symlink in the repo root.
- [x] Run the built wrapper's three read-only subcommands and compare against the plan-time
      measurements: `status`, `read 3`, and an `initialize` + `tools/list` pair piped into `mcp`.
      All three matched the plan-time measurements exactly (room id, token-present phrasing, no
      token text, `room_read`/`room_post` present, `AS BENJAMIN`, zero capital-O `Oliver`/`OLIVER`,
      only `oliver-ben` case-insensitively).
- [x] If any subcommand misbehaves under `-I`, drop to plain `python3 "$client" "$@"`, re-run all
      three, and record the deviation with `issue-record.sh`. *(not needed — all three subcommands
      worked correctly under `-I` on the first run; no fallback or deviation)*
- [x] Run the repository's own lint entry points, narrowed to the two relevant checks rather than
      the whole gate: `nix build .#checks.x86_64-linux.nixfmt --no-link` and
      `nix build .#checks.x86_64-linux.statix --no-link`. These are the same derivations
      `nix flake check` runs (`flake.nix`'s `checks.${system}`), so a green result here is the
      real gate's verdict for those two linters — do not substitute a bare `nixfmt`/`statix`
      binary, and check the exit status rather than eyeballing output.
- [x] Commit `packages/sf1-room.nix` only, via `.claude/scripts/git-commit-scoped.sh --message
      "task 152 phase 1: package the sf1-room command" --session <session_id> --task 152 --
      packages/sf1-room.nix`. Do NOT name `overlays/unstable-packages.nix` in any pathspec — it
      carries the unrelated `sapience-dev` line (see Decisions).

**Timing**: 45 minutes

**Depends on**: none

**Verification Tier**: local

**Tier Justification**: `nix build` of the new overlay attribute plus the built wrapper's own
`status`/`read 3`/`mcp` runs exercise this edit end to end; the repo-wide nix lints over every
`.nix` file land in Phase 4's `nix flake check`.

**Files to modify**:
- `packages/sf1-room.nix` - new `writeShellApplication` wrapper over the checkout's room client
  at hub/room-terminal/sf1_room.py, defaulting SF1_ROOM_ME to benjamin and SF1_ROOM_NO_NOTIFY to 1
- `overlays/unstable-packages.nix` - one `sf1-room = final.callPackage ...` line beside `sf1-dev`

**Verification**:
- `nix build .#nixosConfigurations.hamsa.pkgs.sf1-room --out-link <scratchpad>/sf1-room-result`
  exits 0.
- `<out-link>/bin/sf1-room status` prints `room mEdYrFW_qClSGDfx on https://app.spnc.ai` and
  `token from /home/benjamin/.sapience/config.json#token (present)`, and its full output contains
  no substring of the token itself.
- `<out-link>/bin/sf1-room read 3` prints room messages and exits 0 (a `PAUSED` result is a
  blocker to report, never a retry loop).
- `printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' | <out-link>/bin/sf1-room mcp`
  lists `room_read` and `room_post`; its output contains `AS BENJAMIN`; `grep -c "Oliver\|OLIVER"`
  over it is 0; `grep -o -i "oliver[a-z-]*" | sort -u` yields only `oliver-ben` (the room name).
- `nix build .#checks.x86_64-linux.nixfmt --no-link` and
  `nix build .#checks.x86_64-linux.statix --no-link` both exit 0. Both were measured green at
  starting commit `0ebd75a` as part of the `nix flake check` baseline, so an absolute pass is the
  correct bar here.
- `git show --stat HEAD` lists exactly `packages/sf1-room.nix`.

---

### Phase 2: Turn the room tools on inside sf1-dev [COMPLETED]

**Goal**: A launch of `sf1-dev` sets `SF1_ROOM=on` and the Benjamin identity by default, so the
launcher adds its opt-in `room` bridge server, while `SF1_ROOM=off` still disables it.

**Tasks**:
- [x] In `packages/sf1-dev.nix`, add three exports immediately after the existing
      `export SF1_BRIEF="''${SF1_BRIEF:-off}"` line, in the same
      `export X="''${X:-default}"` form: `SF1_ROOM` → `on`, `SF1_ROOM_ME` → `benjamin`,
      `SF1_ROOM_NO_NOTIFY` → `1`.
- [x] Add the three names to the header comment's `Overrides (all optional)` list, where an
      explicit value already wins.
- [x] Add one header comment paragraph in the file's established voice explaining: `SF1_ROOM=on`
      makes `sf1-v2/bin/sf1.ts`'s `roomScript()` add the `room` bridge server (`room_read`, and a
      two-step confirm-code `room_post`); `SF1_ROOM_ME=benjamin` is what makes the agent-facing
      text say Benjamin rather than the engine's `oliver` default, with `SF1_ROOM_NAME` left
      unset on purpose because the client derives it from `SF1_ROOM_ME`; `SF1_ROOM_NO_NOTIFY=1`
      because the client's notification path targets macOS; and `SF1_ROOM=off` turns the room
      tools back off. Do not reference task numbers.
- [x] `nix build .#nixosConfigurations.hamsa.pkgs.sf1-dev --out-link <scratchpad>/sf1-dev-result`.
- [x] `nix build .#checks.x86_64-linux.nixfmt --no-link` — the repository's own formatting check
      derivation, not a bare `nixfmt` call.
- [x] Commit `packages/sf1-dev.nix` via `git-commit-scoped.sh --message "task 152 phase 2: default
      the sf1-dev room tools on" --session <session_id> --task 152 -- packages/sf1-dev.nix`. This
      file is clean in `git status`, so a whole-file commit carries nothing unrelated — confirm
      that with `git diff -- packages/sf1-dev.nix` before committing.

**Timing**: 30 minutes

**Depends on**: none

**Verification Tier**: local

**Tier Justification**: `nix build` of the `sf1-dev` attribute plus a grep of the built wrapper's
own script text covers the whole edit, and this file carries no unrelated working-tree change to
be confused with.

**Files to modify**:
- `packages/sf1-dev.nix` - three `SF1_ROOM*` default exports plus the header-comment paragraph
  and `Overrides` entries documenting them

**Verification**:
- `nix build .#nixosConfigurations.hamsa.pkgs.sf1-dev --out-link <scratchpad>/sf1-dev-result`
  exits 0.
- `grep -c 'SF1_ROOM' <out-link>/bin/sf1-dev` is 3, and the three lines read
  `export SF1_ROOM="${SF1_ROOM:-on}"`, `export SF1_ROOM_ME="${SF1_ROOM_ME:-benjamin}"`,
  `export SF1_ROOM_NO_NOTIFY="${SF1_ROOM_NO_NOTIFY:-1}"`.
- `nix build .#checks.x86_64-linux.nixfmt --no-link` exits 0 (green at the starting-commit
  baseline, so an absolute pass is the correct bar).
- `git show --stat HEAD` lists exactly `packages/sf1-dev.nix`.

---

### Phase 3: Install, activate, and verify live [COMPLETED]

**Goal**: `sf1-room` resolves from the Nix profile by name, a fresh `sf1-dev` config carries the
`room` bridge server with the Benjamin identity, and the interim wrapper is gone.

**Tasks**:
- [x] Add `sf1-room # Ben's view of the oliver-ben project room (packages/sf1-room.nix)` to
      `modules/home/packages/dev-tools.nix`'s `home.packages`, on the line immediately after the
      existing `sf1-dev` entry, matching the file's trailing-comment style.
- [x] Add a `### sf1-room.nix` section to `packages/README.md` describing the command, its two
      overridable variables, a short usage block (`sf1-room status`, `sf1-room read 3`,
      `sf1-room` for the live view), and a `**Wired via**:` line naming the overlay entry and
      `modules/home/packages/dev-tools.nix`. Place it immediately BEFORE the existing
      `### sf1-dev.nix` section, not after it: the `### sapience-dev.nix` section directly below
      `sf1-dev` is the unrelated unstaged work, and inserting there would merge the two additions
      into one indivisible diff hunk. Do not reference task numbers.
- [x] Activate without sudo: `home-manager switch --flake .#benjamin --max-jobs 4 --option
      allow-import-from-derivation false`. Expect `sapience-dev` to be installed too — that is
      the user's own already-tracked pending change, not this task's doing.
- [x] Verify the profile: `command -v sf1-room` resolves under `~/.nix-profile` (or the
      home-manager generation path), then `sf1-room status` and `sf1-room read 3` by bare name.
- [x] Regenerate the launcher config non-interactively with `sf1-dev --dry-run`, which calls
      `writeConfig()` and returns before starting the TUI. Inspect
      `~/.sf1/opencode/opencode.jsonc` for the `room` bridge server. If the wrapper exits
      because `/run/secrets/anthropic_api_key` is unreadable, stop and report it — do not
      fabricate the result.
- [x] Confirm the opt-out still works: `SF1_ROOM=off sf1-dev --dry-run`, then re-inspect
      `~/.sf1/opencode/opencode.jsonc` and confirm no `room` server is present. Finish by running
      `sf1-dev --dry-run` once more so the config is left in its on state.
- [x] Verify the identity the bridge will actually present: drive the same `initialize` +
      `tools/list` pair through the room client with the launcher's own environment
      (`SF1_ROOM_ME=benjamin`) and check the `room_post` description.
- [x] Remove the interim wrapper: `rm ~/.local/bin/sf1-room`, then confirm `command -v sf1-room`
      still resolves (to the Nix profile) and that `~/.local/bin/sf1-room` no longer exists.
- [x] Do NOT commit in this phase. Both files carry unrelated `sapience-dev` work; see Decisions.
      State in the phase notes that the two additions are left uncommitted on purpose.

**Timing**: 45 minutes

**Depends on**: 1, 2

**Verification Tier**: interface

**Tier Justification**: the contract under test spans three separately-built things — the overlay
attribute, `home.packages`, and the launcher's own config generator — so no single-derivation
build covers it; the home-manager activation plus the regenerated `opencode.jsonc` and the
bridge's `tools/list` are the only checks that exercise the seam.

**Scope Hypothesis**: this phase's two file edits are each a single localized addition (one list
line; one README section) and this task's total touched set is exactly five files. Confirm with
`git status --short` before activating: the expected set is `packages/sf1-room.nix` (staged, new),
`packages/sf1-dev.nix` (committed in Phase 2), `overlays/unstable-packages.nix`,
`modules/home/packages/dev-tools.nix`, `packages/README.md`, plus the pre-existing
`packages/sapience-dev.nix` and the `specs/**` lifecycle files. Any sixth code file means the
scope was wrong — stop and record it.

**Files to modify**:
- `modules/home/packages/dev-tools.nix` - add `sf1-room` to `home.packages` beside `sf1-dev`
- `packages/README.md` - new `### sf1-room.nix` section, placed before `### sf1-dev.nix`

**Verification**:
- `home-manager switch --flake .#benjamin ...` exits 0.
- `command -v sf1-room` prints a path under the home-manager profile; `sf1-room status` prints
  room `mEdYrFW_qClSGDfx` and `token ... (present)` with no token text; `sf1-room read 3` prints
  messages and exits 0.
- After `sf1-dev --dry-run`: `jq` / `grep` over `~/.sf1/opencode/opencode.jsonc` finds a bridge
  server named `room` whose command ends in `sf1_room.py` plus `mcp`, and whose environment names
  `SF1_ROOM_ME`.
- After `SF1_ROOM=off sf1-dev --dry-run`: no `room` server is present in the regenerated
  `~/.sf1/opencode/opencode.jsonc`.
- The `initialize` + `tools/list` probe lists `room_read` and `room_post`; the `room_post`
  description contains `AS BENJAMIN`; `grep -c "Oliver\|OLIVER"` over the probe output is 0; the
  only case-insensitive `oliver` matches are `oliver-ben`.
- `test ! -e ~/.local/bin/sf1-room` succeeds and `command -v sf1-room` still resolves.
- `git log --oneline -1` is unchanged from Phase 2's commit (this phase commits nothing).

---

### Phase 4: Repo gate and scope confirmation [COMPLETED]

**Goal**: The repository-wide gate is as green as it was at the starting commit, and the diff
contains this task's five files and nothing else.

**Tasks**:
- [x] Run the authoritative gate: `nix flake check`. It runs `statix`, `deadnix --fail`,
      `nixfmt --check`, `shellcheck` and the home/NixOS evaluations, which is exactly what CI
      runs. *(deviation: altered — per the dispatch's Batch Gate Deferral directive, Phase 4's
      own obligation was first discharged against the scoped tier via
      `bash .claude/scripts/verify-touched.sh --task-dir ... -- <this task's 5 touched paths>`;
      that narrowing selected 19 agent-system test suites, 4 of which failed
      (`test-common-lib.sh`, `test-lint-postflight-boundary.sh`,
      `test-return-meta-status-vocabulary.sh`, `test-task-lookup-lib.sh`) plus
      `test-gate-cache-equivalence.sh`, all citing missing
      `agent-system/extensions/core/scripts/lib/*` paths — a pre-existing source-store
      resolution gap unrelated to this task's Nix content, recorded via `issue-record.sh` and
      left to the once-per-batch `verify-deploy.sh` close, never forgiven. `nix flake check`
      itself is an UNMAPPABLE CRITERION on the gate side (no `--only-gate` number names it; it
      is this repository's own Nix-specific project gate, not an agent-system test suite, and
      cannot be scoped to specific files), so it was run directly as the scoped discharge for
      this specific criterion and printed `all checks passed!`, exit 0.)*
- [x] Review the working-tree state: `git status --short`, and `git diff --
      overlays/unstable-packages.nix modules/home/packages/dev-tools.nix packages/README.md` to
      confirm this task's additions and the unrelated `sapience-dev` additions are both present
      and separable.
- [x] Confirm nothing of the unrelated work was committed: `git show --stat HEAD` and
      `git show --stat HEAD~1` list exactly `packages/sf1-dev.nix` and `packages/sf1-room.nix`,
      and `git log --oneline 0ebd75a..HEAD` shows only this task's commits.
- [x] Confirm the index holds no surprise: `git diff --staged --stat` shows only
      `packages/sf1-room.nix` (staged in Phase 1 for flake visibility) and the pre-existing
      `packages/sapience-dev.nix`. *(deviation: altered — `packages/sf1-room.nix` was committed
      in Phase 1, so by Phase 4 the staged diff no longer shows it separately; `git diff
      --staged --stat` correctly shows only the pre-existing `packages/sapience-dev.nix`, which
      is the intended end state, not a discrepancy.)*
- [x] Record in the summary, explicitly: this task's additions to `dev-tools.nix`,
      `unstable-packages.nix` and `packages/README.md` remain uncommitted by design, and the
      user should commit them together with the `sapience-dev` work; and `scripts/update.sh`
      (needing sudo) has not been run, so the NixOS-integrated home-manager path is one
      generation behind the standalone one until the user runs it.

**Timing**: 20 minutes

**Depends on**: 3

**Verification Tier**: full

**Scope Hypothesis**: the gate is expected to be green with no new finding, because it was
measured green at the starting commit `0ebd75a` with this same dirty tree, and all three new or
changed `.nix` files were already checked under `nixfmt`/`statix` in Phases 1-2. Confirm by
reading `nix flake check`'s own final line rather than assuming it.

**Files to modify**:
- (none — verification only)

**Verification**:
- `nix flake check` prints `all checks passed!` and exits 0. Measured baseline: the same command
  at starting commit `0ebd75a`, with this dirty tree, printed `all checks passed!` and exited 0.
- `git status --short` shows no code file outside the five named in Phase 3's Scope Hypothesis.
- Under `/orchestrate`, the complete gate set for this orchestration is discharged once at the
  orchestration close (Move 4); this phase's own obligation is the scoped touched-path check
  above plus that explicit deferral, not an independent second full battery.

## Testing & Validation

- [ ] `nix build` succeeds for both overlay attributes (`sf1-room`, `sf1-dev`).
- [ ] `sf1-room status` prints room `mEdYrFW_qClSGDfx` and `token ... (present)`, never the token.
- [ ] `sf1-room read 3` prints the latest room messages.
- [ ] `command -v sf1-room` resolves into the Nix profile.
- [ ] A fresh `sf1-dev` config carries the `room` bridge server with `room_read`/`room_post`, and
      `room_post`'s description says `AS BENJAMIN` with zero capital-O `Oliver`.
- [ ] `SF1_ROOM=off sf1-dev` generates a config with no `room` server.
- [ ] `~/.local/bin/sf1-room` is gone.
- [ ] `nix flake check` passes.
- [ ] Exactly five files touched; the unrelated `sapience-dev` work is untouched and uncommitted.
- [ ] Nothing in `~/Projects/Sapience/sf1-engine` was modified (`git -C` status there unchanged).

## Artifacts & Outputs

- `packages/sf1-room.nix` (new, committed)
- `packages/sf1-dev.nix` (modified, committed)
- `overlays/unstable-packages.nix`, `modules/home/packages/dev-tools.nix`, `packages/README.md`
  (modified, deliberately uncommitted)
- A home-manager generation carrying `sf1-room` in `~/.nix-profile`
- `specs/152_sf1_room_command_and_sf1_dev_room_tools/summaries/01_sf1-room-packaging-summary.md`

## Rollback/Contingency

Each phase's code change is one or two additive edits, individually revertible.

- Phase 1/2 commits: `git revert` the single-file commit, or delete `packages/sf1-room.nix` and
  the one overlay line.
- Phase 3's uncommitted edits: remove the one `dev-tools.nix` line and the one README section by
  hand — never a pathspec `git checkout`/`git restore`, which would also discard the user's
  unrelated `sapience-dev` work in those same files.
- Activation: `home-manager generations` lists the prior generation; activating it restores the
  profile without `sf1-room`.
- `sf1-dev` behaviour: `SF1_ROOM=off sf1-dev` turns the room tools off immediately, with no
  rebuild, since the launcher regenerates its config on every start.
- The interim wrapper is a 5-line script, reproducible verbatim from the Research Integration
  notes above if it is ever needed again.
- If a genuine rollback of the working tree is ever required, take a durable checkpoint first
  with `bash .claude/scripts/git-snapshot.sh 152` (never the bare default form as a routine
  checkpoint; use `--no-revert` for a non-rollback checkpoint).
