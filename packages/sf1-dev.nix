# sf1-dev - launch the SF-1 checkout under development, with the task engine on.
#
# Wraps a mutable checkout rather than a store copy: the SF-1 launcher runs its TypeScript
# straight from source, so whatever branch is checked out is what runs, with no rebuild after a
# commit. Distinct from the installed `sf1` (packages/sapience-flake), which this must not shadow.
#
# The Anthropic key is read at run time from the sops-nix secret (modules/system/secrets.nix)
# into this one process's environment, so it reaches neither the Nix store, argv, nor shell
# history. bun comes from the OpenCode pin the launcher resolves itself (SF1_OPENCODE_ROOT,
# default ~/coretx-worktrees/sf1-opencode), which stays outside Nix. The engine Python is
# SF1_ENGINE_PY below, from sf1-engine-python (packages/sf1-engine-python.nix) -- the launcher's
# own OpenCode-pinned default, ~/coretx-worktrees/sf1-opencode/lab/venv/bin/python, stays
# incomplete by design (it has no engram installed), so without this export the picker and the
# archive writer fail on `from engram import server` even when `sf1-dev doctor`'s own lines read
# `ok`.
#
# Overrides (all optional):
#   SF1_DEV_CHECKOUT   the sf1-engine checkout   (default ~/Projects/Sapience/sf1-engine)
#   SF1_DEV_KEY_FILE   the Anthropic key file    (default /run/secrets/anthropic_api_key)
#   SF1_TASK_WORKFLOW, SF1_WORK_TO_CC, SF1_SHADOW, SF1_PICKER, SF1_ENGINE_PY,
#   SF1_LOCAL_STORE_URL, SF1_LOCAL_INDEX, SF1_BRIEF, SF1_ROOM, SF1_ROOM_ME, SF1_ROOM_NO_NOTIFY,
#   SF1_MODEL, SF1_MAIN_ROLL_CHARS, SF1_CONFIRM, SF1_FOOTER
#     an explicit value wins
#
# SF1_CONFIRM and SF1_FOOTER default to off to keep the TUI's bottom area down to OpenCode's own
# context/cost row. SF1_CONFIRM=off drops the "memory: Save to memory? ... alt+y save · alt+n
# dismiss" cards (opencode-plugin/src/confirm.ts); SF1_FOOTER=off hides the healthy SF-1 status
# line (project, /sources hint, memory budget) and the "Sapience ▸ recalled · written" receipt
# (src/footer.ts). Fault text (unwritten turns, a stopped main link, a held budget, a DEGRADED or
# UNKNOWN receipt) still shows. Set either to on to bring it back.
#
# SF1_MAIN_ROLL_CHARS defaults to 20000000 (the launcher's own default is 1500000). The launcher
# rolls the main conversation over to a NEW session, seeded with a short handover, once its stored
# data passes this size (opencode-plugin/src/mainsession.ts rollDue). The count is the raw message
# data including tool output, so a working session passed 1.5M after about 30 messages and every
# few launches started over. 20M leaves the 400-message limit (SF1_MAIN_ROLL_MESSAGES) as the
# usual trigger; OpenCode compacts a long session's context on its own either way.
#
# SF1_MODEL defaults to opus-5.5: the launcher's main route is matrix > SF1_MODEL > --model > its own
# default (Sonnet 5.5), and on every start it switches the reopened session to that route
# (opencode-plugin/src/continueswitch.ts), so a model picked inside a session was lost at the next
# launch. Pinning the standing model here keeps Opus 5.5. The pin outranks `--model`, so a single
# launch on another model is `SF1_MODEL=sonnet-5.5 sf1-dev`.
#
# SF1_ROOM defaults to on here, which makes sf1-v2/bin/sf1.ts's roomScript() add the launcher's
# opt-in `room` bridge server (room_read, and a two-step confirm-code room_post) to the agent's
# tool set. SF1_ROOM_ME defaults to benjamin, which is what makes that bridge's agent-facing text
# say Benjamin rather than the engine's own `oliver` default; SF1_ROOM_NAME is deliberately left
# unset, since the client derives the display name from SF1_ROOM_ME when it is unset.
# SF1_ROOM_NO_NOTIFY defaults to 1 because the client's notification path targets macOS.
# SF1_ROOM=off turns the room tools back off.
#
# SF1_LOCAL_STORE_URL defaults to off: the vendored engram 5.6.0 has no /v1/changes route, which
# the SF-1 index builds from, so a local KO store here can answer but never be indexed, and the
# launcher would report MEMORY DEGRADED. Off is a supported mode (the health check reads it as
# "SF-1 store only"). Set it to a store's URL to turn the local store back on.
#
# SF1_LOCAL_INDEX defaults to off independently of SF1_LOCAL_STORE_URL: the index server's spawn
# gate (sf1-v2/sapience-mcp/local_index.py's disabled()) reads only this variable, and the MCP
# memory-search path (sapience_pick.py) calls ensure_started() on it directly, bypassing
# bin/sf1.ts's daily-profile-only startLocalIndex() helper. Leaving it unset would fall through to
# that gate's own "on" default and spawn a server that polls a store that is off. Set it to "on"
# to restore the index.
#
# SF1_BRIEF defaults to off so the morning brief adds nothing to the launcher output or the TUI
# footer area, and no detached curator-model call is made to build it. SF1_BRIEF=on restores it.
#
# SF1_WORK_TO_CC, SF1_SHADOW and SF1_PICKER default to off here because the launcher's daily
# profile turns them on, and a Claude Code worker started that way would inherit the API key.
#
# Note: SF1_ENGINE_PY's default below binds to sf1-engine-python's own default checkout
# (~/Projects/Sapience/sf1-engine), not to whatever SF1_DEV_CHECKOUT is set to at run time --
# the engram symlink's target is a Nix build-time input (packages/sf1-engine-python.nix), while
# SF1_DEV_CHECKOUT is a shell-level override read here at run time. Pointing both at a moved
# checkout needs a rebuild of sf1-engine-python, now the only route to repoint the engine
# environment.
{
  writeShellApplication,
  nodejs_24,
  git,
  python3,
  sf1-engine-python,
}:

writeShellApplication {
  name = "sf1-dev";
  runtimeInputs = [
    nodejs_24
    git
    # The launcher's morning-brief build falls back to `python3` on PATH when
    # /usr/bin/python3 is absent (sf1-engine commit 6c5ccfcc), which NixOS never has.
    python3
  ];
  text = ''
    checkout="''${SF1_DEV_CHECKOUT:-$HOME/Projects/Sapience/sf1-engine}"
    keyfile="''${SF1_DEV_KEY_FILE:-/run/secrets/anthropic_api_key}"
    launcher="$checkout/sf1-v2/bin/sf1"

    if [ ! -f "$launcher" ]; then
      echo "sf1-dev: no SF-1 launcher at $launcher (set SF1_DEV_CHECKOUT)" >&2
      exit 1
    fi
    if [ ! -r "$keyfile" ]; then
      echo "sf1-dev: cannot read the key file $keyfile (set SF1_DEV_KEY_FILE)" >&2
      exit 1
    fi

    ANTHROPIC_API_KEY="$(< "$keyfile")"
    export ANTHROPIC_API_KEY
    export SF1_PROVIDER=anthropic
    export SF1_TASK_WORKFLOW="''${SF1_TASK_WORKFLOW:-on}"
    export SF1_WORK_TO_CC="''${SF1_WORK_TO_CC:-off}"
    export SF1_SHADOW="''${SF1_SHADOW:-off}"
    export SF1_PICKER="''${SF1_PICKER:-off}"
    export SF1_LOCAL_STORE_URL="''${SF1_LOCAL_STORE_URL:-off}"
    export SF1_LOCAL_INDEX="''${SF1_LOCAL_INDEX:-off}"
    export SF1_BRIEF="''${SF1_BRIEF:-off}"
    export SF1_ROOM="''${SF1_ROOM:-on}"
    export SF1_ROOM_ME="''${SF1_ROOM_ME:-benjamin}"
    export SF1_ROOM_NO_NOTIFY="''${SF1_ROOM_NO_NOTIFY:-1}"
    export SF1_MODEL="''${SF1_MODEL:-opus-5.5}"
    export SF1_MAIN_ROLL_CHARS="''${SF1_MAIN_ROLL_CHARS:-20000000}"
    export SF1_CONFIRM="''${SF1_CONFIRM:-off}"
    export SF1_FOOTER="''${SF1_FOOTER:-off}"
    export SF1_ENGINE_PY="''${SF1_ENGINE_PY:-${sf1-engine-python}/bin/python}"

    exec bash "$launcher" "$@"
  '';
}
