# The SF-1 launcher, built once and instantiated per line (overlays/unstable-packages.nix):
#
#   sf1      the RELEASE line, from the `main` worktree
#   sf1-dev  the DEV line, from the `integration/work` checkout
#
# Both wrap a mutable checkout rather than a store copy, because the launcher runs its TypeScript
# straight from source: whatever branch that tree is on is what runs, with no rebuild after a
# commit. Packaging the engine itself would freeze it and defeat the point.
#
# ## Why one builder rather than a file per line
#
# The two instances differ only in a checkout path, two state paths and a handful of
# line-specific switches. Everything else -- the key read, the provider pin, the engine python,
# the launcher existence check -- is identical, and a second copy of it is exactly the drift a
# shared builder prevents. The per-line values are REQUIRED arguments with no defaults, so a new
# instance cannot silently inherit another line's state directories.
#
# ## The state separation, which is load-bearing
#
# `sf1-v2/bin/sf1.ts`'s `paths()` derives `confDir` from SF1_HOME (default ~/.sf1) and the session
# store from SF1_STORE (default ~/.sapience/lab/sf1-daily), and `writeConfig` rewrites
# `$SF1_HOME/opencode/opencode.jsonc` on EVERY launch, not just on `install`. Two lines sharing
# one SF1_HOME means whichever launched last owns the provider block and the model route for
# both, which surfaces later as a model or route that changes for no visible reason. Each
# instance therefore gets its own SF1_HOME and its own SF1_STORE, exported unconditionally rather
# than left to the launcher's defaults. Both variables are honoured on `main` as well as on
# `integration/work` (checked against both trees' own `paths()`), so the separation holds on
# either line.
#
# ## The Anthropic key
#
# Read at run time from the sops-nix secret (modules/system/secrets.nix) into this one process's
# environment, so it reaches neither the Nix store, argv, nor shell history. `readKey`'s anthropic
# branch reads ANTHROPIC_API_KEY from the ENVIRONMENT only and never a key file, so exporting it
# here -- rather than pointing SF1_KEY_FILE at the secret -- is the only route that works.
# Deliberately not exported from a shell profile: `claude` and the sf1-hub-ben runner that drives
# it would inherit it and leave the subscription for metered API billing.
#
# ## The headless modes
#
# An ordinary launch always starts OpenCode's TUI: SF-1 is an OpenCode plugin plus this
# launcher, and `sf1-v2/bin/sf1.ts` spawns `<entry> <project> --standalone` with inherited
# stdio. `--standalone` is OpenCode's own flag for a private server that lives and dies with
# that TUI, so passing it on the command line asks for what the launch already does -- it is
# not a way to opt out of the TUI, and there is no launcher flag that is.
#
# Both instances therefore carry two headless subcommands, each running ONE turn through
# OpenCode's `run` entry instead of the TUI:
#
#   gate-arm   the JSON event stream on stdout, for a timed measurement arm; stdin closed
#   headless   human-readable output, stdin passed through, and every remaining argument
#              forwarded to `run`, so --continue, --session, --agent, --file and --thinking
#              work (`--headless` and `--no-tui` are accepted spellings)
#
# Both are documented at their shared site below, next to the five things they compose.
#
# bun comes from the OpenCode pin the launcher resolves itself (SF1_OPENCODE_ROOT, default
# ~/coretx-worktrees/sf1-opencode), which stays outside Nix.
#
# ## The model pin, which is read from the checkout
#
# SF1_MODEL is `routeModels()`'s agent pin (`sf1-v2/bin/sf1.ts`), and every pin is checked
# against that tree's own catalogue, `sf1-v2/opencode-plugin/src/config.ts`'s MODELS. An alias
# absent from the catalogue is a RouteError and SF-1 does not start -- routing fails closed and
# never substitutes another model.
#
# A generation named here would therefore be a standing breakage waiting for a branch to move:
# the two lines sit on different branches, whose catalogues name different generations, and the
# release line follows `main` as it advances (services/sf1-release-update.nix). So this takes a
# model FAMILY (`modelFamily`, e.g. "opus") and resolves the concrete alias at launch from the
# catalogue of whatever is checked out -- the newest alias of that family, by version order.
# Switching a line's branch, or main advancing a generation, then needs no change here.
#
# Resolving to nothing is not an error: SF1_MODEL is left unset and the engine applies its own
# DEFAULT_MODEL, which is by construction an alias its own catalogue defines. The failure mode
# of a catalogue this parser cannot read is therefore the shipped default, not a dead launcher.
#
# ## Arguments
#
#   lineName     the binary name, and the word used in this instance's own error messages
#   checkout     the default sf1-engine checkout for this line
#   sf1Home      this line's SF1_HOME (config dir, worker dir, nightly log)
#   store        this line's SF1_STORE (session store)
#   envPrefix    the override-variable prefix: <PREFIX>_CHECKOUT and <PREFIX>_KEY_FILE
#   modelFamily  the model family this line's SF1_MODEL is resolved from at launch ("opus",
#                "sonnet", "haiku") -- see "The model pin, which is read from the checkout" above
#   extraEnv     line-specific `VAR = "default"` pairs, exported as ''${VAR:-default}; a variable
#                the line's own launcher does not know is simply ignored by it, so this carries
#                only the switches that line actually reads
{
  writeShellApplication,
  nodejs_24,
  git,
  python3,
  sf1-engine-python,
  lineName,
  checkout,
  sf1Home,
  store,
  envPrefix,
  modelFamily,
  extraEnv ? { },
}:

