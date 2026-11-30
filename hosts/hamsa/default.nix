# hamsa-specific NixOS configuration.
{ lib, ... }:
{
  # ==========================================================================
  # Memory-sized resource limits
  # ==========================================================================
  # hamsa carries 64 GB of RAM across two DDR5-5600 SODIMMs, measured at 59.3
  # GB/s read -- above what a single 64-bit channel can deliver, so the pair is
  # interleaved. The shared defaults in modules/system/nix.nix and
  # modules/system/power.nix are sized for the smallest host this flake builds,
  # and both are raised here rather than there: nandi and garuda are a different
  # workstation and laptop whose memory has not been measured.
  #
  # max-jobs * cores = 24 concurrent compile units, matching the thread count, at
  # roughly 2 GB per unit for onnxruntime-class packages -- about 48 GB against
  # ~60 GB usable.
  nix.settings.max-jobs = 4;

  # 25% of 64 GB is a ~16 GB zram pool, the absolute size this was tuned to when
  # the machine had half the RAM. Holding the pool constant rather than the
  # fraction is deliberate: a pool large enough to matter under pressure can
  # compress enough pages to displace the RAM it is trying to free.
  zramSwap.memoryPercent = lib.mkForce 25;

  # VoxCPM2 voice-cloning TTS on the Radeon 890M via ROCm. Enabled on hamsa only: this is the
  # host with the gfx1150 iGPU the ROCm torch targets, and the closure is ~12.6 GiB unpacked,
  # so it has no business on a host that cannot use it. See packages/voxcpm.nix and
  # modules/system/optional/voxcpm.nix.
  imports = [ ../../modules/system/optional/voxcpm.nix ];
  programs.voxcpm.enable = true;

  # Optional Discord bot relay (discord-bot + opencode-serve services) -- currently DISABLED.
  # Uncomment both lines to re-enable (see modules/system/optional/discord-bot.nix,
  # docs/discord-bot.md, and .claude/rules/nix.md's Optional / Host-Toggled Modules convention).
  # imports = [ ../../modules/system/optional/discord-bot.nix ];
  # services.discordBot.enable = true;

  # Trust the ProtonMail Bridge self-signed CA so aerc (and any other client
  # validating against the system trust store) can send through the local
  # Bridge SMTP listener on 127.0.0.1:1025 without a TLS verification failure.
  # This is a public server certificate (no private-key material); the Bridge
  # regenerates it only if its local vault is reset, at which point re-export
  # protonmail-bridge-ca.pem from the running Bridge and rebuild.
  security.pki.certificateFiles = [ ./protonmail-bridge-ca.pem ];

  # ==========================================================================
  # /storage - second half of the internal NVMe
  # ==========================================================================
  # The SN850X carries a 466 GB ext4 partition (partition label "storage") that
  # the install-time partitioning created but never mounted, while the root
  # filesystem on the first half runs past 90% full. Mounting it here makes that
  # capacity usable without repartitioning. The Framework Laptop 13 AMD Ryzen AI
  # 300 mainboard has a single M.2 2280 slot, so this partition is the only
  # internal expansion available short of replacing the drive.
  #
  # nofail + a short device timeout keep a missing or renamed partition from
  # holding up boot: the mount is a convenience, nothing in the system's critical
  # path depends on it.
  #
  # Ownership of the mountpoint is deliberately NOT declared here. The directory
  # that matters is the mounted filesystem's own root inode, so `chown` applied
  # once to it persists across every boot. A systemd.tmpfiles `d` rule was tried
  # and does not work for this: tmpfiles has no ordering relationship with this
  # mount, so it chowns whichever directory is visible when it runs -- in
  # practice the bare mountpoint underneath, which the mount then shadows.
  # ==========================================================================
  fileSystems = {
    "/storage" = {
      device = "/dev/disk/by-uuid/c7098d8f-61ba-4e3c-b43e-508fc8702a05";
      fsType = "ext4";
      options = [
        "defaults"
        "nofail"
        "x-systemd.device-timeout=5s"
      ];
    };

    "/home/benjamin/.local/share/protonmail" = {
      device = "/storage/cache/protonmail";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
      depends = [ "/storage" ];
    };

    "/home/benjamin/.local/state/voxcpm" = {
      device = "/storage/cache/voxcpm";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
      depends = [ "/storage" ];
    };

    "/home/benjamin/.local/share/com.meetily.ai" = {
      device = "/storage/cache/com.meetily.ai";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
      depends = [ "/storage" ];
    };

    "/home/benjamin/.local/share/whisper" = {
      device = "/storage/cache/whisper";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
      depends = [ "/storage" ];
    };

    "/home/benjamin/.ollama/models" = {
      device = "/storage/cache/ollama/models";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
      depends = [ "/storage" ];
    };
  };
}
