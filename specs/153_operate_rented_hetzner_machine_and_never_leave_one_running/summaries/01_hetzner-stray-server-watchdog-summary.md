# Implementation Summary: Hetzner stray-server watchdog

**Completed**: 2026-12-09
**Duration**: approximately 1.5 hours across 5 phases

## Overview

Added one new Home Manager module, `modules/home/services/hetzner-watchdog.nix`, providing a
`systemd.user` oneshot service and 15-minute timer that lists the Hetzner Cloud account's
servers and reports — through a critical desktop notification, a journal line, and a durable
state file — any server whose age from its own `created` timestamp has crossed a threshold
(12 hours by default, overridable at runtime via `HETZNER_WATCHDOG_MAX_AGE_HOURS`, or per-server
via the optional `max-age-hours` label). The unit reports and never deletes. It distinguishes
three failure modes — secret not yet provisioned, secret present but unreadable, and the check
itself failing — so that none can be mistaken for "nothing is running." `docs/hetzner.md` was
rewritten to document the watchdog as the automated counterpart to the existing manual
`hcloud server list` spot-check, and its EUR cost example (dated to a prior same-day reading)
was replaced with a USD figure read live from the account's own `GET /v1/pricing`.

## What Changed

- `modules/home/services/hetzner-watchdog.nix` — new: the oneshot service, the 15-minute timer,
  and the shell script (threshold resolution, secret read, `hcloud server list -o json` call,
  per-server age/threshold/outlived computation, best-effort `estimated_cost_usd`, the
  notification/journal/state-file report, per-id and check-failed dedup with pruning).
- `modules/home/default.nix` — one added import line.
- `docs/hetzner.md` — `## Stray-Server Check` rewritten as `## Stray-Server Watchdog`
  documenting the unit, the definition of "outlived," the override variable, the label key, the
  state-file path, and the journal command; the EUR cost example replaced with a live USD read
  (`ccx53` at `fsn1`: `$1.0088/hr`, `$24.21/day`); the deployed `hcloud` version recorded.
- `docs/README.md` — the one-line `hetzner.md` index description now names the watchdog.
- `docs/how-to-add-service.md` — one added row for `hetzner-watchdog` in the User Services table.

## Decisions

- "Outlived" is age from the server's own `created` field (ISO 8601 UTC, always present),
  against a 12-hour default threshold, per the plan's `## Decisions` section — a `let`-bound
  constant with a runtime environment-variable override rather than a `lib.mkOption`, so the
  live test needed no rebuild.
- No `RemainAfterExit`: the unit is stateless per tick, which removes the `active (exited)`
  latch hazard `zotero-env.nix`'s own header documents, by construction rather than by guard.
- Secret-unreadable and check-failed share one notification dedup file with distinct journal
  messages, per the plan's Phase 1 task bullet (the operative instruction over the plan's
  terser Decisions-section summary, which read slightly differently).
- Per-server dedup pruning checks exact id membership against the live server array directly,
  not a substring match against a flat id list.

## Plan Deviations

- **Phase 1** (altered): the server's location is read from the server object's top-level
  `.location.name` field, not the `.datacenter.location.name` path the plan specified.
  Discovered live in Phase 3 against the real `hcloud 1.64.1-dev` CLI, whose `server list -o
  json` output returns `datacenter: null` with `location` as a sibling top-level field. Fixed in
  the module, rebuilt, redeployed via `home-manager switch`, and verified against the real test
  server before continuing the live test (recorded in both Phase 1's and Phase 3's plan
  sections).
- No other deviations. Every other Phase 1-5 task was completed as specified.

## Verification

- `nix flake check`: exit 0, "all checks passed!" — measured both after Phase 1's module
  addition and again over the finished tree in Phase 5. All five check derivations
  (`home-eval`, `nixfmt`, `statix`, `deadnix`, `shellcheck`) were observed actually building in
  Phase 1 via `nix build --no-link .#checks.x86_64-linux.{home-eval,nixfmt,statix,deadnix,
  shellcheck}`.
- `nixfmt --check` and `shellcheck` on the extracted generated script: both clean.
- Real activation (`home-manager switch --flake .#benjamin`): the timer loaded with a next
  elapse; the service showed `ConditionPathExists` and no `RemainAfterExit`.
- All three failure modes proven live or via a deliberately substituted stand-in: not-yet-
  provisioned (`condition failed`, never active), unreadable secret (exit 1, owner/mode
  message), check-failed (exit 1, distinct "spend is unmonitored" message).
- Headless (`DBUS_SESSION_BUS_ADDRESS` unset) and dedup behavior proven against a local,
  non-billed fixture (a stand-in `hcloud` emitting one canned day-old server), since the live
  account was still empty at that point in the plan's sequencing.
- Live end-to-end test: a real `cpx02` server (id `179797689`, `hel1`) was created, reported
  under a forced `HETZNER_WATCHDOG_MAX_AGE_HOURS=0` (with a correctly computed
  `estimated_cost_usd`), not reported under the untouched 12-hour default, deduped on an
  immediate re-run, then deleted — after which the watchdog reported nothing and the per-id
  dedup file was pruned. Total measured cost for the live test: on the order of $0.0003.
  `hcloud server list -o json` returned `[]` at the end of the task — no server left running.
- `bash .claude/scripts/verify-touched.sh` over the real touched set (five repository paths):
  76 passed, 4 failed, 10 skipped, in both Phase 4 and Phase 5. All 4 failures are pre-existing
  agent-system internal harness tests that depend on an `agent-system/extensions/**`
  source-store tree this deploy-consumer repository does not contain — unrelated to any of the
  five touched paths. The complete gate set (`verify-deploy.sh`) was not run independently;
  per this dispatch's Batch Gate Deferral directive it is deferred to the once-per-batch
  orchestration close.

## Notes

No edits were made under `agent-system/extensions/**` or `.claude/**`, so the Deploy Ordering
directive (redeploy before the final run) does not apply to this task's work.