let
  # `export VAR="${VAR:-default}"`, one line per entry, so an explicit value in the caller's
  # environment always wins over the default pinned here.
  extraExports = builtins.concatStringsSep "\n" (
    builtins.attrValues (
      builtins.mapAttrs (name: default: ''export ${name}="''${${name}:-${default}}"'') extraEnv
    )
  );
in
writeShellApplication {
  name = lineName;
  runtimeInputs = [
    nodejs_24
    git
    # The launcher's morning-brief build falls back to `python3` on PATH when /usr/bin/python3 is
    # absent, which NixOS never has.
    python3
  ];
  text = ''
        checkout="''${${envPrefix}_CHECKOUT:-${checkout}}"
        keyfile="''${${envPrefix}_KEY_FILE:-/run/secrets/anthropic_api_key}"
        launcher="$checkout/sf1-v2/bin/sf1"

        if [ ! -f "$launcher" ]; then
          echo "${lineName}: no SF-1 launcher at $launcher (set ${envPrefix}_CHECKOUT)" >&2
          exit 1
        fi
        if [ ! -r "$keyfile" ]; then
          echo "${lineName}: cannot read the key file $keyfile (set ${envPrefix}_KEY_FILE)" >&2
          exit 1
        fi

        ANTHROPIC_API_KEY="$(< "$keyfile")"
        export ANTHROPIC_API_KEY
        export SF1_PROVIDER=anthropic

        # This line's own state, never shared with the other line -- see the header.
        export SF1_HOME="''${SF1_HOME:-${sf1Home}}"
        export SF1_STORE="''${SF1_STORE:-${store}}"

        export SF1_TASK_WORKFLOW="''${SF1_TASK_WORKFLOW:-on}"
        export SF1_SHADOW="''${SF1_SHADOW:-off}"
        export SF1_PICKER="''${SF1_PICKER:-off}"
        export SF1_LOCAL_STORE_URL="''${SF1_LOCAL_STORE_URL:-off}"
        export SF1_LOCAL_INDEX="''${SF1_LOCAL_INDEX:-off}"
        export SF1_BRIEF="''${SF1_BRIEF:-off}"
        # The newest `${modelFamily}-<version>` alias this checkout's own catalogue defines, by
        # version order. Unset when the file cannot be read or holds no such alias, which hands
        # the choice to the engine's own default rather than to a guess made here.
        #
        # The `|| true` is what makes that fallback reachable at all: this script runs under
        # errexit AND pipefail, so an unreadable catalogue fails the pipeline, fails the command
        # substitution, and kills the launcher before the empty-alias branch below is ever
        # looked at -- observed as a silent exit 2 against a checkout with no config.ts.
        if [ -z "''${SF1_MODEL:-}" ]; then
          sf1_catalogue="$checkout/sf1-v2/opencode-plugin/src/config.ts"
          sf1_alias="$(sed -nE 's/^[[:space:]]*"(${modelFamily}-[0-9.]+)": "anthropic\/claude-${modelFamily}-[0-9.]+".*/\1/p' "$sf1_catalogue" 2>/dev/null | sort -V | tail -1 || true)"
          if [ -n "$sf1_alias" ]; then
            export SF1_MODEL="$sf1_alias"
          else
            echo "${lineName}: no ${modelFamily}-* alias in $sf1_catalogue; using the engine's own default model" >&2
          fi
        else
          export SF1_MODEL
        fi
        export SF1_ENGINE_PY="''${SF1_ENGINE_PY:-${sf1-engine-python}/bin/python}"
    ${extraExports}

        # ------------------------------------------------------------------ headless modes
        #
        # `${lineName} gate-arm   [--model <slug>] [--] <prompt>`  JSON event stream, stdin closed
        # `${lineName} headless   [--model <slug>] [run flags] [--] <prompt>`  human-readable
        #
        # Both run ONE turn in the current directory. gate-arm writes OpenCode's JSON event
        # stream to stdout, which is what a timed measurement arm parses; every message the mode
        # emits itself goes to stderr, so stdout stays a pure event stream. headless is the same
        # launch with OpenCode's default rendering, stdin left attached (so a prompt can be
        # piped) and every remaining argument forwarded to `run` -- `--continue`, `--session`,
        # `--agent`, `--file`, `--thinking` among them.
        #
        # Why these are separate modes rather than a flag on the ordinary launch: the launcher's
        # own path spawns the TUI (`<entry> <project> --standalone`, inherited stdio, no event
        # stream). Headless is a DIFFERENT launch -- the `run` subcommand -- and the launcher
        # never composes it, which is why it bypasses `launchEnv()`/`writeConfig()` and reaches
        # none of the five things a model call needs. Composed here instead:
        #
        #   1. ANTHROPIC_API_KEY    exported above, from the sops secret
        #   2. SF1_PROVIDER         pinned to anthropic above, which is what makes `install`
        #                           below emit a providers.anthropic block at all
        #   3. OPENCODE_CONFIG_DIR  this line's own config dir, plus the config regenerated
        #                           under that provider -- an `install` left from an
        #                           openrouter-shaped run declares no anthropic provider and the
        #                           turn dies on whatever OpenCode's stored auth points at
        #                           (observed: a 402 against Ollama)
        #   4. SF1_AGENT_MODEL      the generated config's model is
        #                           `anthropic/{env:SF1_AGENT_MODEL}` and its own model table is
        #                           keyed by the Anthropic id form, so the slug's `anthropic/`
        #                           prefix is stripped and its dots become dashes, exactly as
        #                           the launcher's own anthropicId() does
        #   5. BUN_OPTIONS          the --standalone server is spawned WITHOUT --config and dies
        #                           on `Cannot find module 'react/jsx-dev-runtime'`, surfacing
        #                           only as "Standalone server exited before reporting readiness"
        #
        # The `run` subcommand takes no project or directory flag -- the project resolves from
        # the working directory -- so both modes are run from inside the project concerned.
        mode=""
        case "''${1:-}" in
          gate-arm) mode="gate-arm" ;;
          headless | --headless | --no-tui) mode="headless" ;;
        esac
        if [ -n "$mode" ]; then
          shift

          # The default is this line's own standing pin, not a slug hardcoded here: the pin is
          # an alias the line's catalogue defines (see the header), and a slug frozen in this
          # wrapper resolves against nothing on a line whose catalogue names another model
          # generation -- `provider.no-route`, before any model call.
          model="''${SF1_MODEL}"
          case "$model" in
            opus-* | sonnet-* | haiku-*) model="anthropic/claude-$model" ;;
          esac
          if [ "''${1:-}" = "--model" ]; then
            if [ -z "''${2:-}" ]; then
              echo "${lineName}: $mode --model needs a model slug" >&2
              exit 2
            fi
            model="$2"
            shift 2
          fi
          [ "''${1:-}" = "--" ] && shift
          if [ "$#" -eq 0 ]; then
            echo "${lineName}: $mode needs a prompt (${lineName} $mode [--model <slug>] <prompt>)" >&2
            exit 2
          fi

          root="''${SF1_OPENCODE_ROOT:-$HOME/coretx-worktrees/sf1-opencode}"
          bun="$root/tools/node_modules/.bin/bun"
          cli="$root/opencode/packages/cli"
          entry="$cli/src/index.ts"
          bunfig="$cli/bunfig.toml"
          for f in "$bun" "$entry" "$bunfig"; do
            if [ ! -e "$f" ]; then
              echo "${lineName}: $mode cannot find $f (set SF1_OPENCODE_ROOT)" >&2
              exit 1
            fi
          done

          case "$model" in
            */*)
              case "$model" in
                anthropic/*) ;;
                *)
                  echo "${lineName}: $mode pins the anthropic provider; $model names another" >&2
                  exit 2
                  ;;
              esac
              ;;
          esac
          SF1_AGENT_MODEL="$(printf '%s' "$model" | sed -E 's#^anthropic/##; s#\.#-#g')"
          # The id form the provider table is keyed by is always claude-*; anything else reached
          # this point as a bare non-Anthropic alias (no slash for the check above to catch) and
          # would no-route with a message naming only the id, not the alias that produced it.
          case "$SF1_AGENT_MODEL" in
            claude-*) ;;
            *)
              echo "${lineName}: $mode pins the anthropic provider; '$model' is not an Anthropic model (try --model anthropic/claude-opus-5.6)" >&2
              exit 2
              ;;
          esac
          export SF1_AGENT_MODEL
          export OPENCODE_CONFIG_DIR="$SF1_HOME/opencode"
          export OPENCODE_DISABLE_AUTOUPDATE=1

          # Regenerate this line's config through the launcher's own `install`, rather than
          # reimplementing writeConfig here, so the config can never drift from what an ordinary
          # launch of the same line writes. --no-workers AND SF1_NO_WORKER_INSTALL because
          # `install` otherwise runs `npm install` for the two worker adapters: a network round
          # trip these modes have no use for. Its output is informational, so it goes to stderr.
          if ! SF1_NO_WORKER_INSTALL=1 bash "$launcher" install --no-workers >&2; then
            echo "${lineName}: $mode could not regenerate $OPENCODE_CONFIG_DIR/opencode.jsonc" >&2
            exit 1
          fi

          export BUN_OPTIONS="--config=$bunfig''${BUN_OPTIONS:+ $BUN_OPTIONS}"

          # `--model` is sent the ANTHROPIC ID form, not the dotted catalogue slug. The two are
          # not interchangeable here: the generated config's provider table is keyed by the id
          # (`claude-opus-5-6`), and a CLI `--model` overrides the config's own
          # `anthropic/{env:SF1_AGENT_MODEL}` template outright -- so passing the dotted slug
          # resolves against nothing and the turn dies on `provider.no-route` before any model
          # call. Reusing $SF1_AGENT_MODEL rather than re-deriving keeps the flag and the
          # template's variable in lockstep by construction.
          echo "${lineName}: $mode in $PWD on anthropic/$SF1_AGENT_MODEL (checkout $checkout)" >&2
          if [ "$mode" = "gate-arm" ]; then
            exec "$bun" "--config=$bunfig" run "$entry" \
              run --standalone --format json --model "anthropic/$SF1_AGENT_MODEL" "$@" </dev/null
          fi
          exec "$bun" "--config=$bunfig" run "$entry" \
            run --standalone --model "anthropic/$SF1_AGENT_MODEL" "$@"
        fi

        # `--standalone` is OpenCode's own flag and the TUI launch below always passes it, so a
        # person reaching for it is asking for a turn without the TUI -- which is what the modes
        # above are. This REFUSES rather than warning: the launch it would otherwise fall
        # through to clears the screen for the TUI, which erases anything printed here, so a
        # warning is unreadable by construction and the launch looks like it ignored the flag.
        if [ "''${1:-}" = "--standalone" ]; then
          echo "${lineName}: --standalone is OpenCode's own flag and an ordinary launch always passes it to the TUI, so it cannot turn the TUI off." >&2
          echo "${lineName}: for one turn without the TUI: ${lineName} headless [--model <slug>] <prompt>" >&2
          exit 2
        fi

        exec bash "$launcher" "$@"
  '';
}
