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
  # The SF-1 launcher, one instance per line, from packages/sf1-launcher.nix. `sf1` is the
  # release line (the sf1-engine-release worktree), `sf1-dev` the working line
  # (integration/work in the sf1-engine checkout). The two
  # SF1_HOME/SF1_STORE pairs below MUST stay distinct: the launcher rewrites
  # $SF1_HOME/opencode/opencode.jsonc on every start, so a shared home lets whichever line ran
  # last own the provider block and the model route for both. `sf1-dev` keeps the launcher's own
  # historical defaults (~/.sf1, ~/.sapience/lab/sf1-daily) so its existing session history stays
  # where it is; the release line is the one given new directories.
  sf1 = final.callPackage ../packages/sf1-launcher.nix {
    lineName = "sf1";
    checkout = "/home/benjamin/Projects/Sapience/sf1-engine-release";
    sf1Home = "$HOME/.sf1-release";
    store = "$HOME/.sapience/lab/sf1-release";
    envPrefix = "SF1_REL";
    # The alias this tree's own MODELS catalogue defines; an absent alias is a RouteError and
    # SF-1 does not start (see packages/sf1-launcher.nix's "The model pin, which is per-line").
    model = "opus-5.6";
    sf1-engine-python = final.sf1-engine-python-release;
  };
  sf1-dev = final.callPackage ../packages/sf1-launcher.nix {
    lineName = "sf1-dev";
    checkout = "/home/benjamin/Projects/Sapience/sf1-engine";
    sf1Home = "$HOME/.sf1";
    store = "$HOME/.sapience/lab/sf1-daily";
    envPrefix = "SF1_DEV";
    # This tree's catalogue names the 5.6 generation. The pin stays per-line rather than
    # shared because each line's alias is checked against its own checkout's MODELS table,
    # and the two checkouts can sit on different generations.
    model = "opus-5.6";
    # Switches only the working line's launcher knows (each reads as 0 occurrences in the
    # release tree's own sf1.ts, so they are omitted there rather than set and ignored).
    extraEnv = {
      SF1_WORK_TO_CC = "off";
      SF1_ROOM = "on";
      SF1_ROOM_ME = "benjamin";
      SF1_ROOM_NO_NOTIFY = "1";
      SF1_MAIN_ROLL_CHARS = "20000000";
      SF1_CONFIRM = "off";
      SF1_FOOTER = "off";
    };
  };
  sf1-room = final.callPackage ../packages/sf1-room.nix { }; # Ben's terminal view of the oliver-ben shared SF-1 project room (wrapper over sf1-engine's room client)
  sf1-engine-python = final.callPackage ../packages/sf1-engine-python.nix { }; # Engine python for the working line: deps from Nix, engram's own code read live from the checkout (sf1-dev's SF1_ENGINE_PY)
  # The same environment aimed at the release worktree, so `sf1` runs release TypeScript against
  # release engram rather than reaching back into the working checkout. The checkout path is a
  # build-time input of the symlink target, which is why this needs its own instance at all.
  sf1-engine-python-release = final.callPackage ../packages/sf1-engine-python.nix {
    checkout = "/home/benjamin/Projects/Sapience/sf1-engine-release";
  };
  sf1-embed-python = final.callPackage ../packages/sf1-embed-python.nix { }; # Deliberately torch-free embedder python, available for provisioning an embedder; no current consumer (SF1_LOCAL_INDEX defaults to off)
  sapience-dev = final.callPackage ../packages/sapience-dev.nix { }; # Launches the Sapience App checkout in the browser (wraps its scripts/dev.sh; engine shimmed onto the local engram source, key read from sops at run time)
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
