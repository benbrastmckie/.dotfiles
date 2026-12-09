# Report: Task 153 - Operate a rented Hetzner machine and never leave one running

- **Task**: 153 - Operate a rented Hetzner machine and never leave one running
- **Started**: 2026-12-09T19:00:00Z
- **Completed**: 2026-12-09T19:30:00Z
- **Effort**: Small (one new `modules/home/services/*.nix` module plus one doc update)
- **Dependencies**: None
- **Sources/Inputs**:
  - Local: `modules/home/packages/dev-tools.nix`, `modules/system/secrets.nix`,
    `modules/system/shell.nix`, `docs/hetzner.md`
  - Local precedent modules: `modules/home/services/zotero-env.nix`,
    `modules/home/services/cache-cleanup.nix`, `modules/home/services/claude-session-reaper.nix`,
    `modules/home/services/mail-sync-timer.nix`, `modules/home/services/sf1-hub-ben.nix`
    (`sf1-hub-ben-guard-watch` unit), `modules/home/memory/monitor.nix`, `modules/system/power.nix`
  - Live verification on this host: `hcloud` CLI, `home-manager generations`, direct calls to
    `api.hetzner.cloud/v1/{servers,pricing,billing,invoices,actions}` using the deployed
    `/run/secrets/hcloud_token`
- **Artifacts**: This report
- **Standards**: report-format.md, status-markers.md
- **Landing Target**: A plan for task 153 creating one new home-manager service module
  (`modules/home/services/hetzner-watchdog.nix`) plus a short addendum to `docs/hetzner.md`
  documenting the watchdog; no other repository is touched.

## Executive Summary

- The previously "unconfirmed clause" is now confirmed live: `hcloud` is on `PATH`
  (`/home/benjamin/.nix-profile/bin/hcloud`, current home-manager generation 309) and
  authenticates successfully against `api.hetzner.cloud` using `/run/secrets/hcloud_token`
  (mode `0400`, owner `benjamin`, readable). One discrepancy worth flagging: the deployed binary
  reports `hcloud version` `1.64.1-dev`, not the `1.70.0` recorded as already-landed in the task
  description — not blocking, but the figure should not be repeated as fact without re-pinning.
- Live-queried `GET /v1/pricing` on 2026-12-09 confirms `currency: "USD"`, `vat_rate:
  "0.000000"` as the task description states, and that `GET /v1/billing` and `GET /v1/invoices`
  both return `404` — there is no billing/spend endpoint, independently reverified, not merely
  carried forward.
- A real, cheap test server was created and deleted live during this research pass (`cpx02`,
  1 vCPU/1 GB, $0.012/hr gross at `fsn1`; up for under two minutes, cost effectively $0.0004).
  This confirms the exact JSON shape the watchdog will parse: every server carries a native
  `created` field (ISO 8601 UTC) and an empty, settable `labels` map — no coordination with
  whatever creates servers is required for the core mechanism to work.
- Decided "outlived" = `now - server.created >= max_age_hours`, a home-manager-configurable
  option (recommended default 12 hours), with an optional `labels.max-age-hours` per-server
  override that degrades gracefully to the default when absent (nothing in scope sets it). A
  bare run-identifier label was considered and rejected as load-bearing: Hetzner's API records
  no notion of "which script created this," so detection cannot depend on a label nothing in
  scope is obligated to set.
- The watchdog reports only; it does not delete. This follows the task's own instruction and is
  not revisited here — the asymmetry (a missed notification is recoverable, an accidental
  delete of an intentionally long-running server is not) argues against automating deletion.
- Found a closer, more applicable local precedent than the two named in the dispatch:
  `sf1-hub-ben-guard-watch` in `modules/home/services/sf1-hub-ben.nix` is an existing
  notify-only, `--user` timer unit using exactly the `notify-send -u critical -t 0` /
  `DBUS_SESSION_BUS_ADDRESS`-gated / per-item dedup-state-file shape this watchdog needs — a
  better template than `cache-cleanup.nix` or `claude-session-reaper.nix` for the "report
  loudly" requirement specifically (those two never notify at all).

## Context & Scope

