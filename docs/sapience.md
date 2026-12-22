# Sapience

[Sapience](https://app.spnc.ai) reads AI-session transcripts (`~/.claude/projects`,
`~/.codex/sessions`), extracts durable facts from them, and serves those facts back as a
searchable vault plus an MCP server that Claude Code can query mid-session.

The MCP server reaches a Claude Code session per repository, not in every session on this
machine: loading the sapience extension (`agent-system/extensions/sapience/`) into a
repository's own `.claude-extensions.json` is what turns the tools, grants and hooks on there,
and unloading it is what turns them off. A durable, machine-wide `SessionStart` hook (see
[below](#why-the-hooks-live-in-the-repo)) is the one piece that is not per-repository, because it
is the mechanism that makes the per-repository gate work at all.

The vendor ships a macOS-only installer that writes a launchd plist, drops shims in `~/bin`, and
appends to a shell rc file. None of that works or belongs on NixOS. Its payload, however, needs
no packaging work at all: eleven pure-stdlib Python 3 files, no third-party imports, with `git` the
only external binary any of them invokes. So `modules/home/services/sapience.nix` replaces the
installer's plumbing and leaves the payload alone.

## How this machine is configured

| Setting | Value | Meaning |
|---------|-------|---------|
| `programs.sapience.backend` | `"anthropic"` | Extraction calls go to `api.anthropic.com` on your own key |
| `programs.sapience.model` | `"claude-haiku-4-5"` | The cheapest tier; nothing is inferred locally |
| `programs.sapience.apiKeyFile` | `/run/secrets/anthropic_api_key` | sops-nix, mode 0400, never in the Nix store |
| `programs.sapience.memoryFiles` | `false` | Generated `CLAUDE.md` trees are not walked |
| `programs.sapience.sessionClassifier` | `false` | No work/personal classifier call; see [Cost shape](#cost-shape) |
| `programs.sapience.sourceDirs` | `~/.config/nvim/agent-system` | The authored source store, ingested by name instead |
| `programs.sapience.tokenFile` | `/run/secrets/sapience_token` | sops-nix, mode 0400, never in the Nix store; non-interactive bootstrap |
| `config.json: auto_approve` | `false` | Findings stage until `sapience review` |
| `programs.sapience.backgroundSync` | `false` | No timer; extraction runs only when asked |
| `users.users.benjamin.linger` | `true` | Lets a user timer fire with no session open, for whenever `backgroundSync` is turned on |

Two credentials, in two places, neither in the Nix store: the Sapience account token in
`~/.sapience/config.json` (mode 600), and the Anthropic API key, which sops-nix decrypts to
`/run/secrets/anthropic_api_key` (mode 0400, owned by this user) and home-manager activation
merges into `~/.sapience/config.json`.

**Setting up a new machine** is two commands: `sapience-bootstrap`, then
`home-manager switch`. See [First-time setup](#first-time-setup). Nothing reads a transcript
until you bootstrap, nothing re-reads one until you ask
([no schedule](#nothing-extracts-on-a-schedule)), and nothing is uploaded until you review.

## What is installed

| Component | Origin | Notes |
|-----------|--------|-------|
| `~/.sapience/*.py` (11 files) | Vendor | Seeded on activation when absent, then left alone |
| `sapience` | Reimplemented | Same subcommand dispatch as the vendor's `~/bin` shim |
| `sapience-chat` | Reimplemented | Terminal chat with the vault |
| `sapience-bootstrap` | This repo | No vendor counterpart; replaces the installer's macOS half |
| `sapience-adddir-sources` | This repo | `adddir` over `sourceDirs`; installed only when that list is non-empty |
| `sapience-sync.service` | This repo | On-demand detached run; replaces the launchd plist |
| `ollama.service` / `ollama-model-loader.service` | This repo | `modules/home/services/ollama.nix` |
| `Sapience`, `Sapience Chat`, `Sapience Web` in the app grid | This repo | Three `.desktop` entries plus icons; CLI, chat, hosted interface |
| `.projects[<abs path>].mcpServers.sapience` in `~/.claude.json` | The sapience extension (per repository) | Written by a `SessionStart` hook the first time a session starts in a repository whose sapience extension is active; the same hook couples that repository's capture entry — see [Adding a repository](#adding-a-repository) |
| `~/.claude/hooks/sapience-mcp-register-project.sh` and `~/.claude/scripts/setup-sapience-mcp.sh` | The sapience extension, via its own installer | The hook above and the writer it calls. Placed by `extensions/sapience/scripts/install-sapience-mcp-session-hook.sh` and by nothing else: **no repository's `.claude/` deploy updates them**, so a change to either in the source store needs that installer re-run or it degrades silently |
| Token shape repair in `config.json` | This repo | Activation entry; the token it repairs is read by the per-project registration writer |
| Five hooks and seven tool grants | The sapience extension (per repository) | Merged from `agent-system/extensions/sapience/settings-fragment.json` into each loaded repository's `.claude/settings.local.json`; one registration `SessionStart` entry lives in `config/claude/settings.json` instead — see [below](#why-the-hooks-live-in-the-repo) |

The vendor docs will tell you to "run the install line again" to re-point a machine or recover a
token. Do not — that is the macOS script. The equivalents here are `sapience-bootstrap` for a
fresh setup or a new token, and `sapience update` (which is the vendor's own, and works) to
refresh the payload.

## First-time setup

The module is enabled in `home.nix`, but it is inert until a token exists. The sync unit carries
`ConditionPathExists=~/.sapience/config.json`, so before bootstrap it reports `condition failed`
rather than running or failing.

1. **Provision both secrets**, which is what lets extraction reach Anthropic and lets bootstrap
   pick up the Sapience token without a prompt. Both come from the same file and the same
   rebuild:

   ```bash
   sops secrets/secrets.yaml   # add anthropic_api_key and sapience_token
   sudo nixos-rebuild switch --flake .#$(hostname)
   ```

   Verify before going further — both files must exist and be readable by you:

   ```bash
   test -r /run/secrets/anthropic_api_key && echo readable
   test -r /run/secrets/sapience_token && echo readable
   ```

2. **Get a Sapience token.** In the web app: Settings, then "Sign in on another device", then
   copy the private link. It is the entire credential for the account — there is no password or
   second factor — so treat it like one.

   Put either the whole link or just its `token=` value into `secrets/secrets.yaml` under
   `sapience_token` as part of step 1's `sops` edit, rather than pasting it at a bootstrap
   prompt. Bootstrap reads whatever is in that file and also tolerates surrounding quotes,
   `<...>` brackets and trailing query parameters, so either form works. What it stores is
   always the bare token, because every client sends that field verbatim and a link in its place
   authenticates as nothing: `/v1/stats` answers 401, and `/ingest-kos` answers 403 `an invite
   code is needed to build a new Sapience`, since a token that opens no brain reads server-side
   as a request to create one.

3. **Bootstrap.** Run it in a real terminal; the vendor refuses onboarding without a TTY, to
   avoid silently replacing your folder choices (`SAPIENCE_ALLOW_ONBOARD=1` overrides, but then
   it picks for you):

   ```bash
   sapience-bootstrap </dev/null   # reads the token from tokenFile, no prompt; still opens the folder picker
   ```

   With step 1's `sops` edit in place, `tokenFile` (`/run/secrets/sapience_token`) is read
   before any interactive fallback, so prompting for the token or link is skipped entirely —
   only the vendor's own folder-selection picker still needs a TTY. The interactive prompt
   (`sapience-bootstrap` with no token staged, or `SAPIENCE_TOKEN=<tok> sapience-bootstrap` for
   a one-off override) is what runs instead whenever `tokenFile` is unset or unreadable.

   It checks the token against `/v1/stats` before writing anything, so one the server does not
   recognise costs a second rather than a full extraction that fails at the upload. An
   unreachable host is not fatal: a well-formed token is accepted with a warning, because an
   outage must not block setup.

   It then writes `~/.sapience/config.json` (mode 600) with the token, backend and host,
   confirms the payload is present, and hands off to the vendor's own onboarding, which lists
   every candidate project folder with file counts for you to tick. Re-running it later keeps a
   valid token and just re-opens the picker; re-running it over a config that stores a link
   repairs the token in place. Either way the folder selection, capture map and `auto_approve`
   choice survive — a rewrite preserves them rather than replacing the object.

   If a sync unit happens to be running, bootstrap stops it so the two do not compete. Nothing
   is lost by that: the vendor leaves un-extracted files un-marked, so a later run re-reads them.

4. **Switch again.**

   ```bash
   cd ~/.dotfiles && home-manager switch --flake .#benjamin
   ```

   Claude Code's registration of the vault is per repository rather than something a single
   `~/.claude.json` edit decides for the whole machine: `$HOME/.claude/hooks/sapience-mcp-register-project.sh`
   runs at the start of every Claude Code session, reads the current repository's own
   `.claude-extensions.json` and the token in `config.json`, and writes (or removes)
   `.projects[<abs path>].mcpServers.sapience` in `~/.claude.json` for that one repository. This
   switch puts the registration hook itself in place durably; it does not populate the entry —
   that happens on the next Claude Code session started in a repository whose sapience extension
   is active. Restart Claude Code afterwards: MCP servers are snapshotted at session start.

   Activation also repairs a link-shaped token in `config.json`, so the registration hook and the
   sync never disagree about its shape. `sapience status` reports per-surface fingerprints for
   the terminal and Codex surfaces directly; for Claude Code it can report only whether a token
   exists to register with, since whether registration has actually happened for a given
   repository depends on whether a session has started there since.

5. **Review.** Only this step uploads anything.

   ```bash
   sapience coverage   # what was read, what was skipped, and why
   sapience pending    # how many findings are staged
   sapience review     # approve
   ```

`sapience coverage` currently reports `skipped (outside 30d window): 0`, so every eligible
transcript already falls inside the default window and `sapience backfill 365` would add
nothing. Reach for it only after a long gap.

**What remains manual after a fresh switch.** Four things, and nothing else:

- Putting the real token into `secrets/secrets.yaml` via `sops` (step 1 above) — a credential,
  so no agent or automated flow handles it.
- `sapience-bootstrap`'s vendor folder-selection picker (step 3 above), which needs a TTY and
  stays that way regardless of `tokenFile`.
- One `sapience-adddir-sources` run to register `sourceDirs` — registration is deliberately not
  wired into activation; see [below](#the-source-store-goes-in-by-name) for why.
- The vendor hook-wiring opt-out, `~/.sapience/config.json`'s `"hooks": false` — tracked and
  made declarative separately from this document's scope; applying it today is still a manual
  edit to that file.

## Everyday use

`sapience help` lists every subcommand; `sapience review`, `coverage`, `pending` and
`sapience-chat "a question"` are the ones used day to day.

```bash
sapience sync                                # extract now, in this terminal
systemctl --user start sapience-sync.service # or detached, logging to the journal
journalctl --user -fu sapience-sync          # logs (not ~/.sapience/sync.log)
sapience-adddir-sources --dry-run            # re-read the source store after editing it
```

`sapience sync` covers session transcripts. `sapience-adddir-sources` is the separate, manual
pass over `programs.sapience.sourceDirs` — worth running after a round of edits to the agent
system, since it sends only what changed. See
[The source store goes in by name](#the-source-store-goes-in-by-name).

### Adding a repository

Loading the sapience extension into a repository is the whole procedure. At the next session
start it grants the seven read-shaped `mcp__sapience__*` tools, merges the five Claude Code
hooks, registers the per-project MCP server — and enables capture for that repository. Unloading
the extension disables it again; activation is consent, in both directions.

Capture enablement is coupled to activation by the same `SessionStart` hook that owns the MCP
entry: it calls `$HOME/.claude/scripts/setup-sapience-mcp.sh --capture-set on|off`, keyed on the
repository's own `.extensions.sapience.status`, which shells out to `sapience projects on|off
<path>`. The vendor CLI stays the only writer of the `capture` key. The coupling keys on the
parent checkout, so a linked worktree follows its checkout rather than acquiring an entry of its
own, and its idempotence check matches the exact path rather than the longest prefix — a
repository nested under an enabled parent still acquires its own entry.

**The installed hook is what runs, and a repository deploy does not update it.** The hook and its
writer live at stable user-level paths, placed there by
`extensions/sapience/scripts/install-sapience-mcp-session-hook.sh` — not by any repository's
`.claude/` deploy. A stale installed copy degrades silently: sessions keep registering MCP while
capture never follows. Re-run the installer (idempotent; `--dry-run` first) after any change to
the extension's hook or writer:

```bash
bash <source-store>/extensions/sapience/scripts/install-sapience-mcp-session-hook.sh --dry-run
grep -c capture-set ~/.claude/hooks/sapience-mcp-register-project.sh   # 0 means stale
```

The manual route remains, for a folder that is not a repository with the extension loaded, or to
override: tick it in the app's capture settings, or run the CLI directly.

```bash
sapience projects on  ~/Projects/Example            # the whole tree below this path
sapience projects off ~/Projects/Example/private    # carve one subtree back out
jq -r '.capture.projects[] | "\(.enabled)\t\(.path_prefix)"' ~/.sapience/config.json
```

Where no capture entry covers a folder, an explicit `mcp__sapience__*` call still works — no MCP
tool handler consults the capture map — but the hooks exit through `folder_allowed(cwd)` and send
nothing, and sync skips that folder's transcripts.

Four things govern which directories an entry covers:

- **An entry covers its whole subtree.** `_under()` in `sapience_capture.py` matches
  `cwd == path_prefix` or any path beneath it.
- **The longest matching prefix wins, enabled or not.** A longer disabled entry therefore carves
  a subtree out of an enabled parent — the `projects off` line above.
- **Enable each repository by its own path, never a shared parent.** A parent entry sweeps in
  every sibling, present and future, with no entry of their own to audit.
- **The legacy `folders` list needs no edit.** `session_allowed()` skips that check for any entry
  explicitly enabled.

An entry survives `home-manager switch` (the module rewrites only `token`, `backend`, `host`,
`auto_approve` and `hooks`), client self-updates and reboots. It has two other co-owners, so a
hand-made change is not necessarily the last word: the app's capture panel, whose newer edit
`capture_sync()` adopts by replacing the whole `capture` key (printing `applied the capture
settings you changed in the app`), and the activation coupling above, which re-asserts the
enabled state of an active repository at every session start. Turning capture off for a
repository whose extension stays loaded therefore does not hold — unload the extension instead.
Run any manual command outside a window where an extraction holds `.run.lock` — see
[One bootstrap at a time, and never during a switch](#one-bootstrap-at-a-time-and-never-during-a-switch).

Capture is independent of linking a repository to a hosted project; see
[Linked repositories and the capture map](#linked-repositories-and-the-capture-map) for the two
gates and why no Nix option sets this.

### Opening it from the desktop

Searching GNOME for "sapience" finds three launchers, because the three things are not the same
session:

| Entry | Opens |
|-------|-------|
| **Sapience** | The CLI — `sapience help`, then a shell prompt to run `review`, `sync`, `coverage` or anything else from |
| **Sapience Chat** | The chat REPL directly, which is where a question goes |
| **Sapience Web** | The hosted interface at `host`, as an app window rather than a browser tab |

All three are files, not a side effect of the binaries being on `$PATH`: GNOME indexes `.desktop`
entries, so a wrapper in `home.packages` is invisible to the Activities search no matter what it
is called. The module writes them, and a hand-drawn icon each, into `~/.local/share`:

```bash
ls -l ~/.local/share/applications/{sapience,sapience-chat,sapience-web}.desktop
ls -l ~/.local/share/icons/hicolor/scalable/apps/{sapience,sapience-chat,sapience-web}.svg
```

All three are searchable under "sapience" — each carries it as a keyword, so none hides behind
its own name. The icons share a square and a palette but differ in their
glyph (a knowledge graph, a shell prompt, a globe), since at app-grid size the glyph is all that
tells them apart.

#### The two terminal entries

The **Sapience** entry runs a small wrapper rather than `sapience` itself, because `sapience`
with no subcommand prints its help and returns — pointed straight at it, a launcher would open a
window and close it in the same instant. Printing the help and then handing over to an
interactive shell turns that into what the help is for: a prompt with every subcommand listed
above it. `sapience-chat` needs no such wrapper; it is a REPL and holds its own window.

Two details in the `terminal` default earn their place, and a replacement wants the equivalents.
`--always-new-process` stops wezterm handing the command to an already-running GUI instance,
which would otherwise own the window and its class; the class then matches `StartupWMClass` in
each entry, so GNOME attributes the window to Sapience or to Sapience Chat rather than to the
terminal.

The option is a function of that class, not a flat list, since the two entries take different
ones and the flag that sets one is not spelled the same everywhere — a foot user wants
`--app-id`. To use a different emulator, override it in `home.nix`:

```nix
programs.sapience.terminal = class: [ "${pkgs.kitty}/bin/kitty" "--class" class "--" ];
```

#### There is no native desktop application

Not on Linux, and not on macOS either — worth stating plainly, because the vendor's macOS-only
framing invites the opposite assumption. The client payload in `~/.sapience/` carries no GUI
toolkit at all: no tkinter, Qt, GTK, webview, Electron or menu-bar binding. The one
macOS-specific artifact is `~/Library/LaunchAgents/ai.coretx.sapience.plist`, a background sync
scheduler — which is precisely what `sapience-sync.service` and its timer replace here. The
vendor's install line, "Mac + Python 3 · about ten minutes", installs the same Python CLI this
module wraps.

So **Sapience Web** is the graphical client, and `--app=` is what makes it an application rather
than a tab: no tab strip, no address bar, its own window, its own entry in the dash.

Its default carries two decisions worth keeping through any replacement. The absolute
`/run/current-system/sw/bin/brave` path matches what `core/xdg.nix` does for sioyek — Brave is a
*system* package here carrying a `--disable-blink-features=ScreenWakeLock` override (see
[no-sleep-agents](no-sleep-agents.md)), and a `${pkgs.brave}/bin/brave` reference from a
home-manager module would quietly resolve to a second, unoverridden Brave and drop that
mitigation. And the URL is a bare `host`, carrying **no credential**: the client prints a private
link shaped `host/?token=...`, but a desktop entry is world-readable and anything Nix generates
lands in the world-readable store — the one place this module's token must never reach. The
hosted app accepts a Google sign-in or an emailed link, so the plain URL reaches the same account
with the credential kept in the browser profile instead.

To point it at a different browser, replace the whole argv:

```nix
programs.sapience.webAppCommand = [
  "/run/current-system/sw/bin/firefox" "--kiosk" "https://app.spnc.ai"
];
```

Set `programs.sapience.desktopEntry = false` to install no launchers at all.

### Nothing extracts on a schedule

`backgroundSync` is `false`, so no timer is installed and nothing reads a transcript unless you
ask. Extraction spends real money or real CPU per run and reads whatever the folder picker has
selected, so it is a decision rather than a consequence of enabling the module. `sapience help`
prints the current arrangement, whichever way it is set.

The two ways to run one are above: `sapience sync` in the terminal, or
`sapience-sync.service` for a detached run that logs to the journal. Both stage findings for
`sapience review`; neither uploads anything on its own unless `auto_approve` is on.

To put it back on a schedule, in `home.nix`:

```nix
programs.sapience.backgroundSync = true;   # syncInterval then applies, default "hourly"
```

`syncInterval` on its own schedules nothing — it is the `OnCalendar` expression the timer uses
once `backgroundSync` turns the timer on. Turning it on also depends on a system-layer setting
this flake grants separately: `users.users.<name>.linger = true` (`modules/system/users.nix`),
without which the timer is declared but will not fire while no session is logged in — the
module's own activation entry warns if that grant is not in effect when `backgroundSync` is on.

### Watching a run

Extraction is **silent by design**: the vendor prints "Extracting knowledge from N sources" and
then nothing until it finishes. There is no verbose flag, nothing is flushed per source, and the
staging queue is written only at the end — so mid-run `sapience pending` and `coverage` both
read zero, which is not a failure. `sapience-bootstrap` therefore shows progress itself, one
line per thirty seconds of actual progress:

```
  classifying: 151/~255 (59%) ~0.3s each, 1m01s elapsed
  extracting: 222/~255 (87%) ~3.5s each, 3m01s elapsed
```

Each line is appended whole, on stderr so it cannot corrupt the vendor's stdout, and only when
the call count has moved. Both properties matter, because the vendor's extraction ends with an
interactive review prompt that carries no trailing newline: a rewritten line would contend with
that prompt for one physical line and erase the question, making a finished run look like a hung
one. Appending cannot erase anything, and printing only on a change means the display falls
silent by itself once the last call lands — so nothing follows the prompt, and no threshold or
liveness probe exists that could stop it for the wrong reason. A slow call simply produces no
line until it completes.

**The phase word explains the rate.** A run classifies every source first, one call each at a
six-token reply budget, which lands in tenths of a second; only then does it enter the chunk
loop at an 8,000-token budget, where calls take seconds. Seeing the rate drop ten-fold partway
through is that handover, not a stall. The label flips when the count passes the source
estimate, so it can lag the real handover by a few calls — `--coverage` counts sources before
the delta and interactivity filters the run itself applies, so it tends to over-count slightly.
With `programs.sapience.sessionClassifier = false` (the default here), there is no classify
phase at all — the ticker goes straight to `extracting`, and the source term drops out of the
estimate denominator entirely.

**The percentage is against an estimate, and the estimate is a floor.** It is sources plus the
50-chunk cap, resolved lazily after the picker since your selection changes it. The cap counts
chunks, not calls: a chunk costs one call per 12,000-character window, and a reply that stops at
the 8,000-token limit is re-extracted as two halves recursively to depth 2, so one chunk can
spend 1, 3 or 7 calls. A run can therefore pass its own denominator — `284/~255` is a normal
sight and means truncation re-splits happened. The `~` marks the denominator as approximate, and
the percentage is clamped to 99 while the run is live, so a progress line never claims
completion; only the closing message gets to say a run finished.

One more thing the count cannot do: it cannot tell Sapience's calls apart from any other
client's, so a `curl` probe against `127.0.0.1:11434` mid-run inflates it.

The count comes from the Ollama journal's GIN access log, one line per completed HTTP call. A
`slot release:` grep would not do: only a *local* inference slot emits it, and a `:cloud` model
never does.

This tick depends on the `ollama` backend: the signal is the local daemon's own access log, and
on `relay`, `anthropic` or `openai` no call transits this machine, so nothing local can count
them. At the `anthropic` backend configured here it is unavailable — bootstrap, `sapience sync`,
`sapience backfill` and `sapience-sync.service` are all as silent as the vendor script. Watch
`journalctl --user -fu sapience-sync` for a unit run, and check `sapience pending` afterwards.

### How a bootstrap ends

The vendor's own last word is either a review prompt or an upload error, neither of which says
what the run achieved. Bootstrap adds that:

```
sapience-bootstrap: done in 15m13s.
  808 findings are staged on this machine, waiting for your review.
  Next: sapience review        approve them and upload to your Sapience
  Nothing syncs on a schedule; run sapience sync when you want another pass.
```

The staged count is the honest measure of a run's yield. Extraction is local, so findings
survive a failed upload: "staged but not sent" is a normal outcome, not a loss, and
`sapience review` retries the upload whenever you like. A non-zero exit says so and notes that
the ledger only advances over work that was staged, so the next run re-reads whatever this one
did not finish.

## Where your data goes

This is the part worth understanding before ticking folders.

**In scope:** transcripts under `~/.claude/projects` and `~/.codex/sessions`, for the projects
you tick. The vendor's deny list refuses `$HOME` itself, `~/Documents` and `~/Downloads`
wholesale, `Desktop`/`Pictures`/`Library`, every dotfolder, `.env`, `*.pem` and SSH keys — with
`.claude` and `.codex` carved out as the exception, since those hold the transcripts.

**Redaction** runs on-device before anything leaves, but catches high-confidence secret shapes
only: PEM blocks, provider key prefixes, JWTs, `password|secret|token|api_key = value`
assignments, connection strings with inline credentials, emails, phones, SSNs and Luhn-valid
card numbers. It deliberately leaves ordinary prose alone, so your text, code, file paths,
project names and architecture are not redacted.

No work/personal filter is applied under this configuration
(`programs.sapience.sessionClassifier = false`; see
[The work/personal classifier is off](#the-workpersonal-classifier-is-off)), so redaction above
is the whole guarantee for ordinary personal prose in a ticked folder — it is not separately
filtered out before reaching the provider.

Backend choice decides what crosses the wire:

| Backend | Transcript text leaves? | Gated by review? |
|---------|------------------------|------------------|
| `ollama` + a local model | No | — |
| `ollama` + a `:cloud` model | Yes, redacted chunks to `ollama.com` | No |
| `relay` (vendor default) | Yes, redacted chunks via `app.spnc.ai` | **No** |
| `anthropic` (configured here) / `openai` | Yes, redacted, to that provider on your own API key | No |

Redaction applies on every path — `extract_local.py:2264` redacts each chunk before the provider
call, with the comment "keep secrets out of the model's view (and your own provider)". The
installer's phrase "raw text goes straight to your provider" means *direct rather than via us*,
not *unredacted*.

Auto-approve controls whether facts are *stored in your vault*, not whether transcripts are
*transmitted* — on the `relay` backend, chunks are POSTed before the review gate applies at all.
Findings themselves are model-written sentences instructed to keep "exact numbers, thresholds,
config values, decisions and their reason", so they are not a summary that drops specifics.

Under the configuration here: redacted chunks reach `api.anthropic.com` during extraction, and
approved findings reach `app.spnc.ai` when you run `sapience review`. Nothing reaches either
before that. The review gate therefore governs the vault, not the transcript — extraction has
already sent the chunk by the time a finding is yours to approve.

## How extraction reaches the provider

`backend = "anthropic"` with `model = "claude-haiku-4-5"`. The vendor client posts each redacted
chunk to `api.anthropic.com` directly, authenticated with the key activation merged into
`~/.sapience/config.json`. Nothing is inferred on this machine, and the local Ollama daemon has
no part in it.

### Why this backend

Four facts about `extract_local.py` bound the choice:

| Line | Fact |
|------|------|
| `:167` | The `ollama` endpoint is `OLLAMA_HOST` + `/api/chat` — overridable |
| `:1511` | That request carries **only** `content-type`. No `Authorization` header, ever |
| `:1526` | The `anthropic` URL is a hardcoded literal |
| `:1537` | The `openai` URL is a hardcoded literal |

`relay` is ruled out on privacy grounds alone: it transits chunks through `app.spnc.ai` before
any review gate applies. That leaves one question — whether extraction runs here or at a
provider — and on this hardware it is viable only under named conditions, not outright. Measured
on this machine (24-core Ryzen AI 9 HX 370, Radeon 890M iGPU, no discrete GPU), `llama3.1`
decodes at roughly **6-7.7 tokens/sec** under Ollama's default (all cores), but the scheduled
sync path deliberately throttles to one thread and measures roughly **2-3 tokens/sec** there. A
typical chunk fits comfortably inside the client's 180s call timeout at either setting, but the
client's own documented dense-chunk case (needing thousands of output tokens) exceeds that
timeout at every thread setting and load condition measured — an occasional outright call
failure, not merely a slow pass, and the reason "ollama" is not a strictly better choice than
`anthropic` rather than not a workable one at all.

The remaining alternative is `ollama` pointed at `ollama.com`'s hosted models, via a `:cloud`
model name that makes the local daemon authenticate and forward. That buys nothing here: the
text leaves the machine either way, so there is no privacy gain, and every hosted model probed —
`gemma4:cloud`, `beam:cloud`, `gpt-oss:20b-cloud`, `gpt-oss:120b-cloud` — answers HTTP 402
*"Add usage credits or subscribe"*. The refusal is account-wide, not per-model, so no choice of
model reaches a working endpoint.

So `anthropic` is selected: it works, it costs money per call rather than per hour of CPU, and
the privacy position it gives up was already given up by any hosted alternative. The honest
statement of the trade is that **chunks of raw transcript leave this machine for a third-party
provider**, redacted but not confined. Revisit if local inference on this hardware becomes
practical — that is the only option that removes the trade rather than accepting it.

### Model choice

What this workload needs is compact JSON inside a fixed reply budget, not reasoning depth.
`llm()` caps replies at 8000 tokens and never asks the provider to suppress thinking, so on a
model that thinks by default the thinking competes with the JSON for that budget — and losing
that race produces no output at all, since a truncated reply yields no findings.

`claude-haiku-4-5` is the cheapest tier and does not emit extended thinking unless asked, so the
whole budget goes to content. It is named explicitly rather than left empty: the client's own
per-backend default for `anthropic` is this same model, but an empty value sends no `--model`
flag and leaves the choice to vendor code that can change underneath this configuration.

The cost is recall, and here it is paid per call rather than per free-tier quota. Raise to a
larger Anthropic model if `sapience review` shows findings are too thin.

`programs.sapience.model` is passed as `--model` for every backend
(`modules/home/services/sapience.nix:509` and `:1177`), so it must always name a model the
selected `backend` actually serves. Changing one without the other fails at the provider, not at
evaluation.

### Cost shape

Extraction is now metered, and the classifier is the dominant per-pass cost. A measured pass
took 29 minutes wall clock against only 3.5s of CPU — entirely network-bound — to extract 71
sources and stage 1208 knowledge objects, and the classifier phase accounted for roughly the
first 20 minutes of that, before chunk extraction began. The classify-eligible backlog does not
drain: two clean before/after pairs across the measured series held it exactly flat, and a fresh
`sapience coverage` reading on 2026-11-18 confirms it again at 136 ("would ingest now"), matching
the earlier reading days before — so the classifier's cost recurs on every run rather than
shrinking as sessions get extracted.

No $/token or per-pass dollar figure is obtainable from this client's own output — confirmed
across `sapience stats`, `sapience coverage` and the systemd journal, each time this was
checked — so wall clock is the only cost signal available here.

`programs.sapience.sessionClassifier = false` is the default in this repository's own module
(`modules/home/services/sapience.nix`), which exports `NO_CLASSIFY=1` and removes the classifier
call entirely rather than merely ignoring its verdict. Redaction still runs unconditionally
either way, so this is not a redaction setting — the trade is a work/personal filter that fired
once across the whole measured series, against a cost that is the majority of every run's wall
clock. Setting `programs.sapience.sessionClassifier = true;` is the one-line way back to the
vendor default. `sapience pending` shows what is still queued regardless of this setting.

### Performance and failure modes

Measured on this corpus. A run makes one small classifier call per session, then works through
chunks:

| Phase | Calls | Latency |
|-------|-------|---------|
| Work/personal classification | one per session | ~1s each |
| Chunk extraction | 50-chunk cap, ≥1 call per chunk | a few seconds per chunk |

So while a backlog exists the classifier phase dominates the call count, and a run spends its
first few minutes there before the slower chunk work begins. A ticker that appears to stall has
usually just crossed that boundary.

For comparison, local `llama3.1` on this CPU decodes at roughly 6-7.7 tokens/sec under Ollama's
default (all cores) or roughly 2-3 tokens/sec under the scheduled sync path's deliberate
one-thread throttle. A typical chunk fits inside the client's hardcoded 180s `urlopen` timeout at
either setting, but a sufficiently dense chunk exceeds it outright at every thread setting
measured, surfacing as a failed call rather than a slow one. That failure mode, not raw slowness
alone, is why extraction does not run locally by default; see
[Why this backend](#why-this-backend).

Two things to watch:

**Reply truncation.** `llm()` caps replies at 8000 tokens and never asks the provider to
suppress thinking, so on a model that thinks by default the thinking competes with the JSON for
that budget. When it trips, stderr says *"a cut-off reply was re-extracted as two halves"* and
`_extract_chunk` recovers by re-extracting each half, recursively to depth 2 — so one overrun
can cost up to seven calls, and on a metered backend seven calls' worth of money. Occasional
warnings are the safety net working; a steady stream means the model is too verbose for the cap.
`claude-haiku-4-5` emits no extended thinking unless asked (see
[Model choice](#model-choice)).

**Retries.** The `anthropic` and `openai` branches wrap their call in `_llm_call(...)`, so a
transient provider error is retried inside the client rather than costing a chunk. The `ollama`
branch calls `urlopen` bare and has no such cover — relevant only if the backend is changed
back.

**The classifier re-runs across the whole backlog, and the backlog does not drain.** It
classifies every not-yet-extracted session on every run, so most of a run's calls are
classification rather than extraction, permanently — not only "while a backlog exists," since
the measured backlog holds steady rather than shrinking run over run.
`programs.sapience.sessionClassifier = false` (the default in this repository's own module)
skips it entirely — the client's own comment is that "redaction is the privacy guarantee, not
this filter" — at the cost of no longer filtering personal conversations out; see
[Cost shape](#cost-shape) and
[The work/personal classifier is off](#the-workpersonal-classifier-is-off). Raising
`MAX_CHUNKS` for a catch-up pass addresses the chunk-extraction side instead and is unaffected
by this setting.

## Design decisions

### Not packaged as a derivation

Upstream has no releases, tags or content hashes. It serves the payload live from
`app.spnc.ai/<name>.py` under `cache-control: no-cache`, with no ETag, no `Last-Modified` and no
version or manifest endpoint; `sapience_upkeep.py` treats a per-file sha256 that the server
compares against what it currently serves as the client's "version", self-updates two ways
(`sapience update`, and a background `--auto-update` that `mcp.py` spawns on its own), and
honours a server-side `CLIENT_AUTO_UPDATE=0` kill switch. A pinned `fetchurl` would break its
hash on the next upstream push *and* be fought by the updater.

So `~/.sapience/*.py` is deliberately mutable state: activation seeds files only when absent and
never overwrites them. Nix owns the wrappers, the units and the registration; upstream owns the
payload.

This is also why there is no nixpkgs package. Beyond the missing hashable artifact, the client
carries no license grant — no headers in the eleven `.py` files, no LICENSE or terms on the site,
patents claimed, and the vendor's reserved PyPI names (`sapience-ai`, `spnc`) are placeholders
declaring `License: Proprietary` — and the service is an invite-only private beta, which fails
nixpkgs' userbase and testability expectations even if the rest were resolved.

A standalone, vendor-shareable packaging built on exactly this reasoning lives at
`packages/sapience-flake/`, which evaluates and builds on its own when copied out of this
repository. Its README documents the live evidence behind each nixpkgs blocker and the two
concrete asks that would unblock two of the three; read it rather than re-deriving this section's
reasoning. It is a separate copy of this module, not a symlink, and nothing keeps the two in
sync — diff them by hand when changing either.

### Home-manager, not NixOS

The NixOS `services.ollama` has `loadModels`, which the home-manager module lacks, so the model
pull is hand-rolled here. That cost buys one rebuild path: the server runs as this user against
`~/.ollama`, needs no sudo, and the whole feature applies with `home-manager switch` rather than
splitting the model store across a system rebuild and its only consumer across a home rebuild.
This one-rebuild-path property is local to the model loader; `programs.sapience.backgroundSync`
(below) is the other half of this module and does carry a system-layer dependency once turned
on, via `users.users.<name>.linger`.

### The Ollama daemon is not part of this path

Sapience does not reach the provider through it: the `anthropic` branch posts to
`api.anthropic.com` itself. The daemon remains enabled for its own sake and its other consumers,
loads no weights, and sits at roughly 20 MB resident; whether anything runs locally is decided
by the *consumer's* model name, not by `services.ollamaModels`.

The GPU question stays retired either way. This machine's Radeon 890M (`gfx1150`, RDNA 3.5) has
only experimental ROCm support, typically needing an `HSA_OVERRIDE_GFX_VERSION` override plus a
multi-gigabyte closure. With extraction remote there is nothing for it to accelerate.

### Memory-file ingestion is off

Sapience walks each selected project root for `CLAUDE.md`, `MEMORY.md`, `AGENTS.md`,
`docs/BACKLOG.md` and `.claude/rules/*.md`, then tags the result at its highest confidence tier
as "curated truth" outranking session-extracted findings.

On this machine those files are not curated truth. Every `.claude/` tree is a generated deploy
artifact, produced from the source store at `~/.config/nvim/agent-system` by the extension
loader in `~/.config/nvim/lua/neotex/plugins/ai/shared/extensions/`, and over twenty
repositories carry one — the generated `CLAUDE.md` says so in its own header. Ingesting them
would import twenty-odd near-identical copies of scaffolding at the highest trust tier,
outranking real findings.

Leaving it off does not mean giving up on that content, because the source store goes in by a
different door.

### The source store goes in by name

`memoryFiles` has no path counterpart. The vendor's only knob is the `NO_MEMFILES` kill switch
the option toggles; discovery in `memory_files()` is entirely implicit — `~/.claude/CLAUDE.md`,
`~/.codex/*.md`, then per enabled capture project the recorded `cwd` root, its `MEMFILE_NAMES`,
`docs/BACKLOG.md`, `.claude/rules/*.md` and a recursive walk. No environment variable and no
`config.json` key accepts a memory-file path. So it cannot be narrowed to the one tree where
that content is authored.

`sapience adddir` can: it takes an explicit path. `programs.sapience.sourceDirs` names the
directories and installs `sapience-adddir-sources`, which runs `adddir` over each of them. The
authored tree at `~/.config/nvim/agent-system` gets in; the twenty-odd generated copies stay
out. That is the division `memoryFiles = false` exists to draw, so the two settings are
complements rather than alternatives.

Registering `sourceDirs` is deliberately never wired into activation, so the declared list stays
inert until this is run by hand. `adddir` reads files only behind a TTY confirmation or an
explicit `--yes`; neither is available to an activation context, so a switch-time call would
either run and read nothing (a no-op that looks like registration) or force `--yes` in, turning
every `home-manager switch` into an unattended, unconfirmed upload of changed file text to the
hosted brain's `/extract-doc` endpoint. `adddir` also has no `remove` subcommand, so a
switch-time step could only ever add a path, never retract one dropped from this list.

```bash
sapience-adddir-sources --dry-run      # what would be sent
sapience-adddir-sources                # prompts before reading anything
sapience-adddir-sources --max-files 50 # cap a first pass
```

Three things worth knowing before the first real run.

**It is a hidden path, which the deny list refuses by default.**
`sapience_capture.deny_reason` rejects any path whose first component under `$HOME` starts with
a dot — "hidden settings and credentials, never read" — exempting only `~/.claude` and
`~/.codex`. That is a macOS premise, where real configuration lives in `~/Library` and is denied
separately; here it locks out `~/.config` and `~/.dotfiles`, which is exactly where
configuration-as-source lives. The wrapper points `$HOME` at `~/.sapience/adddir-home` for the
call, which puts the named directory under neither `$HOME` nor a system root, so the test
passes. This narrows one over-broad path check and nothing else: `deny_below` still prunes
Personal-type folder names, Photos and keychain suffixes, and secrets files (`.env`, ssh keys,
`*.pem`) beneath each named root, per file, on every run.

**The relocated home is persistent on purpose.** `adddir` keys an incremental ledger by content
sha at `$HOME/.sapience/adddir-<sha>.json`, so a re-run sends only files that changed — the
point for a store under active edit. A throwaway home would re-send all ~900 files every time.
Its `config.json` is only the capture map's scratch copy; the real one is read once for the
token and never written, so the account credential is untouched.

**This route is not local.** Each file's text is POSTed to the hosted brain's `/extract-doc`
endpoint, where the server extracts with its own key — a different path from `backend`-driven
extraction, which runs on this machine. The rest of
[Where your data goes](#where-your-data-goes) still holds: findings wait for `sapience review`
before they enter the vault. The upload itself does not wait.

### Linked repositories and the capture map

A repository link file (`.sapience/project.json`) and the capture map (`capture.projects` in
`~/.sapience/config.json`) are two independent gates, not one. The link file decides only which
hosted project a confirmed, bounded, project-tagged write is attributed to. The capture map
decides whether anything leaves the folder at all, via passive transcript extraction. A link
file does not imply capture, and enabling a linked repository for capture stays an explicit
per-machine owner action. Linked-without-capture and capture-without-link are both normal,
unremarkable states — neither is a misconfiguration to reconcile.

**What a linked-but-un-enabled repository does today.** An explicit `mcp__sapience__*` call still
works: the connector's grant is unconditional and has nothing to do with the capture map. Every
Claude Code hook, by contrast, exits through `folder_allowed(cwd)` in `sapience_cli.py` and
returns no request and no state when the folder is outside the capture map. `sapience sync` and
the sync unit skip that folder's transcripts entirely, because `source_skip()`/`session_allowed()`
in `upload.py` evaluate the capture map, not the link file.

**Enabling a repository for capture, two routes.** Tick or edit it in the app's own capture
settings, which this machine adopts on the next sync inside `capture_sync()` in `upload.py`; or
enable it locally with `sapience projects on <path>`. See
[Adding a repository](#adding-a-repository) for the procedure, the subtree semantics and the
timing rule.

**Why this module does not manage `capture.projects`.** `~/.sapience/config.json` is vendor- and
app-written mutable state under a two-way sync: `capture_sync()` both adopts a newer app-side edit
and POSTs the machine's own copy back, so a declaratively written value has no stable convergence
point — the same reasoning
[Not packaged as a derivation](#not-packaged-as-a-derivation) already uses for the payload
itself. No `programs.sapience.*` Nix option is added for it.

### The work/personal classifier is off

The client's `is_personal()` check makes one model call per not-yet-extracted session, asking
whether the content reads as personal rather than work-related, and drops a session it judges
personal before any chunk call is made against it.

On this machine that filter is not worth its cost. Across the whole measured extraction series
over this machine's four captured folders (`nvim`, `dotfiles`, `app`, `abood`), it fired exactly
once — one skipped session in the entire series — while accounting for roughly the first 20
minutes of a measured 29-minute pass, the majority of every run's wall clock on the metered
`anthropic` backend. See [Cost shape](#cost-shape) for the full measurement.

Redaction is unaffected either way: `sapience_redact.py` runs unconditionally on every chunk
regardless of this setting, so turning the classifier off does not weaken redaction — it only
stops a work/personal filter from running *before* the already-unconditional redaction step.
The privacy cost is narrow and named: ordinary personal prose in a ticked folder is no longer
filtered out before the provider call, though it is still redacted the same way work content is.

`programs.sapience.sessionClassifier = false` is the default here, exporting `NO_CLASSIFY=1` at
every client invocation site. Adding a captured folder with a materially different
work/personal content profile — one where personal and work sessions are genuinely mixed,
unlike this machine's four — is the trigger to revisit this default.

### One bootstrap at a time, and never during a switch

Two separate hazards, both found by running this for real.

`sapience-bootstrap` takes a dedicated `.bootstrap.lock`, deliberately **not** the vendor's
shared `.run.lock`, so the only thing that can turn a bootstrap away is another bootstrap. A
running sync unit never blocks it: bootstrap stops that sync instead and takes precedence, which
loses no work because the vendor leaves its files un-marked for the next run. It then holds
`.run.lock` for the extraction alone, so another run starting mid-extraction is skipped by the
vendor's own guard rather than competing; if that lock cannot be had it continues anyway, since
being slower beats refusing a run you asked for.

There is no cooldown and no stale-lock state to clear. `flock` holds nothing on disk — the lock
lives only as long as some process holds the open file descriptor — so an interrupted, crashed
or killed bootstrap frees it the instant the process goes, and the next run starts immediately.

Separately, `sapience-sync.service` is marked `X-SwitchMethod = "keep-old"`. Without it
`sd-switch` restarts the unit on every activation, which kills an in-flight extraction *and*
blocks `home-manager switch` until the replacement finishes. A changed definition is picked up
by the next run instead.

### The token never enters the Nix store

Every client falls back to `~/.sapience/config.json` when `SAPIENCE_TOKEN` is unset, so the
wrappers and the sync unit pass no token at all. The `~/.claude.json` entry gets one, read at
activation time from that mode-600 file, purely so `sapience status` can report matching
fingerprints across surfaces. The `tokenFile` option exists for a non-interactive bootstrap and
must point outside the store — a store path would be world-readable. `home.nix` sets it as a
quoted string (`tokenFile = "/run/secrets/sapience_token";`) rather than an unquoted Nix path
literal, because the latter would make the evaluator copy the secret into the world-readable
store, or fail evaluation outright on a fresh machine before the secret exists.

### The token is validated, not just stored

`config.json` is mutable state: bootstrap, the vendor client and the web onboarding all write
it, and every consumer reads `.token` verbatim. A field holding the private link instead of its
`token=` value therefore breaks every surface at once — the sync, and Claude Code's MCP tools via
the per-project registration writer's copy — while the server's answers name neither cause (401
on `/v1/stats`; 403 `an invite code is needed to build a new Sapience` on `/ingest-kos`).

So the shape is checked rather than assumed, in two places. Bootstrap normalises a paste,
refuses anything that is not `[A-Za-z0-9_-]{8,}`, and confirms the token against `/v1/stats`
before writing. A `sapienceTokenRepair` activation entry heals an already-stored link, so the
per-project registration writer (installed by the sapience extension, invoked by the durable
`SessionStart` hook below) always reads a repaired value. A value that is neither token-shaped
nor repairable is reported with the remedy rather than silently kept.

### Why the hooks live in the repo

`home.activation.claudeSettings` treats `hooks` and `permissions` as enforced keys, resetting
them from `config/claude/settings.json` on every switch, so anything written into the live file
outside that source is reverted on the next switch. That is exactly why the five Sapience hooks
and seven `mcp__sapience__*` grants do NOT live in this file: they live in the sapience
extension's `settings-fragment.json` (`agent-system/extensions/sapience/` in the nvim
repository), merged into each loaded repository's own `.claude/settings.local.json` — a
per-repository merge target the enforced-key mechanism above never touches, since it governs
only this repository's own live `~/.claude/settings.json`.

The ONE Sapience entry that does live in `config/claude/settings.json` is a `SessionStart` hook
invoking `$HOME/.claude/hooks/sapience-mcp-register-project.sh` — installed by the sapience
extension's own installer, not by home-manager. It runs in every Claude Code session, in every
directory, including one with no repository `.claude/` deploy at all, and is bidirectional: it
registers `.projects[<abs path>].mcpServers.sapience` in `~/.claude.json` when the current
repository's sapience extension is active, and removes that entry when it is not. Nothing else
can retract a per-project entry on unload, because the settings-merge engine governs only
in-tree merge targets, never `~/.claude.json`. That retraction property is exactly why this one
entry has to be durable across every switch: the `hooks` key is enforced, so this repository's
copy of the entry is what makes it survive rather than dying on the next `home-manager switch`.
The `2>/dev/null || echo '{}'` tail makes the entry inert if the hook script or its writer
(`$HOME/.claude/scripts/setup-sapience-mcp.sh`) is absent.

`statusLine` is deliberately not wired to Sapience: that slot belongs to
`hooks/statusline-push.sh`, and composing them would mean editing the agent-system source store
rather than the deployed artifact. Append `python3 ~/.sapience/mcp.py --statusline` output to
that script there if you want the segment. `sapience_cli.py`'s own `hook session` and `hook
stop` subcommands are deliberately not wired anywhere, because each would duplicate one of the
extension's `mcp.py`-backed hooks and print a second line per turn.

### The three layers that keep machine-wide hooks out of settings.json

Three independent mechanisms work together to keep `~/.claude/settings.json` free of the
vendor's own machine-wide hooks, each with a distinct job:

1. **`~/.sapience/config.json`'s `"hooks": false`** stops `~/.sapience/sapience_upkeep.py`'s
   `wire_hooks()` from ever writing its three machine-wide hooks (`SessionStart
   --briefing-text`, `SessionEnd --receipt`, `Stop --effect-line`, all invoking
   `~/.sapience/mcp.py`) into `~/.claude/settings.json` on its daily auto-update, and also stops
   `cli_auto_on_plan`'s auto-on probe. `modules/home/services/sapience.nix`'s
   `sapienceBootstrap` defaults this key to `false` at both the first-run mint and the
   re-bootstrap merge, using an explicit null test rather than jq's `//` (which would return its
   right-hand side for an explicit `false` just as it does for an absent key, silently resetting
   a deliberate opt-out back to `true`). The semantics are default-not-force: an explicit value
   of either polarity, once set, is preserved across every re-bootstrap. This is prevention, not
   cleanup — it stops the write from ever happening.
2. **`home.activation.claudeSettings`'s enforced `hooks` key** (`modules/home/core/dotfiles.nix`)
   reverts anything that slips through anyway, by resetting `~/.claude/settings.json`'s `hooks`
   key from this repository's own `config/claude/settings.json` on every switch. This is a
   backstop, not a preventative: it only fires at the *next* `home-manager switch`, so an
   injection written between two switches is live until then.
3. **`sapienceHooksGuard`**, a `home.activation` entry in `sapience.nix` that runs
   `scripts/check-sapience-hooks.sh` against the live, pre-merge `~/.claude/settings.json` and
   reports (loudly, non-fatally) any entry matching the vendor's injection signature. It is
   declared `entryBefore [ "claudeSettings" ]`, deliberately ordered ahead of the enforced-key
   merge above: ordered after it, the guard would always read a file `claudeSettings` had
   already cleaned and could never observe an injection. Non-fatal because aborting activation
   at this point would also prevent `claudeSettings` from stripping the entries it just
   reported, turning a self-healing switch into a manual repair; the hard-failing exit lives only
   in the standalone invocation below.

**What `"hooks": false` does NOT do**: it has no effect on the per-repository hooks the sapience
extension merges into a loaded repository's own `.claude/settings.local.json`
(`settings-fragment.json` in `agent-system/extensions/sapience/`, nvim repository). Those entries
invoke the same `~/.sapience/mcp.py --briefing-text` / `--receipt` / `--effect-line` entry points
and `sapience_cli.py`'s `hook`/`answer` dispatcher, but each checks only `SAPIENCE_TOKEN`
presence, `folder_allowed(cwd)`, and per-session state — never `~/.sapience/config.json`'s
`hooks` key. Only the vendor updater's own machine-wide write and the CLI auto-on probe consult
that key; the per-repository design this document describes elsewhere is unaffected by the
opt-out.

**Standalone check**: `bash scripts/check-sapience-hooks.sh` inspects the live
`~/.claude/settings.json` by hand and exits `1` (naming every offending entry) if the vendor's
injection signature is present, `0` otherwise — the same script `sapienceHooksGuard` runs
non-fatally at every activation.

## Module options

`programs.sapience`:

| Option | Default | Set here | Purpose |
|--------|---------|----------|---------|
| `enable` | `false` | `true` | CLI, sync unit, payload seed |
| `backend` | `"ollama"` | `"anthropic"` | `relay`, `anthropic`, `openai`, `ollama` |
| `model` | `""` | `"claude-haiku-4-5"` | `--model`; empty keeps the client's per-backend default |
| `host` | `"https://app.spnc.ai"` | default | API host, also the payload source |
| `apiKeyFile` | `""` | `/run/secrets/anthropic_api_key` | Provider key for `anthropic`/`openai`; no role under `ollama` |
| `tokenFile` | `null` | `/run/secrets/sapience_token` | Path outside the store for non-interactive bootstrap |
| `backgroundSync` | `false` | default | Install the timer at all; off means on-request only |
| `syncInterval` | `"hourly"` | default | `OnCalendar`, only when `backgroundSync` is true |
| `memoryFiles` | `false` | default | See [above](#memory-file-ingestion-is-off) |
| `sessionClassifier` | `false` | default | See [above](#the-workpersonal-classifier-is-off) |
| `sourceDirs` | `[ ]` | the source store | `adddir` targets; see [above](#the-source-store-goes-in-by-name) |
| `sourceDirInclude` | `"md"` | default | Extensions passed to `adddir --include` |
| `desktopEntry` | `true` | default | The three GNOME launchers; see [below](#opening-it-from-the-desktop) |
| `terminal` | wezterm argv | default | `class: argv` prefix each terminal launcher puts in front of its command |
| `webAppCommand` | brave `--app=` argv | default | Opens `host` as an app window; carries no token |

Not a `programs.sapience.*` option, so outside the table above: `users.users.<name>.linger`
(default `null`, set here to `true` in `modules/system/users.nix`). It is the declarative
equivalent of `loginctl enable-linger`, and it is what lets `backgroundSync`'s
`sapience-sync.timer` fire with no login session open once `backgroundSync` is turned on.

`services.ollamaModels`:

| Option | Default | Set here | Purpose |
|--------|---------|----------|---------|
| `enable` | `false` | `true` | Local server plus the model loader |
| `load` | `[ "llama3.1" ]` | `[ ]` | Models to pull; cloud models need none |
| `pullTimeoutSec` | `3600` | default | Ceiling for a cold multi-gigabyte pull |

Setting `backend = "ollama"` without `services.ollamaModels.enable` emits a build warning rather
than an assertion, so a missing inference server never blocks an unrelated rebuild. Selecting an
API backend with no `apiKeyFile` warns the same way.

## Inspection recipes

```bash
# Is the whole chain healthy?
systemctl --user show sapience-sync.service -p ConditionResult -p Result

# Pre-bootstrap, the expected answer is ConditionResult=no with Result=success:
# condition-failed, so the unit never latches a false success and recovers once
# config.json appears.

# Is the provider key in place? (The key itself is never printed.)
test -r /run/secrets/anthropic_api_key && echo "secret readable"
jq -r '{api_key_env, api_key_set: (.api_key // "" | length > 0)}' ~/.sapience/config.json

# Confirm nothing is running locally: both should be empty or zero.
ollama ps
journalctl --user -u ollama --since -1h | grep -cE 'slot[[:space:]]+release:|llama_model_loader'

# What a run actually did.
journalctl --user -u sapience-sync --since -1h --no-pager

# Is the payload seeded, and is the MCP server registered for THIS repository?
ls ~/.sapience/
jq --arg p "$PWD" '.projects[$p].mcpServers.sapience' ~/.claude.json

# The entry above appears only once a Claude Code session has started in a repository whose
# sapience extension is active -- it is written by a SessionStart hook, not by activation.

# Does the token open the account? 200 with a JSON body is healthy; 401 means the
# stored value is not a token the server knows.
curl -sS -o /dev/null -w '%{http_code}\n' \
  "https://app.spnc.ai/v1/stats?token=$(jq -r .token ~/.sapience/config.json)"

# Do all surfaces agree? The fingerprints must match; a token is never printed.
sapience status

# What did the last sync actually read?
sapience coverage
journalctl --user -u sapience-sync -n 50
```

## Known gaps

**The installed client carries no repo-link resolver.** Nothing in the seeded payload references
`project.json`, a project cid, or a `people`/`projects` endpoint. That is not a packaging choice
made here: the module pins no version and no hash for the payload, seeding each file only when it
is absent, and `sapience_upkeep.py`'s daily `auto_update()` refreshes whichever files the server
serves by comparing a per-file sha256 against `GET /v1/client/version`. The client lags only
because the deployed host does not yet serve the resolver, and whatever capability arrives there
reaches this machine automatically the next time it self-updates, with no packaging change here.
The underlying capability already exists today independent of the vendor CLI, in the extension's
own shell layer — this gap is specific to the vendor client payload, not to repo-link support as
a whole.

**Most sessions here will be skipped, by two separate filters.** Expect coverage well below the
session counts the folder picker shows.

The first is overridable. A transcript must have at least two distinct substantive human turns,
a predicate that exists to drop "benchmark loops, agent runs, probes"; `sapience coverage`
reports these as `skipped (headless/agent)`. Widen one run with `sapience sync
--include-agents`. The sync unit would need `SAPIENCE_INCLUDE_HEADLESS=1` in its environment,
which is deliberately not an option here: agent transcripts are long and repetitive, and would
dominate both the run's chunk budget and the vault.

The second is not overridable at all. `source_skip()` in `upload.py` classifies each transcript
as `subagent` or `harness-started` from its opening turns and those are never read — the run
logs them as `skipped (subagent / harness-started transcripts) ... thread mechanics; never
read`, and the message states outright that `SAPIENCE_INCLUDE_HEADLESS=1` does not override it.
Verdicts are cached in `~/.sapience/source_rules.json`. Given how much work here runs through
orchestrated dispatch, this filter removes more than the first one does: 1013 of 1295
transcripts on disk, against 203 eligible.

**One deny-list gap worth knowing.** `~/Documents/Personal/...` is correctly refused, because
`personal` is on the vendor's denied-names list. `~/Documents/Employment/Applications` is not:
neither word is on that list, and `Applications` is only denied as a top-level folder. Both
carry `.claude/` trees, so untick that one in the folder picker.

**The timer, when enabled, carries no `Requires` on its service**, deliberately. The sibling
timer modules in this repo carry `Requires = [ "<name>.service" ]`, which stop-propagates:
stopping the service would also deactivate the timer and silently end background learning. This
module's timer omits it, because the service does get stopped in normal use — `sapience-bootstrap`
stops it to claim the run. A timer activates its same-named service by default, so the
dependency buys nothing.

**The unit run skips the per-run keep prompt.** `--sync` is non-interactive by design, so
staging is all-or-nothing until you run `sapience review`.

**A run is capped at 50 chunks.** `MAX_CHUNKS` defaults to 50, so a first pass over a large
backlog covers only part of it and the rest waits for later runs; files are left un-marked, so
nothing is lost. `sapience backfill 365` raises the cap for one wide pass.

## Rollback

The two modules are independent and revert separately.

```nix
programs.sapience.enable = false;      # removes CLI, units, activation entries
services.ollamaModels.enable = false;  # removes the server and the model loader
```

Disabling `programs.sapience` leaves things behind on purpose, since none are Nix-managed state:
`~/.sapience/` (payload, token, provider key, folder choices, review queue) and any per-project
`.projects[<path>].mcpServers.sapience` entries already written into `~/.claude.json`. Remove
them by hand if you want them gone:

```bash
rm -rf ~/.sapience
jq 'del(.projects[].mcpServers.sapience)' ~/.claude.json > /tmp/cj && mv /tmp/cj ~/.claude.json
```

Revoke the Anthropic key at the provider as well; removing `~/.sapience/config.json` deletes
this machine's copy but not the key itself. `ollama rm llama3.1` reclaims 4.9 GB if no other
consumer wants that model.

The five hooks and seven tool grants go away by unloading the sapience extension from a
repository's own `.claude-extensions.json`, not by editing anything in this repository — they
never lived here. The one Sapience entry that does live here, the registration `SessionStart`
hook, is removed with
`bash agent-system/extensions/sapience/scripts/install-sapience-mcp-session-hook.sh --remove`
(run from the nvim repository) followed by deleting that hook entry from
`config/claude/settings.json`; because `hooks` is an enforced key, leaving the entry in this
file's source while removing it live would simply have the next switch put it back. The hosted
vault is untouched by any of this — `sapience reset` clears local state only.
