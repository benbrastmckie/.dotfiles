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
# bun comes from the OpenCode pin the launcher resolves itself (SF1_OPENCODE_ROOT, default
# ~/coretx-worktrees/sf1-opencode), which stays outside Nix.
#
# ## Arguments
#
#   lineName     the binary name, and the word used in this instance's own error messages
#   checkout     the default sf1-engine checkout for this line
#   sf1Home      this line's SF1_HOME (config dir, worker dir, nightly log)
#   store        this line's SF1_STORE (session store)
#   envPrefix    the override-variable prefix: <PREFIX>_CHECKOUT and <PREFIX>_KEY_FILE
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
        export SF1_MODEL="''${SF1_MODEL:-opus-5.5}"
        export SF1_ENGINE_PY="''${SF1_ENGINE_PY:-${sf1-engine-python}/bin/python}"
    ${extraExports}

        exec bash "$launcher" "$@"
  '';
}