In scope: a `systemd.user` timer-driven service in `modules/home/services/` that lists the
account's servers via `hcloud`/the Hetzner API, computes each server's age from its native
`created` timestamp, and loudly reports (notification + journal + a durable state file) any
server that has outlived a configurable threshold — surviving both failure modes the task names
(not-yet-provisioned secret, unreadable secret) without either masquerading as success, and
surviving a third failure mode this research adds: the API call itself failing.

Out of scope (per the task description, confirmed unchanged by this pass): the rented machine's
own system configuration; the offload transport/scripts/cost model that create servers
elsewhere (a different repository); which provider to use; and deleting a server automatically.

## Findings

### `hcloud` on PATH — the one unconfirmed clause, now confirmed

```
$ which hcloud
/home/benjamin/.nix-profile/bin/hcloud
$ hcloud version
hcloud 1.64.1-dev
$ home-manager generations | head -1
2026-12-09 10:45 : id 309 -> ... (current)
```

`hcloud` is present, current, and able to read `/run/secrets/hcloud_token` (`-r--------`, owner
`benjamin`, 64 bytes). `hcloud server list -o json` returned `[]` before any test server existed
— confirming authentication succeeds end-to-end, not merely that the binary runs.

### Live API verification superseding carried-forward figures

Directly queried, 2026-12-09, with the deployed token:

| Endpoint | Result |
|---|---|
| `GET /v1/pricing` | `currency: "USD"`, `vat_rate: "0.000000"` (matches the task description's corrected ground) |
| `GET /v1/billing` | `404` |
| `GET /v1/invoices` | `404` |
| `GET /v1/actions` | `410` (Gone — a deprecated endpoint, not load-bearing here, noted only in case it resurfaces in a later search) |

No billing/spend endpoint exists. The watchdog's own report remains the only automated signal
that a machine is still costing money, exactly as the task description frames it — this is now
independently reverified rather than merely carried forward from a same-day composition.

### Live-tested server lifecycle and schema

The account's purchasable catalog no longer includes the generic `cx*` naming the task
description used as a size example (`cx22`/`cx23` prices still appear in `GET /v1/pricing`'s
legacy entries, but `hcloud server create --type cx22` fails with `Server Type not found`, and
`cpx11` similarly fails with "unavailable in fsn1 and can no longer be ordered"). The cheapest
currently-orderable shared-vCPU type at `fsn1` is `cpx02` (1 vCPU / 1 GB, $0.012/hr gross,
$0.0096/hr at `hel1`). A real `cpx02` server was created, inspected, and deleted during this
research pass:

```json
{
  "id": 179792943,
  "name": "research-test-153",
  "status": "running",
  "created": "2026-12-09T19:00:47Z",
  "labels": {},
  "server_type": { "name": "cpx02", ... }
}
```

Confirmed directly (not from documentation): every server object carries a native `created`
field (ISO 8601, UTC, always present — not something the watchdog or any creator script needs
to set) and a `labels` map (empty by default, settable, available for an optional per-server
override). The server was deleted roughly ninety seconds after creation; `hcloud server list`
immediately returned `[]` again. Total cost: a fraction of a cent, within the task's "not an
expensive one" constraint.

### What "outlived" means — the decision this task asks to be written down

**Decision: age-based, using the server's own `created` timestamp, against a configurable
threshold.**

- `age = now - server.created` (both are directly comparable ISO 8601/UTC values; no clock
  skew concern since both come from the same API response).
- `outlived = age >= max_age_hours`, where `max_age_hours` is a home-manager module option.
  Recommended default: **12 hours** — long enough to cover a long-running build or batch job
  without false-positiving on ordinary same-day use, short enough that "forgotten overnight" is
  caught before a second day of billing accrues.
- Optional per-server override: if `labels["max-age-hours"]` is present and parses as a number,
  it overrides the default for that server only. This is a forward-compatible hook, not a
  requirement — nothing in this task's scope sets it (the creator script lives in a different
  repository, explicitly out of scope here), so the mechanism must work correctly when every
  server has `labels: {}}`, which is the common case today.
- A bare run-identifier label (e.g., "which orchestrate session created this") was considered
  and **rejected as load-bearing**, for the same reason: Hetzner's API has no native notion of
  provenance, so the only way a label would exist is if the out-of-scope creator script set it,
  and the watchdog cannot assume that. If the creator script later starts setting a run-id
  label, it is harmless to display in the notification body (for diagnostics) but it must never
  be a precondition for detecting an outlived server — age from `created` is.

