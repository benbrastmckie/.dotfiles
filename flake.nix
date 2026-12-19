{
  description = "system config";

  inputs = {
    # Pinned to the stable release channel for near-100% binary cache hits
    # (Hydra fully builds the stable channel). nixpkgs-unstable stays on
    # unstable to feed pkgs-unstable + nix-ai-tools.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Frozen on purpose: this input names an exact nixpkgs revision, so `nix flake update`
    # cannot move it. It exists only to supply the Himalaya CLI at v1.2.0 with its `oauth2`
    # and `keyring` cargo features (overlays/himalaya-pin.nix); later upstream releases drop
    # both features and change the command tree. Move it only once the email wrappers in
    # modules/home/email/agent-tools/ are ported to the newer CLI.
    nixpkgs-himalaya.url = "github:NixOS/nixpkgs/567a49d1913ce81ac6e9582e3553dd90a955875f";
    # Frozen on purpose, same as nixpkgs-himalaya above: an exact revision `nix flake update`
    # cannot move. It exists only to supply `zotero` (overlays/zotero-pin.nix) from the last
    # revision whose Firefox ESR base compiles; current nixos-26.05 cannot build
    # firefox-esr-140 at all. Same zotero version, so nothing user-visible differs.
    nixpkgs-zotero.url = "github:NixOS/nixpkgs/1e8bc658fc985ef27ccd66d107d767b32bb7ef98";
    # Frozen on purpose, same as the two inputs above: an exact revision `nix flake update`
    # cannot move. It exists only to supply `excalidraw-cli`
    # (overlays/excalidraw-pin.nix), which landed in nixpkgs on 2026-11-09 and so reaches
    # neither nixos-26.05 nor the revision this lock holds `nixpkgs-unstable` at. Drop it once
    # `nixpkgs-unstable` can move past the r-V8 breakage documented in
    # modules/system/packages.nix.
    nixpkgs-excalidraw.url = "github:NixOS/nixpkgs/f13cc2263db2091fb4650f8029eb334455cbde33";
    # NOTE: this input floats on leanprover/lean4's default branch and is NOT the toolchain
    # source for the Comparator proof-verification packaging (packages/comparator.nix,
    # packages/lean-toolchain-bin.nix). That packaging fetches a specific, pinned release
    # tarball for the exact tag Comparator's own lean-toolchain file names
    # (v4.34.0-rc2) directly via fetchurl, since building Lean 4 from source via this input
    # is unnecessary weight for that use case. This input is kept, unpinned, for a possible
    # future consumer that wants to build Lean HEAD from source; it is currently unused.
    lean4 = {
      url = "github:leanprover/lean4";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Niri input - ENABLED (dual-session with GNOME)
    niri = {
      url = "github:YaLTeR/niri";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lectic = {
      url = "github:gleachkr/lectic";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Aeneas (Charon + Aeneas): Rust MIR -> LLBC -> Lean/Coq/F*/HOL4 verification pipeline.
    # Deliberately NOT `inputs.nixpkgs.follows`-ed: upstream pins its own nixpkgs for the
    # OCaml 5.2 toolchain Aeneas needs, and Charon pins its own Rust nightly; following our
    # nixpkgs (nixos-26.05) would break the build. Pinned to the exact revision the Logos
    # Verification toolchain expects (its charon-pin names charon a5591f6), so any move is
    # deliberate and made in lockstep with Verification's own pin. Binaries are substituted
    # from hacl.cachix.org (configured in modules/system/nix.nix) rather than compiled.
    aeneas.url = "github:AeneasVerif/aeneas/227f4e7ac70d687a6b1a4871b3304f5a1c6994bf";
    nix-ai-tools = {
      url = "github:numtide/nix-ai-tools";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    utils.url = "github:numtide/flake-utils";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    # sops-nix for age-based secrets management
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";
    # Declarative disk partitioning, used by hosts/pushpaka (a rented machine with no
    # pre-existing hardware-configuration.nix to generate from) to lay out its single disk.
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    # Note: MCPHub is loaded via lazy.nvim, not as a flake input
    # home-manager = {
    #   url = "github:nix-community/home-manager/release-23.11";
    # };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      nixpkgs-himalaya,
      nixpkgs-zotero,
      nixpkgs-excalidraw,
      home-manager,
      niri,
      lectic,
      nix-ai-tools,
      sops-nix,
      aeneas,
      disko,
      ...
    }:

    let
      inherit (nixpkgs) lib;
      system = "x86_64-linux";

      # Configure unstable packages with allowUnfree
      pkgs-unstable = import nixpkgs-unstable {
        inherit system;
        config = {
          allowUnfree = true;
          allowUnfreePredicate =
            pkg:
            builtins.elem (lib.getName pkg) [
              "claude-code"
            ];
        };
      };

      # Declared ahead of pkgs-rocm because that instance consumes it; see the note there.
      gradioPillowOverlay = import ./overlays/gradio-pillow.nix;

      # A second nixpkgs instance with ROCm as the build default, for the one consumer that
      # needs torch, torchaudio and torchcodec to agree on a single ROCm torch
      # (overlays/voxcpm-rocm.nix explains why `torchWithRocm` alone cannot do that).
      #
      # Its config is spelled out here rather than derived from nixpkgsConfig below, which
      # would be a cycle: nixpkgsConfig.overlays contains an overlay built FROM this instance.
      # Laziness happens to survive it today, but only because recursiveUpdate does not force
      # the overlay list's elements -- not a property to build on. No overlays are passed for
      # the same reason, and because this instance needs stock python3Packages.
      pkgs-rocm = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
          rocmSupport = true;
        };
        # The sole exception to the "no overlays" rule above: gradioPillowOverlay is
        # self-contained -- it curries no package set and references nothing outside the
        # fixed point -- so it cannot re-enter the cycle this instance exists to avoid.
        # Without it `voxcpm`'s python env fails to build at all. See the overlay's header.
        overlays = [ gradioPillowOverlay ];
      };

      # Import overlays from dedicated files
      claudeSquadOverlay = import ./overlays/claude-squad.nix;
      # unstable-packages overlay is curried: it needs pkgs-unstable partially applied
      unstablePackagesOverlay = import ./overlays/unstable-packages.nix pkgs-unstable;
      pythonPackagesOverlay = import ./overlays/python-packages.nix;
      # himalaya-pin overlay is curried: it needs the frozen package set partially applied
      himalayaPinOverlay = import ./overlays/himalaya-pin.nix nixpkgs-himalaya.legacyPackages.${system};
      # zotero-pin overlay is curried the same way, with its own frozen package set
      zoteroPinOverlay = import ./overlays/zotero-pin.nix nixpkgs-zotero.legacyPackages.${system};
      # excalidraw-pin overlay is curried the same way, with its own frozen package set
      excalidrawPinOverlay =
        import ./overlays/excalidraw-pin.nix
          nixpkgs-excalidraw.legacyPackages.${system};
      # voxcpm-rocm overlay is curried the same way, with the rocmSupport package set above
      voxcpmRocmOverlay = import ./overlays/voxcpm-rocm.nix pkgs-rocm;

      # Common nixpkgs configuration
      nixpkgsConfig = {
        inherit system;
        config = {
          allowUnfree = true;
        };
        overlays = [
          claudeSquadOverlay
          unstablePackagesOverlay
          pythonPackagesOverlay
          himalayaPinOverlay
          zoteroPinOverlay
          excalidrawPinOverlay
          voxcpmRocmOverlay
        ];
      };

      # Apply the overlays to the stable package set
      pkgs = import nixpkgs nixpkgsConfig;

      username = "benjamin";
      name = "Ben";

      # Shared specialArgs for both NixOS-integrated and standalone home-manager.
      # Both paths receive identical extraSpecialArgs so home.nix evaluates consistently.
      hmExtraSpecialArgs = {
        inherit pkgs-unstable;
        lectic = lectic.packages.${system}.lectic or lectic.packages.${system}.default or lectic;
        inherit nix-ai-tools;
        # Resolved Aeneas-flake packages, named to avoid shadowing pkgs.charon/pkgs.aeneas
        # (nixpkgs may carry same-named attributes).
        aeneas-charon = aeneas.packages.${system}.charon;
        aeneas-aeneas = aeneas.packages.${system}.aeneas;
      };

      # mkHost: factory for standard NixOS host configurations.
      # Accepts { hostname, extraModules ? [], extraSpecialArgs ? {} }.
      mkHost = import ./lib/mkHost.nix {
        inherit nixpkgs home-manager sops-nix;
        inherit
          nixpkgsConfig
          username
          name
          pkgs-unstable
          lectic
          nix-ai-tools
          aeneas
          system
          ;
        root = self;
      };
    in
    {
      # Two home-manager paths exist in parallel:
      #   1. NixOS-integrated (below)
      #      Updated by: sudo nixos-rebuild switch --flake .#<host>
      #   2. Standalone homeConfigurations (bottom of file)
      #      Updated by: home-manager switch --flake .#benjamin
      # Both evaluate home.nix with the same overlays. update.sh runs both
      # in sequence to keep them in sync. Both install home.packages into the one
      # ~/.nix-profile (useUserPackages = false), so whichever activated last owns it.
      nixosConfigurations = {
        nandi = mkHost {
          hostname = "nandi";
          extraModules = [ ./hosts/nandi/default.nix ];
        };

        hamsa = mkHost {
          hostname = "hamsa";
          extraModules = [ ./hosts/hamsa/default.nix ];
        };

        garuda = mkHost { hostname = "garuda"; };

        # ISO configuration — uses nixpkgs CD template; kept explicit (not via mkHost)
        # because it needs the installer module and custom iso specialArgs (niri).
        iso = lib.nixosSystem {
          inherit system;
          modules = [
            ./configuration.nix
            "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
            { networking.hostName = "nixos-iso"; }

            # sops-nix for age-based secrets management
            sops-nix.nixosModules.sops

            # Apply our unstable packages overlay globally
            { nixpkgs = nixpkgsConfig; }

            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                # Same profile as the standalone path; see lib/mkHost.nix.
                useUserPackages = false;
                # Same rationale as lib/mkHost.nix's own backupFileExtension.
                backupFileExtension = "hm-bak";
                users.${username} = import ./home.nix;
                extraSpecialArgs = hmExtraSpecialArgs;
              };
            }
            ./hosts/iso/default.nix
          ];
          specialArgs = {
            inherit username;
            inherit name;
            inherit pkgs-unstable;
            inherit niri; # Enabled for dual-session with GNOME
            inherit system; # Consumed by hosts/iso/default.nix (nixpkgs.hostPlatform)
            lectic = lectic.packages.${system}.lectic or lectic.packages.${system}.default or lectic;
          };
        };

        # Rented Hetzner Cloud solving machine — summoned for an offload build, then deleted.
        # See hosts/pushpaka/README.md and docs/hetzner.md for the pin criterion, the
        # pin-drift behaviour, and the route decision.
        pushpaka = mkHost {
          hostname = "pushpaka";
          extraModules = [
            disko.nixosModules.disko
            ./hosts/pushpaka/default.nix
          ];
        };

        # USB Installer configuration
        usb-installer = mkHost {
          hostname = "usb-installer";
          extraModules = [
            "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
            ./hosts/usb-installer/default.nix
          ];
          extraSpecialArgs = {
            inherit niri;
          };
        };
      };

      # Standalone home-manager: installs into ~/.nix-profile/, as the NixOS-integrated path does.
      # Enables quick home-only rebuilds without sudo (home-manager switch --flake .#benjamin).
      # Must stay in sync with the NixOS-integrated home-manager above — update.sh runs both.
      homeConfigurations = {
        benjamin = home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          modules = [
            ./home.nix
          ];
          extraSpecialArgs = {
            inherit username;
            inherit name;
          }
          // hmExtraSpecialArgs;
          # Both the NixOS-integrated and standalone paths now resolve lectic to the built
          # package via hmExtraSpecialArgs (see the shared `lectic = lectic.packages.${system}...`
          # expression above); no per-path override is needed.
        };
      };

      # RFC 166 official formatter. pkgs.nixfmt-rfc-style is a deprecated alias of this same
      # derivation in this repo's pinned nixpkgs (nixos-26.05) — use pkgs.nixfmt directly to
      # avoid the deprecation warning. Run via `nix fmt`.
      formatter.${system} = pkgs.nixfmt;

      # -------------------------------------------------------------------------------------
      # The CI gate. Every lint lives here as a flake check rather than as a step in
      # .github/workflows/ci.yml, so `nix flake check` is ONE command that reproduces CI exactly
      # -- by hand, from the pre-push hook (scripts/install-git-hooks.sh), or on a runner, where
      # ci.yml does nothing but invoke it. A lint reachable only through a workflow file cannot
      # be run locally without re-typing it, which is the whole reason for this arrangement;
      # packages/sapience-flake/checks/default.nix makes the same argument for that flake
      # ("evidence only the CI can reproduce is not evidence").
      #
      # DELIBERATELY NOT COVERED: building a host's system closure or the home-manager
      # generation. `nix flake check` EVALUATES every nixosConfigurations.* entry, which is what
      # catches a mistyped option or a broken module; BUILDING them pulls multi-gigabyte closures
      # that do not fit a GitHub runner's disk. The real build is what scripts/update.sh does on
      # the machine itself.
      # -------------------------------------------------------------------------------------
      checks.${system} =
        let
          # Each check sees only the files its linter actually reads, so it is rerun when those
          # change and reused from the store otherwise.
          nixSrc = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [
              (lib.fileset.fileFilter (f: f.hasExt "nix") ./.)
              ./statix.toml # statix reads its config from the working directory
            ];
          };

          shellSrc = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [
              (lib.fileset.fileFilter (f: f.hasExt "sh") ./scripts)
              (lib.fileset.fileFilter (f: f.hasExt "sh") ./tests)
              ./.githooks # tracked git hooks; named for git, so they carry no .sh extension
            ];
          };

          mkCheck =
            name: src: deps: script:
            pkgs.runCommandLocal "check-${name}" { nativeBuildInputs = deps; } ''
              cd ${src}
              ${script}
              touch "$out"
            '';
        in
        {
          statix = mkCheck "statix" nixSrc [ pkgs.statix ] "statix check";

          # Two details are LOAD-BEARING; get either wrong and this check passes while
          # analysing nothing:
          #
          #   1. --fail. Without it deadnix prints its findings and still exits 0.
          #   2. Paths come from `find`, never from `--exclude <pattern> .`. `--exclude` takes a
          #      VARIADIC list, so a trailing `.` is absorbed as one more exclude pattern --
          #      excluding the whole tree -- and it matches literal paths, not globs, so a
          #      pattern like 'hosts/*/hardware-configuration.nix' matches nothing regardless.
          #
          # hosts/*/hardware-configuration.nix is skipped because nixos-generate-config writes
          # it and stamps it "Do not modify this file!"; its unused `pkgs` argument is upstream's
          # to make. The find predicate covers any host added later with no edit here.
          deadnix = mkCheck "deadnix" nixSrc [ pkgs.deadnix ] ''
            find . -name '*.nix' -not -path './hosts/*/hardware-configuration.nix' -print0 \
              | xargs -0 deadnix --fail
          '';

          # An explicit file list, not a directory argument: nixfmt deprecated the latter.
          nixfmt = mkCheck "nixfmt" nixSrc [ pkgs.nixfmt ] ''
            find . -name '*.nix' -print0 | xargs -0 nixfmt --check
          '';

          # `nix flake check` traverses nixosConfigurations, so home.nix is evaluated -- but
          # only through the NixOS-integrated home-manager path. `homeConfigurations` is not a
          # standard flake output: Nix prints "checking flake output 'homeConfigurations'" and
          # traverses nothing. scripts/update.sh builds that standalone path too (it
          # activates last, so it is the generation ~/.nix-profile ends up on), so this check is what keeps a green CI from hiding a broken
          # `home-manager switch --flake .#benjamin`.
          #
          # unsafeDiscardStringContext is what keeps this an EVALUATION check. Reading .drvPath
          # forces the generation to be evaluated end to end -- which is the coverage wanted,
          # since that is where a bad option or missing attribute surfaces -- but interpolating
          # it with its string context intact would make the check depend on the derivation's
          # OUTPUTS, i.e. actually build the multi-gigabyte closure. Discarding the context
          # keeps the evaluation and drops the build.
          home-eval = pkgs.runCommandLocal "check-home-eval" { } ''
            printf '%s\n' ${lib.escapeShellArg (builtins.unsafeDiscardStringContext self.homeConfigurations.benjamin.activationPackage.drvPath)} > "$out"
          '';

          # Covers scripts/, tests/ and the tracked git hooks -- the shell half of this repo,
          # which Nix itself never type-checks.
          shellcheck = mkCheck "shellcheck" shellSrc [ pkgs.shellcheck ] ''
            find . -type f \( -name '*.sh' -o -path './.githooks/*' \) -print0 \
              | xargs -0 shellcheck --external-sources
          '';
        };

      devShells.${system} = {
        default = pkgs.mkShellNoCC {
          packages = [
            pkgs.nixfmt
            pkgs.statix
            pkgs.deadnix
          ];
        };

        # `nix develop .#voxcpm` -- for work that needs the interpreter itself rather than the
        # `voxcpm` CLI: trying LoRA fine-tuning, reading the library's own source, or driving
        # the model from a script of your own.
        #
        # It reuses the package's python env through passthru instead of restating the
        # dependency list, so the shell and the CLI cannot drift apart. The venv bootstrap is
        # NOT repeated here; run `voxcpm-benchmark` (or `voxcpm`) once to create it, then
        # `source "$VOXCPM_VENV/bin/activate"` to get the five PyPI-only packages on sys.path
        # too. Without that, `import voxcpm` fails and torch still works -- which is the right
        # split for poking at torch/ROCm on its own.
        voxcpm = pkgs-rocm.mkShellNoCC {
          packages = [
            pkgs.voxcpm
            pkgs.voxcpm.passthru.pythonEnv
            pkgs-rocm.rocmPackages.rocminfo
            pkgs-rocm.rocmPackages.rocm-smi
          ];

          shellHook = ''
            state="''${XDG_STATE_HOME:-$HOME/.local/state}/voxcpm"
            export VOXCPM_VENV="$state/venv-${pkgs.voxcpm.version}"
            export HF_HOME="$state/hf"
            export MIOPEN_USER_DB_PATH="$state/miopen"
            export MIOPEN_CUSTOM_CACHE_DIR="$state/miopen"
            # Selects AOTriton's fused attention on RDNA 3.5; see packages/voxcpm.nix's
            # prelude comment and docs/voxcpm.md for what it is and is not worth here.
            export TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL=1
            mkdir -p "$MIOPEN_USER_DB_PATH"

            echo "voxcpm ${pkgs.voxcpm.version} dev shell (gfx1150 / ROCm)"
            echo "  rocminfo | grep gfx            check the GPU is enumerated"
            echo "  voxcpm-benchmark ref.wav       measure RTF (bootstraps the venv)"
            echo "  voxcpm-benchmark ref.wav cpu   same, on CPU, to compare"
            echo "  \$VOXCPM_VENV                   $VOXCPM_VENV"
          '';
        };
      };
    };
}
