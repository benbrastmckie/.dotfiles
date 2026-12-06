# Implementation Summary: Task #152

**Completed**: 2026-12-06
**Duration**: approximately 30 minutes

## Overview

Packaged a permanent `sf1-room` command on this machine (Ben's terminal view of the `oliver-ben`
shared SF-1 project room) and defaulted the `sf1-dev` launcher's opt-in `room` bridge server on
with the Benjamin identity, per `plans/01_sf1-room-packaging.md`. Both pieces were built and
verified standalone before a sudo-free `home-manager switch` activated them together, then
verified live against the real room, the regenerated launcher config, and the bridge's own
`tools/list` output. The interim `~/.local/bin/sf1-room` wrapper was removed once the packaged
command was confirmed working. Nothing inside `~/Projects/Sapience/sf1-engine` was touched.

## What Changed

- `packages/sf1-room.nix` (new, committed) — `writeShellApplication` wrapper over the sf1-engine
  checkout's `hub/room-terminal/sf1_room.py`, defaulting `SF1_ROOM_ME` to `benjamin` and
  `SF1_ROOM_NO_NOTIFY` to `1`, running under `python3 -I`.
- `packages/sf1-dev.nix` (committed) — three new default exports (`SF1_ROOM=on`,
  `SF1_ROOM_ME=benjamin`, `SF1_ROOM_NO_NOTIFY=1`) plus header-comment documentation, so the
  launcher's `roomScript()` adds the `room` bridge server (`room_read`, two-step confirm-code
  `room_post`) by default, with `SF1_ROOM=off` still disabling it.
- `overlays/unstable-packages.nix` (uncommitted by design) — one `sf1-room = final.callPackage
  ../packages/sf1-room.nix { };` line beside the existing `sf1-dev` entry.
- `modules/home/packages/dev-tools.nix` (uncommitted by design) — `sf1-room` added to
  `home.packages` beside `sf1-dev`.
- `packages/README.md` (uncommitted by design) — new `### sf1-room.nix` section placed
  immediately before `### sf1-dev.nix`, documenting the command, its overrides, and a short
  usage block.
- `~/.local/bin/sf1-room` — removed; `sf1-room` now resolves from `~/.nix-profile/bin/sf1-room`.

## Decisions

- **Commit scope narrower than the file set, by design.** `overlays/unstable-packages.nix`,
  `modules/home/packages/dev-tools.nix` and `packages/README.md` each share a file with the
  user's own unrelated, already-in-progress `sapience-dev` work. With no sanctioned
  hunk-selective commit mechanism available in this environment, only the two files this task
  does not share with that work (`packages/sf1-room.nix`, `packages/sf1-dev.nix`) were
  committed; the other three carry this task's additions in the working tree, uncommitted, for
  the user to commit together with the `sapience-dev` work.
- `python3 -I` was used for the room client (the engine itself spawns the same script this way);
  verified directly rather than assumed, and it worked without a fallback.
- `SF1_ROOM_NAME` was deliberately left unexported — the client derives the display name from
  `SF1_ROOM_ME` when it is unset.

## Plan Deviations

- Phase 1's "drop to plain `python3`" fallback step was not needed: `status`, `read 3`, and the
  `mcp` `initialize`+`tools/list` probe all worked correctly under `-I` on the first run.
- Phase 4's authoritative-gate task was discharged per the dispatch's Batch Gate Deferral
  directive: the scoped `verify-touched.sh` narrowing (run against this task's 5 touched paths)
  selected 19 agent-system test suites, 4 of which failed plus one more
  (`test-common-lib.sh`, `test-lint-postflight-boundary.sh`,
  `test-return-meta-status-vocabulary.sh`, `test-task-lookup-lib.sh`,
  `test-gate-cache-equivalence.sh`), all citing missing `agent-system/extensions/core/scripts/lib/*`
  paths — a pre-existing source-store resolution gap unrelated to this task's Nix content,
  recorded via `issue-record.sh` and deferred to the once-per-batch `verify-deploy.sh` close
  (never forgiven, not investigated here). `nix flake check` itself — Phase 4's actual declared
  criterion — is an UNMAPPABLE CRITERION on the gate side (no `--only-gate` number names it, and
  it is not file-scopable), so it was run directly as this criterion's own scoped discharge and
  printed `all checks passed!`, exit 0, matching the measured starting-commit baseline.
- Phase 4's "staged diff shows `packages/sf1-room.nix` and `packages/sapience-dev.nix`" wording
  no longer applies verbatim by Phase 4: `packages/sf1-room.nix` was committed in Phase 1, so the
  staged diff at Phase 4 correctly shows only the pre-existing `packages/sapience-dev.nix`. This
  is the intended end state, not a discrepancy.

## Verification

- `nix build .#nixosConfigurations.hamsa.pkgs.sf1-room` and `...pkgs.sf1-dev`: both exit 0.
- `nix build .#checks.x86_64-linux.nixfmt --no-link` and `...statix --no-link`: both exit 0.
- `sf1-room status`: prints room `mEdYrFW_qClSGDfx on https://app.spnc.ai` and
  `token from /home/benjamin/.sapience/config.json#token (present)`, no token text.
- `sf1-room read 3`: prints the latest room messages, exit 0.
- The bridge's `initialize`+`tools/list` probe (both the built wrapper and, after activation,
  the launcher's own environment): lists `room_read`/`room_post`; `room_post`'s description
  contains `AS BENJAMIN`; zero capital-O `Oliver`/`OLIVER`; only `oliver-ben` matches
  case-insensitively.
- `home-manager switch --flake .#benjamin --max-jobs 4 --option allow-import-from-derivation
  false`: exits 0 (`sapience-dev` installed alongside, as expected — the user's own pending
  change).
- `command -v sf1-room`: resolves to `~/.nix-profile/bin/sf1-room`.
- `sf1-dev --dry-run`: regenerates `~/.sf1/opencode/opencode.jsonc` with a `room` bridge server
  (command ending `sf1_room.py mcp`, environment naming `SF1_ROOM_ME`); `SF1_ROOM=off sf1-dev
  --dry-run` removes it; a final plain run left the config in its on state.
- `~/.local/bin/sf1-room` removed; `command -v sf1-room` still resolves.
- `nix flake check`: `all checks passed!`, exit 0.
- `git status --short`: no code file outside the five named in the plan's Scope Hypothesis.
- `git show --stat HEAD`/`HEAD~1`: exactly `packages/sf1-dev.nix` and `packages/sf1-room.nix`.
- `git log --oneline 0ebd75a..HEAD`: only this task's own commits (the plan commit and the two
  phase commits).
- `git diff --staged --stat`: only the pre-existing `packages/sapience-dev.nix`.

## Notes

- `overlays/unstable-packages.nix`, `modules/home/packages/dev-tools.nix` and
  `packages/README.md` carry this task's additions uncommitted, interleaved with the unrelated
  `sapience-dev` work already in the working tree. The user should commit them together.
- `scripts/update.sh` (needing sudo) was not run; the NixOS-integrated home-manager path is one
  generation behind the standalone `home-manager switch --flake .#benjamin` path used here, until
  the user runs it.
- Nothing inside `~/Projects/Sapience/sf1-engine` was modified; its branch
  (`sf1-task-engine-1205`) and working state are unchanged.
