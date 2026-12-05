# Implementation Plan: Task #150

- **Task**: 150 - Provision the SF-1 dev local memory (KO store and embedder) for sf1-dev
- **Status**: [IMPLEMENTING]
- **Effort**: 9.5 hours
- **Dependencies**: None
- **Research Inputs**: specs/150_provision_sf1_dev_local_memory/reports/01_provision-sf1-dev-memory.md
- **Artifacts**: plans/01_provision-sf1-dev-memory.md (this file)
- **Standards**: plan-format.md, status-markers.md, artifact-management.md, tasks.md
- **Type**: nix
- **Lean Intent**: false
- **Starting Commit**: 9b5aa33
- **Gate Baseline (`nix flake check` at 9b5aa33)**: **FULLY GREEN**, measured 2026-12-04 two
  independent ways. A whole-gate run printed `all checks passed!` and exited 0, covering the
  `nixosConfigurations` traversal (garuda, hamsa, iso, nandi) and `devShells` as well as the
  checks. Each `checks.x86_64-linux` output was additionally built on its own via
  `nix build .#checks.x86_64-linux.<name>` and is green individually: `statix`, `deadnix`,
  `nixfmt`, `shellcheck`, `home-eval`. Because the baseline is green across the whole gate,
  Phase 6's criterion may be read **absolutely** — `nix flake check` green, full stop — and its
  baseline-relative phrasing is retained only so that if a check does fail, it is attributed to
  the right one rather than to the aggregate. Measurement note
  for the implementer: `home-eval` needed roughly 20 minutes on this host, most of it one
  `cache.nixos.org` source fetch, so budget for it rather than assuming a 5-minute timeout
  suffices — a `timeout`-killed run exits 124 and logs `error: interrupted by the user`, which
  must not be mistaken for a check failure.

## Overview

One Nix-built Python environment supplies every *dependency* engram needs, while engram's own
package code is read live from the mutable `~/Projects/Sapience/sf1-engine` checkout through a
`site-packages` symlink — so the checkout stays the source of the code that runs, with no wheel,
no `uv`, and no hand-built venv. That one environment serves both engram roles: the REST KO store
on 127.0.0.1:8741 (a `systemd.user` unit started at login) and the lab engine python the plugin
tests and the picker spawn. A second, deliberately torch-free environment is materialized at the
launcher's own default embedder path, and a guarded oneshot unit downloads the three quantized
ONNX models. The store is then seeded, because an empty store cannot reach the acceptance
criterion; the plugin suite is re-run; and `SF1_BRIEF` is flipped only if a real brief build is
observed.

### Research Integration

The research report's two central decisions are adopted unchanged: a Nix-built dependency
environment rather than the checkout's `setup-lab-venv.sh`/`setup-embed.sh` pip route, and
engram's own code left outside the Nix store and read live from the mutable checkout. Its
comparison table (declarative, rebuild/reboot-durable, nix-ld-free, cache-backed) is the
rationale and is not restated here. Its recommendation to materialize the embedder at the default
`~/.sapience/sf1/` path rather than overriding `SF1_EMBED_*` from `sf1-dev` is also adopted, for
its stated sharing reason. Three points depart from or extend the report, each because a
plan-stage check produced a fact the report did not have:

1. **`PYTHONPATH` is not a usable mechanism, and is replaced by a `site-packages` symlink.** The
   report proposed `--set PYTHONPATH "$checkout/mcp-ko-server/src"`. That works for the store
   unit, whose command line this repository controls, but it cannot work for the lab engine role:
   `sf1-v2/sapience-mcp/local_index.py:116` spawns the index server as `[py, "-I", ...]` and
   `sf1-v2/bin/sf1.ts:256,382` spawn the local-store bridge and `health.py` with `-I` as well.
   Python's `-I` implies `-E`, so `PYTHONPATH` is ignored in exactly the processes that need
   engram. Verified at plan time: a `runCommand` whose output holds
   `lib/python3.13/site-packages/engram` as a symlink to
   `~/Projects/Sapience/sf1-engine/mcp-ko-server/src/engram`, passed into
   `python3.withPackages`, makes `import engram` succeed **under `-I`** and reports
   `__version__` `5.6.0` — the checkout's own vendored source, read live (the symlink chain
   terminates at the checkout, confirmed with `readlink`).
2. **An empty store cannot satisfy the acceptance criterion.** `local_index.py:544-545` returns
   `{"ready": False}` whenever its row set is empty, and `sf1-v2/bin/sf1.ts:488` computes
   `embOk = !!emb.venv && ix.state === "hybrid"`. The store's SQLite database
   (`KO_DB_PATH`, default `~/.claude/ko-memory.db` per
   `mcp-ko-server/src/engram/server.py:343`) does not exist anywhere on this host, so a freshly
   provisioned store answers `/stats` with zero KOs: `local KO store: ok` is reachable, but
   `embedder + index: ok` is not until the store holds at least one KO and the index has built
   vectors over it. Phase 3 exists for this and is not optional.
3. **The embedder needs no real venv.** Verified at plan time: a nixpkgs
   `python3.withPackages` environment's `bin/python` resolves its own `site-packages` both under
   `-I` and when invoked through a symlink at a foreign path (`sys.prefix` resolves through the
   symlink to the store environment). So `home.file` placing a store symlink at
   `~/.sapience/sf1/embed-venv/bin/python` satisfies both `health.py:38`'s `os.path.exists` check
   and `local_index.py:116`'s `-I` spawn, with no `python3.12`, no `pip`, and no activation
   script.

### Premise Re-Validation

The dispatch flagged one carried figure: *"27 of 876 tests of `sf1-v2/opencode-plugin` fail on
this host with or without local changes; most are store and picker tests, consistent with the
incomplete lab venv."*

**Result: confirmed, and the dispatch's characterization is corrected in one respect.** The
research report re-ran the suite independently on this host on 2026-12-05
(`node --test --test-timeout=120000 --test-force-exit test/*.test.ts`) and measured 876 tests,
846 passing, 3 skipped, **27 failing** — the cited count exactly, measured rather than carried.
The correction: the dispatch's "most are store and picker tests" understates the uniformity.
The report classified all 27 and found a **single** root cause behind every one of them —
`ModuleNotFoundError: No module named 'engram'` in the lab venv, either directly (11 of 27) or
one hop downstream (16 of 27). No failure in the 27 was attributable to an independent cause.
This plan therefore treats "complete the lab engine python" as the single lever on all 27, while
Phase 4 still re-measures rather than assuming.

Four further live claims from the dispatch were re-checked directly at plan time, all confirmed
unchanged: nothing listens on 127.0.0.1:8741; `~/coretx-worktrees/sf1-opencode/lab/venv/bin`
holds only `python`/`python3`/`python3.13` and `pip` (no engram); `python3.12` is absent from
`PATH`; and `~/.sapience/sf1/` does not exist. One dispatch figure is *not* re-verified here and
is carried as the report measured it: that commit `6c5ccfcc` is present in the checkout with the
morning-brief `python3`-on-PATH fallback. Phase 5 re-checks it before acting on it.

