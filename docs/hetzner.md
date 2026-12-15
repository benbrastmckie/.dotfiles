# Hetzner Cloud

The `hcloud` CLI and its API credential, for renting compute on demand.

## What Is Configured

| Piece | Location | Notes |
|-------|----------|-------|
| `hcloud` CLI | `modules/home/packages/dev-tools.nix` | nixpkgs `hcloud`, under "Cloud Infrastructure" |
| Encrypted token | `secrets/secrets.yaml` (`hcloud_token`) | age-encrypted, committed encrypted |
| Secret declaration | `modules/system/secrets.nix` | owner `benjamin`, mode `0400` |
| Runtime export | `modules/system/shell.nix` | `HCLOUD_TOKEN`, fish and bash |

The token is a project-scoped, read-write Hetzner Cloud API token. `hcloud` reads
`HCLOUD_TOKEN` directly, so no `hcloud context create` login is needed and no token is written
to `~/.config/hcloud/`. The value never appears in a tracked file in plaintext, and never in the
world-readable Nix store.

## Verify After a Rebuild

`HCLOUD_TOKEN` is exported from `interactiveShellInit`, so it reaches interactive login shells
only. A fresh shell is required after `sudo nixos-rebuild switch --flake .#<hostname>`:

```bash
test -r /run/secrets/hcloud_token && echo "secret present"
printf '%s\n' "${#HCLOUD_TOKEN}"   # expect 64
hcloud server list                  # authenticates; empty list is a success
hcloud version                      # deployed build: 1.64.1-dev
```

If `HCLOUD_TOKEN` is empty, check `ls -l /run/secrets/hcloud_token` for owner `benjamin` and
mode `0400`. Note that systemd `--user` units and other non-interactive contexts do NOT inherit
this variable; a unit needing the token must read `/run/secrets/hcloud_token` itself, or use the
`systemctl --user set-environment` pattern in `modules/home/services/zotero-env.nix`.

## Billing Rule: Delete, Never Power Off

**A powered-off server bills at the full hourly rate.** Hetzner's billing documentation states
that a product is invoiced as long as it exists on the account, whether or not it is running or
in use; the resources stay reserved. Stopping the charge requires deleting the server.

The operating rule is therefore **snapshot and delete**, never `poweroff`:

```bash
hcloud server create-image --type snapshot --description "<what this is>" <name>
hcloud server delete <name>
```

Snapshots are themselves billed, but at a small fraction of a running server. Billing is hourly
and postpaid, and deleting a server mid-month bills only the hours it existed, so a short-lived
server is cheap — provided it is actually deleted.

