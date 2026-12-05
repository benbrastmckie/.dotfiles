# SF-1 dev local memory (Provision the SF-1 dev local memory): the KO store sf1-dev's doctor
# checks for, and the embedder + index it needs to reach hybrid.
#
# Two Nix-built Python environments do the work (packages/sf1-engine-python.nix,
# packages/sf1-embed-python.nix); engram's own package code is read live from the mutable
# checkout through a site-packages symlink rather than copied into the store, so the checkout
# stays the source of the code that runs -- see packages/sf1-engine-python.nix's header for why
# PYTHONPATH cannot do this job.
#
# `sf1-local-store` runs the REST KO store (engram-api) on 127.0.0.1:8741 as a systemd.user
# service, started at login and restarted on failure. It is loopback-only and reads no
# credential: no EnvironmentFile, no ENGRAM_API_KEY. `sf1-embed-models` is a guarded oneshot
# that downloads the three quantized ONNX models the embedder needs, skipping any model already
# present so a re-run is a no-op. A `home.file` entry places the embedder interpreter itself at
# the launcher's hardcoded default path, needing no real venv -- see that entry's own comment.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.sf1-local-memory;

  # .override reaches the function callPackage wrapped, so the module's own checkout option
  # drives which checkout the symlink in packages/sf1-engine-python.nix binds to, rather than
  # that package's own hardcoded default.
  sf1-engine-python = pkgs.sf1-engine-python.override { inherit (cfg) checkout; };

  # relative to $HOME, for home.file's key below -- assumes cfg.embedHome stays under
  # config.home.homeDirectory, true of both the default and the launcher's own SF1_EMBED_HOME
  # convention.
  embedHomeRel = lib.removePrefix "${config.home.homeDirectory}/" cfg.embedHome;

  # The upstream model list sf1-v2/bin/setup-embed.sh names, reconciled against that script at
  # implementation time (2026-12-05): three Xenova ONNX repos, each filtered to its tokenizer,
  # config, special-tokens and quantized-model files only.
  embedModels = [
    "Xenova/bge-small-en-v1.5"
    "Xenova/ms-marco-MiniLM-L-6-v2"
    "Xenova/all-MiniLM-L6-v2"
  ];
  embedAllowPatterns = [
    "tokenizer*"
    "*config*.json"
    "special_tokens*"
    "onnx/model_quantized*"
  ];

  embedModelsFetchScript = pkgs.writeShellScript "sf1-embed-models-fetch" ''
    set -eu
    root="${cfg.embedHome}/embed-models"
    mkdir -p "$root"
    export SF1_EMBED_MODELS_ROOT="$root"
    "${pkgs.sf1-embed-python}/bin/python" -I -c '
    import os
    from huggingface_hub import snapshot_download

    root = os.environ["SF1_EMBED_MODELS_ROOT"]
    models = ${builtins.toJSON embedModels}
    patterns = ${builtins.toJSON embedAllowPatterns}
    for repo in models:
        name = repo.split("/", 1)[1]
        dest = os.path.join(root, name)
        onnx_dir = os.path.join(dest, "onnx")
        if os.path.isdir(onnx_dir) and any(f.startswith("model_quantized") for f in os.listdir(onnx_dir)):
            print(f"sf1-embed-models: {name} already present, skipping")
            continue
        print(f"sf1-embed-models: fetching {repo} -> {dest}")
        snapshot_download(repo, local_dir=dest, allow_patterns=patterns)
    '
  '';
in
{
  options.services.sf1-local-memory = {
    enable = lib.mkEnableOption "the SF-1 dev local memory (KO store and embedder + index)";

    checkout = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/Projects/Sapience/sf1-engine";
      description = ''
        Absolute path to the mutable sf1-engine checkout engram's own package code is read
        live from. A build-time input of the engine environment's symlink target: moving the
        checkout needs a rebuild, but editing a file inside it needs only a service restart.
      '';
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8741;
      description = ''
        The loopback port the local KO store (engram-api) listens on, matching the launcher's
        own default (SF1_LOCAL_STORE_URL).
      '';
    };

    embedHome = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/.sapience/sf1";
      description = ''
        Base directory for the embedder interpreter (embed-venv/bin/python) and the downloaded
        ONNX models (embed-models/), matching the launcher's own default SF1_EMBED_HOME so the
        daily sf1 profile shares the same provisioning.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # One `systemd.user = { services = { ... }; };` tree, rather than reopening
    # `systemd.user.services` as a separate dotted path per unit -- statix's `repeated_keys`
    # lint flags a repeated prefix key even though plain Nix merges it correctly (same
    # constraint modules/home/services/sf1-hub-ben.nix and video-call-keepalive.nix document).
    systemd.user = {
      services = {
        sf1-local-store = {
          Unit = {
            Description = "SF-1 local KO store (engram REST API, loopback only)";
            After = [ "network.target" ];
          };
          Service = {
            Type = "simple";
            ExecStart = "${sf1-engine-python}/bin/python -m engram.api --host 127.0.0.1 --port ${toString cfg.port}";
            Restart = "on-failure";
            RestartSec = 5;
            # Loopback-only and credential-free by design: no EnvironmentFile, no
            # ENGRAM_API_KEY. KO_DB_PATH is set explicitly rather than left to engram's own
            # ~/.claude/ko-memory.db default, so the store's database location is declared
            # here rather than implied by an unrelated tool's directory.
            Environment = [
              "KO_DB_PATH=${config.xdg.dataHome}/sf1-local-memory/ko-memory.db"
            ];
          };
          Install = {
            WantedBy = [ "default.target" ];
          };
        };

        sf1-embed-models = {
          Unit = {
            Description = "SF-1 embedder ONNX model download (guarded oneshot, skips already-fetched models)";
          };
          Service = {
            Type = "oneshot";
            RemainAfterExit = true;
            Restart = "on-failure";
            RestartSec = 30;
            ExecStart = "${embedModelsFetchScript}";
          };
          Install = {
            WantedBy = [ "default.target" ];
          };
        };
      };
    };

    # The embedder needs no real venv: a nixpkgs python3.withPackages environment's bin/python
    # resolves its own site-packages both under -I and when invoked through a symlink at a
    # foreign path (sys.prefix follows the symlink), so a plain store symlink at the launcher's
    # hardcoded default path satisfies both health.py's os.path.exists check and
    # local_index.py's -I spawn -- no python3.12, no pip, and no activation script. The default
    # path is used rather than an SF1_EMBED_* override from sf1-dev, so the daily sf1 profile
    # reads the same path and the model download happens once, shared.
    home.file."${embedHomeRel}/embed-venv/bin/python".source = "${pkgs.sf1-embed-python}/bin/python";

    # home.activation is NOT used for the model download (sf1-embed-models above is a oneshot
    # systemd unit instead): a rebuild must not block on, or fail from, a multi-hundred-megabyte
    # network fetch. A fixed-output derivation is not used either: a HuggingFace snapshot
    # filtered by allow_patterns has no single stable hash, and per-file hashes would need
    # re-pinning on every upstream change.
  };
}
