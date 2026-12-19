# lib/mkHost.nix — centralizes the repeated nixpkgs.lib.nixosSystem pattern.
#
# Usage in flake.nix:
#   mkHost = import ./lib/mkHost.nix { ... inherit (inputs) nixpkgs home-manager sops-nix; ... };
#   nandi = mkHost { hostname = "nandi"; extraModules = []; extraSpecialArgs = {}; };
{
  nixpkgs,
  home-manager,
  sops-nix,
  nixpkgsConfig,
  username,
  name,
  pkgs-unstable,
  lectic,
  nix-ai-tools,
  aeneas,
  system,
  # root: absolute path to the dotfiles repository root (pass as `self` or `./.` from flake.nix)
  root,
}:

{
  hostname,
  extraModules ? [ ],
  extraSpecialArgs ? { },
}:

nixpkgs.lib.nixosSystem {
  inherit system;
  modules = [
    "${root}/configuration.nix"
    "${root}/hosts/${hostname}/hardware-configuration.nix"
    { networking.hostName = hostname; }

    # sops-nix for age-based secrets management
    sops-nix.nixosModules.sops

    # Apply our overlays globally
    { nixpkgs = nixpkgsConfig; }

    home-manager.nixosModules.home-manager
    {
      home-manager = {
        useGlobalPkgs = true;
        # false, so this instance installs home.packages into ~/.nix-profile -- the same
        # profile the standalone homeConfigurations path installs into. With true, packages
        # go to /etc/profiles/per-user/<user> and every activation of this instance
        # (each boot included) removes home-manager-path from ~/.nix-profile, leaving every
        # ~/.nix-profile/... path dangling until the next standalone switch. See
        # docs/dual-home-manager.md.
        useUserPackages = false;

        # Rename an unmanaged file out of the way instead of aborting activation when a newly
        # managed path already exists on disk. Without this, adding a `programs.<x>` module
        # that owns a config file fails hard for anyone who already wrote that file by hand:
        # linkGeneration refuses to clobber it and exits 1. On this path that failure arrives
        # as `home-manager-<user>.service` failing *after* the system half of the switch has
        # already activated, so a package moved from `environment.systemPackages` to a
        # `programs.<x>` module in one commit ends up installed in neither profile.
        #
        # The standalone path cannot read this option; it takes the same extension from
        # `-b` in scripts/update.sh, which must be kept in step with the value here. Both set
        # HOME_MANAGER_BACKUP_EXT for the activation script, so the two agree on the suffix and
        # neither re-backs-up what the other already moved.
        #
        # Backup collisions are left fatal (home-manager's own default). A second backup of the
        # same path means a file this configuration already claimed was replaced by a real file
        # again, and the earlier .hm-bak is more likely to hold the edits worth keeping.
        backupFileExtension = "hm-bak";

        users.${username} = import "${root}/home.nix";
        extraSpecialArgs = {
          inherit pkgs-unstable;
          lectic = lectic.packages.${system}.lectic or lectic.packages.${system}.default or lectic;
          inherit nix-ai-tools;
          # Resolved Aeneas-flake packages; see flake.nix's hmExtraSpecialArgs for the
          # matching entries used by the standalone home-manager path.
          aeneas-charon = aeneas.packages.${system}.charon;
          aeneas-aeneas = aeneas.packages.${system}.aeneas;
        };
      };
    }
  ]
  ++ extraModules;
  specialArgs = {
    inherit username;
    inherit name;
    inherit pkgs-unstable;
    lectic = lectic.packages.${system}.lectic or lectic.packages.${system}.default or lectic;
  }
  // extraSpecialArgs;
}
