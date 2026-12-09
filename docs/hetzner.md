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

The failure this rule exists to prevent is a forgotten large instance. A 32-vCPU / 128 GB
dedicated-vCPU server listed at about EUR 0.73 an hour (read 2026-12-08) is roughly EUR 17 a
day, accruing silently whether or not anything is running on it.

## Stray-Server Check

Until an automated watchdog exists, the check is manual and takes one command:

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

## Related

- [packages.md](packages.md) - where `hcloud` sits in the package layout
- [how-to-add-service.md](how-to-add-service.md) - the sops secret pattern in general
- [configuration.md](configuration.md) - rebuild and rollback