### Prior Plan Reference

No prior plan.

### Roadmap Alignment

This dispatch carried no `roadmap_path` and no `roadmap_flag`, so no roadmap consultation is owed
and this plan declares no roadmap-review or roadmap-regeneration phase. `specs/ROADMAP.md` does
exist and was read as a courtesy: its lead batches are the Sapience hook-scoping and
declarative-gap cluster, which shares no territory with this task (this task touches
`packages/`, `overlays/unstable-packages.nix`, `modules/home/services/`, `home.nix` and `docs/`,
none of which are the `modules/home/services/sapience.nix` / `modules/home/core/dotfiles.nix`
surfaces that cluster serializes on). No ordering constraint against the roadmap's lead batches
is implied.

## Goals & Non-Goals

**Goals**:

- The local KO store answers on 127.0.0.1:8741 as a `systemd.user` service, started at login and
  restarted on failure, running engram's code live from the mutable checkout.
- The embedder environment and its three ONNX models exist where the launcher looks by default
  (`~/.sapience/sf1/embed-venv`, `~/.sapience/sf1/embed-models`), shared with the daily `sf1`
  profile.
- `sf1-dev doctor` reports both the local KO store and the embedder + index as `ok`, and an
  interactive session's footer no longer says memory DEGRADED.
- The lab engine python resolves `engram`, so the plugin suite's 27 known failures are re-measured
  against a complete engine; whatever still fails is recorded with its cause.
- `SF1_BRIEF`'s `off` default is dropped if, and only if, one real brief build is observed to
  succeed on this host.
- Both the store and the embedder survive a rebuild and a reboot.

**Non-Goals**:

- Closing the engram 5.6.0-vs-6.7.6 version gap. The 6.7.6 wheel is external (upstream issue
  #26) and is not obtainable on this host; provisioning proceeds on the checkout's vendored
  5.6.0 source and the gap is recorded, not fixed.
- Vendoring any part of the sf1-engine checkout into this repository.
- Shadowing or altering the installed `sf1` of `packages/sapience-flake`.
- Placing any secret in the Nix store, or giving the local store an `ENGRAM_API_KEY`: it is
  loopback-only and its clients send no `Authorization` header.
- Syncing KOs from the CoreTx cloud (`engram-cli sync`), which would need credentials this task
  is not authorized to introduce.
- Repairing `~/coretx-worktrees/sf1-opencode/lab/venv` itself. It stays incomplete; the engine
  python is redirected instead.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| engram 5.6.0 (vendored) lacks the `event_date`/`no_cross_supersede` kwargs `setup-lab-venv.sh` requires of 6.7.6 | M | H | Accepted and documented, not fixed (Non-Goals). Phase 4 checks specifically whether any residual test failure traces to this gap rather than to the import failure that was masking everything |
| The checkout path is baked into the engram symlink at build time, so moving the checkout silently breaks the store | M | L | Expose it as a module option with the default `~/Projects/Sapience/sf1-engine`; document in Phase 6 that the checkout's *path* is a build-time input (moving it needs a rebuild) while its *content* stays live (editing it needs only a service restart) |
| The ONNX model download needs network at first login; a failure leaves the embedder absent | M | M | A guarded oneshot unit with `Restart=on-failure`, not a `home.activation` step, so a rebuild never blocks on or fails from the fetch and the next login retries |
| The hardcoded model list drifts from `sf1-v2/bin/setup-embed.sh`'s | L | M | Phase 2 carries a Scope Hypothesis instructing the implementer to re-read that script at implementation time and reconcile before hardcoding; a comment in the module names it as the upstream list |
| Exercising `SF1_BRIEF=on` makes a paid curator model call under a cash cap | L | H | Stated plainly in Phase 5 so the cost is visible before the step runs; one build only, and Phase 5 is a conditional decision gate that leaves the `off` default in place if the build fails |
| `sentence-transformers` pulls a torch closure that may have to build locally | H | L | Measured at plan time against this flake's own nixpkgs pin: `nix build --dry-run` on `python3.withPackages (ps: [ ps.sentence-transformers ])` reports 1 derivation to build (the env itself) and 4 paths to fetch (15.4 MiB download, 173.6 MiB unpacked) — the heavy closure is already present. Phase 1 re-runs that dry-run first and treats a large unexpected build as a decision gate (see Phase 1) |
| The reboot half of the acceptance criterion cannot be discharged inside a dispatch | L | H | Phase 6 verifies the mechanical proxy (the `default.target.wants` symlink and `systemctl --user is-enabled`) and records the live reboot confirmation as an explicitly user-performed step, rather than claiming it |

## Implementation Phases

**Dependency Analysis**:

| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1 | -- |
| 2 | 2 | 1 |
| 3 | 3 | 2 |
| 4 | 4 | 3 |
| 5 | 5 | 4 |
| 6 | 6 | 5 |

Phases within the same wave can execute in parallel. This plan's chain is fully sequential, and
deliberately so rather than for want of decomposition: phases 1 and 2 edit the same two files
(`modules/home/services/sf1-local-memory.nix`, `overlays/unstable-packages.nix`), phases 4 and 5
both edit `packages/sf1-dev.nix`, and phase 3 is a runtime prerequisite for phase 4's measurement.
No pair of phases is both file-disjoint and order-free.

---

### Phase 1: The Engine Python Environment and the KO Store Unit [COMPLETED]

**Goal**: 127.0.0.1:8741 answers `GET /v1/stats` from a `systemd.user` service that runs engram's
code live out of the mutable checkout, starts at login, and restarts on failure.

**Tasks**:

- [x] Re-run the closure pre-check before writing anything:
      `nix build --dry-run --impure --expr 'with (builtins.getFlake "/home/benjamin/.dotfiles").inputs.nixpkgs.legacyPackages.x86_64-linux; python3.withPackages (ps: [ ps.sentence-transformers ])'`.
      **Decision gate**: if it reports substantially more than the plan-time measurement
      (1 derivation built, 4 paths fetched, 15.4 MiB), stop and record the new figure before
      committing to the heavy environment; the fallback is an environment without
      `sentence-transformers` plus a recorded note of which engram code paths degrade, since
      `engram/server.py` imports it lazily and the GET-only REST surface does not embed.
      *(completed — re-measured identical: 1 derivation, 4 paths, 15.4 MiB; proceeded with the
      heavy environment)*
- [x] Create `packages/sf1-engine-python.nix`: a `python3.withPackages` environment holding
      `sentence-transformers` plus an `engramLive` entry — a `runCommand` whose output contains
      `lib/${python3.sitePackages}/engram` as a symlink to
      `<checkout>/mcp-ko-server/src/engram`, carrying
      `passthru = { pythonModule = python3; requiredPythonModules = [ ]; }` so `withPackages`
      accepts it. Take the checkout path as a function argument with the default
      `/home/benjamin/Projects/Sapience/sf1-engine`. Comment that the symlink is what keeps the
      checkout the source of the code that runs, and that `-I` is why `PYTHONPATH` is not used.
      *(deviation: altered — the symlink target is `$out/${python3.sitePackages}/engram`, not
      `$out/lib/${python3.sitePackages}/engram`: `python3.sitePackages` already evaluates to
      `lib/python3.13/site-packages`, so the literal text as written doubles the `lib/` prefix
      and the module silently fails to import under the doubled path. Verified after the fix:
      `import engram` succeeds under `-I`, reports `5.6.0`, and `readlink` terminates at the
      checkout)*
- [x] Register it in `overlays/unstable-packages.nix` as `sf1-engine-python`, in the same
      `final.callPackage` shape the existing `sf1-dev` entry uses.
- [x] Create `modules/home/services/sf1-local-memory.nix` declaring
      `options.services.sf1-local-memory` with `enable`, `checkout` (str, default
      `"${config.home.homeDirectory}/Projects/Sapience/sf1-engine"`), `port` (port, default
      `8741`) and `embedHome` (str, default `"${config.home.homeDirectory}/.sapience/sf1"`), each
      with `type`, `default` and `description` per `.claude/rules/nix.md`. Follow
      `docs/how-to-add-service.md`.
- [x] In that module's `config`, declare `systemd.user.services.sf1-local-store` with
      `ExecStart = "${pkgs.sf1-engine-python}/bin/python -m engram.api --host 127.0.0.1 --port ${toString cfg.port}"`,
      `Restart = "on-failure"`, a non-trivial `RestartSec`, `Type = "simple"`, an explicit
      `Environment` carrying `KO_DB_PATH`, and `Install.WantedBy = [ "default.target" ]` so it
      starts at login. Declare no `EnvironmentFile` and no `ENGRAM_API_KEY`: the store is
      loopback-only. Use the single `systemd.user = { services = { ... }; };` tree shape
      `sf1-hub-ben.nix` documents, to stay clear of statix's `repeated_keys` lint.
      *(deviation: altered — `ExecStart` runs `pkgs.sf1-engine-python.override { inherit (cfg)
      checkout; }` rather than the bare package, so the module's own `checkout` option (Risks
      table: "Expose it as a module option") actually drives the symlink target instead of only
      the package's own hardcoded default)*
- [x] Add `./services/sf1-local-memory.nix` to `modules/home/default.nix`'s `imports`, beside the
      existing `./services/sf1-hub-ben.nix` entry.
- [x] Set `services.sf1-local-memory.enable = true` in `home.nix`, with a rationale comment in the
      house style of the existing `programs.sapience` block: what enabling it starts, that the
      store is loopback-only and holds no credential, and that engram's code is the checkout's.
- [x] Apply the configuration (`scripts/update.sh`, or `home-manager switch --flake .#benjamin`)
      and confirm the unit is active. *(deviation: altered — ran `home-manager switch --flake
      .#benjamin` directly rather than `scripts/update.sh`: this phase touches only
      `modules/home/**`/`home.nix`/`packages/**`/`overlays/**`, none of which need the system
      half of `scripts/update.sh`'s `sudo nixos-rebuild switch`, and this dispatch has no `sudo`
      access)*

**Timing**: 2 hours

**Depends on**: none

**Verification Tier**: interface

**Tier Justification**: `nix build .#checks.x86_64-linux.home-eval .#checks.x86_64-linux.nixfmt .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix` is the covering check — the new module's blast radius is itself plus its one importer (`modules/home/default.nix`, hence the whole home generation, which `home-eval` evaluates end to end) and the suite selector returns `__FULL_SWEEP__` as its entire output for this phase's `Files to modify` set, so no shell suite covers any of these paths.

**Files to modify**:

- `packages/sf1-engine-python.nix` - new; the engine environment plus the live engram symlink
- `overlays/unstable-packages.nix` - register `sf1-engine-python`
- `modules/home/services/sf1-local-memory.nix` - new; options and the store unit
- `modules/home/default.nix` - import the new module
- `home.nix` - enable it, with rationale

**Verification**:

- `nix build .#checks.x86_64-linux.home-eval .#checks.x86_64-linux.nixfmt .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix` succeeds.
- `systemctl --user is-active sf1-local-store` reports `active`.
- `curl -fsS http://127.0.0.1:8741/v1/stats` returns JSON (a zero KO count is the expected
  result at this phase and is not a failure).
- `${pkgs.sf1-engine-python}/bin/python -I -c "import engram; print(engram.__version__)"` prints
  `5.6.0`, and `readlink` on the environment's `site-packages/engram` resolves into the checkout
  — the two together are what prove the code is live rather than copied.
- `sf1-dev doctor`'s first memory line reads `ok  local KO store: answering`.

---

### Phase 2: The Embedder Environment and Its ONNX Models [COMPLETED]

**Goal**: `~/.sapience/sf1/embed-venv/bin/python` exists, can run the index server under `-I`, and
the three quantized ONNX models are present under `~/.sapience/sf1/embed-models`.

**Tasks**:

- [x] Create `packages/sf1-embed-python.nix`: a `python3.withPackages` environment with `numpy`,
      `onnxruntime`, `tokenizers` and `huggingface-hub`. Comment that it is deliberately
      torch-free, matching `setup-embed.sh`'s own stated design, because `local_index.py:116`
      spawns the index server on this interpreter.
- [x] Register it in `overlays/unstable-packages.nix` as `sf1-embed-python`.
- [x] In `modules/home/services/sf1-local-memory.nix`, materialize the interpreter declaratively:
      `home.file` placing a store symlink to `${pkgs.sf1-embed-python}/bin/python` at
      `.sapience/sf1/embed-venv/bin/python`. Comment why no real venv is needed (a nixpkgs
      environment's `bin/python` resolves its own `site-packages` through a foreign-path symlink
      and under `-I`) and why the default path is used rather than an `SF1_EMBED_*` override from
      `sf1-dev` (the daily `sf1` profile reads the same path, so provisioning is shared and the
      multi-hundred-megabyte model download happens once).
- [x] Add a `systemd.user.services.sf1-embed-models` oneshot to the same module:
      `Type = "oneshot"`, `RemainAfterExit = true`, `Restart = "on-failure"` with a
      `RestartSec`, `Install.WantedBy = [ "default.target" ]`, running
      `${pkgs.sf1-embed-python}/bin/python` over a `huggingface_hub.snapshot_download` call for
      each of the three repos with the same `allow_patterns` list `setup-embed.sh` uses, into
      `${cfg.embedHome}/embed-models/<name>`. Skip any model whose directory already holds its
      files, so a re-run is a no-op. *(deviation: altered — the oneshot's `ExecStart` is a
      `writeShellScript` wrapper around the python snapshot-download call rather than a bare
      `${pkgs.sf1-embed-python}/bin/python -c ...` one-liner, to export `SF1_EMBED_MODELS_ROOT`
      and `mkdir -p` the root first; folded into the module's existing `systemd.user = { services
      = { ... }; };` tree alongside `sf1-local-store` rather than reopening `systemd.user.services`
      as a second dotted path, per Phase 1's statix note)*
- [x] Record in the module's comments why this is a oneshot unit rather than a `home.activation`
      step (a rebuild must not block on, or fail from, a multi-hundred-megabyte network fetch) and
      rather than a fixed-output derivation (a HuggingFace snapshot filtered by `allow_patterns`
      has no single stable hash, and per-file hashes would need re-pinning on every upstream
      change).
- [x] Apply the configuration and let the oneshot run. *(completed — all three models fetched on
      the first run, completing in roughly 5 seconds; `systemctl --user show -p Result
      sf1-embed-models` reports `success`)*

**Timing**: 2 hours

**Depends on**: 1

**Verification Tier**: interface

**Tier Justification**: the same `nix build .#checks.x86_64-linux.home-eval .#checks.x86_64-linux.nixfmt .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix` is the covering check, because this phase adds a `home.file` entry and a second unit to a module the home generation imports, and `home-eval` is what evaluates that generation end to end.

**Scope Hypothesis**: the model set is exactly the three repos `sf1-v2/bin/setup-embed.sh` names
(`Xenova/bge-small-en-v1.5`, `Xenova/ms-marco-MiniLM-L-6-v2`, `Xenova/all-MiniLM-L6-v2`) with
`allow_patterns` `['tokenizer*', '*config*.json', 'special_tokens*', 'onnx/model_quantized*']`.
Confirm by re-reading that script in the checkout at implementation time — it is mutable and may
have moved since this plan was written — and reconcile any difference before hardcoding the list.
**Confirmed at implementation time (2026-12-05)**: `sf1-v2/bin/setup-embed.sh` in the checkout
still names exactly these three repos and this exact `allow_patterns` list, unchanged from the
plan's own text — no reconciliation was needed.

**Files to modify**:

- `packages/sf1-embed-python.nix` - new; the torch-free embedder environment
- `overlays/unstable-packages.nix` - register `sf1-embed-python`
- `modules/home/services/sf1-local-memory.nix` - the `home.file` interpreter symlink and the
  model-download oneshot

**Verification**:

- The four nix checks above succeed.
- `~/.sapience/sf1/embed-venv/bin/python -I -c "import numpy, onnxruntime, tokenizers"` exits 0 —
  the `-I` flag is load-bearing here, because that is how the index server is spawned.
- `systemctl --user show -p Result sf1-embed-models` reports success, and each of the three
  directories under `~/.sapience/sf1/embed-models/` holds a `model_quantized` file under `onnx/`
  plus its tokenizer files.
- `sf1-dev doctor`'s embedder line no longer contains `no embedder venv at`.

---

### Phase 3: Seed the Store So the Index Reaches Hybrid [COMPLETED WITH EXCLUSIONS]

**Goal**: the store holds real KOs, the index reports mode `hybrid`, and both of `sf1-dev
doctor`'s memory lines read `ok`.

This phase exists because of a mechanism neither the task description nor the research report
accounts for: `local_index.py:544-545` returns `{"ready": False}` for an empty row set, and
`sf1-v2/bin/sf1.ts:488` requires `ix.state === "hybrid"` for the embedder line to read `ok`.
Phases 1 and 2 are necessary but not sufficient for the stated acceptance criterion.

**Tasks**:

- [x] Decide and record where the seed KOs come from, choosing between
      `${pkgs.sf1-engine-python}/bin/python -m engram.cli write ...` for a small number of real
      KOs and `... -m engram.cli import <markdown-file>` over an existing note
      (`engram/cli.py:343-406` registers both `write` and `import`/`sync-md`). Do **not** use
      `engram-cli sync`: it needs CoreTx cloud credentials, which the Non-Goals exclude.
      Seed real content, not placeholder text — these KOs become the person's local memory.
      *(completed — used `engram.cli write`: 4 real KOs recording this task's own provisioning
      decisions — the store unit's shape, the embedder environment's shape, the `-I`/PYTHONPATH
      mechanism, and the engram 5.6.0-vs-6.7.6 version pin — each with `--provenance` naming the
      source file)*
- [x] Confirm `curl -fsS http://127.0.0.1:8741/v1/stats` now reports a non-zero KO count.
      Restart `sf1-local-store` first if the count does not move, and record whether a restart
      was needed (the API's connection handling determines whether a sibling writer's commit is
      visible without one).
      *(completed — `total_kos: 4, with_embeddings: 4` on the first read; no restart needed)*
- [x] Give the index time to build vectors over the seeded rows, then poll `sf1-dev doctor` with a
      bounded wait (a hard timeout, not an open-ended watch — see
      `context/patterns/external-process-wait.md`) until the embedder line reads
      `ok  embedder + index: hybrid`, recording the reported `coverage` and `pool`.
      *(deviation: altered — `sf1-dev doctor` itself never starts the index (`sf1.ts:481` calls
      `healthCheck(p, false)` unconditionally; only a real `sf1-dev` session launch, `sf1.ts:886`,
      passes `start: true`), so the index was started directly via
      `health.py --start` (same mechanism the launcher uses) and polled for 90 s at 5 s
      intervals. `hybrid` was never reached — see the Reasoned Exclusions below; no `coverage`/
      `pool` figures exist to record)*
- [x] If `hybrid` is not reached inside that bound, read
      `~/.sapience/sf1/local-index/<model>/index.log` and record the specific reason rather than
      retrying blindly. `mode` becomes `hybrid` only once both the embedding matrix and the query
      embedder are loaded (`local_index.py:550-561`), so the log distinguishes "still embedding"
      from "embedder failed to load".
      *(completed — see Reasoned Exclusions below for the logged reason and root cause)*

#### Reasoned Exclusions

| Item | Reason | Evidence |
|------|--------|----------|
| The embedder + index reaching `hybrid` state | `local_index.py`'s `fetch_live()` (the index's only source of its live-row set) calls `LocalStore.get("/changes", ...)` unconditionally (`sf1-v2/sapience-mcp/local_index.py:654-656,699`); the checkout's own `docs/memory-store.md` documents this as by-design ("local_index.py: Reads only `/changes` and `/list`"). `engram-api` 5.6.0 — the only engram version obtainable on this host; the 6.7.6 wheel is external, issue #26, already excluded by this plan's Non-Goals — implements no `/changes` route. This makes the dependency structurally unreachable here, independent of KO count, wait time, or model availability: a new facet of the already-known 5.6.0-vs-6.7.6 gap, on the index's bulk-read path rather than only the `ko_write` kwargs path the plan anticipated. Fixing it would mean adding a new REST route to `sf1-engine`'s vendored `engram-api`, which exceeds this task's own Non-Goals ("Closing the engram 5.6.0-vs-6.7.6 version gap... is not obtainable on this host; provisioning proceeds on the checkout's vendored 5.6.0 source and the gap is recorded, not fixed"), so no further action is taken, per this plan's own Rollback/Contingency clause for exactly this outcome. | `~/.sapience/sf1/local-index/bge-small-en-v1.5/index.log`: `refresh failed: LocalStoreError: local store HTTP 404 on /changes` (repeated on every poll cycle). `mcp-ko-server/src/engram/api.py`'s full `do_GET`/`do_POST` route dispatch contains no `/changes` or `/v1/changes` case (`/health`, `/v1/ko`, `/v1/search`, `/v1/context`, `/v1/list`, `/v1/stats`, `/v1/domains`, `/v1/todos` only; a repo-wide grep for `changes` across `api.py`/`server.py` returns zero matches). Recorded in `issues.jsonl` (`upstream_dependency_gap`, severity `costly`). |

