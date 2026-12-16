# Nix daemon settings, GC, nix-ld, and nixpkgs configuration.
# deadnix: skip
{ pkgs, lib, ... }:
{
  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.input-fonts.acceptLicense = true;

  # Enable useful Nix features
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true; # Optimize the Nix store automatically
      # Resource limits to prevent OOM on heavy C++ builds. max-jobs * cores caps
      # concurrent compile units; budget roughly 2GB per unit for
      # onnxruntime-class packages. This default is sized for the smallest host
      # the flake builds, so a host with more memory than cores raises it in its
      # own hosts/<name>/default.nix rather than editing this shared module.
      max-jobs = lib.mkDefault 2;
      cores = lib.mkDefault 6;
      # HACL*/Aeneas project cache; serves the pinned aeneas/charon outputs so they are
      # fetched instead of compiled from source (see the aeneas flake input comment).
      substituters = [ "https://hacl.cachix.org" ];
      trusted-public-keys = [ "hacl.cachix.org-1:FzsZ2xsByOwKwIWNPII7yMOelJNDZ12mDAj3d1eGX0c=" ];
    };
    # 14d rather than 30d: the store reached 106G on this host, of which only ~7G was
    # genuinely dead with every generation still rooted -- the bulk is retained
    # generations. Halving the window reclaims that gradually through the weekly timer
    # instead of requiring a `nix-collect-garbage -d`, which would drop every boot-menu
    # rollback target but the current one. auto-optimise-store above already hardlinks
    # identical files across versions, so the retained set costs less than its size suggests.
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  # Enable nix-ld for running unpatched dynamic binaries
  # (required for elan/Lean toolchains, Playwright/Chromium, and other foreign binaries)
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      # Core C/C++ runtime
      stdenv.cc.cc.lib
      zlib
      gmp
      # Chromium/Playwright dependencies
      glib
      nss
      nspr
      atk
      at-spi2-atk
      cups
      dbus
      libdrm
      gtk3
      pango
      cairo
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxcb
      libgbm
      expat
      alsa-lib
      libxkbcommon
    ];
  };
}