### Report, don't delete — not revisited

The task explicitly permits arguing for deletion but asks that any such argument be recorded.
No such argument is made here. The asymmetry is strong: a dismissed/missed notification costs at
most a known, bounded amount of money and is itself visible in the next report; an automated
delete acting on a false positive (a legitimately long-running server, or a mis-set override)
destroys data irreversibly. `docs/hetzner.md` already documents the manual
snapshot-then-delete procedure as the human-performed remedy; the watchdog's job ends at making
that remedy impossible to overlook.

### The two named failure modes, plus one this research adds

The task names two mechanical constraints, both already solved once in this codebase by
`modules/home/services/zotero-env.nix`:

1. **Not-yet-provisioned secret** (`/run/secrets/hcloud_token` does not exist yet, e.g. between
   a fresh host bootstrap and the first `nixos-rebuild switch`): handled by
   `ConditionPathExists = "/run/secrets/hcloud_token"` on the service unit. systemd re-evaluates
   `ConditionPathExists` on every start attempt and reports `condition failed` without entering
   an active state — the unit never latches a false success here, and recovers on its own once
   the secret appears.
2. **Secret exists but is unreadable** (wrong owner/mode — a genuine misconfiguration): the
   script must `exit 1` rather than logging and returning 0. A swallowed failure here is
   invisible in exactly the way `zotero-env.nix`'s header documents happening in production
   (observed "succeeding" at 09:32 against a secret that did not exist until 13:56) — the fix is
   the same non-zero-exit discipline, not `RemainAfterExit` (this unit does not need
   `RemainAfterExit = true` at all: unlike `zotero-env.nix`, which propagates a value into the
   systemd `--user` environment and must therefore hold a persistent terminal state, this
   watchdog's job is a stateless, repeatable check — each timer tick is a fresh, independent
   `oneshot` run with nothing to "remain" between ticks, so there is no `active (exited)` state
   for a swallowed failure to hide behind in the first place).
