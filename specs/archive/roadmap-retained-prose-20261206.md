# Roadmap retained prose

Retained verbatim by migrate-roadmap-to-milestones.sh on 2026-12-06 from `/home/benjamin/.dotfiles/specs/ROADMAP.md` and its state file. Nothing in this file is rendered into the roadmap.

## (preamble)

*Forward-only: this file carries ordering, gates and rulings for open work, never a record of
finished work. A task that reaches a terminal state is removed from it, not annotated. Per-task
detail lives in `specs/TODO.md`; `## Next` and `## Open work` below are rendered from
`specs/state.json` by `.claude/scripts/roadmap-integration.sh` and must not be hand-edited. Gate
state last measured: not yet measured.*

## Gate state

Not yet measured. The gates below are the ones worth measuring before a batch is dispatched; run
them and replace this section with the observed result and the date.

- `nix flake check` -- clean, or the named failing check.
- `sudo nixos-rebuild build --flake .#<host>` -- builds without evaluation errors.
- `home-manager build --flake .#<user>` -- builds without evaluation errors.
- `bash .claude/scripts/validate-state.sh specs/state.json` -- currently FAILS on one
  pre-existing finding: missing/empty `task_type` on legacy tasks 15, 19, 23, 41, 42, 43, 46.

## Unfiled observations (none worth a task yet)

- Task 126's `file_scope` lists only `modules/home/email/aerc.nix` and `.github/workflows/ci.yml`,
  while its actual work is a whole-tree formatter run. The understated scope would let it
  co-dispatch with tasks it will in fact collide with.

## roadmap_notes.next_preamble

Every open Sapience task now leads this list, with the part of it that is actually attendable at the very top. The hook-reinjection convergence work and the fresh-machine declarative gaps both have an empty dependencies[] and can be picked up today; the hooks opt-out default rides in the same batch because it shares the detector surface and the sapience.nix territory with them, even though the graph will skip it until the parked measurement clears. That measurement stays parked -- it is five or more hand-run extraction passes spaced across more than a week, not something a dispatch can discharge -- and the classifier-cost task is blocked behind it, so that pair sits second rather than first. Extraction still runs against a metered third-party key, so every pass costs money and sends raw transcript chunks off this machine, which is what makes the declarative and hook-scoping work above worth taking before the configuration work below it. Everything after the Sapience batches is ordinary configuration work that is not getting more expensive while it waits.

## roadmap_notes.open_work_trailer

The packaging pair (41, 42) is waiting on upstream nixpkgs fixes rather than on anything in this repository, so neither appears in a batch above.

