# Research Report: Task #150

**Task**: 150 - Provision the SF-1 dev local memory (KO store and embedder) for sf1-dev
**Started**: 2026-12-05T06:21:00Z
**Completed**: 2026-12-05T06:50:00Z
**Effort**: medium (one new home-manager service module, one package-wrapper edit, one re-run of an external test suite)
**Dependencies**: None
**Sources/Inputs**:
  - `packages/sf1-dev.nix` (this repo)
  - `modules/system/nix.nix` (nix-ld configuration, this repo)
  - `modules/home/services/sf1-hub-ben.nix`, `modules/home/services/sapience.nix`, `modules/home/default.nix` (this repo, existing systemd-user-service and vendoring patterns)
  - `~/Projects/Sapience/sf1-engine` checkout: `docs/engram.md`, `mcp-ko-server/pyproject.toml`, `mcp-ko-server/src/engram/{server,api}.py`, `sf1-v2/bin/{setup-lab-venv.sh,setup-embed.sh,sf1.ts}`, `sf1-v2/opencode-plugin/src/localstore.ts`, `sf1-v2/opencode-plugin/test/*.test.ts`, `sf1-v2/run-tests.sh`
  - Live measurement: `node --test` run of `sf1-v2/opencode-plugin` on this host, 2026-12-05
  - `mcp__nixos__nix` package search against the `26.05` and `unstable` channels
**Artifacts**: this report
**Standards**: report-format.md, subagent-return.md

## Executive Summary

- The checkout already vendors Engram's own source (`mcp-ko-server/src/engram`, package `ngrm`
  5.6.0), and `docs/engram.md` in that checkout states outright that this vendored copy is
  **older** than what `sf1-v2`'s lab MCP server was written against (wheel 6.7.6, requested from
  Oliver on issue #26, not present anywhere on this host).
- Re-running `sf1-v2/opencode-plugin`'s own test suite on this host reproduced the task's cited
  27-of-876 failure count exactly, and every one of the 27 traces to the same single root cause:
  `ModuleNotFoundError: No module named 'engram'` in the lab venv (`~/coretx-worktrees/sf1-opencode/lab/venv`),
  either directly or as the cause of a child process returning `{"ok":false}` / `"...UNKNOWN"`.
  No evidence was found of a second, independent failure class among the 27.
- nixpkgs (channel `26.05`, the pin this flake already follows) carries
  `python3Packages.sentence-transformers` (pulls in CPU torch/transformers transitively) and
  `python3Packages.{onnxruntime,tokenizers,huggingface-hub}` — every non-engram dependency both
  the KO store and the embedder need is available as a cached, pre-built Nix derivation, with no
  pip/uv wheel-vs-nix-ld fight required for either.
- **Recommended split**: a Nix-built Python environment supplies every *dependency* (torch,
  sentence-transformers, onnxruntime, tokenizers, huggingface_hub) for both roles; the `engram`
  package code itself is never vendored or pip-installed — it is read live from the mutable
  checkout via `PYTHONPATH`, so edits to `mcp-ko-server/src/engram` take effect on the next
  service restart with no Nix rebuild. This satisfies "the checkout is mutable and must stay the
  source of the code that runs" literally, and sidesteps nix-ld entirely for this module (every
  native extension comes from nixpkgs' own patched builds, not a foreign PyPI wheel).
- The engram **version gap is real and is a different problem from "not installed"**: the
  vendored 5.6.0 source will make the REST store at 127.0.0.1:8741 answer and will resolve the
  `ModuleNotFoundError` driving all 27 test failures, but its `ko_write()` lacks the
  `event_date`/`no_cross_supersede` kwargs the checkout's own `setup-lab-venv.sh` self-check
  requires of the 6.7.6 wheel. Getting to "ok" on `sf1-dev doctor` does not require resolving this
  gap; getting every one of the 27 tests fully green might.

## Context & Scope

Task 150 asks for the local KO store and the embedder behind `sf1-dev` (the wrapper for the
SF-1 checkout under development, `packages/sf1-dev.nix`) to reach a working, reboot-durable
state declaratively, re-running the 27 known-failing `opencode-plugin` tests once the lab venv
is complete, and conditionally dropping the `SF1_BRIEF=off` default once the already-landed
upstream fix is exercised. This report investigates and recommends an approach for the four
items in the dispatch; it does not implement them (this is the `research` phase of the task).

