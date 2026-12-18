# sapience-dev - launch the Sapience App checkout under development, in the browser.
#
# Wraps the app repository's own `scripts/dev.sh` rather than reimplementing it: that script
# already boots brain_server.py on a throwaway DATA_DIR, seeds the synthetic "Riva" fixture
# brain, rebuilds web/ whenever a declared input has changed since the last successful build,
# waits on /healthz and prints the ready URL. This wrapper
# supplies the two things dev.sh cannot find on this machine -- an engine and the Anthropic key
# -- and then hands over to it unmodified, so the repository stays the source of the dev path.
#
# The engine. brain_server.py spawns its retrieval engine as `sapience-api`, which upstream is
# an entry point of the gitignored sapience-*.whl ("never commit IP", app README). No wheel is
# present here and none can be built: wheel-build/build.sh packages five modules the local
# engine checkout does not carry (anthropic_memory_handler, brain_router, brain_router_v2_test,
# cross_encoder_rerank, verify). What IS present is the engine's own source, read live from
# ~/Projects/Sapience/sf1-engine/mcp-ko-server/src/engram through sf1-engine-python
# (packages/sf1-engine-python.nix), where `python -I -m engram.api` is importable and serves the
# same REST surface brain_server proxies to. So this wrapper provisions
# <checkout>/.venv/bin/sapience-api as a two-line shim onto that interpreter.
#
# Why that exact path, and not ENGINE_BIN: dev.sh assigns `ENGINE_BIN="$VENV/bin/sapience-api"`
# itself, overriding any inherited value, and installs a wheel into the venv whenever that file
# is not already executable. Writing the shim there satisfies the executable test, so the wheel
# branch is skipped and dev.sh's own export lands on the shim. .venv/ is gitignored, so this
# leaves no tracked change in the app repository.
#
# Engine-version gap, by construction. The hosted engine is 6.3.0 (wheel-build/README.md); the
# local engram source is 5.6.0, so two routes brain_server proxies -- /v1/recent and
# /v1/network/inbox -- answer 404 and the Home panel degrades rather than breaking. Closing that
# needs a newer mcp-ko-server than this machine holds.
#
# The Anthropic key is read at run time from the sops-nix secret (modules/system/secrets.nix)
# into this one process's environment, so it reaches neither the Nix store, argv, nor shell
# history. Unlike sf1-dev this is a warning, not a hard error: only ask and extraction need the
# key, and every other surface (map, briefing, notes, projects, sharing) works without one.
#
# DEV_FLAGS defaults to all here, so every feature flag whose code-level default excludes the
# fixture token is on and those surfaces are reachable without typing the flag each launch.
# dev.sh itself keeps the opt-in default (plain `bash scripts/dev.sh` leaves all of them unset),
# which is what makes the flags-off path provable and what a fresh clone gets; defaulting it on
# is this machine's preference, not the repository's. DEV_FLAGS=off turns the flags back off --
# dev.sh tests for exactly "all", so any other value reads as off.
#
# Overrides (all optional):
#   SAPIENCE_APP_CHECKOUT  the sapience-app checkout  (default ~/Projects/Sapience/sapience-app)
#   SAPIENCE_APP_KEY_FILE  the Anthropic key file     (default /run/secrets/anthropic_api_key)
#   SAPIENCE_DEV_NO_OPEN=1 print the ready URL only, do not launch a browser
#
# Launching the browser. dev.sh's own last act before `wait` is
# `command -v open >/dev/null && open "$URL"`, which is a macOS call: on this machine there is
# no `open`, the test fails, and the launch is silently skipped -- the script simply sits on the
# server in the foreground having printed the URL. Rather than patch the repository's script,
# this wrapper races a bounded poller against it in the background: the poller waits for the
# same /healthz the script waits on, then hands the identical URL to xdg-open. The port is
# probed BEFORE the poller starts because dev.sh refuses to double-start on a busy port and
# exits 1 -- without that probe the poller would see the OTHER server's healthz and open a
# browser onto it. The poller is skipped under DEV_UPSTREAM too: on that path the printed
# fixture-riva token is not the one that opens a real brain, so the URL is yours to assemble.
#
# Passed straight through to scripts/dev.sh, which documents them:
#   DEV_FLAGS=off   leave every feature flag unset (default here is all; see above)
#   PORT=9000       serve on another port (default 8123)
#   KEEP=1          reuse <checkout>/.dev-data between runs instead of a fresh mktemp DATA_DIR.
#                   Note .dev-data is NOT gitignored in the app repository, so this leaves an
#                   untracked directory behind.
#   DEV_UPSTREAM=https://app.spnc.ai
#                   real-brain mode: forward /v1/* to the hosted brain instead of a local
#                   engine, then open with your real brain token. The shim below is unused on
#                   this path.
#
# Note: sf1-engine-python's engram symlink binds to its own default checkout
# (~/Projects/Sapience/sf1-engine) as a build-time input, independently of
# SAPIENCE_APP_CHECKOUT, which is read here at run time. Moving the engine checkout needs a
# rebuild of sf1-engine-python; editing a file inside it needs only a relaunch.
{
  writeShellApplication,
  coreutils,
  curl,
  findutils,
  nodejs_22,
  python3,
  sf1-engine-python,
  xdg-utils,
}:

