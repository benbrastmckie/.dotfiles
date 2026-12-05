# Overlay providing packages sourced from nixpkgs-unstable or custom derivations.
# pkgs-unstable must be passed in by the caller (injected via flake.nix let block).
# Add packages here that require unstable versions or custom builds.
pkgs-unstable: final: prev: {
  # Window Manager - ENABLED (dual-session with GNOME)
  inherit (pkgs-unstable) niri; # Active development with frequent improvements

  # Applications
  claude-code = final.callPackage ../packages/claude-code.nix { }; # Latest AI capabilities (custom build)
  # opencode = pkgs-unstable.opencode; # AI coding agent built for the terminal (sst/opencode)
  opencode = final.callPackage ../packages/opencode.nix { }; # Latest release (custom build, bypasses nixpkgs lag)
  inherit (pkgs-unstable) gemini-cli; # Google Gemini AI CLI tool
  loogle = final.callPackage ../packages/loogle.nix { }; # Lean 4 Mathlib search tool (wrapper)
  aristotle = final.callPackage ../packages/aristotle.nix { }; # AI theorem prover with Lean
  zot = final.callPackage ../packages/zot.nix { }; # Zotero CLI (zotero-cli-cc wrapper, uvx-fetched)
  slidev = final.callPackage ../packages/slidev.nix { }; # Presentation slides from Markdown
  sf1-dev = final.callPackage ../packages/sf1-dev.nix { }; # Launches the SF-1 checkout under development (wrapper; key read from sops at run time)
  sf1-engine-python = final.callPackage ../packages/sf1-engine-python.nix { }; # Engine python for the SF-1 local KO store and lab engine role: deps from Nix, engram's own code read live from the checkout (modules/home/services/sf1-local-memory.nix)
  sf1-embed-python = final.callPackage ../packages/sf1-embed-python.nix { }; # Deliberately torch-free embedder python for SF-1's local index server (modules/home/services/sf1-local-memory.nix)
  playwright-mcp = final.callPackage ../packages/playwright-mcp.nix { }; # Latest version, reuses cached browser (deliberately shadows nixpkgs' derivation)
  kooha = import ../packages/kooha.nix prev.kooha final.gst_all_1; # Screen recorder with full GStreamer plugin support
  meetily = final.callPackage ../packages/meetily.nix { }; # AI meeting assistant (official .deb repackaged; not in nixpkgs)
  landrun = final.callPackage ../packages/landrun.nix { }; # Pinned v0.1.17 (deliberately shadows nixpkgs' 0.1.15 -- recursive ELF ldd resolution Comparator's sandboxed calls depend on; see packages/landrun.nix and packages/README.md)
  lean-toolchain-bin = final.callPackage ../packages/lean-toolchain-bin.nix { }; # Prebuilt Lean v4.34.0-rc2 (FOD fetch + offline unpack), pinned to Comparator's own lean-toolchain
  comparator-lean4export-resolve = final.callPackage ../packages/lean4export.nix { }; # Toolchain-keyed lean4export resolver (not a fixed binary) for Comparator's COMPARATOR_LEAN4EXPORT contract
  comparator = final.callPackage ../packages/comparator.nix { }; # Real pinned Lean proof-verification checker derivation (binary + fixtures + fake-landrun.sh)

  # Custom wrappers extracted from modules/system/packages.nix.
  # zathura/sioyek are self-referential (wrapper name == wrapped package name), so use
  # positional import with prev.X — NOT callPackage — to avoid infinite recursion (kooha pattern).
  zathura = import ../packages/zathura-x11.nix prev.zathura final.writeShellScriptBin;
  sioyek = import ../packages/sioyek-wayland.nix prev.sioyek final.writeShellScriptBin;
  polkit-gnome-authentication-agent-1 =
    final.callPackage ../packages/polkit-gnome-agent-wrapper.nix
      { };

  # TTS/STT Models
  piper = final.callPackage ../packages/piper-bin.nix { }; # Piper TTS prebuilt binary (no onnxruntime compile)
  piper-voice-en-us-lessac-medium = final.callPackage ../packages/piper-voices.nix { }; # Piper TTS voice model
  vosk-model-small-en-us = final.callPackage ../packages/vosk-models.nix { }; # Vosk STT language model
  whisper-ggml-models = final.callPackage ../packages/whisper-ggml-models.nix { }; # Whisper ggml weights (base.en, small.en) for the meeting recorder

  # Add other packages that benefit from using unstable below
  # Format: package-name = pkgs-unstable.package-name; # Reason for using unstable
}
