# Always-on sops-nix wiring: `sops.defaultSopsFile` and `sops.age.keyFile`, held here rather
# than in any optional module so that secrets availability is never coupled to an optional
# service's enable toggle. Imported unconditionally by modules/system/default.nix, so
# /run/secrets/zotero_api_key exists on every real host regardless of which optional services
# are on — which is what lets zotero_api_key be consumed by modules/system/shell.nix,
# modules/home/services/zotero-env.nix and modules/home/core/zotero.nix. Keep these two
# file-scoped settings here; a per-service module declares only its own `sops.secrets.*`.
{
  config,
  username,
  ...
}:
{
  sops = {
    defaultSopsFile = ../../secrets/secrets.yaml;
    age.keyFile = "${config.users.users.${username}.home}/.config/sops/age/keys.txt";

    secrets = {
      "zotero_api_key" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };

      # Anthropic provider key. Owner-readable only, so home-manager activation (which runs as
      # this user) can read it without the key ever reaching the world-readable Nix store.
      "anthropic_api_key" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };

      # Sapience vault token. Same owner/mode shape as anthropic_api_key above, read by
      # sapience-bootstrap via programs.sapience.tokenFile (modules/home/services/sapience.nix)
      # so a fresh machine does not need an interactive token paste.
      "sapience_token" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };

      # Hetzner Cloud API token (project-scoped, read-write). Consumed as HCLOUD_TOKEN by the
      # hcloud CLI, exported from /run/secrets/hcloud_token by modules/system/shell.nix. Same
      # owner/mode shape as the keys above: readable only by this user, never in the
      # world-readable Nix store.
      "hcloud_token" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };

      # SubQ (subquadratic) provider key for the OpenAI-compatible endpoint at
      # https://api.subq.ai/v1. Consumed as SUBQ_API_KEY, exported from /run/secrets/subq_api_key
      # by modules/system/shell.nix and read from there by config/opencode.json's `subq`
      # provider. Same owner/mode shape as the keys above. See docs/decision-models.md.
      "subq_api_key" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };

      # TypeSafe account key for the Jev System One decision models at
      # https://api.typesafe.ai. Account-scoped, not per-model: it serves jev-latest,
      # jev-preview and the pinned jev-1.13.0/jev-1.14.0. Consumed as TYPESAFE_API_KEY (the
      # name the vendor's own quickstart uses), exported from /run/secrets/typesafe_api_key by
      # modules/system/shell.nix. Same owner/mode shape as the keys above.
      # See docs/decision-models.md.
      "typesafe_api_key" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };

      # Logos site password. Same owner/mode shape as the keys above: readable only by this
      # user, never in the world-readable Nix store.
      #
      # Declared with NO CONSUMER YET, which is deliberate and worth stating rather than
      # leaving a reader to wonder. Nothing in this repository reads
      # /run/secrets/logos_site_password: modules/system/shell.nix exports no variable for it,
      # and the Logos mail account authenticates through Proton Bridge via `secret-tool`
      # (docs/himalaya.md), not through this secret. The declaration exists so the value is
      # decrypted and present on disk for whatever is wired to it next; add the consumer
      # alongside its export rather than assuming one already reads this path.
      "logos_site_password" = {
        owner = config.users.users.${username}.name;
        mode = "0400";
      };
    };
  };
}
