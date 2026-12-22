# SF-1 dev local memory

`sf1-dev` launches the SF-1 working line — the `integration/work` checkout at
`~/Projects/Sapience/sf1-engine` — as the OpenCode TUI with the SF-1 plugin and the task engine,
on the Anthropic key from the sops secret. This page is about that line's memory configuration;
the release line (`sf1`) is built from the same `packages/sf1-launcher.nix` and carries the same
switches against its own checkout and its own state directories. See
[sf1-lines.md](sf1-lines.md) for the two-line arrangement and
[The two session stores](#the-two-session-stores) below for where each line's store lives. Its memory configuration is two independent switches
on the working line, both defaulting to off — `SF1_LOCAL_STORE_URL` (no local
knowledge-object store; SF-1 answers from its own hosted store only) and `SF1_LOCAL_INDEX` (no
local hybrid index) — plus one Nix-built Python environment
(`packages/sf1-engine-python.nix`) that supplies the lab engine python, read live from the
checkout's own source rather than through the checkout's own `setup-lab-venv.sh` pip route.

## How this machine is configured

| Setting | Value | Meaning |
|---------|-------|---------|
| the working line's `SF1_ENGINE_PY` | `${sf1-engine-python}/bin/python` (default) | The lab engine python the plugin tests and the picker spawn |
| the working line's `SF1_LOCAL_STORE_URL` | `off` (default) | No local KO store; SF-1 answers from its own store only |
| the working line's `SF1_LOCAL_INDEX` | `off` (default) | No local hybrid index; the index server's spawn gate reads this variable directly |
| the working line's `SF1_BRIEF` | `off` (default) | The morning brief adds nothing to the launcher output or the TUI footer |

## Two Python environments, one checkout

Engram's code (`mcp-ko-server/src/engram`, vendored at version 5.6.0 in the checkout) is never
copied into the Nix store. `packages/sf1-engine-python.nix` builds a `python3.withPackages`
environment holding every *dependency* engram needs — `sentence-transformers` and its closure —
plus a `runCommand` output (`engramLive`) whose `${python3.sitePackages}/engram` is a symlink
straight into the checkout. Carrying
`passthru = { pythonModule = python3; requiredPythonModules = [ ]; }` is what makes
`python3.withPackages` accept a `runCommand` output as if it were an ordinary Python package.
The target path is `${python3.sitePackages}/engram`, not `lib/${python3.sitePackages}/engram`:
`python3.sitePackages` already evaluates to `lib/python3.13/site-packages`, so prefixing another
`lib/` doubles it and the import silently fails.

This is why `PYTHONPATH` cannot do the job it looks like it should: every consumer that needs
engram spawns its python with `-I` (`sf1-v2/sapience-mcp/local_index.py`,
`sf1-v2/bin/sf1.ts`), and `-I` implies `-E`, which makes the interpreter ignore `PYTHONPATH`
entirely. A site-packages symlink is followed regardless of `-I`, because it is resolved by the
filesystem, not by an environment variable the interpreter is told to ignore.

This environment's one consumer is the lab engine python the plugin test suite and the picker
spawn, via `SF1_ENGINE_PY` exported by the launcher wrapper. Without that export the
launcher falls back to its own OpenCode-pinned default,
`~/coretx-worktrees/sf1-opencode/lab/venv/bin/python`, which stays incomplete by design — see
[What stays broken](#what-stays-broken-and-why) — so real sessions would otherwise fail on
`from engram import server` even while `sf1-dev doctor`'s own lines read `ok`.

A second, deliberately torch-free environment (`packages/sf1-embed-python.nix`: `numpy`,
`onnxruntime`, `tokenizers`, `huggingface-hub`) is available for provisioning an embedder, with
no current consumer: `SF1_LOCAL_INDEX` defaults off, so nothing spawns the index server
(`local_index.py`) that would run directly on this interpreter. Turning the index on needs this
environment's interpreter placed at the launcher's hardcoded embedder path
(`~/.sapience/sf1/embed-venv/bin/python`, under `SF1_EMBED_HOME`) and the three quantized ONNX
models (`Xenova/bge-small-en-v1.5`, `Xenova/ms-marco-MiniLM-L-6-v2`, `Xenova/all-MiniLM-L6-v2`)
fetched into that same base directory — neither of which this configuration provisions today.

## Build-time path, run-time content

The checkout's *path* is a build-time input of the engine environment's symlink target: moving
`~/Projects/Sapience/sf1-engine` needs a rebuild (`home-manager switch`) to repoint
`packages/sf1-engine-python.nix`'s default checkout, or an override of the wrapper's
`SF1_DEV_CHECKOUT` for the launcher itself at run time — the two are independent, so pointing
both at a moved checkout needs attention to both. The checkout's *content* is live: editing a
file inside it takes effect the moment a running `sf1-dev` process re-imports it, with no
rebuild needed.

## Why both switches are off, and what that costs

The checkout vendors engram 5.6.0. `local_index.py`'s `fetch_live()` is the index's only source
of its live-row set, and calls `LocalStore.get("/changes", ...)` unconditionally — by design,
per the checkout's own `docs/memory-store.md`. `engram-api` 5.6.0 implements no `/changes` route
at all (confirmed by reading its full route dispatch), so a local KO store here could answer
queries but an index over it could never report `hybrid` against this host's engram version —
independent of KO count, wait time, or model availability. `SF1_LOCAL_STORE_URL=off` and
`SF1_LOCAL_INDEX=off` are the configuration that follows from that: search runs keyword-only
against SF-1's own hosted store, and no local, typed-decision write-back happens.

Two independent switches implement this, not one: the index server's spawn gate
(`local_index.py`'s `disabled()`) reads only `SF1_LOCAL_INDEX` and never consults
`SF1_LOCAL_STORE_URL`, and the MCP memory-search path (`sapience_pick.py`) calls
`ensure_started()` on that gate directly — not through `bin/sf1.ts`'s `startLocalIndex()`
helper, which is gated on `SF1_PROFILE_APPLIED === "daily"` and never fires for a `sf1-dev`
session. `sf1-dev doctor` never exercises that spawn path, so its clean output is not evidence
the index stays down; the decisive check is `local_index.disabled()` itself, evaluated under the
wrapper's own environment.

## What stays broken, and why

The checkout vendors engram 5.6.0; the production wheel this launcher's own guard code expects
is 6.7.6 (upstream issue #26), external and not obtainable on this host. This single version gap
surfaces in two independent places:

- `sapience_lab_mcp.py`'s `require_engine()` inspects `engram.server.ko_write`'s signature and
  raises immediately, at every `Store()` construction, whenever `event_date`/
  `no_cross_supersede` are missing from it — true of 5.6.0. Any test or session component that
  builds a `Store` or spawns `sapience_lab_mcp.py` as a worker/MCP-server child process hits
  this, with symptoms ranging from a hard worker crash to a silently-degraded MCP preload that
  never retries successfully.
- `local_index.py`'s `fetch_live()` is the index's only source of its live-row set, and calls
  `LocalStore.get("/changes", ...)` unconditionally — by design, per the checkout's own
  `docs/memory-store.md`. `engram-api` 5.6.0 implements no `/changes` route at all (confirmed by
  reading its full route dispatch).

Closing this gap means either the 6.7.6 wheel landing, or `engram-api` gaining a `/changes`
route — neither of which this provisioning attempts, since both mean changing the checkout's own
application code rather than provisioning around it.

Re-running the plugin suite (`sf1-v2/opencode-plugin`, `node --test test/*.test.ts`) after
pointing `SF1_ENGINE_PY` at the engine environment holds at the same totals measured before this
work (876 tests, 846 passing, 3 skipped, 27 failing) — but `ModuleNotFoundError: No module named
'engram'`, which every one of those 27 failures traced to before, is now zero. A different 27
replaces it: 19 trace to the `require_engine()` gap above (confirmed by direct reproduction —
spawning `sapience_lab_mcp.py --worker` against the engine python raises the exact
`LabGuardError` at startup, before any operation runs); 7
(`test/pickerrace1105.test.ts`) are independent of the engine python entirely — the picker
(`sapience_pick.py`) reads the lab database directly over read-only `sqlite3` rather than
through `engram.server`, and these tests exercise its handling of a deliberately partial
migration schema, which does not behave as the tests expect; 1
(`test/onemain1117.test.ts`) references neither the engine python nor `engram` at all and its
specific cause was not pinned down.

## The morning brief

The launcher's own morning-brief build (`sf1-v2/bin/sf1.ts`) resolves its python interpreter
with a fallback: the system `/usr/bin/python3` where it exists, a `python3` resolved on `PATH`
otherwise — a path NixOS never has as `/usr/bin/python3`, so the `PATH` fallback is what runs
here — and handles the spawn's `error` event rather than leaving it unhandled.
`packages/sf1-launcher.nix` carries `python3` in
`runtimeInputs` unconditionally. One real brief build was exercised (`SF1_BRIEF=on`, a single
paid curator-model call): it produced a genuine brief, and a follow-up launch displayed it both
in scrollback and inside the TUI's own startup screen. `packages/sf1-launcher.nix` carries
`SF1_BRIEF="''${SF1_BRIEF:-off}"`: the brief is off by default, so the launcher output and the
TUI footer carry nothing, and no detached curator-model call is made; `SF1_BRIEF=on` restores
the build.

## The two session stores

Each line carries its own `SF1_HOME` and `SF1_STORE`, exported by its wrapper rather than left to
the launcher's defaults:

| | `SF1_HOME` | `SF1_STORE` |
|---|---|---|
| `sf1-dev` (working line) | `~/.sf1` | `~/.sapience/lab/sf1-daily` |
| `sf1` (release line) | `~/.sf1-release` | `~/.sapience/lab/sf1-release` |

The separation is not cosmetic. `writeConfig` rewrites `$SF1_HOME/opencode/opencode.jsonc` on
every launch, so one shared home would let whichever line ran last own the provider block and the
model route for both; one shared store would interleave both lines' session histories in one
tree. Each line also takes its own `sf1-engine-python` instance, since the symlink target below
is a build-time input — a single instance would have the release line running release TypeScript
against working-line engram.

Everything else on this page describes the working line. The release line reads the same
switches against its own checkout.

## Standing constraints

- No systemd unit runs at login for this provisioning: `SF1_LOCAL_STORE_URL` and
  `SF1_LOCAL_INDEX` default off on the working line, read fresh by every `sf1-dev`
  invocation.
- `sf1-dev` wraps the mutable working-line checkout. `sf1` is the release line, a second
  instance of the same builder over the `main` worktree with its own state directories. The
  vault chat client is `sapience-chat` (`packages/sapience-flake`), a separate thing that
  reaches no model of its own.
- Neither Python environment's symlink target vendors any part of the checkout into this
  repository.

## Durability

Both switches live in `overlays/unstable-packages.nix`'s working-line instance, read fresh at
every `sf1-dev` launch. Nothing
related to local memory starts at login or persists across a reboot on its own: changing either
default needs a rebuild (`home-manager switch --flake .#benjamin`), and the new default applies
to every subsequent `sf1-dev` launch immediately, independent of any systemd unit's enablement
state.
