# sf1-opencode - key bindings for the OpenCode TUI that sf1-dev runs (packages/sf1-dev.nix).
#
# The SF-1 launcher points OpenCode at ~/.sf1/opencode (OPENCODE_CONFIG_DIR), where the TUI reads
# cli.json. OpenCode also writes that file itself (theme, sidebar and other choices made in the
# TUI), so it is not linked from the store: this activation merges only the `keybinds` object into
# it on every switch, keeping every other key and any keybind not named here. The launcher never
# regenerates cli.json (only opencode.jsonc), so the merged keys persist between switches.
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
in
{
  home.activation.sf1OpencodeKeybinds = config.lib.dag.entryAfter [ "writeBoundary" ] ''
    cliDir="${config.home.homeDirectory}/.sf1/opencode"
    cli="$cliDir/cli.json"
    if [[ -v DRY_RUN ]]; then
      echo "Would merge the sf1-dev keybinds into $cli"
    else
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
    fi
  '';
}