The failure this rule exists to prevent is a forgotten large instance. The account bills in
**USD**, `vat_rate 0.000000` (read 2026-12-09 from this account's own `GET /v1/pricing`). A
32-vCPU / 128 GB dedicated-vCPU server (`ccx53`) at `fsn1` is listed at about **USD 1.01 an
hour**, roughly **USD 24.21 a day**, accruing silently whether or not anything is running on it.

## Stray-Server Watchdog

`systemd.user.services.hetzner-watchdog` and its matching `.timer`
(`modules/home/services/hetzner-watchdog.nix`) check the account every 15 minutes and report,
loudly, any server that has **outlived its run** — age from the server's own `created`
timestamp (an ISO 8601 UTC field every server object carries) at or beyond a threshold,
**12 hours by default**. The threshold is overridable at runtime, with no rebuild, via
`HETZNER_WATCHDOG_MAX_AGE_HOURS`; an optional per-server override is read from the label
`max-age-hours` when present and numeric (not load-bearing today — nothing in this repository
sets that label).

The watchdog **reports; it never deletes**. A finding is written to
`~/.local/state/hetzner-watchdog/outlived.json` on every run (an empty `outlived` array is the
"nothing is running" truth), logged to the journal (`journalctl --user -u hetzner-watchdog`),
and raised as a critical, non-expiring desktop notification naming the snapshot-and-delete
remediation to paste. None of its three failure modes (secret not yet provisioned, secret
present but unreadable, or the check itself failing) can be mistaken for "nothing is running" —
the first recovers on its own and never enters an active state, and the other two surface as a
real unit failure plus a critical notification.

This supplements, rather than replaces, a manual spot-check:

```bash
hcloud server list
```

Any output at all, when no run is in progress, is a server to snapshot and delete. Run it after
every session that created a server, and treat a non-empty list as the default suspicion rather
than an expected state.

## Rotating the Token

A Hetzner API token cannot be read again after its creation dialog closes; rotation means
issuing a new one in the Cloud Console and replacing the stored value:

```bash
sops secrets/secrets.yaml                      # edit hcloud_token
sudo nixos-rebuild switch --flake .#<hostname>
```

Then open a fresh shell and re-run the verification above. Revoke the old token in the Cloud
Console afterwards, not before — a revoked-but-still-deployed token fails every call.

## pushpaka: the Rented Solving Host

`hosts/pushpaka/` declares a Hetzner Cloud VM as a `nixosConfigurations` entry of this flake —
summoned for an offload build, then deleted — so its environment is reviewable and reproducible
rather than a snapshot nobody can describe. See `hosts/pushpaka/README.md` for the install
command and the per-host notes.

### Why nixos-anywhere, Not an Uploaded Image

Two routes exist onto a fresh Hetzner server: `nixos-anywhere` over SSH against a stock Hetzner
image, or building a raw disk image locally with `hcloud-upload-image` and uploading it. This
host uses the former. The rejected alternative, `hcloud-upload-image`, requires tooling this
repository does not otherwise use to build the image, pays Hetzner's image storage, and buys
only a first-boot convenience that is unnecessary because Hetzner already accepts ordinary SSH
to a freshly created server — precisely `nixos-anywhere`'s only precondition. The decisive
property is that `nixos-anywhere` installs from the committed `flake.lock` at install time, so
no intermediate artifact (an uploaded image) can go stale against the flake.

### The Pin-Equality Criterion

The libc that elan's Lean binary and any Lake-built native library resolve through `nix-ld`
(`programs.nix-ld`, enabled on every host via `modules/system/nix.nix`) is addressed by its Nix
store path, not by a version number. Store-path equality for `glibc` — and therefore for that
libc — between this machine and pushpaka holds exactly when:

1. Both machines build from the **identical `nixpkgs` flake-lock revision**. The value recorded
   at this repository's `flake.lock` as of this writing is `643809054d65fdd466a63e3155b8c498cb483c04`
   — stated as the measured example at the time of writing, not as a permanent fact; it moves
   whenever `nix flake lock --update-input nixpkgs` (or an unscoped `nix flake update`) runs.
2. Both machines target the **identical `system`**, `x86_64-linux`.
3. **No overlay or `nixpkgs.config` difference** reaches `stdenv.cc.cc.lib`/`glibc` on either
   side — this flake's `nixpkgsConfig.overlays` list is shared by every host built through
   `mkHost`, pushpaka included, so this condition holds by construction as long as a future
   host-specific overlay is never layered in ahead of it.
4. The rented host is **actually built from this flake at the moment of comparison**, rather
   than running a stale generation from an earlier `nixpkgs` revision.

This is a `nix-ld` fact, not an elan fact: elan's downloaded Lean release binary is an ordinary
non-Nix ELF executable and never enters the Nix store itself. What `nix-ld` does is resolve that
binary's dynamic linker requests against a store-path `glibc` chosen by this flake, which is the
mechanism that makes the comparison meaningful at all.

### Pin-Drift Behaviour

`flake.lock` in this repository can move independently of the generation actually deployed on
pushpaka. Until pushpaka is redeployed (`nixos-anywhere` re-run, or a `nixos-rebuild
switch --flake .#pushpaka` over SSH once it is reachable), it keeps the old `glibc` store path
while this machine's next build moves to a new one the moment `nixpkgs` is updated here.

**This is not an error state** — both store paths are individually valid and individually
reproducible — but it fails *silently* rather than loudly: Lake's own build cache keys embed
toolchain and library store paths, so any cross-machine artifact reuse between this machine and
pushpaka simply stops finding matches and falls back to a full rebuild on whichever side is
behind, rather than raising a mismatch error anywhere. The remedy is procedural, not
mechanical: redeploy pushpaka whenever this repository's `flake.lock` `nixpkgs` revision
changes, before relying on cross-machine artifact reuse between the two.

### The Measured Comparison

Measured, not assumed: both `libc.so.6` store paths agree.

- This machine's elan-managed Lean binary (`ldd $(elan which lean)`, toolchain
  `leanprover/lean4:v4.27.0-rc1`): `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103/lib/libc.so.6`
- pushpaka's elan-managed Lean binary (`ldd $(elan which lean)`, toolchain
  `leanprover/lean4:v4.37.0` — deliberately a DIFFERENT version, to confirm the match tracks the
  nixpkgs pin and not a toolchain-version coincidence):
  `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103/lib/libc.so.6`
- pushpaka's Lake-built native executable (`ldd .lake/build/bin/offloadtest`):
  `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103/lib/libc.so.6`

All three agree exactly. The reproducibility claim this section's pin-equality criterion makes
is now a measurement, not reasoning from derivation-addressing. See `hosts/pushpaka/README.md`
for the full verbatim `ldd` transcripts from both machines and the build detail.

## Related

- [packages.md](packages.md) - where `hcloud` sits in the package layout
- [how-to-add-service.md](how-to-add-service.md) - the sops secret pattern in general
- [configuration.md](configuration.md) - rebuild and rollback
