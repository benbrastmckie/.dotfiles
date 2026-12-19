#!/usr/bin/env bash

set -e

echo "===> Updating dotfiles..."

# Flag parsing: a single scan over "$@" so flags work regardless of
# order or position. Fixes a pre-existing bug where --update was only checked
# at $1/$2 and --no-check only at $1, so `./update.sh --update --no-check`
# silently ignored --no-check.
DO_UPDATE=0
DO_NO_CHECK=0
CHECKPOINT="${UPDATE_CHECKPOINT:-0}"
for arg in "$@"; do
  case "$arg" in
    --update)
      DO_UPDATE=1
      ;;
    --no-check)
      DO_NO_CHECK=1
      ;;
    --checkpoint)
      CHECKPOINT=1
      ;;
  esac
done

# Git checkpoint is opt-in only. The prior unconditional
# `git add -A && git commit` swept unrelated concurrent-session changes into
# misattributed commits during orchestration (incidents 6ba1f4e, 02f806d).
# Pass --checkpoint or set UPDATE_CHECKPOINT=1 to auto-commit a dirty tree
# before updating; otherwise the script refuses to proceed on a dirty tree so
# unrelated changes are never swept into an auto-commit.
if ! git diff-index --quiet HEAD -- 2>/dev/null; then
  if [ "$CHECKPOINT" = "1" ]; then
    echo "===> Creating git checkpoint before update..."
    git add -A
    git commit -m "checkpoint: auto-commit before update

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
    echo "===> Checkpoint created"
  else
    echo "===> ERROR: working tree is dirty; refusing to proceed without an explicit checkpoint opt-in." >&2
    echo "===> Pass --checkpoint or set UPDATE_CHECKPOINT=1 to auto-commit the dirty tree first," >&2
    echo "===> or commit/stash your changes manually and re-run." >&2
    exit 1
  fi
else
  echo "===> No uncommitted changes, skipping checkpoint"
fi

# Update flake inputs — opt-in only. Auto-updating on every rebuild
# outran Hydra and forced local source builds. Run `./update.sh --update` to
# deliberately bump inputs (respecting Hydra cadence); the default path keeps
# the pinned flake.lock.
if [ "$DO_UPDATE" = "1" ]; then
  echo "===> Updating flake inputs..."
  nix flake update
else
  echo "===> Keeping pinned flake.lock (pass --update to bump inputs)"
fi

# Get the hostname
HOSTNAME=$(hostname)
echo "===> Detected hostname: $HOSTNAME"

# Cap concurrent build jobs to avoid OOM on heavy C++ packages.
# Override per-invocation with: NIX_MAX_JOBS=1 ./update.sh
MAX_JOBS="${NIX_MAX_JOBS:-4}"
echo "===> Build job cap: --max-jobs $MAX_JOBS"

# --no-check is accepted but has no effect. Both rebuilds below pass
# `--option allow-import-from-derivation false` UNCONDITIONALLY -- docs/testing.md and
# docs/unstable-packages.md document it as the standing build flag for this repo -- so there is
# nothing for the flag to switch on. It is kept, and says so out loud, because the spelling is
# in those docs and in muscle memory.
if [ "$DO_NO_CHECK" = "1" ]; then
  echo "===> Note: --no-check is a no-op (import-from-derivation is always disabled)."
fi

# Rebuild NixOS configuration (includes NixOS-integrated home-manager -> ~/.nix-profile/)
echo "===> Rebuilding NixOS configuration..."
sudo nixos-rebuild switch --flake ".#$HOSTNAME" --max-jobs "$MAX_JOBS" --option allow-import-from-derivation false

# Rebuild standalone home-manager (-> the same ~/.nix-profile/)
# Both paths evaluate the same home.nix; running both keeps them in sync.
#
# -b renames an unmanaged file out of the way rather than aborting activation when a newly
# managed path already exists on disk. This pin of home-manager has no module-level option the
# standalone path can read, so the extension is spelled here and must match
# lib/mkHost.nix's `home-manager.backupFileExtension`; a mismatch would let the two paths each
# keep their own backup of the same file under a different suffix.
echo "===> Rebuilding Home Manager configuration..."
home-manager switch --flake .#benjamin -b hm-bak --max-jobs "$MAX_JOBS" --option allow-import-from-derivation false

echo "===> Dotfiles update complete!"
