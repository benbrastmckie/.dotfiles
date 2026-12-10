# Dotfiles deployment: session variables, home.file sources from config/, and related
# activation scripts.
# See config/README.md for the full deployment-mechanism reference (symlinks, config-files
# mirrors, and the config/claude/ activation-script copy).
{ config, pkgs, ... }:
{
  home = {
    sessionVariables = {
      EDITOR = "nvim";
      # Prefer Wayland over X11
      NIXOS_OZONE_WL = "1";
      SASL_PATH = "${pkgs.cyrus-sasl-xoauth2}/lib/sasl2:${pkgs.cyrus_sasl}/lib/sasl2";
      # Cursor settings for WezTerm and other applications
      XCURSOR_THEME = "Adwaita";
      XCURSOR_SIZE = "24";
      # Library path for CVC5 C++ dependencies
      LD_LIBRARY_PATH = "${pkgs.stdenv.cc.cc.lib}/lib";
      # Centralized literature repository for all projects (Claude Code --lit flag)
      LITERATURE_DIR = "${config.home.homeDirectory}/Projects/Literature";
      # `excalidraw render` drives a real browser over CDP and probes only for binaries named
      # chrome/chromium/edge/firefox, so it does not find Brave on its own and exits rather
      # than downloading one. The absolute `/run/current-system/sw/bin` path is deliberate,
      # matching `services/sapience.nix` and `core/xdg.nix`: Brave is a *system* package
      # carrying a `commandLineArgs` override (ScreenWakeLock plus the renderer-memory flags,
      # see `modules/system/packages.nix`), and a `${pkgs.brave}/bin/brave` reference
      # from this home-manager module would resolve to a second, unoverridden Brave.
      EXCALIDRAW_BROWSER_PATH = "/run/current-system/sw/bin/brave";
    };

    file = {
      ".config/fastfetch/config.jsonc".source = ../../../config/fastfetch.jsonc;
      ".config/opencode/opencode.json".source = ../../../config/opencode.json;
      ".config/sioyek/prefs_user.config".source = ../../../config/sioyek/prefs_user.config;
      ".config/sioyek/keys_user.config".source = ../../../config/sioyek/keys_user.config;
      # Niri config - ENABLED (dual-session with GNOME)
      ".config/niri/config.kdl".source = ../../../config/config.kdl;
      # WezTerm config is now managed by programs.wezterm above
      # ".config/wezterm/wezterm.lua".source = ../../../config/wezterm.lua;

      # Active configuration files
      ".config/fish/config.fish".source = ../../../config/config.fish;
      ".config/kitty/kitty.conf".source = ../../../config/kitty.conf;
      ".config/zathura/zathurarc".source = ../../../config/zathurarc;
      ".config/alacritty/alacritty.toml".source = ../../../config/alacritty.toml;
      ".config/wezterm/wezterm.lua".source = ../../../config/wezterm.lua;
      ".config/himalaya/config.toml".source = ../../../config/himalaya-config.toml;
      # NOTE: .claude/{settings,keybindings}.json managed via activation script (not symlink)
      # so that Claude Code can write runtime changes. Source: config/claude/
      # See home.activation.claudeSettings below (settings.json: three-way jq merge that resets
      # only an enforced key set; keybindings.json: plain copy) and, for the distinct
      # single-file ~/.claude.json (mcpServers etc.), home.activation.claudeMcpServers (merge,
      # never overwrite) further below.
      ".tmux.conf".source = ../../../config/.tmux.conf;
      ".latexmkrc".source = ../../../config/latexmkrc;

      # Config-files directory (actual file copies for version control)
      ".config/config-files/config.fish".text = builtins.readFile ../../../config/config.fish;
      ".config/config-files/kitty.conf".text = builtins.readFile ../../../config/kitty.conf;
      ".config/config-files/zathurarc".text = builtins.readFile ../../../config/zathurarc;
      ".config/config-files/alacritty.toml".text = builtins.readFile ../../../config/alacritty.toml;
      ".config/config-files/wezterm.lua".text = builtins.readFile ../../../config/wezterm.lua;
      ".config/config-files/.tmux.conf".text = builtins.readFile ../../../config/.tmux.conf;
      ".config/config-files/latexmkrc".text = builtins.readFile ../../../config/latexmkrc;

      # TTS/STT Models - declaratively managed
      ".local/share/piper".source = pkgs.piper-voice-en-us-lessac-medium;
      ".local/share/vosk/vosk-model-small-en-us-0.15".source = pkgs.vosk-model-small-en-us;
    };

    # Zulip configuration
    file.".zuliprc".source = ../../../config/zuliprc;

    activation = {
      # Claude config files are regular files (not symlinks) so Claude Code can write to them.
      #
      # settings.json is MERGED rather than overwritten, because Claude Code writes this file
      # itself: every setting changed through /config or /model (editorMode, autoCompactEnabled,
      # agentPushNotifEnabled, remoteControlAtStartup, ...) is persisted here. The previous
      # rm -f + cp defeated the very writability the "regular files" choice was made for -- each
      # rebuild silently reverted every interactive change, and the only remedy was to notice the
      # loss and hand-fold each key back into the source.
      #
      # The merge is three-way, so the repo keeps ownership of what it actually cares about:
      #   source defaults  <  live values  <  source enforced keys
      # Keys in ENFORCED are forced back to the source value on every activation (system
      # behaviour and anything the repo references by path). Every other key in the source acts
      # as a seed: it populates a fresh machine, but a live value wins thereafter, so preferences
      # set interactively survive. Keys the source does not mention are always preserved.
      #
      # Adding a key to ENFORCED makes it repo-owned and un-changeable from inside Claude Code
      # (the next rebuild reverts it), so add deliberately. model is enforced on purpose: Opus is
      # the intended default, and a per-session /model switch is still free -- only the persisted
      # default is reset.
      #
      # Failure mode is fail-safe: if the live file is missing or unparseable, or jq errors, the
      # source is copied verbatim rather than leaving a broken or absent settings file. Guarded
      # by the same DRY_RUN variable the claudeMcpServers block below uses, for the same reason.
      #
      # _SAPIENCE_NOTE is enforced because it documents which Sapience surfaces this file owns;
      # a stale live copy actively misinforms a reader of ~/.claude/settings.json about which
      # mechanism is responsible for what (it once claimed a vendor hook it did not actually
      # guard was guarded). Detecting a vendor hook injected BETWEEN two activations is not this
      # entry's job: sapienceHooksGuard in modules/home/services/sapience.nix (declared
      # entryBefore this entry so it reads the pre-merge live file) via
      # scripts/check-sapience-hooks.sh is the automatic, every-switch detector; the
      # agent-system sapience extension's verify-sapience-mcp.sh is the on-demand one. This
      # entry is the backstop that reverts what those two report, never the thing that reports.
      #
      # keybindings.json keeps the plain copy: it is not written back by Claude Code the way
      # settings.json is, so there is nothing to preserve.
      claudeSettings = config.lib.dag.entryAfter [ "writeBoundary" ] ''
        claudeDir="${config.home.homeDirectory}/.claude"
        settingsSrc="${../../../config/claude/settings.json}"
        settingsDst="$claudeDir/settings.json"

        if [[ -v DRY_RUN ]]; then
          echo "Would merge $settingsSrc into $settingsDst (enforced keys reset, others preserved)"
          echo "Would copy keybindings.json into $claudeDir"
        else
          mkdir -p "$claudeDir"

          merged=0
          if [ -f "$settingsDst" ] && ${pkgs.jq}/bin/jq -e . "$settingsDst" >/dev/null 2>&1; then
            tmpFile="$(mktemp "$claudeDir/settings.json.XXXXXX")"
            if ${pkgs.jq}/bin/jq -s             --argjson enforced '["_NOTE","_SAPIENCE_NOTE","env","hooks","model","permissions","statusLine"]'             '.[0] as $src | .[1] as $live
               | ($src * $live)
               | reduce $enforced[] as $k (.;
                   if ($src | has($k)) then .[$k] = $src[$k] else . end)'             "$settingsSrc" "$settingsDst" > "$tmpFile" 2>/dev/null && [ -s "$tmpFile" ]; then
              mv "$tmpFile" "$settingsDst"
              merged=1
            else
              rm -f "$tmpFile"
            fi
          fi

          # No live file, unparseable live file, or a failed merge: fall back to the source.
          if [ "$merged" -eq 0 ]; then
            cp "$settingsSrc" "$settingsDst"
          fi
          chmod u+w "$settingsDst"

          rm -f "$claudeDir/keybindings.json"
          cp ${../../../config/claude/keybindings.json} "$claudeDir/keybindings.json"
          chmod u+w "$claudeDir/keybindings.json"
        fi
      '';

      # Reinstall uv tools after rebuild (Python interpreter path changes break virtualenvs)
      uvTools = config.lib.dag.entryAfter [ "writeBoundary" ] ''
        if command -v uv &>/dev/null; then
          run uv tool install --force lean-lsp-mcp 2>/dev/null || true
        fi
      '';

      # Idempotently merge the playwright and nixos MCP servers into ~/.claude.json, both at user
      # (machine) scope. Deliberate counterpoint to claudeSettings above: this file also carries
      # Claude Code's OAuth/session/project-list state, which must survive every rebuild, so this
      # block merges via jq (like .claude/scripts/setup-lean-mcp.sh). It preserves every key
      # unconditionally, where claudeSettings above resets its ENFORCED set -- nothing here is
      # repo-owned. The per-project mcpServers.lean-lsp entries (and every other key) are left
      # untouched.
      #
      # playwright stays at user scope because it is a Nix-built `playwright-mcp` wrapper binary on
      # PATH via home.packages, depends on the machine-level ~/.cache/ms-playwright browser cache,
      # needs no per-project arguments, and is useful across every repository -- not because
      # subagents can't see a project-scoped .mcp.json (that belief was disproven by direct
      # experiment: a .mcp.json-registered stdio server was reachable from a filesystem-based
      # subagent, including via the agent system's own custom agent class, with permission
      # pre-granted. The earlier belief came from a confounded observation -- an already-running
      # session cannot see a server added to .mcp.json after that session started, which is a
      # session-start snapshot effect that affects the main session identically and has nothing to
      # do with subagents or scope).
      #
      # nixos (mcp-nixos, run via uvx) is registered under the server name "nixos", not
      # "mcp-nixos": tools are addressed as mcp__<server-name>__<tool-name>, and the agent system's
      # existing grants and docs already use mcp__nixos__nix / mcp__nixos__nix_versions. It is
      # invoked via the system-level `uvx` (resolves at /run/current-system/sw/bin/uvx) rather than
      # `uv tool install`, whose ~/.local/bin is not on PATH in this configuration.
      #
      # jq output needs shell redirection, which the `run` helper (a plain "$@" exec, no shell)
      # cannot express directly, so — unlike uvTools' `run`-wrapped form — this block guards its
      # own mutating body behind the same `DRY_RUN` variable `run` itself checks, keeping
      # `home-manager switch --dry-run` non-destructive without fighting `run`'s
      # argument-vector-only interface.
      claudeMcpServers = config.lib.dag.entryAfter [ "writeBoundary" ] ''
        claudeJson="${config.home.homeDirectory}/.claude.json"
        if [[ -v DRY_RUN ]]; then
          echo "Would merge mcpServers.playwright and mcpServers.nixos into $claudeJson"
        else
          [ -f "$claudeJson" ] || echo '{}' > "$claudeJson"
          tmpFile="$(mktemp "${config.home.homeDirectory}/.claude.json.XXXXXX")"
          if ${pkgs.jq}/bin/jq \
            --argjson pw '{"type":"stdio","command":"playwright-mcp","args":[]}' \
            --argjson nixos '{"type":"stdio","command":"uvx","args":["mcp-nixos"]}' \
            '.mcpServers.playwright = $pw | .mcpServers.nixos = $nixos' \
            "$claudeJson" > "$tmpFile"; then
            mv "$tmpFile" "$claudeJson"
            chmod u+w "$claudeJson"
          else
            rm -f "$tmpFile"
          fi
        fi
      '';
    };
  };

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;
}