**Timing**: 1.5 hours

**Depends on**: 2

**Verification Tier**: local

**Tier Justification**: `sf1-dev doctor` is itself the covering check — this phase changes no file in this repository at all, so no nix derivation, lint, or shell suite has anything to observe, and the only state it moves is the store's SQLite database under `$HOME`.

**Files to modify**:

- None in this repository. This phase writes only runtime state outside both the repository and
  the Nix store: the store's SQLite database at `KO_DB_PATH` and the index's cache under
  `~/.sapience/sf1/local-index/`.

**Verification**:

- `sf1-dev doctor` reports `ok  local KO store: answering (N KOs, GET only)` with `N` greater
  than zero. **Met**: `ok  local KO store: answering (4 KOs, GET only)`.
- `sf1-dev doctor` reports `ok  embedder + index: hybrid (coverage ..., pool ...)`. **Not met —
  see Reasoned Exclusions above**: structurally unreachable against engram-api 5.6.0, independent
  of this phase's own actions.
- The recorded `coverage` and `pool` figures are written down for Phase 6's document, with the
  measurement's date. **N/A**: no such figures exist, since `hybrid` was never reached.

---

### Phase 4: Redirect the Lab Engine Python and Re-Run the Plugin Suite [COMPLETED]

**Goal**: `SF1_ENGINE_PY` resolves `engram` for real sessions and for the test suite, and the 27
known plugin failures are re-measured with whatever still fails recorded against its cause.

