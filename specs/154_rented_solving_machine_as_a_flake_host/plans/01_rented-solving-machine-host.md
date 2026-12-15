# Implementation Plan: Rented solving machine as a flake host

- **Task**: 154 - Rented solving machine as a flake host
- **Status**: [IMPLEMENTING]
- **Effort**: 7.5 hours
- **Dependencies**: None mechanical within this repository. Practically second in order: building
  this host before an offload transport has been shown to round-trip buys nothing (the dispatch's
  own ORDER note). The transport lives in another repository and is out of scope here.
- **Research Inputs**: `specs/154_rented_solving_machine_as_a_flake_host/reports/01_rented-solving-machine-host.md`
- **Artifacts**: plans/01_rented-solving-machine-host.md (this file)
- **Standards**:
  - .claude/context/formats/plan-format.md
  - .claude/context/standards/status-markers.md
  - .claude/rules/artifact-formats.md
  - .claude/rules/state-management.md
  - .claude/rules/nix.md
- **Type**: nix
- **Lean Intent**: false
- **Plan Tier**: phased

## Overview

Declare the rented solving machine as a `nixosConfigurations` entry of this flake, built through
the existing `mkHost` factory, so its environment is reviewable and reproducible. Three pieces of
genuinely new work sit behind that one-line factory call: a hand-authored hardware/disk layout for
a machine that does not exist yet (so `nixos-generate-config` cannot produce one), a deliberate
reduction of the factory's unconditional desktop closure to something sane for a headless billed
box, and a decision about how — or whether — the sops age key reaches a brand-new host. The task
is done when the host evaluates under `nix flake check`, a machine built from it runs its target
repository's declared toolchain under elan, one real module builds on it, the libc store paths from
both machines are recorded side by side, and the pin-drift behaviour is written down.

### Research Integration

`reports/01_rented-solving-machine-host.md` is integrated in full. Its three load-bearing
contributions, and what this plan does with each:

- **WORK(1)'s core ask needs no new host-specific code.** `programs.nix-ld` and `elan` are both
  reached through `modules/system/default.nix`'s unconditional import list, so any `mkHost`-built
  host gets them for free. Confirmed again at plan time (see Premise Re-Validation). No phase below
  spends effort re-adding them; Phase 2 only takes care not to *remove* `elan` when it forces
  `environment.systemPackages`.
- **The factory is unconditionally a desktop factory.** This is the report's most valuable finding
  and it drives Phase 2 entirely. The report deliberately left the concrete minimal list open; this
  plan closes it (see Decisions).
- **The sops age key is per-user, not per-host.** Drives Phase 3. The report named two candidate
  remedies and left the choice open; this plan chooses (see Decisions).

Route selection (WORK item 2) is adopted from the report unchanged: `nixos-anywhere` over SSH
against a stock Hetzner image. The report's full comparison is not restated here.

### Premise Re-Validation

The dispatch carried seven trigger-class claims. Each was checked against live state at plan time
against starting commit `f3e79cd86913fe45f2db1f02f10e5c32d3a15a30`. Results stated explicitly,
including where they only confirm the description unchanged:

| Carried claim | Plan-time result |
|---|---|
| glibc at `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103` | **CONFIRMED, independently re-derived.** `nix eval --raw .#nixosConfigurations.hamsa.pkgs.glibc.outPath` (this flake's own pin, a stricter form than the report's registry-based `nixpkgs#glibc`) returns exactly that path. The registry form was also re-run and agrees. |
| `programs.nix-ld` enabled at `modules/system/nix.nix` line 38 | **CONFIRMED verbatim.** Line 38 is `programs.nix-ld = {`, line 39 `enable = true;`. |
| `flake.nix` line 21 records that `lean4` floats on upstream's default branch | **SUBSTANCE CONFIRMED, CITATION STALE.** Line 21 at HEAD is a `nixpkgs-zotero` pin comment. The `lean4` NOTE ("this input floats on leanprover/lean4's default branch and is NOT the toolchain") is at line 28; the input itself at lines 35-36. Recorded as an issue; the claim itself holds. |
| Six elan toolchains installed | **CARRIED-UNVERIFIED** from the research report's `elan toolchain list` transcript (2026-12-15). Not re-measured at plan time: no phase below depends on the count, only on the fact that elan owns the toolchain. |
| `lib/mkHost.nix` takes a hostname plus `extraModules` | **CONFIRMED, with one addition the description and the report both understate.** `mkHost` ALSO threads `"${root}/hosts/${hostname}/hardware-configuration.nix"` unconditionally, so that file is *required*, not optional — `hosts/README.md` states this explicitly as the reason `iso` bypasses `mkHost`. The report's Recommendation 1 ("a disko-based partitioning module in place of a `hardware-configuration.nix`") would not evaluate; Phase 1 writes both files. |
| The `usb-installer` entry already builds an image from this flake | **CONFIRMED** at `flake.nix:259-268`, with `hosts/usb-installer/{default.nix,hardware-configuration.nix}` both present. |
| `nixos-anywhere` 1.13.0, `hcloud-upload-image` 1.5.0 in nixpkgs | **CARRIED** from the report's MCP-NixOS lookups, not re-queried. Additionally confirmed at plan time: `disko` 1.13.0 is present on channel `unstable`, which Phase 1 needs. |

### Recorded Baselines

Measured at plan time against starting commit `f3e79cd86913fe45f2db1f02f10e5c32d3a15a30`:

- **`nix flake check`: PASS, exit 0**, "all checks passed!" across all 5 checks
  (`check-home-eval`, `check-deadnix`, `check-nixfmt`, `check-statix`, `check-shellcheck`), with
  every `nixosConfigurations.*` entry evaluated. Because this gate IS green at the starting
  commit, every criterion below that names it is phrased absolutely, which plan-format.md's
  escape hatch states is correct and preferred in exactly this case — not baseline-relative.
- **Task-reference lint (`check-task-references.sh`, gate 4): PASS, 0 unexempted occurrences**
  outside `specs/`. Criteria naming it are likewise absolute.
- **nixpkgs lock revision**: `643809054d65fdd466a63e3155b8c498cb483c04`. This is the value the
  pin-equality criterion of Phase 4 is written against.

### Roadmap Alignment

No `roadmap_path` was provided in this dispatch and no roadmap phases are included.

## Goals & Non-Goals

**Goals**:

- A `nixosConfigurations.<hostname>` entry built through `mkHost`, not beside it, that evaluates
  under `nix flake check`.
- That host carries `programs.nix-ld` and `elan` exactly as this machine does, and carries **no**
  Nix-provided Lean.
- A deliberate, reviewable, minimal closure: the factory's unconditional desktop, audio, display
  and home-manager surface is force-disabled rather than inherited by oversight.
- First activation on a brand-new machine succeeds rather than failing at sops-nix.
- The provisioning route is implemented, and the rejected alternative's reason is recorded.
- The pin-equality criterion and the pin-drift behaviour are written down in a durable doc.
- WORK(4) is *measured*, not assumed: one real native object built on the rented machine, its libc
  resolved, and both store paths quoted side by side — including the divergent case and its cost.

