# Overlay supplying `excalidraw-cli` from a frozen nixpkgs revision.
#
# The caller (flake.nix) passes the package set of the `nixpkgs-excalidraw` input, which is
# locked to one revision and is not moved by `nix flake update`.
#
# `excalidraw-cli` landed in nixpkgs on 2026-11-09 and so reaches neither nixos-26.05 nor the
# revision flake.lock holds `nixpkgs-unstable` at. That lock is held deliberately -- a newer
# unstable breaks r-V8 and with it gt -> gtsummary (see modules/system/packages.nix) -- so the
# CLI gets its own narrow input rather than forcing that lock forward.
#
# Fold this into `pkgs-unstable` and drop both the input and this overlay once
# `nixpkgs-unstable` can move again, at which point `pkgs-unstable.excalidraw-cli` resolves
# without a dedicated revision.
pkgs-excalidraw: _final: _prev: {
  inherit (pkgs-excalidraw) excalidraw-cli;
}