3. **The watchdog's own API call fails** (expired/revoked token, network outage, Hetzner API
   outage) — not named in the task description, but the single most dangerous failure mode for
   a unit whose entire purpose is "notice unexpected spend": if a failed check is reported
   identically to "nothing outlived," the operator is lulled into false confidence by a silently
   broken watchdog. Unlike the pure notify-only precedents below (`claude-session-reaper.nix`,
   `sf1-hub-ben-guard-watch`, which always exit 0 because their failure mode is merely "nothing
   happens"), this unit must treat "the check itself could not run" as a real, surfaced failure:
   notify critically *and* exit non-zero, deliberately accepting a `systemctl --user status`
   "failed" state as the visible symptom — the same rationale `zotero-env.nix` applies to an
   unreadable secret, extended to a broken check rather than a broken precondition.

### The right local precedent for "report loudly" — not the two named in the dispatch

The task description points at `claude-session-reaper.nix` and `screen-blank-watchdog.nix` as
pattern sources; both are `oneshot` + `systemd.user.timers` shape precedents, but neither one
ever surfaces anything to the operator (they act silently). The closest existing precedent for
"report, and make sure a human actually sees it" is the already-built
`sf1-hub-ben-guard-watch` unit inside `modules/home/services/sf1-hub-ben.nix`
(lines ~294-390), which already solves every piece of this watchdog's reporting problem:

- `${pkgs.libnotify}/bin/notify-send -a <app> -u critical -t 0 "<title>" "<body>"` — `-t 0`
  means the notification does not auto-expire, which matters exactly as much here as it does
  for a stuck guard marker.
- Gated on `[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]` before attempting `notify-send` at all, with
  a logged fallback (`echo ... skipping notification, no DBus session`) when no graphical
  session bus is present — this unit will sometimes run headless (SSH-only session, no GNOME
  logged in), and `notify-send` would otherwise fail silently.
- A per-item dedup state file (there: per-checkout-and-marker `mtime`; here: naturally, per
  server id) so the same condition is not re-announced on every tick, while still being able to
  re-fire for a genuinely new occurrence.
- Explicit comment recording *why* `notify-send --wait` is avoided: it would hold the oneshot
  unit active indefinitely and block later timer activations — directly relevant if the Hetzner
  watchdog's design is ever tempted to add a one-click "delete this" action via `--wait`.

One deliberate difference from that precedent, beyond the always-exit-0 point already covered:
`sf1-hub-ben-guard-watch`'s dedup is "notify once per marker mtime change, no reminder." For a
unit whose job is bounding financial exposure, a single easily-dismissed notification that never
repeats is a weaker guarantee than the task's "loudly" calls for. Recommend: re-notify on a
fixed reminder interval (e.g., every 6 hours) for as long as a given server id remains outlived,
tracked via a per-server-id "last notified at" state file (pruned when the server disappears
from the live list — which is also how the DONE WHEN criterion "reporting nothing once deleted"
is satisfied structurally, not as a special case).

### Reporting destination — recommend three redundant channels, not one

Given that this report is "the only automated signal," a single channel (a desktop popup that
can be accidentally dismissed, or a journal entry nobody tails) is not enough on its own:

1. `notify-send -u critical -t 0`, as above — the one a human is most likely to see live.
2. `echo` to stdout, which lands in `journalctl --user -u hetzner-watchdog` — the always-present
   audit trail, visible even in a headless window, and not dependent on a graphical session.
3. A durable state file (e.g. `${config.xdg.stateHome}/hetzner-watchdog/outlived.json`) listing
   every currently-outlived server id, name, age, and estimated accrued cost, rewritten on every
   run regardless of dedup — so a future `/recap`-style command, or a human running
   `cat` on it directly, has a single current-truth file to check without parsing the journal or
   depending on having seen a still-visible notification.

## Decisions

- "Outlived" is decided as **age from the server's native `created` timestamp, against a
  configurable `max_age_hours` option (default 12), with an optional per-server
  `labels.max-age-hours` override that is never load-bearing**. No run-identifier label is
  required or relied upon.
- The watchdog **reports only; it never deletes**. No argument for automated deletion is made.
- The service unit uses `ConditionPathExists` for the not-yet-provisioned secret and a
  non-zero exit for an unreadable secret, following `zotero-env.nix`; **no `RemainAfterExit`**
  is used, because this unit is stateless per tick (reasoned above), unlike `zotero-env.nix`'s
  environment-propagation problem.
- A **third failure mode** — the watchdog's own API/auth call failing — is added beyond the two
  the task names, and is treated as a real, surfaced failure (notify + non-zero exit), not a
  silent no-op, because this unit's entire value is in not silently going dark.
- Reporting uses **three channels** (critical desktop notification, journal log, durable state
  file), modeled primarily on `sf1-hub-ben-guard-watch`'s notify-send/DBus-gating/dedup shape
  rather than on `claude-session-reaper.nix`/`screen-blank-watchdog.nix`, which never notify.
- The implementation calls the `hcloud` CLI (already a declared, confirmed-on-PATH package)
  rather than raw `curl`, matching how the token is already consumed elsewhere in this repo.

## Recommendations

1. Plan and implement `modules/home/services/hetzner-watchdog.nix`: a `systemd.user.services` +
   `systemd.user.timers` pair, `oneshot`, no `RemainAfterExit`, `ConditionPathExists =
   "/run/secrets/hcloud_token"`, interval recommendation `OnCalendar = "*:0/15"` with a short
   `RandomizedDelaySec` (mirroring `mail-sync-timer.nix`'s cadence choice — frequent enough that
   an hourly-billed resource is caught well within an hour, infrequent enough to cost nothing
   meaningful in API calls).
2. Script shape: export `HCLOUD_TOKEN` from `/run/secrets/hcloud_token` directly inside the
   script (this unit does not need `zotero-env.nix`'s `systemctl --user set-environment`
   propagation pattern, since it is the sole consumer of the token here); call
   `hcloud server list -o json`; parse with `${pkgs.jq}/bin/jq`; compute age per server against
   `max_age_hours` (module option, default 12, overridable via `labels."max-age-hours"`).
3. On finding outlived servers: write/update the durable state file; notify critically via
   `notify-send -u critical -t 0`, gated on `DBUS_SESSION_BUS_ADDRESS`, deduped per server id
   with a ~6-hour re-notify reminder interval; log via `echo` regardless.
4. On an `hcloud`/API call failure itself (nonzero exit from the CLI, or unparseable JSON):
   notify critically with a distinct message ("Hetzner watchdog check failed — spend is
   unmonitored") and exit non-zero, rather than treating it as "nothing outlived."
5. Add a short section to `docs/hetzner.md` documenting the watchdog: what "outlived" means,
   the default threshold, where the state file lives, and that it is report-only — place it
   next to the existing "Stray-Server Check" section, which this watchdog supersedes as the
   automated version of that same manual `hcloud server list` check.
6. Verify end-to-end exactly as done in this research pass: create one real `cpx02` (or
   similarly cheap) test server with `created` deliberately old enough to cross a lowered test
   threshold (or lower `max_age_hours` to a small value for the test), confirm the watchdog
   reports it on the next tick (or a manual `systemctl --user start hetzner-watchdog.service`),
   delete the server, confirm the next run reports nothing and the state file is pruned.
7. Re-run `hcloud version` after the next `home-manager switch` and record the actual deployed
   version in `docs/hetzner.md` rather than repeating the `1.70.0` figure, which did not match
   what this host reports (`1.64.1-dev`).

## Risks & Mitigations

- **Risk**: `notify-send` is silently ineffective in a headless/no-GUI session, and the operator
  never sees anything. **Mitigation**: the journal log and durable state file are unconditional
  and do not depend on a graphical session; recommend the implementation phase also consider
  whether this host is ever headless for extended periods and, if so, whether a lower-friction
  channel (e.g., the existing `mcp__sapience__sapience_remember`/notes path, or a mail-send
  mechanism already used elsewhere in this repo) should be a fourth channel. Left as an
  implementation-phase judgment call, not decided here, since it was not asked for explicitly.
- **Risk**: a default `max_age_hours` of 12 is a guess, not a measured usage pattern.
  **Mitigation**: make it a home-manager option so it is a one-line change, not a rebuild of the
  module, if the real usage pattern (checked after a few weeks of actual rented-machine use)
  argues for a different default.
- **Risk**: relying solely on `labels` for an override means a creator script that sets a
  differently-named label (e.g. `ttl_hours` vs `max-age-hours`) silently does nothing.
  **Mitigation**: this is already addressed by treating the override as non-load-bearing;
  document the exact label key expected in `docs/hetzner.md` so a future update to the
  (out-of-scope) creator script has one place to check.

## Appendix

- Hetzner Cloud API endpoints exercised live, 2026-12-09: `GET /v1/servers`, `GET /v1/pricing`,
  `GET /v1/billing` (404), `GET /v1/invoices` (404), `GET /v1/actions` (410);
  `POST /v1/servers` and `DELETE /v1/servers/{id}` via `hcloud server create`/`hcloud server
  delete`, test server id `179792943`, type `cpx02`, location `fsn1`, lifetime under two
  minutes.
- Server-type catalog as of 2026-12-09 (`hcloud server-type list -o json`): `cpx02`, `cpx11`,
  `cpx12`, `cpx21`, `cpx22`, `cpx31`, `cpx32`, `cpx41`, `cpx42`, `cpx51`, `cpx52`, `cpx62`,
  `cax11`, `cax21`, `cax31`, `cax41`, `ccx13`, `ccx23`, `ccx33`, `ccx43`, `ccx53`, `ccx63`,
  `cx23`, `cx33`, `cx43`, `cx53` — note `cx22` (used as the task description's size example) is
  priced in `GET /v1/pricing` but no longer orderable via `hcloud server create`.
- Local files read: `modules/home/packages/dev-tools.nix:24-30`,
  `modules/system/secrets.nix:35-47`, `modules/system/shell.nix:22-54`, `docs/hetzner.md`
  (full), `modules/home/services/zotero-env.nix` (full), `modules/home/services/cache-cleanup.nix`
  (full), `modules/home/services/claude-session-reaper.nix` (full),
  `modules/home/services/mail-sync-timer.nix` (full),
  `modules/home/services/sf1-hub-ben.nix:280-396`, `modules/home/memory/monitor.nix:70-83`,
  `modules/system/power.nix:19-31`.
