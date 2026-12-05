# Implementation Summary: Provision the SF-1 dev local memory (KO store and embedder) for sf1-dev

- **Task**: 150 - Provision the SF-1 dev local memory (KO store and embedder) for sf1-dev
- **Status**: [COMPLETED]
- **Started**: 2026-12-04T23:11:00Z
- **Completed**: 2026-12-05T09:30:00Z
- **Effort**: ~5 hours (plan estimated 9.5)
- **Dependencies**: None
- **Artifacts**: specs/150_provision_sf1_dev_local_memory/plans/01_provision-sf1-dev-memory.md
- **Standards**: summary-format.md, status-markers.md, artifact-management.md

## Overview

Provisioned `sf1-dev`'s local memory declaratively: a REST KO store and a torch-free embedder
environment, each built from Nix, with engram's own package code read live from the mutable
`~/Projects/Sapience/sf1-engine` checkout through a site-packages symlink rather than copied
into the store. All six plan phases completed, two (Phase 3, Phase 6) with a single, fully
evidenced, non-revisitable exclusion.

## What Changed

- `packages/sf1-engine-python.nix` (new) — the engine Python environment; `sentence-transformers`
  from Nix, `engram` read live from the checkout via a `runCommand` symlink.
- `packages/sf1-embed-python.nix` (new) — a deliberately torch-free embedder environment
  (`numpy`, `onnxruntime`, `tokenizers`, `huggingface-hub`).
- `modules/home/services/sf1-local-memory.nix` (new) — `services.sf1-local-memory` options
  (`enable`, `checkout`, `port`, `embedHome`); the `sf1-local-store` systemd.user service
  (loopback-only, credential-free); the `sf1-embed-models` guarded oneshot; the `home.file`
  embedder-interpreter symlink.
- `overlays/unstable-packages.nix` — registered `sf1-engine-python` and `sf1-embed-python`.
- `modules/home/default.nix`, `home.nix` — imported and enabled the new module.
- `packages/sf1-dev.nix` — exports `SF1_ENGINE_PY`; carries `python3` in `runtimeInputs`
  unconditionally; dropped the `SF1_BRIEF=off` default and its header paragraph after one real
  brief build succeeded; corrected the header comment's claim about the engine Python's origin.
- `docs/sf1-dev-memory.md` (new), `docs/README.md` — the durable record of the arrangement, the
  accepted version gap, and the measured outcomes.
- Runtime state only, no repository file: the local KO store seeded with 4 real KOs; three ONNX
  models downloaded to `~/.sapience/sf1/embed-models/`.

## Decisions

- Dependencies from Nix, engram's own code read live from the checkout (`packages/sf1-engine-python.nix`'s
  `runCommand` symlink), so the checkout stays the source of the code that runs — `PYTHONPATH`
  cannot do this job because every engram consumer spawns python with `-I`.
- The module's `checkout` option is wired through `pkgs.sf1-engine-python.override { inherit (cfg)
  checkout; }`, not left at the package's own hardcoded default, so the Risk table's "expose it
  as a module option" mitigation actually has effect.
- Both systemd units live in one `systemd.user = { services = { ... }; };` tree to avoid
  statix's `repeated_keys` lint.
- Seeded the store with real content describing this provisioning's own decisions
  (`engram.cli write`), not placeholder text, and not `engram-cli sync` (which needs excluded
  cloud credentials).
- `home-manager switch --flake .#benjamin` was used in place of `scripts/update.sh` throughout —
  this dispatch has no `sudo`, and every phase touches only `modules/home/**`/`home.nix`/
  `packages/**`/`overlays/**`/`docs/**`, none of which need `scripts/update.sh`'s system half.

## Plan Deviations

- `packages/sf1-engine-python.nix`'s symlink target is `$out/${python3.sitePackages}/engram`,
  not the plan's literal `$out/lib/${python3.sitePackages}/engram` — `python3.sitePackages`
  already includes `lib/`; caught and fixed before the Phase 1 build.
- Phase 1's store unit uses the nested `systemd.user = { services = { ... }; };` tree rather
  than a dotted `systemd.user.services.<name>` path, anticipating Phase 2's second service.
  `ExecStart` runs the `.override`-wired engine environment, not the bare package.
  `home-manager switch` ran directly rather than through `scripts/update.sh`.
- Phase 2's `sf1-embed-models` `ExecStart` is a `writeShellScript` wrapper rather than a bare
  one-liner, to export `SF1_EMBED_MODELS_ROOT` and `mkdir -p` the root first.
- Phase 3 closed `[COMPLETED WITH EXCLUSIONS]`: the embedder+index cannot reach `hybrid` against
  this host's vendored `engram-api` 5.6.0, which implements no `/changes` route that
  `local_index.py`'s `fetch_live()` depends on unconditionally — a new facet of the already-known
  5.6.0-vs-6.7.6 version gap (issue #26), confirmed by direct code-path reproduction, not fixed
  (fixing it means adding a route to the checkout's vendored REST API, exceeding this task's
  Non-Goals).
- Phase 4's `SF1_ENGINE_PY` export resolves `sf1-engine-python` via `callPackage`'s automatic
  package-set resolution rather than an explicit overlay argument.
- Phase 6 closed `[COMPLETED WITH EXCLUSIONS]` for the same root cause as Phase 3, since it
  propagates into this phase's own acceptance check (the embedder+index line and the
  interactive footer). The live reboot confirmation is reported as a mechanical proxy
  (`systemctl --user is-enabled` plus the `default.target.wants` symlink), not claimed as
  performed.

## Impacts

- `sf1-dev`'s local KO store answers on 127.0.0.1:8741, holds real KOs, and survives a
  from-clean re-apply, started at login and restarted on failure.
- Real `sf1-dev` sessions and the plugin test suite now resolve `engram` through
  `SF1_ENGINE_PY`, eliminating every `ModuleNotFoundError: No module named 'engram'` the plugin
  suite previously hit (0 occurrences now, confirmed by `grep -c`).
- The plugin suite's 27 residual failures are fully classified: 19 trace to the engram version
  gap (externally blocked, Non-Goals), 7 (`test/pickerrace1105.test.ts`) are an independent,
  out-of-scope picker-schema issue, 1 (`test/onemain1117.test.ts`) is unclassified.
- `SF1_BRIEF` no longer forces `off`; the morning brief build and display both work on this
  host.
- The embedder+index half of the acceptance criterion, and an interactive session's "no memory
  DEGRADED" footer claim, remain unreached — honestly reported, not silently dropped — pending
  either the external 6.7.6 wheel or a `/changes` route in the checkout's own `engram-api`,
  neither attempted here per the Non-Goals.

## Follow-ups

- No follow-up task is recorded — both exclusions are decided and will not be revisited by this
  task; see each phase's own Reasoned Exclusions table for the five-condition admission test.
- A person should perform the live reboot confirmation this dispatch could not run.
- The checkout's own `test/onemain1117.test.ts` failure and the 7 `pickerrace1105.test.ts`
  failures remain open in the checkout (out of this task's scope); worth a separate look there
  if SF-1's own maintainers want the picker's partial-schema handling fixed.

## References

- `specs/150_provision_sf1_dev_local_memory/plans/01_provision-sf1-dev-memory.md` — the
  six-phase plan, with every phase's own checklist annotations, Reasoned Exclusions tables, and
  Residual Failure Classification.
- `specs/150_provision_sf1_dev_local_memory/reports/01_provision-sf1-dev-memory.md` — the
  research report.
- `docs/sf1-dev-memory.md` — the durable design record.
- `specs/150_provision_sf1_dev_local_memory/issues.jsonl` — per-phase issue/win log.
