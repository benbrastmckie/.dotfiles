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
# ## The gate-arm mode
#
# Both instances carry a `gate-arm` subcommand for a headless, timeable single turn -- the shape
# a measurement arm needs, as opposed to the interactive TUI an ordinary launch starts. It is
# documented at its own site below, next to the five things it composes.
#
# bun comes from the OpenCode pin the launcher resolves itself (SF1_OPENCODE_ROOT, default
# ~/coretx-worktrees/sf1-opencode), which stays outside Nix.
#
# ## The model pin, which is per-line
#
# SF1_MODEL is `routeModels()`'s agent pin (`sf1-v2/bin/sf1.ts`), and every pin is checked
# against that tree's own catalogue, `sf1-v2/opencode-plugin/src/config.ts`'s MODELS. An alias
# absent from the catalogue is a RouteError and SF-1 does not start -- routing fails closed and
# never substitutes another model. The two lines' catalogues name different model generations,
# so one shared default cannot satisfy both: it is a REQUIRED per-line argument, like the state
# paths, so that a new instance cannot inherit an alias its own tree does not define. When a
# line's catalogue moves to another generation, this is the value to move with it.
#
# ## Arguments
#
#   lineName     the binary name, and the word used in this instance's own error messages
#   checkout     the default sf1-engine checkout for this line
#   sf1Home      this line's SF1_HOME (config dir, worker dir, nightly log)
#   store        this line's SF1_STORE (session store)
#   envPrefix    the override-variable prefix: <PREFIX>_CHECKOUT and <PREFIX>_KEY_FILE
#   model        this line's SF1_MODEL (the main session's standing model pin), given as a
#                catalogue ALIAS -- see "The model pin, which is per-line" above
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
  model,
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
        export SF1_MODEL="''${SF1_MODEL:-${model}}"
        export SF1_ENGINE_PY="''${SF1_ENGINE_PY:-${sf1-engine-python}/bin/python}"
    ${extraExports}

        # ------------------------------------------------------------------ gate-arm (headless)
        #
        # `${lineName} gate-arm [--model <slug>] [--] <prompt>` runs ONE headless turn in the
        # current directory and writes OpenCode's JSON event stream to stdout, which is what a
        # timed measurement arm parses. Every message this mode emits itself goes to stderr, so
        # stdout stays a pure event stream.
        #
        # Why this is a separate mode rather than a flag on the ordinary launch: the launcher's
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
        # the working directory -- so this mode is run from inside the project being measured.
        if [ "''${1:-}" = "gate-arm" ]; then
          shift

          model="anthropic/claude-sonnet-5.5"
          if [ "''${1:-}" = "--model" ]; then
            if [ -z "''${2:-}" ]; then
              echo "${lineName}: gate-arm --model needs a model slug" >&2
              exit 2
            fi
            model="$2"
            shift 2
          fi
          [ "''${1:-}" = "--" ] && shift
          if [ "$#" -eq 0 ]; then
            echo "${lineName}: gate-arm needs a prompt (${lineName} gate-arm [--model <slug>] <prompt>)" >&2
            exit 2
          fi

          root="''${SF1_OPENCODE_ROOT:-$HOME/coretx-worktrees/sf1-opencode}"
          bun="$root/tools/node_modules/.bin/bun"
          cli="$root/opencode/packages/cli"
          entry="$cli/src/index.ts"
          bunfig="$cli/bunfig.toml"
          for f in "$bun" "$entry" "$bunfig"; do
            if [ ! -e "$f" ]; then
              echo "${lineName}: gate-arm cannot find $f (set SF1_OPENCODE_ROOT)" >&2
              exit 1
            fi
          done

          case "$model" in
            */*)
              case "$model" in
                anthropic/*) ;;
                *)
                  echo "${lineName}: gate-arm pins the anthropic provider; $model names another" >&2
                  exit 2
                  ;;
              esac
              ;;
          esac
          SF1_AGENT_MODEL="$(printf '%s' "$model" | sed -E 's#^anthropic/##; s#\.#-#g')"
          export SF1_AGENT_MODEL
          export OPENCODE_CONFIG_DIR="$SF1_HOME/opencode"
          export OPENCODE_DISABLE_AUTOUPDATE=1

          # Regenerate this line's config through the launcher's own `install`, rather than
          # reimplementing writeConfig here, so the config can never drift from what an ordinary
          # launch of the same line writes. --no-workers AND SF1_NO_WORKER_INSTALL because
          # `install` otherwise runs `npm install` for the two worker adapters: a network round
          # trip this mode has no use for. Its output is informational, so it goes to stderr.
          if ! SF1_NO_WORKER_INSTALL=1 bash "$launcher" install --no-workers >&2; then
            echo "${lineName}: gate-arm could not regenerate $OPENCODE_CONFIG_DIR/opencode.jsonc" >&2
            exit 1
          fi

          export BUN_OPTIONS="--config=$bunfig''${BUN_OPTIONS:+ $BUN_OPTIONS}"

          # `--model` is sent the ANTHROPIC ID form, not the dotted catalogue slug. The two are
          # not interchangeable here: the generated config's provider table is keyed by the id
          # (`claude-sonnet-5-5`), and a CLI `--model` overrides the config's own
          # `anthropic/{env:SF1_AGENT_MODEL}` template outright -- so passing the dotted slug
          # resolves against nothing and the turn dies on `provider.no-route` before any model
          # call. Reusing $SF1_AGENT_MODEL rather than re-deriving keeps the flag and the
          # template's variable in lockstep by construction.
          echo "${lineName}: gate-arm in $PWD on anthropic/$SF1_AGENT_MODEL (checkout $checkout)" >&2
          exec "$bun" "--config=$bunfig" run "$entry" \
            run --standalone --format json --model "anthropic/$SF1_AGENT_MODEL" "$@" </dev/null
        fi

        exec bash "$launcher" "$@"
  '';
}
