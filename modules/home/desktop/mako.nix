# Mako notification daemon configuration.
_: {
  services.mako = {
    enable = true;
    settings = {
      default-timeout = 5000;
      background-color = "#2e3440";
      text-color = "#eceff4";
      border-color = "#5e81ac";
      border-size = 2;
      icons = true;
      max-icon-size = 64;

      # claude-refresh's idle Lean LSP Kill/Keep prompt must stay on screen until the user acts
      # on it, not auto-dismiss after the global default-timeout above (read as "Keep" by
      # default). No `on-button-left`/`on-button-right` lines here: `invoke-default-action` /
      # `dismiss` are already mako's own defaults, so the prompt's default action (Kill) fires on
      # left-click and dismiss (snooze) fires on right-click with no extra configuration.
      "app-name=claude-refresh" = {
        default-timeout = 0;
        border-color = "#bf616a";
      };
    };
  };
}
