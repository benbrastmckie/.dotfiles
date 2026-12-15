# Implementation Summary: Rented Solving Machine as a Flake Host

**Completed**: 2026-12-15
**Duration**: ~5 hours across 6 phases

## Overview

Declared a rented Hetzner Cloud VM (`pushpaka`) as a `nixosConfigurations` entry of this flake,
built through the existing `mkHost` factory rather than beside it: a hand-authored hardware
profile, a declarative `disko` disk layout, a closure reduced from a desktop's ~57.7 GB to
~6.19 GB, a zero-secrets sops decision, and documentation of the pin-equality criterion and the
pin-drift behaviour. Installed the host onto a real throwaway Hetzner server via
`nixos-anywhere`, ran an elan-managed Lean toolchain and built a real module on it, and measured
— not assumed — that its `glibc` store path matches this development machine's exactly. The
server was deleted immediately after the measurement.

## What Changed

- `flake.nix` — added the `disko` flake input; added the `nixosConfigurations.pushpaka` entry
  via `mkHost`.
- `flake.lock` — regenerated with only the `disko` nodes added.
- `hosts/pushpaka/hardware-configuration.nix` — new, hand-authored virtio hardware profile (no
  machine existed yet to generate one from).
- `hosts/pushpaka/disko.nix` — new, declarative single-disk GPT layout (1M BIOS-boot, 512M ESP,
  ext4 root).
- `hosts/pushpaka/default.nix` — new, host module: GRUB boot-loader override, closure reduction
  (`disabledModules` excluding `modules/system/packages.nix`, graphical/audio surface forced
  off by option name), zero declared secrets, `sshd` with key-only auth.
- `hosts/pushpaka/README.md` — new, per-host notes including the measured comparison.
- `docs/hetzner.md` — new "pushpaka: the Rented Solving Host" section: route decision, the
  pin-equality criterion, the pin-drift behaviour, and the measured comparison.
- `hosts/README.md`, `README.md`, `docs/configuration.md` — host inventories updated.
- `specs/154_rented_solving_machine_as_a_flake_host/records/libc-comparison.txt` — the verbatim
  captured `ldd` output from both machines.
- `specs/154_rented_solving_machine_as_a_flake_host/records/server-session.txt` — the rented
  server's name, creation and deletion timestamps.

## Decisions

- Hostname `pushpaka` (vahana-naming convention), over the task-record alternative `solve-box`.
- Minimal closure via `disabledModules` excluding `modules/system/packages.nix`, with the
  graphical/audio surface force-disabled by option name — NOT via `lib.mkForce` on
  `environment.systemPackages` directly (see Plan Deviations: that approach broke twice).
- Zero declared secrets (`sops.secrets = lib.mkForce { };`) over pre-seeding the age key via
  `nixos-anywhere --extra-files`, because the latter means copying the one private key that
  decrypts every secret in this repository onto a third-party rented machine.
- Route: `nixos-anywhere` over SSH against a stock Hetzner image, over `hcloud-upload-image`
  (adopted unchanged from research).

## Plan Deviations

- **Phase 1**: `boot.loader.grub.devices` deliberately NOT set in `hosts/pushpaka/default.nix` —
  disko's own `gpt` module injects it from the `EF02` boot partition; setting it again
  duplicated the device and failed NixOS's `mirroredBoots` assertion.
- **Phase 2**: the single largest deviation in this task. Two real `nixos-anywhere` install
  failures, both traced to the SAME root cause in different guises: `lib.mkForce` on
  `environment.systemPackages` discards EVERY other module's contribution to that option at the
  same priority, not only `modules/system/packages.nix`'s GUI-heavy list — first NixOS's own
  `corePackages`/`defaultPackages` (`bashInteractive`, `coreutils-full`, etc., from
  `nixos/modules/config/system-path.nix`), then `systemd.nix`'s own package (`systemctl`,
  `journalctl`). The actual fix was structurally different from both patch attempts:
  `disabledModules = [ ../../modules/system/packages.nix ];`, which removes that one module from
  evaluation by file path, leaving every other always-on module's contribution to
  `environment.systemPackages` completely untouched. Final measured reduction: 367 → 173
  packages, ~57.7 GB → ~6.19 GB. Also added `services.blueman.enable` and
  `hardware.bluetooth.enable` forces, beyond the plan's literal list, because disabling GNOME
  flips `blueman.enable` ON via a `mkIf` in `audio.nix`.
