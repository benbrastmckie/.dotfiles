# pushpaka Host Configuration

A rented Hetzner Cloud VM, summoned for an offload build and deleted afterward — not a
permanently-running host. Named for the Ramayana's borrowed flying chariot, continuing this
repository's vahana naming convention (`nandi`, `hamsa`, `garuda`) for a machine that is
summoned and dismissed rather than owned.

## What This Host Is For

A declaratively reproducible environment for running an elan-managed Lean toolchain (never a
Nix-provided Lean) under `nix-ld`, on hardware this repository does not own, billed by the hour.
See `docs/hetzner.md`'s "pushpaka: the Rented Solving Host" section for the pin-equality
criterion between this machine and the rented one, the pin-drift behaviour, and the route
decision (`nixos-anywhere` over `hcloud-upload-image`).

## Files

- **`hardware-configuration.nix`** — **hand-authored**, not generated. Every other host's file
  here is written by `nixos-generate-config`, which requires a running machine to inspect; this
  host does not exist until `nixos-anywhere` installs it, so this file is written by hand
  against Hetzner's documented Cloud VM hardware (virtio disk/network devices). Do not run
  `nixos-generate-config` over it.
- **`disko.nix`** — declarative single-disk GPT layout: a 1M BIOS-boot partition, a 512M ESP,
  and an `ext4` root filling the remainder. The device name (`/dev/sda`) is a single `let`
  binding at the top of the file.
- **`default.nix`** — the host module: boot-loader override (GRUB, not `systemd-boot`), the
  closure reduction described below, zero declared secrets, and `sshd`.

## Closure Reduction

`mkHost` is unconditionally a desktop factory: every host built through it inherits GNOME, a
full audio stack, and a large `environment.systemPackages` list unless a host module overrides
them. `hosts/pushpaka/default.nix` forces all of that off by option name — `services.xserver`,
`services.desktopManager.gnome`, the `services.gnome.*` cluster, `services.pipewire.*`,
`security.rtkit`, `services.blueman` (which `modules/system/audio.nix` would otherwise flip ON
once GNOME is disabled), and `hardware.bluetooth` — and forces `environment.systemPackages` to a
short allow-list that **explicitly re-adds `elan`**, since the override replaces rather than
appends. `home-manager.users.benjamin` is forced to a bare `home.stateVersion`, displacing the
desktop/email/Zotero/meeting-recorder stack `home.nix` would otherwise bring in.

## Zero Secrets

`sops.secrets = lib.mkForce { };` — none of the six secrets this repository declares
unconditionally (`modules/system/secrets.nix`) has any use on a headless solving host, and
pre-seeding the age key via `nixos-anywhere --extra-files` would mean copying the one private
key that decrypts every secret in this repository onto a machine rented from a third party.
`--extra-files` is the correct answer the day this host genuinely needs a secret; see
`docs/hetzner.md` for the full reasoning.

## Installing

```bash
nix run nixpkgs#nixos-anywhere -- --flake .#pushpaka --target-host root@<ip>
```

Confirm the firmware mode (BIOS vs UEFI) and the root device name (`lsblk`) against the actual
rescue system before installing — `disko.nix`'s `device` binding and `default.nix`'s loader
override both assume BIOS and `/dev/sda`, a hypothesis to confirm on the real server, not a
measured fact.

## Billing: Delete, Never Power Off

Per `docs/hetzner.md`'s billing rule, a powered-off server still bills at the full hourly rate.
Every session that creates this host **must** end with:

```bash
hcloud server delete <name>
hcloud server list   # confirm nothing remains
```

## The Measured Comparison

The first (and so far only) real install and measurement, against a Hetzner Cloud `cx23` VM at
`fsn1`: `nixos-anywhere --flake .#pushpaka --target-host root@<ip>` completed cleanly, the
machine rebooted into "NixOS 26.05 (Yarara)", `elan --version` ran, `systemctl is-active sshd`
reported `active`, and `/run/secrets` did not exist (the zero-secrets decision held — nothing
for sops-nix's activation step to fail on).

A real elan toolchain was installed (`leanprover/lean4:v4.37.0`, via `elan toolchain install` +
`elan default` — a different version from this development machine's own
`leanprover/lean4:v4.27.0-rc1`, deliberately, to confirm the libc match below tracks the nixpkgs
pin rather than the toolchain version) and a minimal `lake new offloadtest exe` project built
one native object and one linked executable (`lake build` reported "Built Main", "Built
Main:c.o", "Built offloadtest:exe").

`ldd` resolved the identical `libc.so.6` store path on all three of: this machine's own
elan-managed Lean binary, pushpaka's elan-managed Lean binary, and pushpaka's Lake-built
executable:

```
/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103/lib/libc.so.6
```

Both machines were built from the identical nixpkgs flake-lock revision and the identical
`system`, through the same `mkHost` factory and the same `nixpkgsConfig.overlays` list — see
`docs/hetzner.md`'s pin-equality criterion for exactly what has to keep matching for this
result to keep holding, and its pin-drift behaviour for what happens, and how it fails
(silently, as a Lake cache miss, never an error), the day it stops matching.

The server was deleted immediately after capturing this measurement (`hcloud server delete`,
confirmed with `hcloud server list`), per the billing rule above.
