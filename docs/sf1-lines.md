# The two SF-1 lines

The SF-1 agent harness is developed in `~/Projects/Sapience/sf1-engine` and runs its TypeScript
straight from source: whatever branch a checkout is on is what runs, with no rebuild after a
commit. Two checkouts are kept, one per branch, and one command launches each.

| Command | Checkout | Branch | Capability manifest |
|---------|----------|--------|---------------------|
| `sf1` | `~/Projects/Sapience/sf1-engine-release` | `main` | 1.0.0 |
| `sf1-dev` | `~/Projects/Sapience/sf1-engine` | `integration/work` | 1.1.0 |

The release checkout is a git worktree of the same repository, so the two share one object
store:

```bash
git -C ~/Projects/Sapience/sf1-engine worktree add \
  ~/Projects/Sapience/sf1-engine-release main
```

Neither command is a packaged copy of the engine. Packaging would freeze the tree in the Nix
store and need a rebuild after every commit, which is the opposite of what a working line is
for, so both are thin wrappers around a mutable checkout.

## One builder, two instances

`packages/sf1-launcher.nix` is the whole implementation; `overlays/unstable-packages.nix`
instantiates it twice. The two instances differ in a checkout path, two state paths, an engine
python and a few switches — everything else (the key read, the provider pin, the launcher
existence check, `gate-arm` below) is shared, and a second copy of it would be drift waiting to
happen.

Each instance names its own override variables, so a one-off redirect of one line cannot move
the other:

| | `sf1` | `sf1-dev` |
|---|---|---|
| checkout override | `SF1_REL_CHECKOUT` | `SF1_DEV_CHECKOUT` |
| key-file override | `SF1_REL_KEY_FILE` | `SF1_DEV_KEY_FILE` |

`sf1-room` (`packages/sf1-room.nix`) reads `SF1_DEV_CHECKOUT`, so the room view follows the
working line.

## Separate state, which is load-bearing

`sf1-v2/bin/sf1.ts`'s `paths()` derives the config directory from `SF1_HOME` and the session
store from `SF1_STORE`, and `writeConfig` rewrites `$SF1_HOME/opencode/opencode.jsonc` on
**every** launch, not only on `install`. Both variables are honoured on either branch.

| | `SF1_HOME` | `SF1_STORE` |
|---|---|---|
| `sf1` | `~/.sf1-release` | `~/.sapience/lab/sf1-release` |
| `sf1-dev` | `~/.sf1` | `~/.sapience/lab/sf1-daily` |

Both wrappers export both variables unconditionally rather than leaving them to the launcher's
defaults. One shared `SF1_HOME` would let whichever line launched last own the provider block
and the model route for both lines, and the symptom arrives much later as a model or route that
changes for no visible reason. One shared `SF1_STORE` would interleave both lines' session
histories in one tree.

Each line also gets its own `sf1-engine-python` instance (`sf1-engine-python` and
`sf1-engine-python-release`). That derivation symlinks engram's code into site-packages from a
**build-time** checkout path, so a single instance would have the release line running release
TypeScript against working-line engram. See [sf1-dev-memory.md](sf1-dev-memory.md) for what
those environments hold and why the symlink exists.

## The Anthropic key

Both lines read `/run/secrets/anthropic_api_key` (sops-nix, `modules/system/secrets.nix`) at
launch into that one process's environment and pin `SF1_PROVIDER=anthropic`. The key reaches
neither the Nix store, argv, nor shell history. `readKey`'s anthropic branch reads
`ANTHROPIC_API_KEY` from the **environment only** and never a key file, so pointing
`SF1_KEY_FILE` at the secret does nothing on this branch — exporting it is the only route that
works.

The key is deliberately **not** exported from a shell profile. `claude` and the `sf1-hub-ben`
runner that drives it would inherit it and leave the Claude Code subscription for metered API
billing. Because each wrapper reads the secret itself, a script or a dispatched agent running as
this user can invoke either line with nothing in its own environment.

## gate-arm: a headless, timeable turn

```bash
cd <project being measured>
sf1      gate-arm "Reply with exactly: OK"
sf1-dev  gate-arm [--model <slug>] "Reply with exactly: OK"
```