- **Phase 5**: no specific target repository was named in this task's own scope (the offload
  transport and the repositories it serves are explicitly left out), so there was no toolchain
  file to install from. Installed `leanprover/lean4:v4.37.0` directly via elan and built a
  minimal `lake new offloadtest exe` project instead of an external repository's module — this
  satisfies WORK(1)'s actual requirement (a real elan-managed toolchain, never a Nix-provided
  Lean) without depending on which repository names the version.
- **Phase 4**: `docs/hetzner.md`'s existing section structure was judged a reasonable fit for
  the new pushpaka content; the contingency file `docs/rented-solving-host.md` was not created.

## Verification

- `nix flake check`: PASS ("all checks passed!"), confirmed after every phase that touched a
  `.nix` file, and again at close.
- `check-task-references.sh`: PASS, 0 unexempted occurrences, confirmed at close.
- `nix build` on `config.system.build.toplevel`: succeeds; `sw/bin/bash`, `sw/bin/systemctl`,
  and `sw/bin/elan` all confirmed present in the built closure.
- Real install: `nixos-anywhere --flake .#pushpaka --target-host root@<ip>` completed cleanly on
  the third attempt (the first two failed for the reasons recorded under Plan Deviations above);
  the machine rebooted into "NixOS 26.05 (Yarara)" and accepted SSH.
- `elan show` on the rented machine: `leanprover/lean4:v4.37.0 (default)`.
- `lake build`: produced `Main.c.o` and a linked `offloadtest` executable.
- `ldd` on both the elan Lean binary and the Lake-built executable, on both machines: all
  resolve to the IDENTICAL `glibc` store path
  (`/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103`), captured verbatim in
  `records/libc-comparison.txt` before the server was deleted.
- `hcloud server list` after deletion: no server named `pushpaka-1797307159` remains; the one
  other server listed belongs to a different, concurrent task and was left untouched.
- `/run/secrets` absent on the rented host, and `sudo systemctl --failed` reported only two
  pre-existing, hardware-specific, out-of-scope unit failures (a laptop speaker-amp service and
  a laptop power-profile service) — sops-nix activation itself was a non-event, as intended.

## Notes

Two pre-existing systemd units fail on pushpaka after install —
`disable-speaker-amp.service` and `init-power-profile.service` — both targeting laptop hardware
this Hetzner Cloud VM does not have, both from shared always-on modules outside this task's edit
scope, and neither blocking boot, SSH, elan, or `lake build`.

## Impacts

- A future task adding a real offload transport (explicitly out of scope here) now has a real,
  reviewable host to target via `nixos-anywhere --flake .#pushpaka --target-host root@<ip>`,
  rather than needing to declare one from scratch.
- `docs/hetzner.md`'s pin-equality criterion and pin-drift behaviour are now durable reference
  material for anyone redeploying this or any future rented host built through the same
  `mkHost` factory.

## Follow-ups

- Explicitly left out of this task, not oversights: the offload transport and its scripts
  (another repository's own source store); the Hetzner account, its credential, and the
  stray-machine watchdog (already built elsewhere; this task only consumed the existing
  `HCLOUD_TOKEN` wiring); and any widening of what a future transport carries, which is a
  decision to take deliberately after this comparison, not a consequence of this host existing.
- The two pre-existing, out-of-scope unit failures noted above could be addressed in a future
  task if they prove to matter in practice (they did not block anything measured here).

## References

- `specs/154_rented_solving_machine_as_a_flake_host/reports/01_rented-solving-machine-host.md`
- `specs/154_rented_solving_machine_as_a_flake_host/plans/01_rented-solving-machine-host.md`
- `specs/154_rented_solving_machine_as_a_flake_host/records/libc-comparison.txt`
- `specs/154_rented_solving_machine_as_a_flake_host/records/server-session.txt`
- `docs/hetzner.md`, `hosts/pushpaka/README.md`
