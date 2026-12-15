# Host module for pushpaka: a rented Hetzner Cloud solving machine, summoned for an offload
# build and then deleted. See hosts/pushpaka/README.md for the install command and the
# delete-never-power-off billing rule, and docs/hetzner.md for the pin criterion and the
# pin-drift behaviour.
#
# `lib.mkForce` is required, not `lib.mkDefault`, everywhere this file overrides a shared
# module's setting below: modules/system/boot.nix sets `loader.systemd-boot.enable = true` as
# a plain `true`, which only `mkForce` can override.
{
  config,
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [ ./disko.nix ];

  # ==========================================================================
  # Closure reduction: this host is billed and headless, not a desktop.
  # ==========================================================================
  # modules/system/default.nix's always-on import list is unconditionally a desktop factory:
  # desktop.nix (X11/GDM/GNOME), audio.nix (PipeWire/Bluetooth/rtkit), packages.nix (a long
  # GUI-heavy environment.systemPackages list), and mkHost's own home-manager wiring (the full
  # home.nix desktop/email/Zotero/meeting-recorder stack). Every force below is `lib.mkForce`,
  # not `lib.mkDefault`, because every option it overrides is set as a plain value (not already
  # a default) in the module it comes from.

  # Re-adds `elan` explicitly: this `environment.systemPackages` override REPLACES
  # `modules/system/packages.nix`'s own GUI-heavy list rather than appending to it, so `elan`'s
  # presence here is load-bearing and must not be "tidied away" as a duplicate of that module's
  # own `elan` entry (see WORK(1): the whole point of this host is that an elan-managed
  # toolchain runs under nix-ld exactly as it does on this machine, never a Nix-provided Lean).
  #
  # `config.environment.corePackages ++ config.environment.defaultPackages` MUST be included
  # explicitly in this forced list — this is the one genuinely load-bearing correction a real
  # install caught: `environment.systemPackages = config.environment.corePackages ++
  # config.environment.defaultPackages;` in nixpkgs's own
  # `nixos/modules/config/system-path.nix` sets `environment.systemPackages` itself, at the same
  # (normal) priority as `modules/system/packages.nix`'s list, so a bare `lib.mkForce [...]`
  # here does not just replace packages.nix's contribution — it discards NixOS's own baseline
  # too (`bashInteractive`, `coreutils-full`, `findutils`, `gnugrep`, `gnused`, `util-linux`,
  # `stdenv.cc.libc`, and the rest of `corePackages`/`defaultPackages`), since the module system
  # keeps only the lowest-priority (most forceful) definitions for a given option and discards
  # every other definition entirely, regardless of which module provided it. A first attempt
  # that omitted this produced a target system with no `/bin/bash`: `nixos-anywhere`'s chroot
  # step failed with "chroot: failed to run command
  # '/nix/var/nix/profiles/system/sw/bin/bash': No such file or directory", confirmed by
  # inspecting the target's own `/mnt/nix/store` after the failed install. `environment.corePackages`
  # and `environment.defaultPackages` are public options (not internal), so reading them back
  # here is unaffected by this file's own force on `systemPackages`.
  environment.systemPackages = lib.mkForce (
    config.environment.corePackages
    ++ config.environment.defaultPackages
    ++ (with pkgs; [
      elan
      git
      curl
      gnumake
      gcc
      python3
      neovim
      tmux
      ripgrep
      fd
      htop
    ])
  );

  # Graphical surface and audio, forced off by option name in one `services` block (statix's
  # repeated-keys check rejects re-opening `services.*` separately per line): desktop.nix and
  # audio.nix set each of these as a plain `true`, so forcing `environment.systemPackages`
  # alone does not reach any of them. `blueman` is included because audio.nix's
  # `services.blueman.enable = lib.mkIf (!config.services.desktopManager.gnome.enable) true;`
  # means disabling GNOME above would otherwise FLIP blueman ON, the opposite of "headless" —
  # caught by re-deriving the enumeration from HEAD rather than assuming the gnome force alone
  # is sufficient. No always-on module sets displayManager auto-login (only
  # hosts/usb-installer/default.nix does, which is not in pushpaka's module list) — confirmed
  # by search, nothing to force for that one.
  services = {
    xserver.enable = lib.mkForce false;
    displayManager.gdm.enable = lib.mkForce false;
    desktopManager.gnome.enable = lib.mkForce false;
    gnome = {
      gnome-settings-daemon.enable = lib.mkForce false;
      gnome-online-accounts.enable = lib.mkForce false;
      evolution-data-server.enable = lib.mkForce false;
      gnome-keyring.enable = lib.mkForce false;
      gnome-remote-desktop.enable = lib.mkForce false;
    };
    pipewire = {
      enable = lib.mkForce false;
      alsa.enable = lib.mkForce false;
      pulse.enable = lib.mkForce false;
      jack.enable = lib.mkForce false;
      wireplumber.enable = lib.mkForce false;
    };
    blueman.enable = lib.mkForce false;

    # Without this, the installed machine is unreachable and Phase 5 cannot proceed.
    openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
    };
  };
  security.rtkit.enable = lib.mkForce false;
  hardware.bluetooth.enable = lib.mkForce false;

  # home-manager.users.${username}'s per-user value is a submodule-typed option: mkHost's own
  # `home-manager.users.${username} = import home.nix;` definition and this one are two
  # separate module-system definitions at the same option path, so `lib.mkForce` on this
  # definition causes NixOS's module merge to drop the other definition entirely rather than
  # merging the two home.nix-and-this-file module sets together — verified by evaluation below
  # (the openssh-authorized-keys criterion exists because `${username}`'s home-manager
  # generation would otherwise carry the full desktop/email/Zotero/meeting-recorder stack).
  home-manager.users.${username} = lib.mkForce {
    # Matches home.nix's own frozen stateVersion (see its comment) rather than introducing a
    # second value for this one host.
    home.stateVersion = "24.11";
  };

  users.users = {
    root.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKYimx8+F2HVySxMYnMpHjo/VAWNYwl7iWl9q/3DYvo6 benbrastmckie@gmail.com"
    ];
    ${username}.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKYimx8+F2HVySxMYnMpHjo/VAWNYwl7iWl9q/3DYvo6 benbrastmckie@gmail.com"
    ];
  };

  # ==========================================================================
  # Zero secrets: sops-nix has nothing to decrypt, so first activation cannot fail on a
  # missing age key.
  # ==========================================================================
  # modules/system/secrets.nix declares six secrets unconditionally (zotero_api_key,
  # anthropic_api_key, sapience_token, hcloud_token, subq_api_key, typesafe_api_key), none of
  # which has any use on a headless solving host. `secrets/secrets.yaml` is encrypted to
  # exactly one age recipient, so the alternative (`nixos-anywhere --extra-files` to pre-seed
  # `sops.age.keyFile`) would mean copying the single private key that decrypts EVERY secret in
  # this repository onto an ephemeral machine rented from a third party — a materially worse
  # trade than declaring no secrets at all. `--extra-files` remains the right answer the day
  # this host genuinely needs a secret.
  #
  # `sops.age.keyFile` still points at a path that will not exist on this machine
  # (confirmed: no home-manager module, zotero-env.nix, zotero.nix, or sapience.nix, reaches
  # this host — all were already displaced above by forcing home-manager.users.${username} to
  # a minimal module). With zero secrets declared, sops-nix's activation step has nothing to
  # decrypt and the missing key file stops mattering. The three remaining consumers named in
  # the plan are shell exports in modules/system/shell.nix guarded by `test -r
  # /run/secrets/...` (fish) / `[ -r /run/secrets/... ]` (bash) — confirmed by reading that
  # file — so each one degrades to an unset/empty variable rather than failing.
  sops.secrets = lib.mkForce { };

  # Hetzner Cloud's x86 VM types are hypothesized to boot legacy BIOS (see Phase 1's Scope
  # Hypothesis in the implementation plan) — confirm against the real server's rescue system
  # before installing, and correct disko.nix's `device` binding if it turns out to be UEFI
  # instead. `boot.loader.grub.devices` is NOT set here: disko.nix's `EF02` boot partition
  # makes disko itself inject `boot.loader.grub.devices = [ device ]` (lib/types/gpt.nix in
  # the disko flake input) — setting it again here would concatenate the same device twice
  # and fail NixOS's "duplicated devices in mirroredBoots" assertion.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.grub = {
    enable = true;
    efiSupport = false;
  };
}
