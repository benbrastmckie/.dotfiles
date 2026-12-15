# Research Report: Rented solving machine as a flake host

- **Task**: 154 - Rented solving machine as a flake host
- **Started**: 2026-12-15T03:15:56Z
- **Completed**: 2026-12-15T03:23:15Z
- **Effort**: ~7 minutes (design research; no live infrastructure provisioned)
- **Dependencies**: None mechanical within this repository; practically benefits from running
  after a round-trip control exists for whatever offload transport will actually rent/destroy
  the machine (that transport lives in a different repository and is explicitly out of scope
  here — see Context & Scope).
- **Sources/Inputs**:
  - Local: `flake.nix`, `lib/mkHost.nix`, `modules/system/nix.nix`, `modules/system/default.nix`,
    `modules/system/packages.nix`, `modules/system/secrets.nix`, `modules/home/default.nix`,
    `home.nix`, `hosts/README.md`, `hosts/{nandi,hamsa,garuda,usb-installer}/`,
    `docs/hetzner.md`, `.sops.yaml`
  - Live measurement on this host (hamsa): `elan which lean`, `ldd` on the resolved Lean
    binary, `elan toolchain list`, `nix eval --raw nixpkgs#glibc.outPath`
  - MCP-NixOS: package lookups for `nixos-anywhere` and `hcloud-upload-image`
  - Related task artifact: `specs/153_operate_rented_hetzner_machine_and_never_leave_one_running/`
    (the Hetzner watchdog; confirms the provider, the account/credential, and that this
    codebase already autonomously creates/deletes small billed test servers for verification)
- **Artifacts**: This report
- **Standards**: report-format.md, status-markers.md, nix.md
- **Landing Target**: a new host under `hosts/<hostname>/` plus a `nixosConfigurations.<hostname>`
  entry in `flake.nix` built via `mkHost`, exactly as `usb-installer` is today — no new factory
  mechanism is needed, only a new host directory and a small `extraModules` override module.

## Executive Summary

- **GROUND claim re-verified live, not carried forward.** `elan which lean` ->
  `~/.elan/toolchains/leanprover--lean4---v4.27.0-rc1/bin/lean`; `ldd` on that binary resolves
  `libc.so.6` to `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103`, which is exactly
  what `nix eval --raw nixpkgs#glibc.outPath` reports for this flake's pinned `nixpkgs`
  (`nixos-26.05`) right now. `elan toolchain list` shows exactly six installed toolchains,
  matching the dispatch's carried count. The mechanism is nix-ld, not elan: elan's downloaded
  Lean binary is an ordinary non-Nix ELF, and `programs.nix-ld` (enabled, `modules/system/nix.nix`
  line 38) is what substitutes this exact nixpkgs-built glibc as its runtime loader/libc. This
  makes the pin-equality requirement precise (see Decisions).
- **WORK(1)'s core ask is already satisfied for free.** `programs.nix-ld` and the `elan` package
  are both wired in `modules/system/nix.nix`/`modules/system/packages.nix`, both of which are
  always-on (`modules/system/default.nix`), so *any* host built via `mkHost` — including a brand
  new one with zero extra configuration — already gets the identical nix-ld + elan setup this
  machine has. The genuinely new per-host work is elsewhere (next two bullets).
- **The existing factory is unconditionally a desktop/personal-workflow factory.** `mkHost`
  always threads in `home.nix` (-> `modules/home/default.nix`: GNOME/waybar/mako desktop
  modules, email, Zotero, meeting recorder) and `configuration.nix` (->
  `modules/system/packages.nix`: GNOME tools, three browsers, `texlive.combined.scheme-full`,
  LibreOffice, Obsidian, Spotify, …). Built through this factory with no override, the rented
  host would build and ship this entire closure to a billed, ephemeral, headless machine — the
  opposite of lean. This is a real new decision point for planning, not something research
  should silently resolve; `lib.mkForce` on `environment.systemPackages` and on
  `home-manager.users.<user>` in the new host's own `extraModules` is the mechanism, already
  proven idiomatic in this codebase's priority system, but the actual minimal package/module
  list is a plan-level decision.
- **A second, independently discovered obstacle: per-user sops age key, not per-host.**
  `modules/system/secrets.nix` (also always-on) points `sops.age.keyFile` at
  `~/.config/sops/age/keys.txt` and `secrets/secrets.yaml` is encrypted to one age recipient. A
  brand-new host has no copy of that private key on first boot, so sops-nix's activation step —
  which every host runs unconditionally — fails at first install unless the key is pre-seeded
  onto the target filesystem before activation (nixos-anywhere's `--extra-files` is the
  mechanism built for exactly this). None of the secrets this file declares
  (`hcloud_token`, `anthropic_api_key`, `zotero_api_key`, …) are actually needed by a headless
  solving host.