Scope boundaries honored: `sf1-dev` keeps wrapping the mutable `~/Projects/Sapience/sf1-engine`
checkout (no vendoring of its sources into this repository, unlike the `sf1-hub-ben` module's
own vendor-and-copy approach, which that module's own header explains is specific to a payload
with no heavy Python ML dependencies); nothing here proposes storing a secret in the Nix store
(the local store is loopback-only and its TS/Python clients send no `Authorization` header, so
`ENGRAM_API_KEY` can stay unset); `packages/sapience-flake`'s installed `sf1` is untouched.

## Findings

### 1. The local KO store (127.0.0.1:8741) — two roles, one engram, two different freshness needs

`docs/engram.md` in the sf1-engine checkout names two distinct roles for Engram:

- **Role 1 (REST store, port 8741)**: `engram-api` (console-script entry point
  `engram.api:main` in `mcp-ko-server/pyproject.toml`) backs the GET-only REST API that
  `sf1-dev doctor`/the footer/the TUI check (`sf1-v2/opencode-plugin/src/localstore.ts`'s
  `LocalStore` class, `DEFAULT_LOCAL_URL = "http://127.0.0.1:8741/v1"`). This is memory source
  #1; the TS and Python clients allowlist `GET` on a fixed path set and never open the SQLite
  file directly.
- **Role 2 (in-process lab engine)**: `sf1-v2/sapience-mcp/sapience_lab_mcp.py` does
  `from engram import server as eng` directly (line 130) to back the lab's own `ko.db`, used by
  the picker, the archive writer, and most of the Python test suite (`sf1-v2/run-tests.sh`'s
  `$PY` is `SF1_ENGINE_PY`, defaulting to `~/coretx-worktrees/sf1-opencode/lab/venv/bin/python`).

Both roles need the same thing: an `engram` module importable from whatever Python runs them,
plus `sentence-transformers` (imported lazily inside `server.py`'s embedding function, but still
a hard install-time dependency per `mcp-ko-server/pyproject.toml`'s
`dependencies = ["sentence-transformers>=2.2.0"]`).

**Version gap, confirmed directly from the checkout's own documentation** (`docs/engram.md`,
"Version note"):

> The vendored source in this repository is `ngrm` 5.6.0 ... SF-1's lab MCP server imports
> whatever `engram.server` is installed in its engine virtualenv; its module header records the
> wheel it was written against (6.7.6). Check the installed wheel before assuming the vendored
> source describes the engine a given lab store was built with.

Confirmed by reading the code: the vendored `ko_write()` (`mcp-ko-server/src/engram/server.py:1018`)
does not accept `event_date` or `no_cross_supersede` as named kwargs, while
`sf1-v2/bin/setup-lab-venv.sh`'s own self-check (`REQUIRED_KO_WRITE_KWARGS`) requires both,
unless `ko_write` instead takes `**kwargs` (which the vendored version does not). `event_date`
is read widely elsewhere in `sf1-v2` (e.g. `sf1-v2/claims/common.py`,
`sf1-v2/opencode-plugin/src/fixes1116.ts`), confirming it is a real, load-bearing KO field in the
engine this checkout's TypeScript was written against — not a speculative future field.

A filesystem search of this host (`find / -iname "*engram*.whl"`, `find ~`) found no 6.7.6 wheel
anywhere; `pip index versions ngrm` returns only a squatted placeholder `0.0.1` on PyPI. **The
6.7.6 wheel is not obtainable on this host today** — `setup-lab-venv.sh`'s documented
prerequisite ("requested from Oliver on issue #26 ... not yet available on this machine") is
still true as of this research pass.

### 2. Decision: Nix-built Python environment for dependencies, mutable checkout for `engram` itself

