# sf1-dev - launch the SF-1 checkout under development, with the task engine on.
#
# Wraps a mutable checkout rather than a store copy: the SF-1 launcher runs its TypeScript
# straight from source, so whatever branch is checked out is what runs, with no rebuild after a
# commit. Distinct from the installed `sf1` (packages/sapience-flake), which this must not shadow.
#
# The Anthropic key is read at run time from the sops-nix secret (modules/system/secrets.nix)
# into this one process's environment, so it reaches neither the Nix store, argv, nor shell
# history. bun and the engine Python come from the OpenCode pin the launcher resolves itself
# (SF1_OPENCODE_ROOT, default ~/coretx-worktrees/sf1-opencode), which stays outside Nix.
#
# Overrides (all optional):
#   SF1_DEV_CHECKOUT   the sf1-engine checkout   (default ~/Projects/Sapience/sf1-engine)
#   SF1_DEV_KEY_FILE   the Anthropic key file    (default /run/secrets/anthropic_api_key)
#   SF1_TASK_WORKFLOW, SF1_WORK_TO_CC, SF1_SHADOW, SF1_PICKER, SF1_BRIEF   an explicit value wins
#
# SF1_WORK_TO_CC, SF1_SHADOW and SF1_PICKER default to off here because the launcher's daily
# profile turns them on, and a Claude Code worker started that way would inherit the API key.
#
# SF1_BRIEF defaults to off because the launcher builds the morning brief by spawning
# /usr/bin/python3, a path NixOS does not have; the failed spawn is unhandled and kills the
# launcher at startup.
{
  writeShellApplication,
  nodejs_24,
  git,
}:

writeShellApplication {
  name = "sf1-dev";
  runtimeInputs = [
    nodejs_24
    git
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
    export SF1_BRIEF="''${SF1_BRIEF:-off}"

    exec bash "$launcher" "$@"
  '';
}