- **Route recommendation: `nixos-anywhere` over `hcloud-upload-image`** (both confirmed present
  in nixpkgs at the versions the task description names: `nixos-anywhere` 1.13.0,
  `hcloud-upload-image` 1.5.0). Reasoning and the rejected alternative's case are in Decisions.
- **Live round-trip verification (WORK item 4) is deferred, not attempted, in this research
  pass** — it requires provisioning a real NixOS installation on an actual rented machine, which
  cannot happen before the host configuration that would be installed exists. This is a
  sequencing fact, not a caution being applied in place of doing the work: see Risks &
  Mitigations and the exact recipe given for whoever executes it next.

## Context & Scope

In scope: how to declare the rented solving machine as a `nixosConfigurations` entry of this
flake, reusing `lib/mkHost.nix`; which provisioning route gets a NixOS system onto a rented
machine; what exactly must match for store paths (specifically glibc, the thing nix-ld hands
elan's downloaded Lean binary) to be identical between this machine and the rented one; and what
happens when this machine's pin moves ahead of the rented machine's.

Out of scope, per the task description and independently confirmed by reading
`specs/153_operate_rented_hetzner_machine_and_never_leave_one_running/`: the offload transport
and its scripts (owned by the agent-system's own source store, a different repository); the
Hetzner account, its credential, and the stray-machine watchdog (already built in task 153 —
`modules/home/services/hetzner-watchdog.nix`, `docs/hetzner.md`); and any widening of what that
transport carries. This report does not touch any of those.

Ordering note confirmed from the dispatch: building this host before a round-trip control exists
elsewhere buys nothing, so this task is expected to land after that control, not before it. This
report does not assume that control exists yet, and does not attempt to substitute for it.

## Findings

### Pin equality is a nix-ld fact, not an elan fact

`programs.nix-ld.enable = true` (`modules/system/nix.nix`) works by substituting a dynamic
loader/libc for ordinary (non-Nix-patched) ELF binaries, resolved from `programs.nix-ld.libraries`
— a list headed by `stdenv.cc.cc.lib`, which pulls in this flake's pinned `nixpkgs`'s `glibc`.
elan's downloaded Lean release binary is exactly such an ordinary ELF binary; it never touches the
Nix store itself. So "the libc path elan's Lean binary resolves to" is entirely a function of
*this repository's `nixpkgs` pin and nix-ld configuration* — not of elan, not of which Lean
toolchain version is in use, and not of anything upstream Lean's own CI built against. Two
machines reproduce the identical glibc store path if and only if:

1. Same `nixpkgs` flake input — the exact revision `flake.lock` pins `nixpkgs` to (currently
   `nixos-26.05`).
2. Same `system` (`x86_64-linux` for every host in this flake, including a Hetzner Cloud VM).
3. No overlay or `nixpkgs.config` difference that reaches `stdenv.cc.cc.lib`/`glibc`'s own build
   inputs (none of this flake's overlays — `claude-squad`, `unstable-packages`,
   `python-packages`, the three frozen pins, `voxcpm-rocm` — touch glibc or the base `stdenv`).
4. The rented host is actually built from this same flake (not a stale generation) at the moment
   of comparison.

Nothing about this requires the rented host to be a physically different machine from this one
in any Nix-visible sense: store paths are derivation/content-addressed, not
hardware-addressed, so identical inputs produce an identical path on any `x86_64-linux` machine.

### WORK(1) (nix-ld + elan) needs zero new host-specific code

Both `programs.nix-ld` (`modules/system/nix.nix`) and the `elan` package
(`modules/system/packages.nix`) are reached through `modules/system/default.nix`'s always-on
import list, which every `mkHost`-built host gets automatically (`lib/mkHost.nix` always prepends
`configuration.nix`, which always imports `./modules/system`). A new host built via
`mkHost { hostname = "..."; }` with **no** `extraModules` already has the identical nix-ld +
elan setup measured on this machine. The task description's framing ("a further host is a known
operation rather than a new one") is correct for this specific piece; the genuinely new work is
in the next two findings.

### The existing factory is not a minimal/headless factory

`lib/mkHost.nix` unconditionally threads in two things beyond `extraModules`:

- `configuration.nix` -> `./modules/system` (always-on): `modules/system/packages.nix` alone
  installs GNOME tools, three browsers (`vivaldi`, `brave`, …), `texlive.combined.scheme-full`,
  LibreOffice, Obsidian, Zed, VSCodium, Spotify, Signal, and more under
  `environment.systemPackages`. `modules/system/desktop.nix`, `display.nix`, and `audio.nix` are
  also always-on.
- `home-manager.users.${username} = import "${root}/home.nix"` (also unconditional inside
  `mkHost`, not an `extraModules` slot): `home.nix` -> `modules/home/default.nix` wires GNOME,
  waybar, mako, kanshi, swaylock desktop modules; full email stack (mbsync, notmuch, aerc,
  msmtp, Proton Bridge); Zotero; a meeting recorder; and more.

A rented, ephemeral, billed, headless solving machine has use for essentially none of this. Built
through `mkHost` unmodified, the install would build and transfer this entire closure — large,
slow, and largely nonsensical on a box with no display, no audio hardware, and no user present
to run a browser. NixOS's option-merge priority system (`lib.mkForce`, already used idiomatically
elsewhere in this repository, e.g. `isoImage.edition = lib.mkForce "..."` in
`hosts/usb-installer/default.nix`) is the mechanism to override both
`environment.systemPackages` and `home-manager.users.${username}` wholesale from the new host's
own `extraModules` entry — `environment.systemPackages = lib.mkForce [ pkgs.elan ... ]` would
discard `packages.nix`'s list entirely in favor of a short, host-specific one (re-adding `elan`
explicitly, since the override replaces rather than appends). The *exact* minimal list is a plan
decision, not resolved here — see Recommendations.

