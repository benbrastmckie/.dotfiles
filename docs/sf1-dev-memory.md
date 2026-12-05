# SF-1 dev local memory

`sf1-dev` (`packages/sf1-dev.nix`) launches the SF-1 checkout under development
(`~/Projects/Sapience/sf1-engine`): the OpenCode TUI with the SF-1 plugin and the task engine,
on the Anthropic key from the sops secret. Its local memory — a REST knowledge-object (KO)
store and a hybrid keyword+vector index over it — is provisioned declaratively here, as two
Nix-built Python environments and a pair of `systemd.user` units, rather than through the
checkout's own `setup-lab-venv.sh`/`setup-embed.sh` pip route.

## How this machine is configured

| Setting | Value | Meaning |
|---------|-------|---------|
| `services.sf1-local-memory.enable` | `true` | The store unit and the embedder's `home.file` symlink are declared |
| `services.sf1-local-memory.checkout` | `~/Projects/Sapience/sf1-engine` (default) | Where engram's own code is read live from |
| `services.sf1-local-memory.port` | `8741` (default) | Matches the launcher's own `SF1_LOCAL_STORE_URL` default |
| `services.sf1-local-memory.embedHome` | `~/.sapience/sf1` (default) | Matches the launcher's own `SF1_EMBED_HOME` default, shared with the daily `sf1` profile |
| `packages/sf1-dev.nix`'s `SF1_ENGINE_PY` | `${sf1-engine-python}/bin/python` (default) | The lab engine python the plugin tests and the picker spawn |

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

The same environment serves two roles: the REST KO store (`sf1-local-store`, below) and the lab
engine python the plugin test suite and the picker spawn, via `SF1_ENGINE_PY` exported from
`packages/sf1-dev.nix`. Without that export the launcher falls back to its own
OpenCode-pinned default, `~/coretx-worktrees/sf1-opencode/lab/venv/bin/python`, which stays
incomplete by design — see [What stays broken](#what-stays-broken-and-why) — so real sessions
would otherwise fail on `from engram import server` even while `sf1-dev doctor`'s own lines read
`ok`.

The embedder is a second, deliberately torch-free environment
(`packages/sf1-embed-python.nix`: `numpy`, `onnxruntime`, `tokenizers`, `huggingface-hub`),
because `local_index.py` spawns the index server directly on this interpreter rather than
importing it elsewhere. It needs no real venv: a nixpkgs `python3.withPackages` environment's
`bin/python` resolves its own `site-packages` both under `-I` and when invoked through a symlink
at a foreign path, because `sys.prefix` follows the symlink. A `home.file` entry places a plain
store symlink at the launcher's hardcoded default path
(`~/.sapience/sf1/embed-venv/bin/python`) rather than overriding `SF1_EMBED_PY` from
`packages/sf1-dev.nix` — the default path is shared with the daily `sf1` profile, so the
multi-hundred-megabyte model download happens once.

## Build-time path, run-time content

The checkout's *path* is a build-time input of the engine environment's symlink target: moving
`~/Projects/Sapience/sf1-engine` needs a rebuild (`home-manager switch`), reflected either by
changing `services.sf1-local-memory.checkout` or by overriding `packages/sf1-dev.nix`'s
`SF1_DEV_CHECKOUT` (the two are independent — the module's `checkout` option feeds the store
unit's own copy of the engine environment via `.override`, while `SF1_DEV_CHECKOUT` is a
shell-level override `packages/sf1-dev.nix` reads at run time for the launcher itself; pointing
both at a moved checkout needs attention to both). The checkout's *content* is live: editing a
file inside it takes effect the moment a process re-imports it, so `systemctl --user restart
sf1-local-store` is enough to pick up an edit to `engram`'s own source — no rebuild needed.

## The local KO store and the embedder's models

`sf1-local-store` runs `engram-api` (`python -m engram.api --host 127.0.0.1 --port 8741`) as a
`systemd.user` service, started at login (`WantedBy = [ "default.target" ]`) and restarted on
failure. It is loopback-only and credential-free by design: no `EnvironmentFile`, no
`ENGRAM_API_KEY`. `KO_DB_PATH` is set explicitly to
`${config.xdg.dataHome}/sf1-local-memory/ko-memory.db`, rather than left at engram's own
`~/.claude/ko-memory.db` default.

`sf1-embed-models` is a guarded `systemd.user` oneshot
(`Type = "oneshot"; RemainAfterExit = true`) that downloads the three quantized ONNX models
`sf1-v2/bin/setup-embed.sh` names (`Xenova/bge-small-en-v1.5`, `Xenova/ms-marco-MiniLM-L-6-v2`,
`Xenova/all-MiniLM-L6-v2`) via `huggingface_hub.snapshot_download`, skipping any model whose
directory already holds its quantized file so a re-run is a no-op. It is a oneshot rather than a
`home.activation` step because a rebuild must not block on, or fail from, a
multi-hundred-megabyte network fetch, and not a fixed-output derivation because a HuggingFace
snapshot filtered by `allow_patterns` has no single stable hash.

An empty store cannot reach the embedder's `hybrid` state on its own: `local_index.py` returns
`{"ready": False}` for a zero-row index, and the launcher's combined health line requires
`ix.state === "hybrid"` for `ok`. The store was seeded with real content —
`engram.cli write` entries recording this arrangement's own provisioning decisions, not
placeholder text — rather than `engram-cli sync`, which needs CoreTx cloud credentials this
provisioning is not authorized to introduce.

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
  reading its full route dispatch), so this call 404s on every poll, `ix.ready` never becomes
  `True`, and the index can never report `hybrid` against this host's engram version —
  independent of KO count, wait time, or model availability.

The practical result: `sf1-dev doctor`'s local-KO-store line reads `ok`, and its embedder+index
line stays `DEGRADED` (`keyword only: store not readable (LocalStoreError)`), and an interactive
session's footer still reads `memory DEGRADED (keyword only)`. Closing this gap means either the
6.7.6 wheel landing, or `engram-api` gaining a `/changes` route — neither of which this
provisioning attempts, since both mean changing the checkout's own application code rather than
provisioning around it.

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
`packages/sf1-dev.nix` carries `python3` in
`runtimeInputs` unconditionally. One real brief build was exercised (`SF1_BRIEF=on`, a single
paid curator-model call): it produced a genuine brief, and a follow-up launch displayed it both
in scrollback and inside the TUI's own startup screen. `SF1_BRIEF`'s forced `off` default is
therefore gone from `packages/sf1-dev.nix`.

## Standing constraints

- `sf1-local-store` declares no `EnvironmentFile` and no `ENGRAM_API_KEY`; it is loopback-only
  and holds no credential. The Anthropic key `sf1-dev` itself uses is read at run time from
  `/run/secrets/anthropic_api_key` into one process's environment, never the Nix store.
- `sf1-dev` wraps the mutable checkout and does not shadow the installed `sf1`
  (`packages/sapience-flake`); `command -v sf1` resolves to a distinct store path from
  `sf1-dev`.
- Neither Python environment's symlink targets or downloaded models vendor any part of the
  checkout into this repository.

## Durability

Both units carry `Install.WantedBy = [ "default.target" ]`, confirmed by
`systemctl --user is-enabled sf1-local-store` reporting `enabled` and the unit's own symlink
present under `default.target.wants`. A full `home-manager switch --flake .#benjamin` from a
clean tree leaves `sf1-local-store` active and `sf1-embed-models` a successful oneshot that does
not re-download already-present models. The reboot half of that claim is a mechanical proxy, not
a live reboot performed by this provisioning — confirming the unit actually survives a reboot is
a step for a person to run by hand.
