# Shell configuration — programs.fish and programs.bash system-wide settings.
_: {
  # Shell configuration
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      # Initialize zoxide for better directory navigation
      zoxide init fish | source

      # Discord bot link token for Neovim integration (read from sops-nix secret)
      if test -r /run/secrets/link_api_token
        set -gx DISCORD_BOT_LINK_TOKEN (cat /run/secrets/link_api_token)
      end

      # Zotero credentials for the literature write-back path (read from sops-nix secret).
      # ZOTERO_API_KEY is what the consuming repo's gate-check scripts test; ZOT_API_KEY /
      # ZOT_LIBRARY_ID are what the zot CLI itself reads. Both are required.
      if test -r /run/secrets/zotero_api_key
        set -gx ZOTERO_API_KEY (cat /run/secrets/zotero_api_key)
        set -gx ZOT_API_KEY $ZOTERO_API_KEY
        # 2622830 is the Zotero userID for benbrastmckie, derived from
        # GET https://api.zotero.org/keys/current on 2026-08-11. Not sensitive (Zotero user IDs
        # are not secret); recorded as a plain constant rather than re-derived on every rebuild.
        set -gx ZOT_LIBRARY_ID 2622830
      end

      # Hetzner Cloud API token (read from sops-nix secret). HCLOUD_TOKEN is the variable
      # the hcloud CLI itself reads, so no `hcloud context` login is needed on any host.
      if test -r /run/secrets/hcloud_token
        set -gx HCLOUD_TOKEN (cat /run/secrets/hcloud_token)
      end

      # SubQ provider key (read from sops-nix secret). SUBQ_API_KEY is the name the vendor's
      # own quickstart uses and the name config/opencode.json's `subq` provider interpolates,
      # so no separate opencode login step is needed. The endpoint is OpenAI-compatible at
      # https://api.subq.ai/v1, which is also what an ad-hoc `openai` SDK script needs.
      # See docs/decision-models.md.
      if test -r /run/secrets/subq_api_key
        set -gx SUBQ_API_KEY (cat /run/secrets/subq_api_key)
      end

      # TypeSafe account key for the Jev System One decision models (read from sops-nix
      # secret). TYPESAFE_API_KEY is the name the vendor's quickstart uses. Jev answers only
      # POST https://api.typesafe.ai/v1/systemone and returns typed probabilities rather than
      # text, so there is no chat-completions surface and no opencode provider to register --
      # this export is the whole integration. See docs/decision-models.md.
      if test -r /run/secrets/typesafe_api_key
        set -gx TYPESAFE_API_KEY (cat /run/secrets/typesafe_api_key)
      end
    '';
  };

  # No precedent existed for programs.bash.interactiveShellInit in this repo before this task —
  # only programs.fish was configured. Bash-specific option preferred over the shell-agnostic
  # environment.interactiveShellInit, matching NixOS docs' guidance not to assume Bash there.
  programs.bash = {
    interactiveShellInit = ''
      # Zotero credentials for the literature write-back path (read from sops-nix secret).
      # Mirrors the fish block above — see its comments for the ZOTERO_API_KEY / ZOT_API_KEY /
      # ZOT_LIBRARY_ID rationale.
      if [ -r /run/secrets/zotero_api_key ]; then
        ZOTERO_API_KEY="$(cat /run/secrets/zotero_api_key)"; export ZOTERO_API_KEY
        ZOT_API_KEY="$ZOTERO_API_KEY"; export ZOT_API_KEY
        export ZOT_LIBRARY_ID=2622830
      fi

      # Hetzner Cloud API token (read from sops-nix secret). Mirrors the fish block above.
      if [ -r /run/secrets/hcloud_token ]; then
        HCLOUD_TOKEN="$(cat /run/secrets/hcloud_token)"; export HCLOUD_TOKEN
      fi

      # SubQ provider key. Mirrors the fish block above — see its comments for the rationale.
      if [ -r /run/secrets/subq_api_key ]; then
        SUBQ_API_KEY="$(cat /run/secrets/subq_api_key)"; export SUBQ_API_KEY
      fi

      # TypeSafe account key for the Jev decision models. Mirrors the fish block above.
      if [ -r /run/secrets/typesafe_api_key ]; then
        TYPESAFE_API_KEY="$(cat /run/secrets/typesafe_api_key)"; export TYPESAFE_API_KEY
      fi
    '';
  };
}
