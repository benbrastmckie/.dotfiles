# System services: printing, network discovery, keyboard layout, input, and the disk
# caps on systemd's two unbounded log/dump consumers (journald, coredump).
_: {
  services = {
    # Enable CUPS to print documents.
    # Using IPP Everywhere (driverless) - HPLIP removed as it conflicts with IPP
    printing = {
      enable = true;
      # drivers = with pkgs; [ hplip ];  # Removed - causes blank pages with IPP
    };

    # Enable network printer discovery
    avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };

    # Configure keymap in X11
    xserver = {
      xkb.layout = "us";
      xkb.options = "caps:swapescape,ctrl:swap_lalt_lctl";
    };

    # Enable touchpad support (enabled default in most desktopManager).
    libinput.enable = true;

    # Cap persistent journal size (was growing to ~4G unbounded)
    journald.extraConfig = ''
      SystemMaxUse=500M
    '';
  };

  # Bound systemd-coredump, which ships with no config here and therefore inherits its
  # built-in MaxUse default of 10% of the filesystem -- a ~45G allowance on this host's
  # 457G root. It had accumulated 3.8G of core.lean dumps before being cleared.
  #
  # ProcessSizeMax is the load-bearing setting, not MaxUse. A ModelChecker/Lean process
  # holds ~17G anon-rss, so each crash writes a ~500MB compressed image of memory whose
  # contents are already known: the deliberate 20G MemoryMax cap on the measurement scope
  # killed it. Refusing to dump an oversized process at all avoids that write entirely,
  # where a size cap alone would still pay it and then evict older dumps. 2G keeps
  # ordinary crashes (browser, editor) debuggable.
  systemd.coredump.settings.Coredump = {
    ProcessSizeMax = "2G";
    MaxUse = "1G";
  };
}
