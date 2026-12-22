# Home Manager module aggregator.
# Imports all home-manager modules used by the benjamin profile.
{ ... }:
{
  imports = [
    # Core modules
    ./core/git.nix
    ./core/lazygit.nix
    ./core/neovim.nix
    ./core/dotfiles.nix
    ./core/xdg.nix
    ./core/zotero.nix
    ./core/sf1-opencode.nix

    # Desktop modules
    ./desktop/gnome.nix
    ./desktop/waybar.nix
    ./desktop/mako.nix
    ./desktop/kanshi.nix
    ./desktop/swaylock.nix

    # Email modules
    ./email/mbsync.nix
    ./email/protonmail.nix
    ./email/notmuch.nix
    ./email/aerc.nix
    ./email/msmtp.nix
    ./email/mail-sync.nix
    ./email/agent-tools

    # Package modules
    ./packages/dev-tools.nix
    ./packages/media-dictation.nix
    ./packages/email-tools.nix
    ./packages/python.nix
    ./packages/rust.nix
    ./packages/misc.nix

    # Script modules (inline shell scripts)
    ./scripts/sioyek-theme.nix
    ./scripts/sioyek-sync.nix
    ./scripts/whisper.nix

    # Service modules (systemd user services and timers)
    ./services/screenshot.nix
    ./services/ydotool.nix
    ./services/cache-cleanup.nix
    ./services/mail-sync-timer.nix
    ./services/claude-session-reaper.nix
    ./services/ollama.nix
    ./services/sapience.nix
    ./services/sf1-hub-ben.nix
    ./services/sf1-release-update.nix
    ./services/zotero-translation-server.nix
    ./services/zotero-env.nix
    ./services/screen-blank-watchdog.nix
    ./services/video-call-keepalive.nix
    ./services/meeting-recorder.nix
    ./services/hetzner-watchdog.nix
    ./services/claude-refresh.nix

    # Memory monitoring (co-located: scripts + systemd services, three-tier system)
    ./memory/monitor.nix
    ./memory/services.nix

    # Miscellaneous settings (activation, autoExpire, sessionVariables, startServices)
    ./misc.nix
  ];
}