### A second, independently discovered obstacle: the sops age key is per-user, not per-host

`modules/system/secrets.nix` (also always-on, also unconditional) sets:

```
sops.age.keyFile = "${config.users.users.${username}.home}/.config/sops/age/keys.txt";
```

and `secrets/secrets.yaml` is encrypted to exactly one age recipient (`.sops.yaml`). This key
file is not derived from host identity (e.g. an SSH host key) and is not itself tracked in the
repository — it exists only as a private file that must already be present on a machine's disk.
A brand-new rented host has no such file on first boot. sops-nix's secrets-activation step, which
every host runs unconditionally via this module, will fail at first activation unless the private
key is placed on the target filesystem *before* activation runs. `nixos-anywhere` has a built-in
mechanism for exactly this case — its `--extra-files <dir>` flag copies arbitrary files into the
target's filesystem ahead of the first activation, which is the standard way this exact
sops-nix/nixos-anywhere interaction is solved elsewhere in the Nix ecosystem. The alternative is
to narrow `secrets.nix`'s declaration for this one host, since none of the secrets it declares
(`hcloud_token`, `anthropic_api_key`, `zotero_api_key`, `sapience_token`, `subq_api_key`,
`typesafe_api_key`) are actually needed by a headless solving host — but `secrets.nix` is not
written to be overridden per-host today, so this, too, is a plan-level decision rather than one
to make unilaterally here.

### Provisioning route: confirmed packages, chosen route, and why the other was not taken

Both tools the task description names are confirmed present in nixpkgs at exactly the stated
versions (`mcp__nixos__nix`, channel `unstable`): `nixos-anywhere` 1.13.0 ("Install nixos
everywhere via ssh") and `hcloud-upload-image` 1.5.0 ("Quickly upload any raw disk images into
your Hetzner Cloud projects").

**Recommended route: `nixos-anywhere` (SSH, against a stock Hetzner Cloud server), not
`hcloud-upload-image`.**

- `nixos-anywhere` installs directly from this flake over SSH (kexec into an in-memory NixOS
  installer, partition/format per a disko configuration, then install and activate). It reads
  whatever `flake.lock` is committed *at install time*, which is exactly the property WORK(3)
  needs: no intermediate artifact (a built image) can go stale relative to the flake.
- It needs no custom image: it runs against Hetzner's own stock image (any cheap
  Debian/Ubuntu image boots and accepts SSH), so there is no image-build, upload, or
  Hetzner image-storage cost, and nothing to keep in sync beyond the flake itself.
- Re-deploying after this machine's pin moves is the *same* command (`nixos-anywhere` again, or
  an ordinary `nixos-rebuild switch --flake .#<host> --target-host ...` once the system is
  installed) — directly matching the pin-drift remedy below.
