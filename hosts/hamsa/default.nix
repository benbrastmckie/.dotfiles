# hamsa-specific NixOS configuration.
_: {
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
  fileSystems."/storage" = {
    device = "/dev/disk/by-uuid/c7098d8f-61ba-4e3c-b43e-508fc8702a05";
    fsType = "ext4";
    options = [
      "defaults"
      "nofail"
      "x-systemd.device-timeout=5s"
    ];
  };

  # ==========================================================================
  # Model and app caches, bind-mounted from /storage
  # ==========================================================================
  # These four trees are large, regenerable, and grow without a ceiling: the
  # ProtonMail Bridge message cache, the VoxCPM HuggingFace download, the Meetily
  # store, and the whisper models. Keeping them on /storage holds the root
  # filesystem's working set down, and a bind mount does it without asking each
  # application to learn a new path -- every one of them still sees its own XDG
  # directory where it expects it.
  #
  # depends ties each mount to /storage so it cannot be ordered before the
  # filesystem it reads from. nofail keeps a failure non-fatal: the application
  # then sees the empty mountpoint and recreates what it needs, rather than the
  # boot stalling.
  #
  # Ollama's weights are bind-mounted here with the rest rather than redirected
  # through the OLLAMA_MODELS variable its home-manager module exposes. That
  # variable lives in modules/home/services/ollama.nix, which home.nix enables
  # for every host, while /storage exists on hamsa alone -- setting it there
  # would hand garuda and nandi a models path that is not on their disks. Host
  # knowledge belongs in the host file.
  # ==========================================================================
  fileSystems."/home/benjamin/.local/share/protonmail" = {
    device = "/storage/cache/protonmail";
    fsType = "none";
    options = [
      "bind"
      "nofail"
    ];
    depends = [ "/storage" ];
  };

  fileSystems."/home/benjamin/.local/state/voxcpm" = {
    device = "/storage/cache/voxcpm";
    fsType = "none";
    options = [
      "bind"
      "nofail"
    ];
    depends = [ "/storage" ];
  };

  fileSystems."/home/benjamin/.local/share/com.meetily.ai" = {
    device = "/storage/cache/com.meetily.ai";
    fsType = "none";
    options = [
      "bind"
      "nofail"
    ];
    depends = [ "/storage" ];
  };

  fileSystems."/home/benjamin/.local/share/whisper" = {
    device = "/storage/cache/whisper";
    fsType = "none";
    options = [
      "bind"
      "nofail"
    ];
    depends = [ "/storage" ];
  };

  fileSystems."/home/benjamin/.ollama/models" = {
    device = "/storage/cache/ollama/models";
    fsType = "none";
    options = [
      "bind"
      "nofail"
    ];
    depends = [ "/storage" ];
  };
}