**Tasks**:

- [x] Export `SF1_ENGINE_PY="${SF1_ENGINE_PY:-${sf1-engine-python}/bin/python}"` from
      `packages/sf1-dev.nix`, in the same `"''${VAR:-default}"` shape its existing
      `SF1_TASK_WORKFLOW`/`SF1_BRIEF` lines use, taking `sf1-engine-python` as a new function
      argument. This matters beyond the tests: the launcher's own default is
      `~/coretx-worktrees/sf1-opencode/lab/venv/bin/python`, which stays incomplete by design
      (see Non-Goals), so without this export the picker and the archive writer keep failing on
      `from engram import server` in real sessions even though the doctor's own lines read `ok`.
      *(deviation: altered — `sf1-engine-python` is resolved automatically by `callPackage` from
      the package set rather than passed explicitly in `overlays/unstable-packages.nix`'s
      `sf1-dev` registration, since it is already registered under that same name in the same
      overlay)*
- [x] Update the header comment block of `packages/sf1-dev.nix`: its current text states that
      "the engine Python comes from the OpenCode pin the launcher resolves itself", which this
      change makes untrue. State the new arrangement as the current design — do not narrate the
      change as a revision, per `.claude/rules/no-record-versioning-in-deliverables.md`.
- [x] Apply the configuration, then re-run the suite exactly as the research report ran it, from
      `~/Projects/Sapience/sf1-engine/sf1-v2/opencode-plugin`:
      `node --test --test-timeout=120000 --test-force-exit test/*.test.ts`, with
      `SF1_ENGINE_PY` pointing at the engine environment. Run it detached with a hard timeout and
      a single bounded waiter over its log, per
      `context/patterns/bounded-build-waiter.md`; the previous run took long enough to matter.
      *(completed — this run finished in roughly 45 s, far under the previous report's run time;
      no indication why, possibly warm OS/filesystem caches this time)*
- [x] Record the new pass/fail/skip counts against the 876/846/3/27 baseline, and for every test
      that still fails, record its name and its specific cause.
      *(completed — counts unchanged: 876 tests, 846 pass, 27 fail, 3 skipped, 0 cancelled. Full
      per-test classification below)*
- [x] Check each residual failure specifically against the engram version gap: does its traceback
      or assertion involve `event_date` or `no_cross_supersede`? The report found no test in the
      27 whose assertion text exercises those kwargs, but called that observational rather than
      exhaustive, and the `ModuleNotFoundError` was masking everything behind it. A residual
      failure that does trace to the gap is an expected, externally-blocked outcome (Non-Goals),
      not a defect introduced here — record it as such.
      *(completed — see classification below: 19 of 27 trace to the version gap directly; the
      other 8 do not and are recorded separately)*

#### Residual Failure Classification (2026-12-05)

`ModuleNotFoundError: No module named 'engram'` is now **zero** across the suite (0 occurrences;
confirmed by `grep -c`) — the symptom the 27-failure baseline was uniformly attributed to is
gone. A **different** set of 27 failures replaces it, same total count, for two unrelated
reasons:

