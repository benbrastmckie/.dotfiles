# Host module for pushpaka: a rented Hetzner Cloud solving machine, summoned for an offload
# build and then deleted. See hosts/pushpaka/README.md for the install command and the
# delete-never-power-off billing rule, and docs/hetzner.md for the pin criterion and the
# pin-drift behaviour.
#
# `lib.mkForce` is required, not `lib.mkDefault`, everywhere this file overrides a shared
# module's setting below: modules/system/boot.nix sets `loader.systemd-boot.enable = true` as
# a plain `true`, which only `mkForce` can override.
{ lib, ... }:
{
  imports = [ ./disko.nix ];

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
