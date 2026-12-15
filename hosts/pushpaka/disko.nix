# Declarative single-disk GPT layout for pushpaka, installed by nixos-anywhere via the disko
# flake input. Hetzner Cloud's smallest x86 VM types present a single virtio block device.
#
# The device name is kept here, in one place, so correcting it after inspecting the real
# server (via `lsblk` over the rescue system, per the plan's Phase 1 Scope Hypothesis) is a
# one-line edit. `hosts/pushpaka/default.nix` does NOT also declare `boot.loader.grub.devices`
# — the `EF02` boot partition below makes disko inject that setting itself, from this same
# `device` binding, so there is only ever one place this value needs to change.
let
  device = "/dev/sda";
in
{
  disko.devices = {
    disk.main = {
      type = "disk";
      inherit device;
      content = {
        type = "gpt";
        partitions = {
          # BIOS boot partition for GRUB's core.img when booting in legacy BIOS mode — the
          # hypothesized firmware mode for Hetzner Cloud's x86 VM types (see Phase 1's Scope
          # Hypothesis; confirm against the real server's rescue system before installing).
          boot = {
            size = "1M";
            type = "EF02";
          };
          # ESP, included as a hedge in case the real server turns out to boot UEFI instead —
          # unused by the BIOS/GRUB path below unless that hypothesis is refuted.
          ESP = {
            size = "512M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
            };
          };
          root = {
            size = "100%";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };
        };
      };
    };
  };
}