Framed as the dispatch asks ("decide between a Nix-built Python environment and the checkout's
own venv route, and say why"):

| | Nix-built env (deps only) + `PYTHONPATH` into the checkout | checkout's own `uv venv` route (`setup-lab-venv.sh`) |
|---|---|---|
| Keeps checkout as the live source | Yes — `engram`'s `.py` files are read via `PYTHONPATH`, never copied or pip-installed | Yes — `uv pip install -e` is also editable, but installs declared *deps* via pip wheels |
| Declarative / survives rebuild+reboot | Yes — a `systemd.user.services` unit with `ExecStart` pointing at a Nix store path needs no provisioning step | No — the venv is `~/coretx-worktrees/...`, built once by hand; nothing re-creates it after e.g. a `$HOME` wipe |
| Avoids nix-ld entirely | Yes — `python3Packages.sentence-transformers`/`onnxruntime` are native nixpkgs builds, already patched for NixOS | No — PyPI wheels for `torch`/`onnxruntime` are prebuilt against FHS paths; needs `nix-ld` (already configured in `modules/system/nix.nix`, so this is a tie-breaker only, not a blocker either way) |
| Heavy-dependency cost | Paid once via the binary cache (`cache.nixos.org` already carries `python313Packages.sentence-transformers` built, confirmed via `mcp__nixos__nix` against channel `26.05`) | Paid once via pip, locally compiled/downloaded wheels (confirmed slow: `setup-lab-venv.sh`'s own comment, "first install pulls sentence-transformers and torch; this is slow and expected") |
| Matches this repo's existing idiom | Closer — every other Python-dependency package in this repo (e.g. `sf1-hub-ben.nix`) is Nix-packaged; only the mutable application code is deliberately left outside the store | `setup-lab-venv.sh` is the checkout's own idiom, written for a host with no Nix at all |

**Recommendation: the Nix-built environment.** Package a `python3.withPackages (ps: [ ps.sentence-transformers ])`
(nixpkgs already resolves the transitive `torch`/`transformers` pin; version constraint in
`mcp-ko-server/pyproject.toml` is the loose `>=2.2.0`, satisfied by the `26.05`-channel
`5.4.1`/`unstable`-channel `6.2.0` nixpkgs carries). Wrap `engram-api` as a small
`writeShellApplication` (same shape as `packages/sf1-hub-ben.nix`'s `makeWrapper` use, but
`--set PYTHONPATH "$checkout/mcp-ko-server/src"` instead of copying files) that execs
`${pythonEnv}/bin/python -m engram.api`, with `$checkout` resolved the same way
`packages/sf1-dev.nix` already resolves `SF1_DEV_CHECKOUT` (default
`~/Projects/Sapience/sf1-engine`). No wheel, no `uv`, no manual provisioning step; `nix-ld`'s
existing `modules/system/nix.nix` libraries remain unneeded for this module specifically (they
stay in place for Playwright/Lean, which are unrelated).

This decision resolves the `ModuleNotFoundError` driving all 27 failing tests for Role 1
immediately. For Role 2 (the lab venv `sapience_lab_mcp.py` spawns via `SF1_ENGINE_PY`), the same
"PYTHONPATH into the mutable checkout" trick applies if `SF1_ENGINE_PY` is pointed at a
Nix-built interpreter with `sentence-transformers` and the checkout's `src/` on its
`PYTHONPATH` — but see the version-gap caveat below before assuming this alone turns every one of
the 27 fully green.

**The version gap is a separate, non-blocking risk, not a reason to wait.** Installing the
vendored 5.6.0 `engram` (by either route) makes `import engram` succeed and the REST store
answer, which is what `sf1-dev doctor`'s "local KO store: ok" and "memory DEGRADED" footer line
actually check (`sf1-v2/bin/sf1.ts` lines ~474-497). It does not retroactively add the
`event_date`/`no_cross_supersede` kwargs the checkout's own `setup-lab-venv.sh` wants from 6.7.6.
Whether that gap causes any of the 27 tests to still fail after engram becomes importable can
only be determined by re-running the suite once the fix lands (item 3 below); this report found
no test among the 27 whose assertion text specifically exercises `event_date`/`no_cross_supersede`
write-time behavior, but that is observational, not exhaustive.

### 3. The 27 failing `opencode-plugin` tests: one root cause, independently reproduced

Re-ran `sf1-v2/opencode-plugin`'s test suite on this host (`node --test --test-timeout=120000
--test-force-exit test/*.test.ts`, 2026-12-05): **876 tests, 846 pass, 3 skipped, 27 fail** —
matching the dispatch's cited count exactly, measured independently rather than carried from the
task description.

Classifying all 27 failures by root cause (full list: `accept1030.test.ts` x4,
`daily2.test.ts` x1, `engine1029.test.ts` x3, `fixes1116.test.ts` x1, `heldout1101.test.ts` x1,
`khoj1030.test.ts` x2, `onemain1117.test.ts` x1, `pickerrace1105.test.ts` x7, `plugin.test.ts` x1,
`provenance.test.ts` x1, `speed1029.test.ts` x1, `verify1101.test.ts` x2,
`writeback1030.test.ts` x2):

- **4 of 27** (`daily2.test.ts`, `engine1029.test.ts` x3) show the exact traceback:
  `ModuleNotFoundError: No module named 'engram'` surfacing through
  `sapience_lab_mcp.py:130`'s `from engram import server as eng`.
- **7 of 27** (`pickerrace1105.test.ts`, every subtest) fail identically on
  `Command failed: .../lab/venv/bin/python -I -c "from engram import server as s; ..."` — same
  cause, different call site.
- **The remaining 16 of 27** fail on secondary symptoms one hop downstream of the same cause:
  `"memory UNKNOWN (the SF-1 store did not answer: error)"` (4 tests: `accept1030.test.ts` x3,
  `verify1101.test.ts` x1), `{"ok":false}` from a capture/write call that itself shells out to
  the lab engine (`khoj1030.test.ts`, `writeback1030.test.ts`), an archive flush that never
  completes because its backing MCP server process dies on import
  (`plugin.test.ts`, `provenance.test.ts`), and a few whose assertion text is about downstream
  content ("Vega budget is 40k", the retrieval-mode receipt line) that depends on the same
  pipeline answering instead of erroring (`heldout1101.test.ts`, `khoj1030.test.ts` scope test,
  `verify1101.test.ts`, `onemain1117.test.ts`, `fixes1116.test.ts`). One test
  (`speed1029.test.ts`, "MCP server writes a per-call timing ledger") fails on a plain
  `ENOENT` reading `mcp-ledger.jsonl` — the ledger file the MCP server would have written had it
  started; also downstream of the same import failure, not an independent cause.

No test in the 27 was found to fail for a reason unrelated to the lab engine's `engram` import.
This is a strong, but not certain, basis for expecting "most or all 27" to go green once
`SF1_ENGINE_PY` resolves `engram` — re-running the suite after the fix lands (explicitly called
for by the dispatch) is still required to confirm, and to catch any failure the version gap
(Finding 1) surfaces only once the `ModuleNotFoundError` itself stops masking it.

### 4. The embedder (`SF1_EMBED_PY`/`SF1_EMBED_HOME`/`SF1_EMBED_MODELS`)

`sf1-v2/bin/setup-embed.sh` needs `python3.12` on `PATH` (confirmed absent via `which python3.12`
on this host; `nix-shell -p python312` resolves it only transiently) and pip-installs
`numpy`, `onnxruntime`, `tokenizers`, `huggingface_hub`, then downloads three quantized ONNX
models (`bge-small-en-v1.5`, `ms-marco-MiniLM-L-6-v2`, `all-MiniLM-L6-v2`) into
`~/.sapience/sf1/embed-models`. Confirmed via `mcp__nixos__nix` (channel `26.05`) that
`python3Packages.{onnxruntime,tokenizers,huggingface-hub}` all exist as nixpkgs derivations.
`~/.sapience/sf1/` does not exist on this host yet (checked directly) — this is genuinely
unprovisioned, shared ground between `sf1-dev` and the daily `sf1` profile (both default
`SF1_EMBED_HOME` to `$HOME/.sapience/sf1`), not `sf1-dev`-specific state.

Two paths satisfy item 2, matching the dispatch's own "or" framing:

- **Materialize at the default path**: `home.activation` step (idempotent, same shape as
  `sf1-hub-ben.nix`'s `home.activation.sf1HubBenGuardConfig`) that symlinks
  `~/.sapience/sf1/embed-venv/bin/python` to a Nix-built `python3.withPackages (ps: [ numpy
  onnxruntime tokenizers huggingface-hub ])`, then runs the `huggingface_hub.snapshot_download`
  step once (checking for existing model files first, consistent with this repo's
  check-before-write activation convention) — needs no `sf1-dev.nix` edit at all, since the
  launcher's own defaults already point here.
- **Point via overrides**: export `SF1_EMBED_PY`/`SF1_EMBED_HOME`/`SF1_EMBED_MODELS` from
  `packages/sf1-dev.nix` (same pattern as the existing `SF1_TASK_WORKFLOW`-style
  `"${...:-default}"` lines) at a Nix store path — simpler to wire but couples the embedder to
  `sf1-dev` specifically rather than sharing it with the daily `sf1` profile, which seems like
  the wrong default given both profiles read the same `$HOME/.sapience/sf1` by default today.

**Recommendation: materialize at the default path** (first option), for the sharing reason
above; only fall back to the override-from-`sf1-dev` route if a future need arises to run
`sf1-dev` against a different embedder than the daily profile.

### 5. `SF1_BRIEF` default

The upstream fix the dispatch names is already landed in the checkout: commit `6c5ccfcc`
("sf1 launcher: build the morning brief with the python on PATH where /usr/bin/python3 is
absent") is present in `git log` for `~/Projects/Sapience/sf1-engine` as of this research pass,
and its diff (`sf1-v2/bin/sf1.ts`) matches the dispatch's description exactly: falls back from
the hardcoded `/usr/bin/python3` to `python3` resolved on `PATH`, and releases the build lock on
a spawn error instead of leaving the launcher silently dead.

`python3` currently resolves on this host's interactive shell to `/home/benjamin/.nix-profile/bin/python3`
— an ad hoc, non-declarative `nix-profile` entry, not something `packages/sf1-dev.nix` itself
guarantees. The dispatch's own condition ("once a morning brief is shown to build on this host")
has not yet been exercised in this research pass (`SF1_BRIEF` was not flipped on and no live
brief build was observed) — this is left to the implementation/verification phase, which should
add `python3` to `packages/sf1-dev.nix`'s `runtimeInputs` regardless of the ad hoc profile entry
(the whole point of `runtimeInputs` is not depending on what happens to already be on `PATH`),
then flip `SF1_BRIEF`'s default and remove its now-stale comment only after observing one real
brief build succeed.

## Decisions

- Use a **Nix-built Python environment for dependencies** (`sentence-transformers` and its
  transitive `torch`, for Role 1 and Role 2's embedding needs; `numpy`/`onnxruntime`/`tokenizers`/
  `huggingface-hub` for the embedder), never a pip/`uv`-managed venv for those dependencies — see
  Finding 2's comparison table.
- Keep `engram`'s own package code **out of the Nix store entirely**: reference it live from
  `~/Projects/Sapience/sf1-engine/mcp-ko-server/src` via `PYTHONPATH`, resolved through the same
  `SF1_DEV_CHECKOUT`-style override `packages/sf1-dev.nix` already uses — never vendor a copy
  into this repository (unlike `sf1-hub-ben.nix`'s vendoring, which is specific to that module's
  much lighter, externally-versioned payload).
- Treat the engram 5.6.0-vs-6.7.6 version gap (Finding 1) as an accepted, documented risk for
  this task rather than a blocker: the checkout's own documentation already names it and its
  remedy (the 6.7.6 wheel via issue #26) is external and not obtainable on this host today.
  Provisioning proceeds on the vendored 5.6.0 source.
- Materialize the embedder at its default path (`~/.sapience/sf1/embed-venv`,
  `~/.sapience/sf1/embed-models`) rather than overriding `SF1_EMBED_*` from `sf1-dev.nix`, so the
  daily `sf1` profile benefits from the same provisioning (Finding 4).
- Defer the `SF1_BRIEF` default flip to the implementation/verification phase, gated on actually
  observing one successful brief build with `python3` reachable via `runtimeInputs` (Finding 5).

## Recommendations

1. **Implement the KO store as a new home-manager module** (e.g.
   `modules/home/services/sf1-local-store.nix`, imported from `modules/home/default.nix`
   alongside `sf1-hub-ben.nix`/`sapience.nix`), modeled on `sf1-hub-ben.nix`'s
   `systemd.user.services` shape (`Restart = "on-failure"`, `WantedBy = [ "default.target" ]`
   for login-start) but with a `makeWrapper`/`PYTHONPATH` payload instead of a copied vendor
   tree. Point it at the checkout via the same `SF1_DEV_CHECKOUT`-style default
   `~/Projects/Sapience/sf1-engine`. No `EnvironmentFile`/secret needed — the store is
   loopback-only (Finding 1, Context & Scope).
2. **Package the embedder environment declaratively** and add the one-time, idempotent model
   download as a `home.activation` step at the default `~/.sapience/sf1/` paths (Finding 4),
   rather than editing `packages/sf1-dev.nix`'s overrides.
3. **Re-run `sf1-v2/opencode-plugin`'s test suite** once both of the above are live, and record
   whatever still fails with its specific cause (dispatch item 3) — expect most or all of the 27
   to clear per Finding 3, but confirm rather than assume, and check specifically whether any
   residual failure traces to the `event_date`/`no_cross_supersede` version gap from Finding 1.
4. **Leave `SF1_BRIEF=off` in place** until a real brief build is observed to succeed on this
   host with `python3` added to `packages/sf1-dev.nix`'s `runtimeInputs`; only then drop the
   default and its comment (dispatch item 4, Finding 5).
5. **Verify `sf1-dev doctor` and the interactive footer** after (1)+(2), and verify the unit
   survives `home-manager switch` and a reboot (the dispatch's stated acceptance criteria),
   before considering the task's provisioning goal met.

## Risks & Mitigations

- **Engram version gap (5.6.0 vendored vs. 6.7.6 the lab MCP server expects)**: documented
  explicitly by the checkout itself (Finding 1); mitigate by re-running the test suite after
  provisioning (Recommendation 3) and recording any residual failure's cause rather than
  assuming full parity. Not fixable from this repository — the 6.7.6 wheel is an external
  dependency on issue #26.
- **nixpkgs `sentence-transformers`/`torch`/`onnxruntime` version drift from what
  `mcp-ko-server/pyproject.toml` was tested against**: the pyproject constraint is loose
  (`>=2.2.0`), which minimizes but does not eliminate this risk; mitigate by treating the first
  real `ko_write`/embedder run as the actual verification, not the package build succeeding.
- **`~/.nix-profile/bin/python3` is not declarative**: if that ad hoc profile entry is ever
  removed, `SF1_BRIEF=on` (once flipped per Recommendation 4) would regress to the pre-fix
  failure mode unless `packages/sf1-dev.nix` itself supplies `python3` via `runtimeInputs`;
  mitigated by Recommendation 4's explicit instruction to add it regardless of the ad hoc entry.
- **Shared embedder state with the daily `sf1` profile** (Finding 4): a future change to the
  daily profile's embedder expectations would also affect `sf1-dev`, and vice versa; this is a
  deliberate trade-off (avoiding duplicate multi-GB model downloads) rather than an oversight,
  but worth flagging if the two profiles' embedder needs ever diverge.

## Appendix

- Live test run command: `node --test --test-timeout=120000 --test-force-exit test/*.test.ts`
  from `~/Projects/Sapience/sf1-engine/sf1-v2/opencode-plugin`, 2026-12-05.
- `mcp__nixos__nix` queries: `search sentence-transformers` (channels `unstable`, `26.05`),
  `search onnxruntime` (channel `26.05`), `search tokenizers huggingface_hub` (channel `26.05`).
- Filesystem checks: `find / -iname "*engram*.whl"`, `pip index versions ngrm`, `which
  python3.12`, `ls ~/.sapience/sf1/`, `ls ~/coretx-worktrees/sf1-opencode/lab/venv/bin`.
- Checkout commit referenced: `6c5ccfcc` in `~/Projects/Sapience/sf1-engine` (morning-brief
  `python3`-on-PATH fallback).
