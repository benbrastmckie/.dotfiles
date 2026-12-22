# Keeps the SF-1 release line's checkout level with `main`, so `sf1` follows the branch instead
# of whatever commit it was last left on by hand.
#
# The release worktree (overlays/unstable-packages.nix's `sf1` instance, SF1_REL_CHECKOUT) runs
# its TypeScript straight from source: whatever that tree holds is what `sf1` runs, with no
# rebuild. That makes an advance of `main` a pull, not a Nix change -- and makes a stale tree
# invisible, since nothing about the launcher's output says which commit it came from.
#
# ## Why it can only ever fast-forward
#
# This unit updates a tree a person also uses. It therefore does the narrowest thing that counts
# as "level with main" and refuses every situation it did not expect, rather than resolving it:
#
#   - HEAD must be on `main`. A detached HEAD or another branch means someone put that tree
#     somewhere deliberately (bisecting, testing a slice), and moving it would discard their
#     position without asking.
#   - The tree must be clean. Uncommitted work is a person's work, never this unit's to stash.
#   - The merge is `--ff-only`. Local commits on `main` make the fast-forward fail, which is the
#     correct outcome: nothing is rebased, merged or dropped behind the person's back.
#
# Each refusal is reported in the journal and exits 0, because a watchdog that fails on every run
# degrades the whole systemd --user session and surfaces as a warning on every switch (the same
# discipline as services/claude-refresh.nix and services/claude-session-reaper.nix).
#
# The model pin needs no attention when this advances a generation: the launcher resolves it from
# whatever the checkout defines (packages/sf1-launcher.nix's "The model pin, which is read from
# the checkout"). A fetch over SSH works without an agent -- the key is passphrase-less -- and
# BatchMode plus GIT_TERMINAL_PROMPT=0 make sure a credential problem fails fast instead of
# hanging a timer run on a prompt nobody can answer.
#
# No `Requires` on the timer: `Requires=` stop-propagates, so stopping the service would silently
# end the schedule. A timer activates its same-named service through `Timer.Unit` by default.
{ config, pkgs, ... }:
let
  checkout = "${config.home.homeDirectory}/Projects/Sapience/sf1-engine-release";
in
{
  systemd.user.services.sf1-release-update = {
    Unit = {
      Description = "Fast-forward the SF-1 release checkout to origin/main";
      ConditionPathExists = "${checkout}/.git";
    };
    Service = {
      Type = "oneshot";
      ExecStart =
        let
          script = pkgs.writeShellScript "sf1-release-update" ''
            export PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH"
            export GIT_TERMINAL_PROMPT=0
            export GIT_SSH_COMMAND="ssh -o BatchMode=yes"
            # Deliberately no `set -e`: every call below is guarded so this unit cannot end up
            # `failed`. It always reaches `exit 0`.

            git="$(command -v git || true)"
            if [ -z "$git" ]; then
              echo "sf1-release-update: no git on PATH; nothing done"
              exit 0
            fi

            branch="$("$git" -C "${checkout}" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
            if [ "$branch" != "main" ]; then
              echo "sf1-release-update: the release checkout is on '$branch', not main; left alone"
              exit 0
            fi

            if [ -n "$("$git" -C "${checkout}" status --porcelain 2>/dev/null || true)" ]; then
              echo "sf1-release-update: the release checkout has uncommitted changes; left alone"
              exit 0
            fi

            if ! "$git" -C "${checkout}" fetch --quiet origin main 2>&1; then
              echo "sf1-release-update: fetch of origin/main failed; left alone"
              exit 0
            fi

            before="$("$git" -C "${checkout}" rev-parse --short HEAD 2>/dev/null || true)"
            if "$git" -C "${checkout}" merge --ff-only --quiet FETCH_HEAD 2>&1; then
              after="$("$git" -C "${checkout}" rev-parse --short HEAD 2>/dev/null || true)"
              if [ "$before" = "$after" ]; then
                echo "sf1-release-update: already level with origin/main at $after"
              else
                echo "sf1-release-update: $before -> $after"
              fi
            else
              echo "sf1-release-update: origin/main does not fast-forward onto $before (local commits?); left alone"
            fi
            exit 0
          '';
        in
        "${script}";
    };
  };

  systemd.user.timers.sf1-release-update = {
    Unit = {
      Description = "Timer for the daily SF-1 release checkout fast-forward";
      # Note: no `Requires` here -- see module header comment.
    };
    Timer = {
      OnCalendar = "daily";
      RandomizedDelaySec = 1800;
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };
}