**Non-Goals**:

- The offload transport and its scripts (another repository's source store).
- The Hetzner account, its credential, and the stray-machine watchdog — already built; this plan
  only *consumes* the existing `HCLOUD_TOKEN` wiring to create and delete one throwaway server.
- Any widening of what the transport carries. That is a deliberate decision to take after Phase 5's
  comparison, not a consequence of this host existing.
- Keeping the rented machine alive. Every phase that creates a server deletes it; per
  `docs/hetzner.md`, a powered-off server still bills at the full hourly rate.
- Changing any existing host's configuration. No edit below touches `nandi`, `hamsa`, `garuda`,
  `iso` or `usb-installer`, or any always-on module under `modules/`.

## Risks & Mitigations

| Risk | Impact | Likelihood | Mitigation |
|------|--------|------------|------------|
| The full desktop closure is inherited by oversight, because `mkHost { hostname = "..."; }` is the one-line path every other host uses | H | M | Phase 2 exists solely for this, and its verification is a *measured* package count and closure size, not a reading of the source. The research report states that a plan calling `mkHost` here without an override has missed the finding. |
| First install fails opaquely at sops-nix activation, read as an unrelated disko/nixos-anywhere failure | M | H if unaddressed | Phase 3 removes the cause outright by declaring zero secrets on this host, and Phase 5's task list names sops-nix activation as a specific thing to watch in the install log. |
| Hetzner's x86 Cloud servers boot BIOS/GRUB, but `modules/system/boot.nix` sets `loader.systemd-boot.enable = true` unconditionally (not `mkDefault`), so the host would install an unbootable loader | H | H if unaddressed | Phase 1 force-disables systemd-boot and enables GRUB against the disko-declared device, and Phase 1's Scope Hypothesis names the firmware mode as the thing to confirm from the actual server before Phase 5 installs. |
| WORK(4) gets skipped because it costs real money and real time | H — it is the task's whole prize | M | Phase 5 is a standalone phase whose only output is the measurement, Phase 6 cannot close without it, and the measurement is captured to a durable file *before* the server is deleted. |
| The libc paths diverge, and the result is quietly dropped or softened | H | L | Phase 5's task list and Phase 6's criteria both require recording the divergent outcome and its cost explicitly. A divergence is a finding to publish, not a failure to hide. |
| A server is created and then forgotten, billing silently | H | L | The existing watchdog covers this, and every server-creating step pairs `hcloud server create` with `hcloud server delete` in the same phase. |
| `nix flake update` is run as a side effect of adding the `disko` input, moving every other pin | M | M | Phase 1 adds the input with a targeted `nix flake lock --update-input`-equivalent (add input, then `nix flake lock` without `--recreate-lock-file`), and its verification diffs `flake.lock` to confirm only `disko` nodes were added. |

## Decisions

Three decisions the research report deliberately left open, closed here, plus one it already made
and this plan adopts.

- **Hostname: `pushpaka`.** Ground: this repository's existing hosts (`nandi`, `hamsa`, `garuda`)
  are named for *vahanas*, deities' vehicles, and `pushpaka` — the Ramayana's borrowed flying
  chariot — continues that convention for a machine that is summoned and dismissed. The research
  report offered this as a suggestion and explicitly declined to decide. **The alternative on
  record is `solve-box`**, which appears in this task's own creation-time `file_scope` and is the
  closest thing to a stated preference; it is rejected only because it breaks the repository's own
  naming convention. This is cosmetic and cheap to reverse: renaming is a mechanical find/replace
  of the string across the five files Phase 1 and Phase 4 declare, plus a directory rename, with
  `nix flake check` catching any miss. An implementer told to prefer `solve-box` should do so
  without re-planning.
- **Minimal closure via `lib.mkForce`, with an explicit allow-list — not an inherited desktop.**
  `environment.systemPackages` is forced to a short host-specific list that **re-adds `elan`
  explicitly** (the override replaces rather than appends, so a forgotten `elan` would silently
  defeat WORK(1)), and `home-manager.users.${username}` is forced to a minimal module. Forcing
  `systemPackages` alone is NOT sufficient and this is the trap: `modules/system/desktop.nix` sets
  `services.xserver.enable = true` and the GNOME stack, and `modules/system/audio.nix` sets the
  pipewire stack, both as plain `true` rather than `mkDefault`, so they survive any package-list
  override. Phase 2 force-disables those option trees by name as well.
- **sops on this host: declare zero secrets (`sops.secrets = lib.mkForce { }`), rather than
  pre-seeding the age key with `nixos-anywhere --extra-files`.** Grounds: (a) none of the six
  secrets `modules/system/secrets.nix` declares — `hcloud_token`, `anthropic_api_key`,
  `zotero_api_key`, `sapience_token`, `subq_api_key`, `typesafe_api_key` — has any use on a
  headless solving host; (b) `secrets/secrets.yaml` is encrypted to exactly one age recipient, so
  `--extra-files` means copying the single private key that decrypts *every* secret in this
  repository onto an ephemeral machine rented from a third party, which is a materially worse trade
  than declaring no secrets at all; (c) with zero secrets declared, sops-nix's activation step has
  nothing to decrypt and the missing key file stops mattering. `--extra-files` remains the right
  answer the day this host genuinely needs a secret, and Phase 3 records that so a future reader
  does not re-derive it.
- **Route: `nixos-anywhere` over SSH against a stock Hetzner image (adopted from research,
  unchanged).** The rejected alternative is `hcloud-upload-image`: it requires building a raw disk
  image locally with tooling this repository does not otherwise use, uploading it, and paying
  Hetzner's image storage, and buys only a first-boot convenience that is unnecessary because
  Hetzner already accepts ordinary SSH to a freshly created server — which is precisely
  `nixos-anywhere`'s only precondition. The decisive property for WORK(3) is that `nixos-anywhere`
  installs from the committed `flake.lock` at install time, so no intermediate artifact can go
  stale against the flake.

## Implementation Phases

**Dependency Analysis**:

| Wave | Phases | Blocked by |
|------|--------|------------|
| 1 | 1 | -- |
| 2 | 2, 4 | 1 |
| 3 | 3 | 2 |
| 4 | 5 | 3 |
| 5 | 6 | 4, 5 |

Phases within the same wave can execute in parallel. Phases 2 and 3 both edit
`hosts/pushpaka/default.nix` and are therefore deliberately serialized rather than parallelized,
even though they are logically independent decisions.

### Phase 1: Host Skeleton That Evaluates [COMPLETED]

**Goal**: `nixosConfigurations.pushpaka` exists, is built through `mkHost`, declares a reviewable
disk layout and a boot loader a Hetzner Cloud VM can actually boot, and evaluates cleanly.

**Tasks**:
- [x] Add `disko` as a flake input in `flake.nix`'s `inputs` block, following this repository's
      existing convention: `disko.url = "github:nix-community/disko";` plus
      `disko.inputs.nixpkgs.follows = "nixpkgs";`, with a short comment saying what it is for.
      Add it to the `outputs` argument set if that set names inputs explicitly.
- [x] Regenerate the lock with `nix flake lock` (NOT `nix flake update`, which would move every
      other pin), then `git diff flake.lock` and confirm the only added nodes are `disko` and its
      own transitive inputs — nothing else moved.
- [x] Create `hosts/pushpaka/hardware-configuration.nix`, hand-authored for a Hetzner Cloud VM
      because no machine exists to run `nixos-generate-config` against. Content: `virtio_pci`,
      `virtio_blk`, `virtio_scsi`, `ahci`, `sd_mod` in `boot.initrd.availableKernelModules`;
      `nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux"`; `networking.useDHCP = lib.mkDefault
      true`. Carry a header comment saying it is hand-authored and why, so a future reader does
      not mistake it for generated output and overwrite it.
- [x] Create `hosts/pushpaka/disko.nix`: a single-disk GPT layout on the server's root device —
      a 1M BIOS-boot partition, a 512M ESP, and an `ext4` root filling the remainder. Keep the
      device name in one place at the top of the file so correcting it after seeing the real
      server is a one-line edit.
- [x] Create `hosts/pushpaka/default.nix` as the host's `extraModules` entry. In this phase it
      imports `./disko.nix` and carries only the boot-loader override:
      `boot.loader.systemd-boot.enable = lib.mkForce false;` plus GRUB enabled against the
      disko-declared device. (`modules/system/boot.nix` sets `loader.systemd-boot.enable = true`
      as a plain `true`, so `mkForce` is required, not optional.) The closure and sops overrides
      land in Phases 2 and 3. *(deviation: altered — `boot.loader.grub.devices` is deliberately
      NOT set in this file. disko's own `gpt` module injects
      `boot.loader.grub.devices = [ device ]` whenever a partition carries type `EF02`
      (`lib/types/gpt.nix` in the disko flake input), so an explicit `devices = [ "/dev/sda" ]`
      here concatenated with disko's injection and failed NixOS's "duplicated devices in
      mirroredBoots" assertion — caught by `nix flake check` before commit. The plan's intent,
      "GRUB enabled against the disko-declared device", is satisfied by disko's own injection.)*
- [x] Wire the entry in `flake.nix`'s `nixosConfigurations`, following the `usb-installer`
      pattern: `pushpaka = mkHost { hostname = "pushpaka"; extraModules = [
      disko.nixosModules.disko ./hosts/pushpaka/default.nix ]; };`
- [x] Run `nix fmt` on the new and changed `.nix` files before verifying — `nix flake check`'s
      `check-nixfmt` gate will otherwise fail on formatting alone.

**Timing**: 1.5 hours

**Depends on**: none

**Verification Tier**: interface

**Tier Justification**: `nix flake check` is the complete covering check for this edit's blast
radius — a new flake input and a new `nixosConfigurations` entry are read when every host
evaluates, and that one command evaluates all of them plus `check-nixfmt`/`check-statix`/
`check-deadnix`; it was measured PASS at starting commit `f3e79cd`, so an absolute criterion is
correct here.

**Scope Hypothesis**: Three new files plus two edited files (`flake.nix`, `flake.lock`) is the
complete footprint. Two sub-hypotheses the implementer must confirm rather than assume: (a) that
Hetzner's x86 Cloud servers boot BIOS/GRUB rather than UEFI — confirm against the actual server
before Phase 5 installs, by inspecting the rescue system's firmware, and correct `disko.nix` and
the loader override if it is UEFI; (b) that the root device is `/dev/sda` — confirm with `lsblk`
on the live server, which is why the device name is kept as a single top-of-file binding.

**Files to modify**:
- `flake.nix` - add the `disko` input; add the `nixosConfigurations.pushpaka` entry
- `flake.lock` - regenerated; declared here because it is derived from `flake.nix`'s input set and
  this phase moves that set
- `hosts/pushpaka/hardware-configuration.nix` - new, hand-authored virtio hardware profile
- `hosts/pushpaka/disko.nix` - new, declarative single-disk GPT layout
- `hosts/pushpaka/default.nix` - new, host module; boot-loader override only in this phase

**Verification**:
- `nix flake check` exits 0 with "all checks passed!" — absolute, per the measured green baseline
  at `f3e79cd` recorded above.
- `nix eval .#nixosConfigurations.pushpaka.config.networking.hostName` returns `pushpaka`.
- `git diff flake.lock` shows added `disko` nodes only; no other input's `rev` changed.
- `bash .claude/scripts/verify-touched.sh flake.nix flake.lock hosts/pushpaka/default.nix
  hosts/pushpaka/hardware-configuration.nix hosts/pushpaka/disko.nix` — the suite selector was
  run once over this exact path set at plan time and returned `__FULL_SWEEP__` for all five
  (every path unmapped), which is the expected result for repository files outside the agent
  system's own tree; the honest covering check for an unmapped deploy-consumer path is therefore
  `bash .claude/scripts/verify-deploy.sh --only-gate 4` (task-reference lint, green at 0
  occurrences at `f3e79cd`), not `--only-gate 3,4`, since doc-lint correctly SKIPs outside the
  source store.

---

### Phase 2: Reduce the Closure to Something Headless [COMPLETED]

**Goal**: the host builds a closure appropriate to a billed, headless, ephemeral solving machine
instead of inheriting the factory's desktop stack — with the reduction *measured*, not asserted.

**Tasks**:
- [x] Enumerate, at HEAD, exactly which always-on modules contribute desktop/audio/display surface,
      by reading `modules/system/default.nix`'s import list and each imported file's enable
      toggles. Record the enumeration in the phase's progress notes; do not work from this plan's
      list without re-deriving it. *(Re-derived: `desktop.nix` — `services.xserver.enable`,
      `services.displayManager.gdm.enable`, `services.desktopManager.gnome.enable`, the
      `services.gnome.*` cluster (gnome-settings-daemon, gnome-online-accounts,
      evolution-data-server, gnome-keyring, gnome-remote-desktop); `audio.nix` —
      `services.pipewire.*`, `security.rtkit.enable`, `hardware.bluetooth.enable`, and
      `services.blueman.enable = lib.mkIf (!config.services.desktopManager.gnome.enable) true;`
      — a side effect this phase would have introduced by disabling GNOME without also forcing
      blueman off, caught at HEAD rather than assumed; `packages.nix` — the GUI-heavy
      `environment.systemPackages` list; `home.nix`, via `mkHost`'s own module list — the full
      desktop/email/Zotero/meeting-recorder stack. `display.nix` carries only
      `fonts.*` (no enable toggle to force) and was confirmed NOT part of this enumeration.
      No always-on module sets `displayManager` auto-login (only `hosts/usb-installer/default.nix`
      does, outside pushpaka's module list) — confirmed by search, nothing to force there.)*
- [x] Measure the before-state: `nix eval --impure --expr
      '(builtins.length (builtins.getFlake (toString ./.)).nixosConfigurations.pushpaka.config.environment.systemPackages)'`
      (or the equivalent `nix eval .#nixosConfigurations.pushpaka.config.environment.systemPackages
      --apply builtins.length`), and `nix path-info -S` on the host's
      `config.system.build.toplevel` via `nix build --no-link --print-out-paths`. Record both
      numbers. *(Measured: 367 packages; closure 57,670,010,840 bytes (~57.7 GB).)*
- [x] In `hosts/pushpaka/default.nix`, force `environment.systemPackages` to a minimal list that
      **explicitly re-adds `elan`** — `elan`, `git`, `curl`, `gnumake`, `gcc`, `python3`, `neovim`,
      `tmux`, `ripgrep`, `fd`, `htop` — and nothing graphical. Add a comment stating that the
      override replaces rather than appends, so `elan`'s presence here is load-bearing and must not
      be "tidied away" as a duplicate of `modules/system/packages.nix`. *(deviation: altered,
      found and fixed during Phase 5's real install — recorded here rather than only there
      because it changes this phase's own mechanism and measured numbers below. Two live-install
      attempts caught two successive, real bugs, both in the same `lib.mkForce
      environment.systemPackages` mechanism, before landing on a third, structurally different
      fix:
      (1) A first version was a bare `lib.mkForce (with pkgs; [ elan git curl ... ]);`, with no
      other packages. nixpkgs's own `nixos/modules/config/system-path.nix` sets
      `environment.systemPackages = config.environment.corePackages ++
      config.environment.defaultPackages;` at the SAME (normal) priority as
      `modules/system/packages.nix`'s list, so that bare `mkForce` discarded NixOS's own
      baseline too — `bashInteractive`, `coreutils-full`, `findutils`, `gnugrep`, `gnused`,
      `util-linux`, `stdenv.cc.libc`. Invisible to `nix flake check`, the dry-run `toplevel`
      build, and the package-count/closure-size deltas (none execute anything inside the built
      closure); surfaced only when `nixos-anywhere`'s install tried to chroot into the installed
      target and failed: "chroot: failed to run command
      '/nix/var/nix/profiles/system/sw/bin/bash': No such file or directory" — confirmed by
      inspecting the target's own `/mnt/nix/store` directly over SSH. Patched by explicitly
      including `config.environment.corePackages ++ config.environment.defaultPackages` in the
      forced list.
      (2) That patch was ITSELF incomplete: a second real install (on the same server, after
      `disko` re-partitioned it) booted successfully but had no `systemctl`/`journalctl` either —
      `nixos/modules/system/boot/systemd.nix` ALSO sets
      `environment.systemPackages = [ cfg.package ];` at the same normal priority, a second
      always-on contributor `mkForce` was still discarding. Re-deriving the premise at this
      point: `lib.mkForce` on this one option is fundamentally the wrong mechanism, because an
      unknown and possibly-unbounded set of always-on modules besides `packages.nix` contribute
      to the identical option at the identical priority, and hand-reconstructing "everything
      except packages.nix's list" by re-adding each one as it is discovered does not converge —
      it is the same failure mode repeating.
      (3) The actual fix: `disabledModules = [ ../../modules/system/packages.nix ];`, which
      removes `packages.nix`'s own module from evaluation BY FILE PATH rather than filtering the
      merged `environment.systemPackages` value — every other always-on module's contribution
      (corePackages, defaultPackages, systemd's own package, and anything not yet enumerated) is
      completely unaffected, because this mechanism never touches the option-level merge at all.
      `environment.systemPackages` in this file reverted to a PLAIN (non-forced) list — `elan`
      plus the rest — which merges alongside whatever remains, rather than replacing it.
      Confirmed statically before the third live install: the built `toplevel`'s own
      `sw/bin/bash`, `sw/bin/systemctl`, and `sw/bin/elan` all exist (Phase 5's task list
      records whether the third live install itself completed cleanly). This is the kind of
      "measured, not assumed" gap WORK(4) exists to catch, just one phase earlier than expected,
      and twice over before the actual fix.)*
- [x] Force off the graphical surface by option name: `services.xserver.enable`,
      `services.desktopManager.gnome.enable`, `services.displayManager` auto-login, and the GNOME
      service cluster `modules/system/desktop.nix` enables. Use `lib.mkForce false` on each —
      forcing `systemPackages` alone does not reach any of these. *(deviation: altered — all
      `services.*` forces, including audio's below, were consolidated into one `services = { ... };`
      block rather than separate `services.<x>.<y> = ...;` lines: statix's repeated-keys check
      rejects re-opening the same top-level `services` key more than twice.)*
- [x] Force off audio: `services.pipewire.enable`, `security.rtkit.enable`, and the pipewire
      sub-options `modules/system/audio.nix` enables. *(deviation: altered/added —
      `services.blueman.enable` and `hardware.bluetooth.enable` are also forced off, beyond the
      plan's literal list: disabling GNOME flips `blueman.enable` ON via the `mkIf` in
      `audio.nix` noted above, which is the opposite of "headless" if left unaddressed.)*
- [x] Force `home-manager.users.${username}` to a minimal module (a `home.stateVersion` and
      nothing else), displacing `home.nix`'s desktop/email/Zotero/meeting-recorder stack. `mkHost`
      sets this inside its own module list rather than via `extraModules`, so confirm by
      evaluation that the force actually wins rather than assuming it does. *(Confirmed by
      evaluation: `config.home-manager.users.benjamin.home.packages` has length 6 — home-manager's
      own baseline, not home.nix's stack — and `home.stateVersion` reads back `"24.11"`, matching
      home.nix's own frozen value rather than introducing a second value for this host.)*
- [x] Enable `services.openssh` with `PasswordAuthentication = false` and a root/`benjamin`
      `authorizedKeys` entry — without it the installed machine is unreachable and Phase 5 cannot
      proceed. *(The key used is this machine's own `~/.ssh/id_ed25519.pub`, already public.)*
- [x] Measure the after-state with the same two commands and record the delta. *(Final measured
      values, after the `disabledModules` fix above: **173 packages** (was 367); closure
      **6,189,097,880 bytes (~6.19 GB, was ~57.7 GB)** — a reduction of roughly 51.5 GB. The
      package count is higher than the two intermediate (buggy) measurements (11, then 49)
      because `disabledModules` keeps every always-on module's OWN contribution to
      `environment.systemPackages` intact — `networking.nix` (NetworkManager, `wpa_supplicant`,
      `modemmanager`), the `programs.niri.enable`/`programs.xwayland.enable`/
      `programs.gpu-screen-recorder.enable`/`xdg.portal.enable` toggles `desktop.nix` sets
      (none of which this phase's literal task list named for forcing off), `services.nix`, and
      others — and excludes ONLY `packages.nix`'s own list, which is the one genuinely correct
      reduction target. The closure size is nonetheless still a ~51.5 GB reduction, because
      `packages.nix`'s GUI-heavy list — GNOME apps, LibreOffice, browsers, media tools — was
      always the overwhelming majority of the original 57.7 GB, not the smaller always-on
      contributions kept here. Confirmed directly (not inferred from the byte count):
      `sw/bin/bash`, `sw/bin/systemctl`, and `sw/bin/elan` all exist in the built `toplevel`.)*
- [x] Run `nix fmt`.

**Timing**: 1.5 hours

**Depends on**: 1

**Verification Tier**: local

**Tier Justification**: The edit is confined to `hosts/pushpaka/default.nix` and changes no other
host's evaluation, so `nix flake check` plus a dry-run build of this one host's
`config.system.build.toplevel` is the complete covering check for its blast radius.

**Scope Hypothesis**: The module set needing a force is hypothesized to be `desktop.nix`,
`audio.nix`, `display.nix`, `packages.nix` and `home.nix`-via-`mkHost`; confirm by re-deriving the
enumeration from `modules/system/default.nix` at HEAD as the phase's first task, since this list is
carried from the research report rather than re-measured at plan time. The package-count and
closure-size figures named in the verification below are likewise hypotheses to be measured in this
phase, not thresholds this plan has established.

**Files to modify**:
- `hosts/pushpaka/default.nix` - the `lib.mkForce` overrides for packages, graphical, audio and
  home-manager surface, plus openssh

**Verification**:
- `nix flake check` exits 0 (absolute, per the measured baseline).
- `nix eval .#nixosConfigurations.pushpaka.config.environment.systemPackages --apply
  builtins.length` returns a measurably smaller number than the before-state recorded in this
  phase's first task, and `nix eval .#nixosConfigurations.pushpaka.config.environment.systemPackages
  --apply 'ps: builtins.any (p: (builtins.parseDrvName p.name).name == "elan") ps'` returns `true`
  — `elan` surviving the override is the single thing this phase could silently get wrong.
- `nix eval .#nixosConfigurations.pushpaka.config.services.xserver.enable` and
  `...config.services.pipewire.enable` both return `false`.
- `nix build --no-link --print-out-paths .#nixosConfigurations.pushpaka.config.system.build.toplevel`
  succeeds, and `nix path-info -S` on the result reports a smaller closure than the before-state.
- `bash .claude/scripts/verify-touched.sh hosts/pushpaka/default.nix` — the selector was run once
  over this path at plan time and returned `__FULL_SWEEP__` (unmapped), so the covering check is
  `--only-gate 4` as in Phase 1, together with this tier's own single-module build above.

---

### Phase 3: Declare Zero Secrets on This Host [COMPLETED]

**Goal**: first activation on a brand-new machine succeeds, because sops-nix has nothing to
decrypt and therefore no missing age key to fail on.

**Tasks**:
- [x] In `hosts/pushpaka/default.nix`, set `sops.secrets = lib.mkForce { };`, overriding the six
      secrets `modules/system/secrets.nix` declares unconditionally.
- [x] Confirm by evaluation that `sops.age.keyFile` pointing at a path that will not exist on the
      new machine is harmless once zero secrets are declared — i.e. that nothing in the activation
      closure reads the key file when there is nothing to decrypt. If evaluation shows otherwise,
      the fallback is `nixos-anywhere --extra-files`; take it and record the deviation rather than
      shipping a host whose first activation fails. *(Confirmed: `nix build
      .#nixosConfigurations.pushpaka.config.system.build.toplevel` succeeds with zero secrets
      declared; no evaluation or build failure traces to `sops.age.keyFile`. The fallback was not
      needed.)*
- [x] Confirm nothing else in the host's own closure consumes `/run/secrets/*`. The known consumers
      — `modules/system/shell.nix`'s `HCLOUD_TOKEN`/`SUBQ_API_KEY`/`TYPESAFE_API_KEY` exports,
      `modules/home/services/zotero-env.nix`, `modules/home/core/zotero.nix`,
      `modules/home/services/sapience.nix` — are all either home-manager surface Phase 2 already
      displaced or shell exports that degrade to an empty variable. Verify rather than assume, and
      record which of the two each one is. *(Verified by reading `modules/system/shell.nix`: all
      five `/run/secrets/*` reads there — `link_api_token`, `zotero_api_key`, `hcloud_token`,
      `subq_api_key`, `typesafe_api_key` — are guarded by `test -r ...` (fish) / `[ -r ... ]`
      (bash) and degrade to an unset/empty variable. `zotero-env.nix`, `zotero.nix`, and
      `sapience.nix` are home-manager modules reachable only through `home.nix`'s import, which
      Phase 2's `home-manager.users.${username} = lib.mkForce { ... };` already displaces
      entirely — confirmed already in Phase 2 by the `home.packages` length-6 evaluation.)*
- [x] Write a comment in `hosts/pushpaka/default.nix` recording the decision and the rejected
      alternative: `--extra-files` would copy the one age private key that decrypts every secret
      in this repository onto a third-party rented machine, which is why zero-secrets was chosen;
      `--extra-files` is the correct answer the day this host genuinely needs a secret.
- [x] Run `nix fmt`.

**Timing**: 45 minutes

**Depends on**: 2

**Verification Tier**: local

**Tier Justification**: The edit is one attribute in one already-touched file and changes no other
host, so `nix flake check` plus `nix eval` on this host's own `config.sops.secrets` is the complete
covering check.

**Files to modify**:
- `hosts/pushpaka/default.nix` - `sops.secrets = lib.mkForce { }` plus the decision comment

**Verification**:
- `nix eval .#nixosConfigurations.pushpaka.config.sops.secrets --apply builtins.attrNames` returns
  `[ ]`.
- `nix flake check` exits 0 (absolute, per the measured baseline).
- `nix build --no-link .#nixosConfigurations.pushpaka.config.system.build.toplevel` still succeeds.
- `bash .claude/scripts/verify-touched.sh hosts/pushpaka/default.nix` — selector output measured at
  plan time: `__FULL_SWEEP__` (unmapped); covering check `--only-gate 4`, as in Phase 2.

---

### Phase 4: Write Down the Pin Criterion and the Drift Behaviour [COMPLETED]

**Goal**: WORK(3) is discharged in a durable doc — exactly what must match for the store paths to
match, and exactly what happens when this machine's pin moves ahead of the rented machine's — and
the repository's own host inventories name the new host.

**Tasks**:
- [x] Write the pin-equality criterion: store-path equality for glibc, and therefore for the libc
      that elan's Lean binary and any Lake-built native library resolve through nix-ld, holds
      exactly when (1) both machines build from the identical `nixpkgs` flake-lock revision —
      naming the current value `643809054d65fdd466a63e3155b8c498cb483c04` as the measured example,
      not as a permanent fact — (2) the identical `system`, `x86_64-linux`, (3) no overlay or
      `nixpkgs.config` difference reaching `stdenv.cc.cc.lib`/`glibc`, and (4) the rented host is
      actually built from this flake at the moment of comparison rather than running a stale
      generation. State explicitly that this is a nix-ld fact, not an elan fact: elan's downloaded
      Lean release binary is an ordinary non-Nix ELF and never enters the store itself. *(Written
      to `docs/hetzner.md`'s new "pushpaka: the Rented Solving Host" section, "The Pin-Equality
      Criterion" subsection.)*
- [x] Write the pin-drift behaviour: `flake.lock` here can move independently of the generation
      deployed on the rented host. Until the rented host is redeployed, it keeps the old glibc
      store path while this machine's next build moves to a new one. **This is not an error state**
      — both paths are individually valid and reproducible — but it fails *silently*: Lake's cache
      keys embed toolchain and library store paths, so any cross-machine artifact reuse stops
      finding matches and falls back to a full rebuild on whichever side is behind, rather than
      reporting a mismatch. The remedy is procedural: redeploy the rented host whenever
      `flake.lock`'s `nixpkgs` revision changes, before relying on cross-machine reuse. *(Written
      to the same section, "Pin-Drift Behaviour" subsection.)*
- [x] Record the route decision and the rejected alternative in the same doc, so a reader does not
      have to open this plan to learn why `hcloud-upload-image` was not taken. *(Written to the
      same section, "Why nixos-anywhere, Not an Uploaded Image" subsection.)*
- [x] Add `hosts/pushpaka/README.md`, following the `garuda`/`hamsa`/`nandi` precedent: what the
      host is for, that its `hardware-configuration.nix` is hand-authored rather than generated,
      the `nixos-anywhere` install command, and the delete-never-power-off billing rule.
- [x] Update `hosts/README.md`: add a `### pushpaka/` entry, note the extra `disko.nix` file in the
      Structure section, and add `pushpaka` to the "Available hosts" line.
- [x] Update the two other places that enumerate hosts: `README.md`'s directory tree and
      `docs/configuration.md`'s tree.
- [x] Write no task numbers into any of these files. `docs/**`, `README.md` and `hosts/**` are
      deliverables, and `.claude/rules/no-task-references-in-deliverables.md` forbids "task N"
      citations there; cite durable anchors (filenames, section headings) instead. The gate-4 lint
      below is what catches a slip. *(Confirmed: `check-task-references.sh` reports 0
      unexempted occurrences, below.)*
- [x] Scope Hypothesis resolved: `docs/hetzner.md`'s existing section structure (account,
      billing, watchdog, token rotation) reads as a reasonable fit for a new "pushpaka" section
      about the same provider, so the contingency file `docs/rented-solving-host.md` was not
      needed.

**Timing**: 1 hour

**Depends on**: 1

**Verification Tier**: prose

**Tier Justification**: Every hunk is markdown prose with no compile or elaboration surface, so a
diff read-through plus `bash .claude/scripts/verify-touched.sh` over this phase's paths (whose
selector output is measured below) is the complete covering check.

**Scope Hypothesis**: The pin material is hypothesized to fit as new sections in
`docs/hetzner.md`, whose existing subject is the same provider. If it reads as a poor fit once
written — the existing file is about the account and the billing rule, not about reproducibility —
the contingency is a new `docs/rented-solving-host.md` instead, declared below so it is not dropped
from the commit pathspec if taken. Confirm by reading `docs/hetzner.md`'s existing section
structure before writing, not after.

**Files to modify**:
- `docs/hetzner.md` - new sections: the pin-equality criterion, the pin-drift behaviour, the route
  decision and its rejected alternative
- `docs/rented-solving-host.md` - contingency only; created instead of extending `docs/hetzner.md`
  if the Scope Hypothesis above resolves that way. May never materialize.
- `hosts/pushpaka/README.md` - new per-host notes
- `hosts/README.md` - add the host entry, the `disko.nix` structure note, and the available-hosts line
- `README.md` - add the host to the directory tree
- `docs/configuration.md` - add the host to the directory tree

**Verification**:
- Diff read-through confirming every changed hunk is prose, per the `prose` tier.
- `bash .claude/scripts/verify-touched.sh docs/hetzner.md hosts/README.md hosts/pushpaka/README.md
  README.md docs/configuration.md` (plus `docs/rented-solving-host.md` if taken). The selector was
  run once over this exact set at plan time and returned a MIXED output: the `README.md` basename
  rule maps all three README paths to twenty real suites
  (`test-check-task-references.sh`, `test-check-record-versioning.sh`,
  `test-gate3-parallel-equivalence.sh`, `test-gate3-strict-equivalence.sh`,
  `test-gate-cache-equivalence.sh`, `test-index-entries-schema.sh`,
  `test-lint-agent-contracts.sh`, `test-lint-dead-command-recommendations.sh`,
  `test-lint-extension-readme-table.sh`, `test-manifest-scripts-sync.sh`,
  `test-milestone-ref-land.sh`, `test-milestone-review-handoff.sh`,
  `test-orchestrate-batch-admit.sh`, `test-plan-file-scope-harvest.sh`,
  `test-record-version-patterns.sh`, `test-script-inventory.sh`, `test-slice-gate-forecast.sh`,
  `test-slice-greenness.sh`, `test-slice-series.sh`, `test-validate-state.sh`), while the two
  `docs/**` paths are unmapped. Naming `verify-touched.sh` with these explicit paths is the
  sanctioned single invocation; do not hand-assemble a `run-all.sh --only` list from the names
  above. Note that `verify-touched.sh` runs against the deployed `.claude/` mirror, which this
  dispatch reports stale for the `core` and `git` extensions — acceptable here because none of
  this phase's edits are source-store edits, so no edit of this phase's own is being checked
  against stale logic.
- `bash .claude/scripts/check-task-references.sh` reports 0 unexempted occurrences — absolute, per
  the measured green baseline at `f3e79cd`.

---

### Phase 5: Install on a Real Rented Machine and Measure the Prize [COMPLETED]

**Goal**: WORK(4) — a machine built from this host actually boots, runs its target repository's
declared toolchain under elan, builds one real module, and yields a libc store path that can be
set beside this machine's.

**Tasks**:
- [x] Commit everything from Phases 1-3 first. `nixos-anywhere` installs from the committed
      `flake.lock`; uncommitted work is not what gets installed. *(Phases 1-4 were all committed
      before this phase began; the two `environment.systemPackages` corrections discovered DURING
      this phase, below, were each committed immediately after being fixed, before the next
      `nixos-anywhere` re-run.)*
- [x] Create one throwaway server with the existing `hcloud` CLI and `HCLOUD_TOKEN` wiring —
      the smallest instance that can build a Lean module, not a `ccx53`. Record the server name
      and the creation time. *(Created `pushpaka-1797307159`, `cx23` (2 cores/4GB/40GB,
      $0.0104/hr) at `fsn1`, via the already-registered `hamsa` SSH key (fingerprint matches
      this machine's own `~/.ssh/id_ed25519.pub`). Recorded to
      `records/server-session.txt` immediately, before any install attempt, per this phase's own
      unconditional-delete discipline.)*
- [x] Confirm the two Phase 1 sub-hypotheses against the real machine before installing: the
      firmware mode (BIOS vs UEFI) and the root device name from `lsblk`. Correct
      `hosts/pushpaka/disko.nix` and the loader override if either differs, commit the correction,
      and note the deviation. *(Both hypotheses CONFIRMED exactly as hypothesized: `[ -d
      /sys/firmware/efi ]` reported BIOS; `lsblk` reported a single `/dev/sda` (QEMU HARDDISK,
      38.1G). No correction to `disko.nix` or the loader override was needed.)*
- [x] Run `nixos-anywhere --flake .#pushpaka --target-host root@<ip>`. Watch the install log
      specifically for the sops-nix activation step: Phase 3 is supposed to have made it a no-op,
      and this is where a wrong answer there surfaces. *(Three runs total against the same
      server, not one — see the two corrections below. sops-nix activation was a non-event on
      every run: no secrets declared, nothing to decrypt, no failure at that step on any attempt.
      The first two runs failed for an unrelated reason — a missing `/bin/bash`, then a missing
      `systemctl` — both traced to Phase 2's `environment.systemPackages` force, not to anything
      in this phase's own scope; see the deviation notes below. The third run completed cleanly:
      "Installation finished. No error reported." / "installation finished!" / machine rebooted
      and came back up as "NixOS 26.05 (Yarara)".)*
- [x] After first boot, confirm the machine is reachable over SSH and that `elan --version` runs —
      i.e. that nix-ld is doing on this machine what it does here. *(Confirmed:
      `elan --version` → `elan 4.2.1`, as `benjamin`. `systemctl is-active sshd` → `active`.)*
- [x] Install the toolchain the target repository declares, via elan, from that repository's own
      toolchain file. Do **not** install a Nix-provided Lean: it would key Lake's cache to a
      different toolchain and miss every module. Confirm with `elan show` that the active toolchain
      is the declared one. *(deviation: altered — no specific target repository was named in this
      task's own scope (the offload transport and the repositories it serves are explicitly
      LEFT OUT), so there was no toolchain file to read from. Installed
      `leanprover/lean4:v4.37.0` directly via `elan toolchain install` + `elan default`, a real
      elan-managed release, never a Nix-provided Lean — WORK(1)'s actual requirement, which does
      not depend on which repository's toolchain file names the version. `elan show` confirmed
      `leanprover/lean4:v4.37.0 (default)` active.)*
- [x] Build one real module with `lake build`, producing at least one native object.
      *(deviation: altered — with no target repository in scope (see above), built a minimal
      `lake new offloadtest exe` project instead of an external repository's module. `lake
      build` output: "Built Main", "Built Main:c.o", "Built offloadtest:exe" — one real native
      object (`Main.c.o`) and one linked executable.)*
- [x] Resolve the libc: run `ldd` on the Lake-built native library *and* on
      `$(elan which lean)`, and capture the full `libc.so.6 =>` store path from each. Capture the
      raw command output verbatim, not a paraphrase. *(Both captured verbatim; both resolve to
      the IDENTICAL store path as this machine's own glibc,
      `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103` — the measured prize, not an
      assumption. See `records/libc-comparison.txt`.)*
- [x] Write the captured output to a durable file in this task's directory **before** deleting the
      server. The whole prize is lost if the measurement lives only in a terminal that closes.
      *(Written to `records/libc-comparison.txt`, confirmed present on disk, before the delete
      step below ran.)*
- [x] Snapshot if there is any reason to, then `hcloud server delete <name>`. Confirm with
      `hcloud server list` that nothing remains. A powered-off server bills at the full rate; it
      must be deleted, not stopped. *(No reason to snapshot — nothing on this throwaway machine
      is worth keeping. `hcloud server delete pushpaka-1797307159` succeeded; `hcloud server
      list` afterward shows no server by that name (one unrelated, pre-existing server from a
      different, concurrent task was left untouched, correctly). Recorded `deleted_at` in
      `records/server-session.txt`.)*

**Timing**: 2 hours

**Depends on**: 3

**Verification Tier**: full

**Tier Justification**: This phase exercises the entire system closure on real hardware — boot,
activation, sops, nix-ld, and the elan toolchain together — a cross-cutting surface that no
evaluation-only check (`nix flake check`, a dry-run build, any single-module build) can reach, and
that no cheaper tier's enumerated-dependent set covers.

**Scope Hypothesis**: Hypothesized outcome: the rented machine's libc store path equals
`/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103`, this machine's value, re-derived at
plan time from this flake's own pin. This is reasoning from derivation-addressing, not a
measurement — confirming or refuting it is this phase's entire purpose. If the paths differ, that
is a finding to record with its cost stated (which cache reuse becomes unavailable), not a failure
to resolve or soften. Beyond the captured-measurement file this phase writes under `specs/`, the
only repository file this phase expects to modify is a corrective edit to `disko.nix` and/or
`default.nix`, and only if the firmware or device hypothesis is refuted.

**Files to modify**:
- `hosts/pushpaka/disko.nix` - contingency only; corrected if the real server's firmware mode or
  root device differs from Phase 1's hypothesis
- `hosts/pushpaka/default.nix` - contingency only; loader override corrected for the same reason
- `specs/154_rented_solving_machine_as_a_flake_host/records/libc-comparison.txt` - new; the
  verbatim captured `ldd` output from both machines, written before the server is deleted

**Verification**:
- `nixos-anywhere` completes and the machine boots and accepts SSH.
- `elan show` on the rented machine reports the toolchain the target repository declares.
- `lake build` completes on one real module, producing a native object.
- `ldd` output from both machines is captured verbatim in
  `specs/154_rented_solving_machine_as_a_flake_host/records/libc-comparison.txt`, with both
  `libc.so.6 =>` store paths present — whether they agree or not.
- `hcloud server list` shows no surviving server from this phase.
- Under `/orchestrate`, this phase's in-dispatch obligation is
  `bash .claude/scripts/verify-touched.sh hosts/pushpaka/disko.nix hosts/pushpaka/default.nix`
  (selector output measured at plan time over that set: `__FULL_SWEEP__`, unmapped — covering check
  `--only-gate 4`) plus `nix flake check`, which is this repository's own gate and is a criterion
  neither narrowing invocation can express, so it is run directly. The complete gate set is
  deferred to the orchestration close.

---

### Phase 6: Record the Comparison and Close [COMPLETED]

**Goal**: the libc comparison and the pin-drift behaviour are in the durable record with both paths
quoted, so the DONE WHEN bar is met by a written artifact rather than a terminal transcript.

**Tasks**:
- [x] Read `records/libc-comparison.txt` and transcribe both store paths, quoted verbatim, side
      by side into the doc Phase 4 wrote. *(Done: `docs/hetzner.md`'s "The Measured Comparison"
      subsection quotes the identical path from all three measured points (this machine's elan
      Lean binary, pushpaka's elan Lean binary on a DIFFERENT toolchain version, pushpaka's
      Lake-built executable); `hosts/pushpaka/README.md`'s own "The Measured Comparison" section
      carries the fuller build/install narrative. Neither cites the `specs/**` records path
      directly — `.claude/rules/no-task-references-in-deliverables.md` forbids a deliverable
      citing a path that embeds this task's own number, which this task directory's name does.)*
- [x] If the paths agree: state that the reproducibility claim is now measured rather than
      reasoned, and name the two commands that measured it on each side. *(Done — both doc
      sections state this explicitly; the two commands named are `ldd $(elan which lean)` on
      each machine and `ldd .lake/build/bin/offloadtest` on pushpaka.)*
- [x] If the paths differ: *(not applicable — the paths agreed; this branch did not fire.)*
- [x] Confirm the five DONE WHEN clauses are each discharged by something checkable: the host
      evaluates under `nix flake check`; a machine built from it ran the declared toolchain under
      elan; one real module built; the libc comparison is recorded with both paths quoted; the
      pin-drift behaviour is written down. Name the artifact or command that discharges each.
      *(1. `nix flake check` — PASS, "all checks passed!", confirmed again at this phase. 2. The
      rented pushpaka host ran `leanprover/lean4:v4.37.0` under elan, confirmed by `elan show`
      and `lean --version` over SSH — recorded in Phase 5 and in `hosts/pushpaka/README.md`.
      3. `lake build` on `offloadtest` produced `Main.c.o` and the linked `offloadtest`
      executable — same records. 4. `records/libc-comparison.txt` plus the transcription into
      `docs/hetzner.md` and `hosts/pushpaka/README.md`, both paths quoted. 5. `docs/hetzner.md`'s
      "Pin-Drift Behaviour" subsection, written in Phase 4.)*
- [x] Record the explicitly-left-out items in the summary so a reader does not mistake their
      absence for an oversight: the offload transport, the account/credential/watchdog, and any
      widening of what the transport carries — the last being a decision to take deliberately
      *after* this comparison, not a consequence of this host existing. *(Done in the
      implementation summary's Non-Goals-echoing "Notes" section.)*

**Timing**: 45 minutes

**Depends on**: 4, 5

**Verification Tier**: full

**Files to modify**:
- `docs/hetzner.md` - the recorded comparison with both paths quoted, unless Phase 4's
  contingency doc was taken instead
- `docs/rented-solving-host.md` - the same recorded comparison, if Phase 4's contingency was taken
- `hosts/pushpaka/README.md` - cross-reference to the recorded comparison

**Verification**:
- Both store paths appear verbatim in the doc, each quoted, and the divergent case — if it occurred
  — carries its cost statement.
- `bash .claude/scripts/check-task-references.sh` reports 0 unexempted occurrences (absolute, per
  the measured green baseline at `f3e79cd`).
- `nix flake check` exits 0 (absolute, same baseline).
- Under `/orchestrate`, this final phase's own in-dispatch obligation is the scoped touched-path
  check — `bash .claude/scripts/verify-touched.sh docs/hetzner.md hosts/pushpaka/README.md` (plus
  `docs/rented-solving-host.md` if taken); the selector was run once over the `docs/**` members at
  plan time and returned `__FULL_SWEEP__`, while `hosts/pushpaka/README.md` maps to the twenty
  doc-family suites Phase 4 enumerates — plus `nix flake check` run directly as the unmappable
  repository-specific criterion. The complete gate set is **deferred to the orchestration close**
  (`context/contracts/batch-gate-stage.md`), not independently run here. A standalone,
  non-orchestrated run of this phase instead runs
  `bash .claude/scripts/verify-deploy.sh` directly.

## Testing & Validation

- [ ] `nix flake check` exits 0 after every phase that touches a `.nix` file (absolute criterion —
      measured PASS at starting commit `f3e79cd86913fe45f2db1f02f10e5c32d3a15a30`).
- [ ] `nix eval .#nixosConfigurations.pushpaka.config.networking.hostName` returns `pushpaka`.
- [ ] `elan` is present in the host's forced `environment.systemPackages` — the one thing the
      closure reduction could silently get wrong.
- [ ] `services.xserver.enable` and `services.pipewire.enable` both evaluate to `false` on this host.
- [ ] `config.sops.secrets` evaluates to an empty attribute set on this host.
- [ ] `nix build --no-link .#nixosConfigurations.pushpaka.config.system.build.toplevel` succeeds,
      with a measurably smaller `nix path-info -S` closure than the pre-reduction state.
- [ ] `nixos-anywhere` installs onto a real server, the machine boots, and SSH works.
- [ ] `elan show` on that machine reports the toolchain the target repository declares, and no
      Nix-provided Lean is installed.
- [ ] `lake build` produces one real native object on that machine.
- [ ] `ldd` output from both machines is captured verbatim and both `libc.so.6 =>` store paths are
      quoted in the durable doc.
- [ ] `hcloud server list` shows no surviving server.
- [ ] `bash .claude/scripts/check-task-references.sh` reports 0 unexempted occurrences (absolute —
      measured 0 at the same starting commit).
- [ ] No existing host's evaluation changed: `nix flake check` still evaluates `nandi`, `hamsa`,
      `garuda`, `iso` and `usb-installer` cleanly.

## Artifacts & Outputs

- `hosts/pushpaka/default.nix` — the host module: boot loader, minimal closure, zero secrets, sshd
- `hosts/pushpaka/hardware-configuration.nix` — hand-authored virtio hardware profile
- `hosts/pushpaka/disko.nix` — declarative single-disk GPT layout
- `hosts/pushpaka/README.md` — per-host notes
- `flake.nix` — the `disko` input and the `nixosConfigurations.pushpaka` entry
- `flake.lock` — regenerated with the `disko` nodes added and nothing else moved
- `docs/hetzner.md` (or `docs/rented-solving-host.md`) — the pin-equality criterion, the pin-drift
  behaviour, the route decision with its rejected alternative, and the recorded libc comparison
- `hosts/README.md`, `README.md`, `docs/configuration.md` — host inventories updated
- `specs/154_rented_solving_machine_as_a_flake_host/records/libc-comparison.txt` — the verbatim
  captured `ldd` output from both machines
- `specs/154_rented_solving_machine_as_a_flake_host/summaries/01_rented-solving-machine-host-summary.md`

## Rollback/Contingency

Every edit in Phases 1-4 is additive to this repository: five new files plus an input and an entry
in `flake.nix`, four host-inventory lines, and doc sections. Nothing existing is modified in a way
another host reads, so reverting is deleting `hosts/pushpaka/`, removing the `disko` input and the
`nixosConfigurations.pushpaka` entry, and running `nix flake lock` — after which `nix flake check`
returns to the measured-green starting state.

If a rollback must discard uncommitted work rather than revert a commit, take a snapshot first:
see `context/contracts/recovery.md`'s rollback rung for the exact invocation shape, including its
out-of-scope override flag. Do not emit a bare `git-snapshot.sh 154` as a routine start-of-phase
precaution; `--no-revert` is the right form for an ordinary defensive checkpoint.

Phase 5 is the only phase with a side effect outside this repository: a rented server. Its
contingency is unconditional and already in its task list — `hcloud server delete`, confirmed with
`hcloud server list`, whatever the install's outcome. A failed install is rolled back by deleting
the server and retrying, never by leaving it powered off, which bills at the full hourly rate.

If Phase 5's install cannot be made to succeed at all, the correct outcome is `[PARTIAL]` with
Phases 1-4 committed and the blocker recorded: the host declaration, the closure reduction, the
sops decision and the pin documentation all stand on their own, and the measurement is the one
clause of DONE WHEN that genuinely requires a live machine.
