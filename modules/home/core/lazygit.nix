# lazygit: terminal UI for git.
#
# Nerd font icons are opt-in. Left at lazygit's default (`nerdFontsVersion: ""`,
# `showIcons: false`) every glyph is suppressed, including the per-forge icon lazygit puts
# beside a branch that has a pull request. Only plain-Unicode markers survive, so a branch
# carrying a PR renders as a bare "●" instead of the forge's own symbol.
#
# Keep every key here current rather than deprecated: lazygit rewrites its own config file in
# place when it migrates a renamed key (pkg/config/app_config.go, migrateUserConfig), and that
# write fails against the read-only store path this module installs, which stops lazygit from
# starting until the key is updated here.
_: {
  programs.lazygit = {
    enable = true;

    settings = {
      gui.nerdFontsVersion = "3";
    };
  };
}
