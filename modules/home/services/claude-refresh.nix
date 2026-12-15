# Hourly dry-run pass over idle Lean LSP process trees left behind by lingering
# Claude/lean-lsp-mcp sessions (lake serve -> lean --server -> lean --worker), which has no idle
# timeout of its own. Runs `claude-refresh.sh --dry-run` from the nvim source store on an hourly
# calendar timer; the prompt-launching PSS/idle-tracking logic itself lives there, out of this
# module's edit scope.
#
# Dry-run only: this module never flips `--dry-run` off. The script decides on its own, from PSS
# accounting against a reclaimable-memory floor and CPU-delta idle tracking, whether a detected
# idle tree is worth a desktop-notification Kill/Keep prompt; this unit only makes sure that pass
# actually runs hourly.
#
# Failure discipline (do not "optimize" this away in a future edit): this is a watchdog unit, and
# a user unit that fails on every run degrades the whole systemd --user session, surfacing as a
# warning on each `home-manager switch` (see services/claude-session-reaper.nix and
# services/hetzner-watchdog.nix for the same discipline on sibling units). `ConditionPathExists`
# guards against the script being absent (nvim source store not yet cloned/symlinked); the
# generated script never uses `set -e`, guards every external call with `|| true`, and always
# ends with `exit 0`, so this unit can never end up `failed`.
#
# No `Requires = [ "claude-refresh.service" ]` on the timer: `Requires=` stop-propagates, so
# `systemctl --user stop claude-refresh.service` would also deactivate this timer and silently
# end the schedule. A timer activates its same-named service through `Timer.Unit` by default, so
# the dependency only ever cost us that footgun -- see claude-session-reaper.nix for the same
# note.
{ config, pkgs, ... }:
let
  scriptPath = "%h/.config/nvim/.claude/scripts/claude-refresh.sh";
in
{
  systemd.user.services.claude-refresh = {
    Unit = {
      Description = "Hourly dry-run pass over idle Lean LSP process trees (claude-refresh.sh)";
      ConditionPathExists = scriptPath;
    };
    Service = {
      Type = "oneshot";
      ExecStart =
        let
          script = pkgs.writeShellScript "claude-refresh-wrapper" ''
            export PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH"
            # Deliberately no `set -e`: every external call below is individually guarded so a
            # single failure (script missing, script erroring) can never trip this unit into a
            # `failed` state. The wrapper always reaches `exit 0`.

            echo "claude-refresh: starting"

            "${config.home.homeDirectory}/.config/nvim/.claude/scripts/claude-refresh.sh" --dry-run || true

            echo "claude-refresh: done"
            exit 0
          '';
        in
        "${script}";
    };
  };

  systemd.user.timers.claude-refresh = {
    Unit = {
      Description = "Timer for the hourly claude-refresh idle Lean LSP dry-run pass";
      # Note: no `Requires = [ "claude-refresh.service" ]` here -- see module header comment.
    };
    Timer = {
      OnCalendar = "hourly";
      RandomizedDelaySec = 300;
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };
}
