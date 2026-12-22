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
#   ctrl+j / ctrl+k jump the transcript to the next and previous message.
#   The prompt's own ctrl+d (delete char), ctrl+u (delete to line start) and ctrl+k (delete to
#   line end) are dropped, and ctrl+j is removed from input.newline, since the prompt holds focus
#   and would otherwise take those keys before the session command saw them. Newline keeps
#   shift+return, ctrl+return and alt+return.
#
# There is no focus to move between the prompt and the transcript, so ctrl+j/ctrl+k cannot be
# bound to that: the prompt is the only focusable input on the session screen, and the transcript
# is navigated by commands that scroll it (`scrollToMessage` in routes/session/index.tsx).
# `pane.focus.left`/`pane.focus.right` are not that either -- their layer is enabled only when the
# right pane is a terminal or a panel, so they move between the session pane and THAT pane.
# For taking text out of the transcript: `messages.copy` (<leader>y, also /copy) puts the last
# assistant message on the clipboard, `session.copy` copies the whole transcript, and
# `session.export` (<leader>x) opens it in $EDITOR, where selection is the editor's own.
# Terminal-native click-drag selection is a `mouse` setting in the same cli.json, not a keybind.
# Plain `opencode` (~/.config/opencode/tui.json, ctrl+d leader) is not touched.
{ config, pkgs, ... }:
let
  keybinds = builtins.toJSON {
    "app.exit" = "ctrl+c,ctrl+q,<leader>q";
    "session.half.page.up" = "ctrl+u,ctrl+alt+u";
    "session.half.page.down" = "ctrl+d,ctrl+alt+d";
    "input.delete" = "delete,shift+delete";
    "input.delete.to.line.start" = "none";
    "session.message.next" = "ctrl+j";
    "session.message.previous" = "ctrl+k";
    "input.newline" = "shift+return,ctrl+return,alt+return";
    "input.delete.to.line.end" = "none";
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