- The rejected alternative, `hcloud-upload-image`, requires building a raw NixOS disk image
  locally (via `nixos-generators` or similar — new tooling surface this repository does not
  otherwise use), uploading it (bandwidth, plus Hetzner's own image-storage billing), and
  creating the server from that image. That upload machinery only buys a first-boot
  convenience (no brief SSH-rescue/kexec window) that this provider does not need, since Hetzner
  already supports ordinary SSH to a freshly created server — `nixos-anywhere`'s precondition.
  Every *subsequent* update to the rented host, under either route, happens via an ordinary
  `nixos-rebuild switch --flake ... --target-host`; the image route's extra machinery pays for
  itself only on day one, and even then only by avoiding a step `nixos-anywhere` already
  automates.
- `nixos-anywhere`'s declarative-partitioning half (disko) is new surface to this repository
  (grep for `disko`/`nixos-anywhere` across the tree found nothing outside this task's own
  description), but it is the standard, well-precedented pairing and keeps the disk layout
  reviewable in-repo rather than imperative — consistent with the task's own framing
  ("reviewable and reproducible rather than a snapshot nobody can describe").

## Decisions

- **Pin-equality criterion (WORK item 3, precise statement)**: store-path equality for glibc (and
  therefore for the libc elan's Lean binary and any Lake-built native library resolve through
  nix-ld) holds exactly when both machines build from the identical `nixpkgs` flake-lock
  revision, the identical `system` (`x86_64-linux`), and no diverging overlay/config reaching
  `stdenv`/`glibc` — all independently confirmed true of this repository's current state by
  re-measurement (see Findings), not assumed.
- **Pin-drift behavior (WORK item 3, the "what happens" half)**: this repository's `flake.lock`
  can move (`nix flake update`, or a scripted pin bump, as already done three times for
  `nixpkgs-himalaya`/`nixpkgs-zotero`/`nixpkgs-excalidraw`) independently of whatever generation
  is currently deployed on the rented host. Until the rented host is redeployed against the new
  lock (re-run `nixos-anywhere`, or `nixos-rebuild switch --flake ... --target-host`), it keeps
  the *old* glibc store path while this machine's next build moves to a new one. This is not an
  error state — both paths are individually valid and reproducible — but any workflow that
  compares or transfers compiled native objects between the two machines (the entire reason
  store-path equality matters here) silently stops finding matches in that window: Lake's own
  cache keys embed the toolchain and library store paths, so a diverged pin means every
  comparison or transfer falls back to a full rebuild on whichever side is behind, rather than
  failing loudly. The remedy is procedural, not mechanical: redeploy the rented host whenever
  `flake.lock`'s `nixpkgs` revision changes, before relying on cross-machine artifact reuse.
- **Route decision (WORK item 2)**: `nixos-anywhere` over SSH against a stock Hetzner image, not
  `hcloud-upload-image`. Full reasoning and the rejected alternative's case are recorded in
  Findings above (not repeated here per this format's Appendix/Findings non-duplication rule).
- **WORK item 1's core ask needs no new code**: nix-ld and elan both already land on any
  `mkHost`-built host for free, confirmed by this report's own live re-measurement of this
  machine's current state, not inferred from the task description alone.
- **WORK item 4 (live round-trip verification) is not performed in this research pass.** It
  requires a NixOS installation that physically does not exist until the host configuration this
  report recommends is implemented and deployed — a planning/implementation-phase action, not a
  research one. See Risks & Mitigations for the exact recipe to run once that exists, and the
  reasoning for why this is a sequencing fact rather than a caution substituting for the work.

## Recommendations

1. **Plan a new host directory** (e.g. `hosts/<hostname>/`, following the `usb-installer`
   precedent: a `default.nix` extraModule plus a disko-based partitioning module in place of a
   `nixos-generate-config`-produced `hardware-configuration.nix`, since none can be generated
   before the machine exists) and a matching `nixosConfigurations.<hostname> = mkHost { ... };`
   entry in `flake.nix`. Hostname is a cosmetic detail left to planning/the user; this repo's
   existing hosts (`nandi`, `hamsa`, `garuda`) are named for *vahanas* (deities' vehicles) —
   `pushpaka`, the Ramayana's borrowed flying chariot, would continue that theme for a rented,
   summoned-and-dismissed machine, offered only as a naming suggestion, not a decision.
2. **Decide the minimal package/module override explicitly in the plan**, using `lib.mkForce` on
   `environment.systemPackages` and `home-manager.users.${username}` in the new host's own
   `extraModules` entry, rather than inheriting the full desktop closure. The concrete minimal
   list (elan, build tooling the target repository's modules actually need, `git`, `openssh`, …)
   is a plan decision this report deliberately leaves open.
3. **Decide how the sops age key reaches the new host before first activation** — either
   `nixos-anywhere --extra-files` pre-seeding the existing private key, or narrowing
   `secrets.nix`'s unconditional declaration for this one host — as its own plan step, since
   neither this report nor the task description settles it.
4. **Implement the `nixos-anywhere` + disko route** against a stock, cheap Hetzner Cloud server,
   reusing the already-configured `hcloud` CLI/token from task 153's work (`docs/hetzner.md`) only
   to create/destroy the throwaway target server for the install itself — not as the offload
   transport, which stays explicitly out of scope.
5. **Perform WORK item 4's live verification as an acceptance step of implementation**, once the
   host exists and has been deployed once: build one native object on the rented machine (e.g.
   `lake build` on one module of the target repository under its declared toolchain), then run
   `ldd <built object>` (or the same Lean-binary check this report ran locally) and record both
   paths side by side in the implementation summary. If they diverge, the implementation summary
   must say so and state the cost (which cache reuse becomes unavailable, not that anything is
   broken).

## Risks & Mitigations

- **Risk**: planning or implementation inherits the full desktop closure by oversight (simply
  calling `mkHost` with no override, because that is the one-line path every other host in
  this repo uses). **Mitigation**: this report's Decisions/Recommendations name the override
  mechanism explicitly and by file; a plan that calls `mkHost` for this host without an
  `environment.systemPackages`/`home-manager.users` override should be treated as having missed
  this finding, not as a valid minimal design.
- **Risk**: first install fails opaquely at sops-nix activation because the age key was not
  pre-seeded, which could be mistaken for an unrelated nixos-anywhere/disko failure.
  **Mitigation**: named explicitly above as its own decision point with the concrete remedy
  (`--extra-files`), so a failure here is recognized rather than re-diagnosed from scratch.
- **Risk**: WORK item 4's live verification gets skipped entirely because it requires spending
  real time and a small real cost on an actual rented machine, and no later dispatch picks it
  back up. **Mitigation**: Recommendation 5 states the exact recipe (the same `ldd`-based check
  already run and recorded in this report for the local side) so whichever dispatch implements
  the host can execute it directly without re-deriving the method.
- **Risk**: this task is implemented before the actual offload transport (a different
  repository) exists, making the resulting host unreachable/unused in practice. **Mitigation**:
  already named in the dispatch's own ORDER note and restated in Context & Scope; not something
  this report can resolve, since the transport is explicitly out of scope here.

## Appendix

- Live measurement transcript (this host, hamsa, 2026-12-15):
  - `elan which lean` -> `/home/benjamin/.elan/toolchains/leanprover--lean4---v4.27.0-rc1/bin/lean`
  - `ldd` on that binary -> `libc.so.6 => /nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103/lib/libc.so.6` (and the matching `ld-linux-x86-64.so.2`, `libpthread`, `libdl`, `libm`, `librt` under the same store path)
  - `nix eval --raw nixpkgs#glibc.outPath` -> `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103`
  - `elan toolchain list` -> `leanprover/lean4:v4.26.0`, `v4.27.0-rc1`, `v4.31.0`, `v4.33.0-rc1`, `v4.34.0-rc1`, `v4.35.0` (six)
  - `readlink -f /run/current-system/sw/bin/ldd` -> `/nix/store/63q6d44vsh55d3scq8fg5lrbyxwc5x13-glibc-2.42-103-bin/bin/ldd` (the `-bin` output of the same glibc derivation; distinct store path from the `-lib`/plain `glibc` output above by design, not a discrepancy)
- MCP-NixOS lookups: `nixos-anywhere` 1.13.0 (channel `unstable`, also present at the same
  version on channel `25.11`); `hcloud-upload-image` 1.5.0 (channel `unstable`; not found by
  exact-name `info` lookup on `25.11`, found by `search` on `unstable`).
- References: `lib/mkHost.nix`, `hosts/README.md`, `hosts/usb-installer/default.nix`,
  `modules/system/nix.nix` (line 38, `programs.nix-ld.enable`), `modules/system/packages.nix`,
  `modules/system/secrets.nix`, `modules/home/default.nix`, `docs/hetzner.md`,
  `specs/153_operate_rented_hetzner_machine_and_never_leave_one_running/reports/`.
