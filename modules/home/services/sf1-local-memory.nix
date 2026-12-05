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
# credential: no EnvironmentFile, no ENGRAM_API_KEY.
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
      };
    };
  };
}