writeShellApplication {
  name = "sapience-dev";
  runtimeInputs = [
    # dev.sh polls /healthz with curl, seeds the fixture with a bare `python3`, and builds web/
    # with npm when a declared input is newer than the last successful build's stamp. That
    # staleness test shells out to `find`, and the surrounding script to touch/mktemp/tail, so
    # findutils and coreutils are declared rather than inherited: writeShellApplication only
    # PREPENDS runtimeInputs to $PATH, so a launch from a context with a minimal PATH (a .desktop
    # entry, a systemd unit, cron) would otherwise lose them. A missing `find` fails silently in
    # the wrong direction -- the test is `-n "$(find ... 2>/dev/null)"`, so no output reads as
    # "not stale" and web/ would never rebuild after the first successful build.
    coreutils
    curl
    findutils
    nodejs_22
    python3
    # The browser launch below; dev.sh's own `open` call is macOS-only and no-ops here.
    xdg-utils
  ];
  text = ''
    checkout="''${SAPIENCE_APP_CHECKOUT:-$HOME/Projects/Sapience/sapience-app}"
    keyfile="''${SAPIENCE_APP_KEY_FILE:-/run/secrets/anthropic_api_key}"
    dev="$checkout/scripts/dev.sh"

    if [ ! -f "$dev" ]; then
      echo "sapience-dev: no dev launcher at $dev (set SAPIENCE_APP_CHECKOUT)" >&2
      exit 1
    fi

    # The engine shim, and the interpreter dev.sh runs brain_server.py with. Both are
    # idempotent: a real venv already holding python3 keeps it, and the shim is rewritten each
    # launch so a store-path change after a rebuild is picked up.
    venvbin="$checkout/.venv/bin"
    mkdir -p "$venvbin"
    if [ ! -e "$venvbin/python3" ]; then
      ln -s "${python3}/bin/python3" "$venvbin/python3"
    fi
    printf '#!/bin/sh\nexec "%s/bin/python" -m engram.api "$@"\n' \
      "${sf1-engine-python}" > "$venvbin/sapience-api"
    chmod +x "$venvbin/sapience-api"

    # Default this machine's launches to flags-on; an explicit value wins (DEV_FLAGS=off).
    export DEV_FLAGS="''${DEV_FLAGS:-all}"

    if [ -r "$keyfile" ]; then
      ANTHROPIC_API_KEY="$(< "$keyfile")"
      export ANTHROPIC_API_KEY
    else
      echo "sapience-dev: cannot read the key file $keyfile (set SAPIENCE_APP_KEY_FILE);" >&2
      echo "  ask and extraction will be unavailable, every other surface still works" >&2
    fi

    # The browser launch dev.sh cannot perform here (see the header). Bounded at ~5 minutes
    # because a cold web/ rebuild runs before the server is started and can be slow; every exit
    # is quiet, since failing to open a browser must never fail the launch itself.
    port="''${PORT:-8123}"
    url="http://127.0.0.1:$port/?token=fixture-riva"
    if [ -z "''${DEV_UPSTREAM:-}" ] && [ -z "''${SAPIENCE_DEV_NO_OPEN:-}" ] &&
       ! curl -s -m 1 -o /dev/null "http://127.0.0.1:$port/healthz"; then
      (
        for _ in $(seq 1 600); do
          if curl -s -m 1 -o /dev/null "http://127.0.0.1:$port/healthz"; then
            xdg-open "$url" >/dev/null 2>&1 || true
            exit 0
          fi
          sleep 0.5
        done
      ) &
    fi

    exec bash "$dev" "$@"
  '';
}