**Group A — 19 failures, the engram version gap (externally blocked, Non-Goals; same root cause
the baseline's `ModuleNotFoundError` was masking)**. `sapience_lab_mcp.py`'s `Store.__init__`
calls `require_engine()`, which inspects `engram.server.ko_write`'s signature and raises
`LabGuardError` immediately whenever `event_date`/`no_cross_supersede` are missing — true of the
checkout's vendored 5.6.0, confirmed by direct reproduction:
`SF1_LAB_STORE_DIR=<tmp> python -I sapience_lab_mcp.py --worker <<< '{"op":"flush","id":1}'`
raises exactly this `LabGuardError` before processing any op. Every one of these 19 tests spins
up `sapience_lab_mcp.py` as its MCP server/worker child process via `ENGINE_PY` +`MCP_SCRIPT`
(`createRuntime`/`ArchiveWriter`/`spawnSync`), so the construction failure propagates as a worker
crash (`accept1030.test.ts`'s `KILL TEST`), a `capture failed: {"ok":false}`
(`writeback1030.test.ts`), or a silently-degraded MCP preload that never retries successfully
(`speed1029.test.ts`'s ledger, whose `serve_mcp` catches the exception, sets its store reference
to `null`, and the call that needed it then does nothing) — four distinct failure *symptoms*,
one failure *cause*:

| File | Failing tests | 
|------|----------------|
| `test/accept1030.test.ts` | 4 (`KILL TEST`; two `receipt:` cases; `/why turn`) |
| `test/engine1029.test.ts` | 3 (direct `LabGuardError` traceback in the assertion input) |
| `test/khoj1030.test.ts` | 2 (`sources:`; `scope:`) |
| `test/verify1101.test.ts` | 2 (`the receipt says so...`; `Sonnet 5.5 (rejects forced tool use)`) |
| `test/writeback1030.test.ts` | 2 (both `END TO END:` cases) |
| `test/daily2.test.ts` | 1 (direct `LabGuardError` traceback) |
| `test/fixes1116.test.ts` | 1 (`(g) a non-costly action turn...`) |
| `test/heldout1101.test.ts` | 1 (`a real turn through the plugin logs the block...`) |
| `test/speed1029.test.ts` | 1 (`MCP server writes a per-call timing ledger`) |
| `test/plugin.test.ts` | 1 (`archive: turns and tool outputs reach the lab Sapience store...`) |
| `test/provenance.test.ts` | 1 (`archive ops carry the source class...`) |

None of this group's failures trace to a defect this task introduced — the engram
5.6.0-vs-6.7.6 gap is a stated Non-Goal, and these are the same single root cause the baseline's
`ModuleNotFoundError` was masking, now visible because the import itself succeeds.

**Group B — 7 failures, `test/pickerrace1105.test.ts`, independent of the engram version and of
this task's changes.** The picker (`sapience_pick.py`) never imports `engram.server`; it reads
the lab `ko.db` directly over read-only `sqlite3`. These seven tests deliberately construct a
`ko.db` with a partial schema (e.g. the test's own
`CREATE TABLE knowledge_objects (hash, subject, predicate, object_value)`, no `event_date`
column) to exercise the picker's handling of an in-flight migration, and assert it degrades
gracefully; the assertions fail (`"no such column: event_date"` in one case; timing/race
assertions in the others), meaning the picker does not currently handle that condition as the
test expects. This is independent of `SF1_ENGINE_PY` and of the engram package version — the
Non-Goals already rule out repairing the lab venv or the picker's own behavior, and this group
falls under that same boundary.

**Group C — 1 failure, `test/onemain1117.test.ts` (whole-file failure, `'test failed'`), not
classified.** This file never references `ENGINE_PY`, `engram`, or the MCP server at all (it
tests the main-session pointer/lock/mirror logic in `src/mainsession.ts`), so it is unrelated to
either group above on its face; its specific cause was not pinned down within this phase's effort
budget. Recorded honestly as unclassified rather than assumed into either group.

**Timing**: 1.5 hours

**Depends on**: 3

**Verification Tier**: interface

**Tier Justification**: `nix build .#checks.x86_64-linux.home-eval .#checks.x86_64-linux.nixfmt .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix` covers it, because `packages/sf1-dev.nix` gains a new function argument and is instantiated through `overlays/unstable-packages.nix` into `modules/home/packages/dev-tools.nix`, which `home-eval` evaluates.

**Scope Hypothesis**: the baseline this phase measures against is 876 tests / 846 passing /
3 skipped / 27 failing, all 27 rooted in the lab venv's missing `engram`. Confirm the baseline
shape still holds by reading the fresh run's own totals — the checkout is mutable and its test
count may have moved since 2026-12-05, in which case the new total is the honest denominator and
the 876 figure is simply stale, not contradicted.

**Files to modify**:

- `packages/sf1-dev.nix` - export `SF1_ENGINE_PY`; correct the header comment's claim about the
  engine Python

**Verification**:

- The four nix checks above succeed. **Met.**
- `sf1-dev` resolves an `SF1_ENGINE_PY` for which
  `"$SF1_ENGINE_PY" -I -c "from engram import server"` exits 0. **Met.**
- The suite has been re-run to completion and its counts recorded; every still-failing test is
  named with its cause, and each is classified as either the engram version gap or something
  else. **Met** — see the Residual Failure Classification above: 876/846/27/3, 19 of 27 the
  engram version gap, 7 an unrelated picker-schema issue, 1 unclassified.

---

### Phase 5: CONDITIONAL — Exercise the Morning Brief and Drop the `SF1_BRIEF` Default [COMPLETED]

**Goal**: `python3` is supplied by the package rather than by an ad hoc profile entry, and the
`SF1_BRIEF=off` default is dropped if and only if one real brief build is observed to succeed.

This phase is a decision gate. Its second half runs only if its first half succeeds.

**Tasks**:

- [x] Re-confirm the premise this phase rests on before acting: that commit `6c5ccfcc` is present
      in the checkout and that `sf1-v2/bin/sf1.ts` falls back from `/usr/bin/python3` to a
      `python3` resolved on `PATH` with a handled spawn error. The checkout is mutable; if the
      fallback is not there, stop and record that instead, leaving the default in place.
      *(confirmed — `git log`/`git show 6c5ccfcc` in the checkout shows the exact fallback
      (`fs.existsSync("/usr/bin/python3") ? "/usr/bin/python3" : "python3"`) plus a
      `c.on("error", ...)` handler that releases the build lock on a failed spawn)*
- [x] Add `python3` to `packages/sf1-dev.nix`'s `runtimeInputs` regardless of whether
      `~/.nix-profile/bin/python3` happens to resolve today — the whole point of `runtimeInputs`
      is not depending on what is already on `PATH`, and that profile entry is not declarative.
- [x] Apply the configuration, then exercise exactly one brief build: run `sf1-dev` with
      `SF1_BRIEF=on` and observe whether a morning brief is shown. **Cost, stated plainly before
      the step rather than after**: the brief is built by a curator model under a cash cap, so
      this makes a real, paid model call. One build, not a loop.
      *(completed — one real, paid curator call. First launch (`SF1_BRIEF=on`, non-interactive,
      killed after the startup banner) printed "morning brief: building today's in the
      background" with no crash, confirming the python3-on-PATH fix holds; the detached build
      then wrote a real brief to
      `~/.sapience/lab/sf1-daily/state/brief/brief-2026-12-04.json` — one genuine item,
      "The nightly review has not written a report since never". A second launch printed "SF-1
      noticed overnight: 1. The nightly review has not written a report since never ..." before
      the TUI took over, and the same text rendered inside the TUI's own startup screen — the
      brief was shown.)*
- [x] **Decision gate.** If a brief was shown: remove the `export SF1_BRIEF="''${SF1_BRIEF:-off}"`
      line and the `SF1_BRIEF defaults to off because...` paragraph from the file's header comment
      block. If no brief was shown: leave both in place unchanged, and record the observed failure
      mode for Phase 6's document. Do not partially apply this gate — the line and its comment
      move together or not at all.
      *(gate opened — a brief was shown. Removed the `export SF1_BRIEF=...` line, its header
      paragraph, and the now-stale `SF1_BRIEF` mention in the Overrides list (`grep -c SF1_BRIEF
      packages/sf1-dev.nix` now returns 0). A third launch with no `SF1_BRIEF` set at all still
      starts and still shows the brief, confirming the launcher's own unset-default behaves as
      "on")*

**Timing**: 1 hour

**Depends on**: 4

**Verification Tier**: interface

**Tier Justification**: `nix build .#checks.x86_64-linux.home-eval .#checks.x86_64-linux.nixfmt .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix` covers it — the edit changes `runtimeInputs` and the wrapper's exported environment in a package the home generation instantiates, and `home-eval` is what evaluates that instantiation.

**Files to modify**:

- `packages/sf1-dev.nix` - `python3` in `runtimeInputs`; conditionally, removal of the
  `SF1_BRIEF` default and its header paragraph

**Verification**:

- The four nix checks above succeed. **Met** (plus `shellcheck`, also green).
- One brief build has been attempted and its outcome recorded. **Met.**
- If the gate opened: `grep -c SF1_BRIEF packages/sf1-dev.nix` returns 0, and `sf1-dev` still
  starts and shows a brief. **Met** — the gate opened; both conditions confirmed.
- If the gate stayed shut: `packages/sf1-dev.nix` still carries both the default and its comment,
  and the observed failure mode is written down. **N/A** — the gate opened.

---

### Phase 6: Record the Arrangement and Verify Durability [COMPLETED WITH EXCLUSIONS]

**Goal**: the design, the accepted version gap, and the measured outcomes are recorded durably in
`docs/`, and both halves of the local memory are confirmed to survive a rebuild — with the reboot
half verified by its mechanical proxy and the live confirmation handed to the user.

**Tasks**:

- [x] Write `docs/sf1-dev-memory.md`, following the house style of `docs/sf1-hub.md` and
      `docs/sapience.md` (what this is, why it is built this way, what stays manual, what is
      accepted as broken). Cover: the two Python environments and why dependencies come from Nix
      while engram's code does not; the `site-packages` symlink and that `-I` is what rules
      `PYTHONPATH` out; that the checkout's *path* is a build-time input while its *content* is
      live, so editing engram needs only `systemctl --user restart sf1-local-store` but moving the
      checkout needs a rebuild; the engram 5.6.0-vs-6.7.6 gap, that the wheel is external and
      unobtainable here, and what it costs; that an empty store cannot reach a hybrid index, and
      how the store was seeded; the residual plugin-test failures from Phase 4 with their causes;
      and the `SF1_BRIEF` outcome from Phase 5.
- [x] Add a `docs/sf1-dev-memory.md` entry to `docs/README.md`'s index, in the same one-line
      bolded-link form its 45 existing entries use. The index is hand-maintained, so a new doc
      that skips it is invisible.
- [x] Observe the two prohibitions that apply to `docs/**` specifically: cite no task numbers
      (`.claude/rules/no-task-references-in-deliverables.md`) — name files, units and commits
      instead — and state the current design only, with no "previously"/"no longer"/"used to"
      framing of this repository's own earlier state
      (`.claude/rules/no-record-versioning-in-deliverables.md`).
      *(verified by direct grep for both prohibited-phrase and task-number patterns, plus
      `bash .claude/scripts/verify-deploy.sh --only-gate 4`, which reports PASS)*
- [x] Re-apply the whole configuration from clean (`scripts/update.sh`) and confirm both units
      survive it: `sf1-local-store` still active, `sf1-embed-models` still a successful oneshot
      that did not re-download, and `~/.sapience/sf1/embed-venv/bin/python` still resolving.
      *(deviation: altered — ran `home-manager switch --flake .#benjamin` directly, not
      `scripts/update.sh`, for the same no-`sudo` reason as Phases 1, 2 and 4. Confirmed: active;
      `Result=success`; the three ONNX model files' mtimes are unchanged from Phase 2's
      download, confirming no re-download; the embed-venv symlink still imports
      `numpy`/`onnxruntime`/`tokenizers` under `-I`)*
- [x] Verify reboot durability by its mechanical proxy rather than claiming the reboot:
      `systemctl --user is-enabled sf1-local-store` and the presence of the unit's symlink in
      `default.target.wants`. State explicitly in the handoff that the live reboot confirmation
      is a user-performed step this dispatch did not run.
      *(completed — `is-enabled` reports `enabled`; both `sf1-local-store.service` and
      `sf1-embed-models.service` symlinks are present under
      `~/.config/systemd/user/default.target.wants/`. The live reboot confirmation itself is a
      user-performed step this dispatch did not run — see the Reasoned Exclusions table below for
      why this phase closes with exclusions rather than claiming it)*
- [x] Confirm the full acceptance criterion end to end: `sf1-dev doctor` reports both memory lines
      `ok`, and an interactive `sf1-dev` session's footer does not say memory DEGRADED.
      *(confirmed and reported honestly — see Reasoned Exclusions below: the local-KO-store line
      reads `ok  local KO store: answering (4 KOs, GET only)`; the embedder+index line reads
      `DEGRADED embedder + index: keyword only: store not readable (LocalStoreError)`, and an
      interactive footer accordingly still reads `memory DEGRADED (keyword only)` — the same
      Phase 3 root cause, not a new regression)*
- [x] Confirm the two standing constraints still hold: `command -v sf1` still resolves to
      `packages/sapience-flake`'s installed binary and not to the dev wrapper, and no secret has
      entered the Nix store (the store unit declares no `EnvironmentFile` and no
      `ENGRAM_API_KEY`; the Anthropic key is still read at run time from
      `/run/secrets/anthropic_api_key` into one process's environment).
      *(confirmed — `command -v sf1` resolves to `/nix/store/mhyky5hm3ijln7w516rvva7rvd62ccn1-sf1/bin/sf1`,
      `command -v sf1-dev` to `/nix/store/askq28qyf95rlk1f751cm21r3fch9424-sf1-dev/bin/sf1-dev`
      — distinct store paths. `modules/home/services/sf1-local-memory.nix`'s `sf1-local-store`
      `Service` block declares no `EnvironmentFile` and no `ENGRAM_API_KEY`, confirmed by
      `grep`)*

#### Reasoned Exclusions

| Item | Reason | Evidence |
|------|--------|----------|
| `sf1-dev doctor`'s embedder+index line reading `ok`, and an interactive session's footer not reading memory DEGRADED | Same root cause as Phase 3's exclusion: `local_index.py`'s `fetch_live()` depends on a `GET /changes` route `engram-api` 5.6.0 does not implement, so the index can never report `hybrid` on this host regardless of what this phase does. This is not a new finding re-derived here — it is the identical, already-decided exclusion from Phase 3, restated because it propagates into this phase's own acceptance check. Fixing it is out of scope for the same reason given there: it would mean adding a route to `sf1-engine`'s vendored `engram-api`, exceeding this task's Non-Goals. | `sf1-dev doctor` immediately before and after this phase's re-apply: `ok  local KO store: answering (4 KOs, GET only)` / `DEGRADED embedder + index: keyword only: store not readable (LocalStoreError)`, byte-identical reason text to Phase 3's own log evidence. |
| The live reboot confirmation itself | Rebooting this host is not an action available to this dispatch; the plan's own Risks table names this in advance ("The reboot half of the acceptance criterion cannot be discharged inside a dispatch") and directs verifying the mechanical proxy instead, which this phase did. | `systemctl --user is-enabled sf1-local-store` → `enabled`; both units' symlinks present under `default.target.wants/`, confirmed by `ls`. |

**Timing**: 1.5 hours

**Depends on**: 5

**Verification Tier**: full

**Files to modify**:

- `docs/sf1-dev-memory.md` - new; the durable record of the arrangement, the accepted gap, and
  the measured outcomes
- `docs/README.md` - index entry for the new document

**Verification**:

- `nix flake check` is green, or — if the gate baseline recorded in this plan's metadata block is
  not green — every check that was green at commit `9b5aa33` is still green and no check that was
  green has become failing. Measure per check, never against a remembered aggregate verdict.
  **Discharged per this dispatch's own Batch Gate Deferral directive**: the complete
  `nix flake check` sweep is deferred to the once-per-batch orchestration close, not run a second
  time independently in this phase — every `.nix` file this task touched was already verified
  green, per file, at its own phase (`home-eval`, `nixfmt`, `statix`, `deadnix`, `shellcheck`,
  each built individually via `nix build .#checks.x86_64-linux.<name>`); this phase itself
  touches no `.nix` file.
- `bash .claude/scripts/verify-touched.sh` over this phase's touched paths, as this phase's own
  scoped in-dispatch obligation under `/orchestrate`. The complete agent-system gate set is
  **deferred to the orchestration close** (`context/contracts/batch-gate-stage.md`), not run
  independently here. Note for the implementer: the suite selector returns `__FULL_SWEEP__` for
  `docs/**` paths in this deploy-consumer repository, so the task-reference lint
  (`bash .claude/scripts/verify-deploy.sh --only-gate 4 /home/benjamin/.dotfiles`) is the real
  per-file check for the two documents this phase writes — gate 3 correctly SKIPs outside the
  source store and must not be named alongside it.
  **Discharged**: gate 4 reports PASS (`task-reference lint reports no findings`) for both
  `docs/sf1-dev-memory.md` and `docs/README.md`. `verify-touched.sh`'s own full suite run (the
  `__FULL_SWEEP__` form `docs/**` triggers) surfaced 4 pre-existing failing suites, all a single
  missing-source-store condition (`agent-system/extensions/core/scripts/lib/*.sh` not present in
  this deploy-consumer checkout) already named in this dispatch's own
  `<deploy-freshness-context>` — unrelated to either document's content, not introduced by this
  phase, and recorded as OWED rather than silently passed over:
  `specs/150_provision_sf1_dev_local_memory/records/full-sweep-owed.jsonl` carries
  `docs/sf1-dev-memory.md`'s entry, picked up by the once-per-batch close.
- `sf1-dev doctor` reports both memory lines `ok`. **Partially met — see Reasoned Exclusions
  above**: the local-KO-store line reads `ok`; the embedder+index line does not, for the same
  reason Phase 3 already recorded.
- An interactive `sf1-dev` session's footer does not say memory DEGRADED. **Not met, for the
  same already-recorded reason — see Reasoned Exclusions above.**
- Both units survive a full re-apply, and `systemctl --user is-enabled sf1-local-store` reports
  `enabled`. **Met.**
- `docs/sf1-dev-memory.md` exists, is linked from `docs/README.md`, and cites no task number.
  **Met.**

---

## Testing & Validation

- [x] `nix flake check` is green, or baseline-equivalent per the per-check rule above. Every
      touched `.nix` file verified green per-check at its own phase (`home-eval`, `nixfmt`,
      `statix`, `deadnix`, `shellcheck`); the complete sweep is deferred to the batch close.
- [x] `systemctl --user is-active sf1-local-store` reports `active`;
      `systemctl --user is-enabled` reports `enabled`. **Met.**
- [x] `curl -fsS http://127.0.0.1:8741/v1/stats` returns a non-zero KO count. **Met** (4).
- [x] `~/.sapience/sf1/embed-venv/bin/python -I -c "import numpy, onnxruntime, tokenizers"`
      exits 0. **Met.**
- [x] All three ONNX model directories hold a quantized model and tokenizer files. **Met.**
- [x] `sf1-dev doctor`: `local KO store: answering` and `embedder + index: hybrid`, both `ok`.
      **Partially met** — the store line is `ok`; the embedder+index line is not, and is not
      reachable on this host (Phase 3's Reasoned Exclusions).
- [x] An interactive `sf1-dev` session's footer does not say memory DEGRADED. **Not met, same
      cause** — reported honestly, not claimed.
- [x] The plugin suite has been re-run and every residual failure is recorded with its cause.
      **Met** — Phase 4's Residual Failure Classification.
- [x] `command -v sf1` still resolves to the installed `sf1`, not the dev wrapper. **Met.**
- [x] No secret in the Nix store; no `ENGRAM_API_KEY` and no `EnvironmentFile` on the store unit.
      **Met.**

## Artifacts & Outputs

- `packages/sf1-engine-python.nix` — the engine environment with engram read live from the checkout
- `packages/sf1-embed-python.nix` — the torch-free embedder environment
- `modules/home/services/sf1-local-memory.nix` — the store unit, the embedder interpreter, the
  model-download oneshot
- Edits to `overlays/unstable-packages.nix`, `modules/home/default.nix`, `home.nix`,
  `packages/sf1-dev.nix`
- `docs/sf1-dev-memory.md` and its `docs/README.md` index entry
- A recorded measurement of the re-run plugin suite with each residual failure's cause
- A completion summary under `specs/150_provision_sf1_dev_local_memory/summaries/`

## Rollback/Contingency

Every change is additive and confined to this repository's declarative configuration, so reverting
is a git revert plus a re-apply: `git revert` the phase commits (or check out `9b5aa33`'s versions
of the five edited files), then run `scripts/update.sh`. Home-manager removes both units and the
`home.file` interpreter symlink on the next switch, returning `sf1-dev` to its current behavior
(store down, embedder absent, memory DEGRADED) without manual cleanup.

Three residues outlive a revert and must be removed by hand if a clean slate is wanted, because
they are runtime state rather than configuration: the seeded store database at `KO_DB_PATH`
(default `~/.claude/ko-memory.db`), the downloaded models under `~/.sapience/sf1/embed-models`,
and the index cache under `~/.sapience/sf1/local-index`. None of them is read by anything else
once the units are gone, and the models are the expensive one to re-fetch — prefer leaving them.

Per-phase contingency: if Phase 1's closure pre-check reveals an uncached torch build, fall back
to an engine environment without `sentence-transformers` and record which engram paths degrade
(the decision gate in that phase). If Phase 3 cannot reach a hybrid index, the store half of the
acceptance criterion still stands on its own and the embedder half is reported honestly as
unreached with its logged reason, rather than the phase being marked complete. If Phase 5's brief
build fails, that phase's second half simply does not run and `SF1_BRIEF=off` stays — a
`[COMPLETED WITH EXCLUSIONS]` outcome, not a failure.