Runs one turn and writes OpenCode's JSON event stream to stdout; every message the mode emits
itself, and `install`'s output, go to stderr, so stdout stays parseable by a timing harness. The
`run` subcommand takes no project or directory flag — the project resolves from the working
directory — so this is run from inside the directory being measured.

It is a separate mode rather than a flag because headless is a different launch. An ordinary
launch spawns the TUI (`<entry> <project> --standalone`, inherited stdio, no event stream), and
the launcher never composes the `run` subcommand at all, so that path bypasses `launchEnv()` and
`writeConfig()` and reaches none of what a model call needs. `gate-arm` composes six things:

1. `ANTHROPIC_API_KEY`, from the sops secret.
2. `SF1_PROVIDER=anthropic` — what makes step 3 emit a `providers.anthropic` block at all.
3. `OPENCODE_CONFIG_DIR`, plus the config regenerated under that provider. A config left by a
   launch on another provider declares no anthropic provider, and the turn then dies on whatever
   OpenCode's own stored auth points at. The regeneration runs the launcher's own
   `install --no-workers` (with `SF1_NO_WORKER_INSTALL=1`, which keeps it off the network)
   rather than a second copy of `writeConfig`, so it cannot drift from what an ordinary launch of
   the same line writes.
4. `SF1_AGENT_MODEL`, in the **Anthropic id form** — `claude-sonnet-5-5`, the slug's
   `anthropic/` prefix stripped and its dots turned to dashes, exactly as the launcher's own
   `anthropicId()` does.
5. `--model`, sent that same id form as `anthropic/$SF1_AGENT_MODEL`.
6. `BUN_OPTIONS=--config=<bunfig>`, without which the `--standalone` server spawns with no
   `--config` and dies on a missing `react/jsx-dev-runtime`, surfacing only as
   `Standalone server exited before reporting readiness`.

### The dotted slug and the Anthropic id are not interchangeable

This is the distinction most likely to be got wrong, because both forms name the same model and
only one of them resolves.

| Form | Example | Where it belongs |
|------|---------|------------------|
| dotted catalogue slug | `anthropic/claude-sonnet-5.5` | `SF1_MODEL`, the launcher's `--model`, the catalogue |
| Anthropic id | `claude-sonnet-5-5` | `SF1_AGENT_MODEL`, the generated config's provider table, `gate-arm`'s own `--model` |

The generated config's model is `anthropic/{env:SF1_AGENT_MODEL}` and its provider table is keyed
by the id. A CLI `--model` **overrides that template outright**, so handing the headless launch a
dotted slug resolves against nothing and the turn fails with `provider.no-route` — before any
model call, so such a failure costs nothing but a dead arm. `gate-arm` therefore reuses
`$SF1_AGENT_MODEL` for the flag instead of deriving the value twice and trusting the two
derivations to agree.

Because the mode pins the anthropic provider, a slug naming another provider is refused with
exit 2 rather than composing a nonsense `anthropic/<other>/…`.

### Cost

A `gate-arm` turn is a real, metered call on the pay-as-you-go API account — not the Claude Code
subscription. It is the one thing either wrapper does that spends money, which is why it is an
explicit subcommand and never part of an ordinary launch.

## Verifying

```bash
sf1 gate-arm                      # exit 2 and a usage line; makes no call
sf1-dev gate-arm --model          # exit 2; --model needs a value
SF1_OPENCODE_ROOT=/nonexistent sf1 gate-arm hi   # exit 1, naming the path it wanted

cd /home/benjamin/sf1-m1-gate && sf1-dev gate-arm "Reply with exactly: OK"
# exit 0, a step_start/text stream on stdout, the model replying OK
```

The first three make no model call. The last one does.

## Related

- [sf1-dev-memory.md](sf1-dev-memory.md) — the two Nix-built Python environments and the local
  KO store and embedder switches
- [sf1-hub.md](sf1-hub.md) — the hub runner, a separate thing: the worker half that runs room
  task cards under the Claude Code login
- [sapience.md](sapience.md) — the Sapience vault client and `sapience-chat`, unrelated to the
  engine
- `packages/README.md` — the wrapper derivations and how they are wired
