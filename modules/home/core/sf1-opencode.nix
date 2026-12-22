# sf1-opencode - key bindings for the OpenCode TUI that the SF-1 launcher lines run
# (packages/sf1-launcher.nix, instantiated per line in overlays/unstable-packages.nix).
#
# Each line points OpenCode at its own OPENCODE_CONFIG_DIR, where the TUI reads cli.json.
# OpenCode also writes that file itself (theme, sidebar and other choices made in the TUI), so it
# is not linked from the store: this activation merges only the `keybinds` object into it on every
# switch, keeping every other key and any keybind not named here. The launcher never regenerates
# cli.json (only opencode.jsonc), so the merged keys persist between switches.
#
# Every line is covered, because a binding set that follows only one of them is indistinguishable
# in use from a broken keymap: the TUI looks identical on both lines and nothing says which config
# dir it read. `configDirs` below is what makes that true, and the drift guard at the end of the
# activation reports any `.sf1*` config dir this module does not name, so a line added to the
# overlay without a matching entry here announces itself instead of silently losing its keys.
#
# Bindings (command ids from the pinned OpenCode's packages/tui/src/config/keybind.ts):
#   ctrl+u / ctrl+d scroll the messages half a page (ctrl+alt+u/d kept: nvim's terminal-mode
#   mapping sends ESC+ctrl+u/d, which arrives as ctrl+alt+u/d); ctrl+q exits instead of ctrl+d.
#   The prompt's own ctrl+d (delete char) and ctrl+u (delete to line start) are dropped, since the
#   focused prompt would otherwise take those keys before the scroll command sees them.
# Plain `opencode` (~/.config/opencode/tui.json, ctrl+d leader) is not touched.
{ config, pkgs, ... }:
let
  keybinds = builtins.toJSON {
    "app.exit" = "ctrl+c,ctrl+q,<leader>q";
    "session.half.page.up" = "ctrl+u,ctrl+alt+u";
    "session.half.page.down" = "ctrl+d,ctrl+alt+d";
    "input.delete" = "delete,shift+delete";
    "input.delete.to.line.start" = "none";
  };

  # One home-relative SF1_HOME per launcher line. The values are owned by
  # overlays/unstable-packages.nix (`sf1Home`, absolute and shell-expanded there); these are the
  # same directories, named relative to $HOME because home-manager has its own prefix for it.
  configDirs = [
    ".sf1-release" # sf1, the release line
    ".sf1" # sf1-dev, the working line
  ];
in
{
  home.activation.sf1OpencodeKeybinds = config.lib.dag.entryAfter [ "writeBoundary" ] ''
    home="${config.home.homeDirectory}"
    covered=(${builtins.concatStringsSep " " (map (d: ''"${d}"'') configDirs)})

    for rel in "''${covered[@]}"; do
      cliDir="$home/$rel/opencode"
      cli="$cliDir/cli.json"
      if [[ -v DRY_RUN ]]; then
        echo "Would merge the SF-1 keybinds into $cli"
        continue
      fi
      mkdir -p "$cliDir"
      [ -s "$cli" ] || echo '{"$schema":"https://opencode.ai/v2/cli.json"}' > "$cli"
      tmp="$(mktemp "$cliDir/.cli.json.XXXXXX")"
      if ${pkgs.jq}/bin/jq --argjson kb '${keybinds}' '.keybinds = ((.keybinds // {}) + $kb)' "$cli" > "$tmp"; then
        chmod 0600 "$tmp"
        mv "$tmp" "$cli"
      else
        rm -f "$tmp"
        echo "sf1OpencodeKeybinds: $cli is not valid JSON; left unchanged" >&2
      fi
    done

    # Drift guard: a line whose SF1_HOME is not in `configDirs` keeps whatever keybinds its
    # cli.json happens to hold, which in the TUI is indistinguishable from these bindings being
    # broken. Report it rather than leaving it to be rediscovered from the keyboard.
    for cli in "$home"/.sf1*/opencode/cli.json; do
      [ -e "$cli" ] || continue
      rel="''${cli#"$home/"}"
      rel="''${rel%%/*}"
      found=""
      for c in "''${covered[@]}"; do
        # An `if`, not `[ ... ] && found=1`: home-manager runs the activation under `set -e`, and
        # a bare test that fails on the last iteration would abort the whole switch.
        if [ "$c" = "$rel" ]; then found=1; fi
      done
      [ -n "$found" ] || echo "sf1OpencodeKeybinds: $home/$rel is an SF-1 config dir this module does not name; its keybinds are unmanaged (add it to configDirs in modules/home/core/sf1-opencode.nix)" >&2
    done
  '';
}
