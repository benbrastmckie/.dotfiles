# Notices a rented Hetzner Cloud server that has outlived its run and reports it loudly, on a
# 15-minute `systemd.user` timer. "Outlived" means age from the server's own `created`
# timestamp (an ISO 8601 UTC field every server object carries natively) against a threshold,
# default 12 hours: `outlived = (now - server.created) >= max_age_hours`. The default is
# overridable at runtime, without a rebuild, via `HETZNER_WATCHDOG_MAX_AGE_HOURS`; an optional
# per-server override is read from `labels."max-age-hours"` when present and numeric, and is
# never load-bearing today because nothing in this repository's scope sets that label.
#
# This unit reports; it never deletes. A missed notification costs a bounded, known amount of
# money and is re-reported on the next tick; an automated delete acting on a false positive
# destroys data irreversibly. `docs/hetzner.md` documents the human remedy
# (`hcloud server create-image --type snapshot ... && hcloud server delete ...`); this watchdog's
# job ends at making that remedy impossible to overlook.
#
# Reads /run/secrets/hcloud_token itself: `HCLOUD_TOKEN` is exported from `interactiveShellInit`
# in modules/system/shell.nix, which reaches interactive login shells only -- a systemd `--user`
# unit does not inherit it. See modules/home/services/zotero-env.nix for the sibling pattern
# (there, the secret is propagated via `systemctl --user set-environment` instead, because that
# unit's job is to populate the environment for *other* units; this unit only needs the token
# for itself, so it reads the file directly).
#
# No RemainAfterExit: unlike zotero-env.nix, which must hold a persistent terminal state because
# it propagates a value into the systemd --user environment, this unit is stateless per tick --
# each timer activation is an independent check with nothing to remain between ticks. Omitting
# RemainAfterExit removes the `active (exited)` state that zotero-env.nix's own header records
# as a latch hazard (a oneshot whose skip path exits 0 is recorded as a permanent success,
# indistinguishable from a real one); that hazard needs RemainAfterExit to exist at all, so it is
# designed out here rather than guarded against.
#
# Three failure modes, three distinguishable outcomes -- none can masquerade as "nothing is
# running":
#   1. Secret not yet provisioned: `ConditionPathExists` on /run/secrets/hcloud_token, which
#      systemd re-evaluates on every start. Reported as `condition failed`; the unit never enters
#      an active state and recovers on its own once the secret appears.
#   2. Secret present but unreadable (wrong owner/mode): a genuine misconfiguration. Logged to
#      stderr naming the expected owner/mode, a deduped critical notification fires ("spend is
#      unmonitored"), and the script exits 1 -- a real unit failure.
#   3. The check itself failed (`hcloud` non-zero, or output `jq -e .` rejects): the most
#      dangerous mode for a unit whose purpose is noticing spend. A deduped critical notification
#      fires with a distinct journal message, and the script exits 1.
# Modes 2 and 3 share one notification dedup file (`notified/_check_failed`) -- both mean "the
# check could not run" -- but keep separate journal messages, because the operator action differs
# (fix owner/mode vs. rotate the token) even though the consequence does not. Finding an outlived
# server is NOT a failure: it exits 0, carried by the notification, the journal line, and the
# state file, so `systemctl --user status hetzner-watchdog` can distinguish "working and found
# something" from "broken".
#
# Notification shape modeled on modules/home/services/sf1-hub-ben.nix's
# `sf1-hub-ben-guard-watch`: gated on `DBUS_SESSION_BUS_ADDRESS` being set (logging an explicit
# skip line otherwise, since this unit is not tied to graphical-session.target and is expected to
# run usefully in a headless session via the journal line and the state file alone), using
# `notify-send -u critical -t 0` and never `--wait` (which would hold this oneshot active
# indefinitely and block later timer activations).
{ config, pkgs, ... }:
let
  # Default age threshold, in hours, before a running server is reported as outlived.
  # Overridable at runtime via HETZNER_WATCHDOG_MAX_AGE_HOURS, with no rebuild required.
  defaultMaxAgeHours = 12;

  # Re-notify interval, in seconds, for both the per-server outlived notification and the
  # shared check-failed notification: a stray server left running for days should not re-spam
  # on every 15-minute tick.
  renotifySeconds = 6 * 3600;

  script = pkgs.writeShellScript "hetzner-watchdog" ''
    set -u

    stateDir="${config.xdg.stateHome}/hetzner-watchdog"
    notifiedDir="$stateDir/notified"
    outlivedFile="$stateDir/outlived.json"
    checkFailedDedupFile="$notifiedDir/_check_failed"
    secretFile="/run/secrets/hcloud_token"

    ${pkgs.coreutils}/bin/mkdir -p "$notifiedDir" 2>/dev/null || true

    max_age_hours="''${HETZNER_WATCHDOG_MAX_AGE_HOURS:-${toString defaultMaxAgeHours}}"
    now_epoch=$(${pkgs.coreutils}/bin/date +%s)
    renotify_seconds=${toString renotifySeconds}

    # Sends a critical, non-expiring notification at most once per $renotify_seconds per dedup
    # file, and gates on a reachable DBus session bus. Writes the dedup file whether or not the
    # notification reached a bus, so an unreachable bus does not re-raise on every tick.
    notify_once() {
      local dedupFile title body last_notified should_notify elapsed
      dedupFile="$1"
      title="$2"
      body="$3"

      last_notified=""
      if [ -r "$dedupFile" ]; then
        last_notified=$(${pkgs.coreutils}/bin/cat "$dedupFile" 2>/dev/null) || last_notified=""
      fi
      case "$last_notified" in
        *[!0-9]*|"") last_notified="" ;;
      esac

      should_notify=1
      if [ -n "$last_notified" ]; then
        elapsed=$(( now_epoch - last_notified ))
        if [ "$elapsed" -lt 0 ]; then
          elapsed=0
        fi
        if [ "$elapsed" -lt "$renotify_seconds" ]; then
          should_notify=0
        fi
      fi

      if [ "$should_notify" -eq 1 ]; then
        echo "$now_epoch" > "$dedupFile" 2>/dev/null || true
        if [ -n "''${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
          ${pkgs.libnotify}/bin/notify-send -a hetzner-watchdog -u critical -t 0 "$title" "$body" 2>/dev/null || true
        else
          echo "hetzner-watchdog: no DBus session bus, skipping notification ($title)" >&2
        fi
      fi
    }

    # --- Failure mode 2: secret present (ConditionPathExists passed) but unreadable. ---
    if [ ! -r "$secretFile" ]; then
      echo "hetzner-watchdog: $secretFile exists but is not readable (check owner/mode; expected 0400 benjamin) -- spend is unmonitored" >&2
      notify_once "$checkFailedDedupFile" "hetzner-watchdog: spend is unmonitored" \
        "/run/secrets/hcloud_token exists but is not readable (expected 0400 benjamin). Check cannot run."
      exit 1
    fi

    token=$(${pkgs.coreutils}/bin/cat "$secretFile" 2>/dev/null) || token=""
    if [ -z "$token" ]; then
      echo "hetzner-watchdog: $secretFile read as empty -- spend is unmonitored" >&2
      notify_once "$checkFailedDedupFile" "hetzner-watchdog: spend is unmonitored" \
        "/run/secrets/hcloud_token read as empty. Check cannot run."
      exit 1
    fi
    export HCLOUD_TOKEN="$token"

    # --- Failure mode 3: the check itself failed (hcloud non-zero, or unparseable JSON). ---
    servers=$(${pkgs.hcloud}/bin/hcloud server list -o json 2>/dev/null)
    hcloud_exit=$?
    if [ "$hcloud_exit" -ne 0 ] || ! printf '%s' "$servers" | ${pkgs.jq}/bin/jq -e . >/dev/null 2>&1; then
      echo "hetzner-watchdog: hcloud server list failed (exit $hcloud_exit) or returned unparseable JSON -- spend is unmonitored" >&2
      notify_once "$checkFailedDedupFile" "hetzner-watchdog: spend is unmonitored" \
        "hcloud server list failed or returned unparseable JSON (exit $hcloud_exit). Check cannot run."
      exit 1
    fi

    # --- Happy path: the check ran. Compute per-server age/threshold/outlived state. ---
    server_count=$(printf '%s' "$servers" | ${pkgs.jq}/bin/jq 'length')
    outlived_objs=()

    i=0
    while [ "$i" -lt "$server_count" ]; do
      entry=$(printf '%s' "$servers" | ${pkgs.jq}/bin/jq -c ".[$i]")
      i=$(( i + 1 ))

      id=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r '.id')
      name=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r '.name')
      server_type=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r '.server_type.name // ""')
      created=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r '.created // ""')
      # Measured live (2026-12-09, hcloud 1.64.1-dev): `hcloud server list -o json` returns a
      # top-level `location` field and a null `datacenter`, not the nested `datacenter.location`
      # shape documented elsewhere -- read the field this CLI actually emits.
      location=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r '.location.name // ""')
      label_override=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r '(.labels["max-age-hours"] // "") | tostring')

      [ -n "$created" ] || continue
      created_epoch=$(${pkgs.coreutils}/bin/date -d "$created" +%s 2>/dev/null) || created_epoch=""
      [ -n "$created_epoch" ] || continue

      age_seconds=$(( now_epoch - created_epoch ))
      [ "$age_seconds" -ge 0 ] || age_seconds=0

      threshold_hours="$max_age_hours"
      case "$label_override" in
        *[!0-9.]*|"") : ;;
        *) threshold_hours="$label_override" ;;
      esac

      age_hours=$(${pkgs.jq}/bin/jq -n --argjson s "$age_seconds" '$s / 3600')
      is_outlived=$(${pkgs.jq}/bin/jq -n --argjson age_s "$age_seconds" --argjson thr_h "$threshold_hours" '$age_s >= ($thr_h * 3600)')

      if [ "$is_outlived" = "true" ]; then
        hourly_gross=$(printf '%s' "$entry" | ${pkgs.jq}/bin/jq -r --arg loc "$location" \
          '[(.server_type.prices // [])[] | select(.location == $loc) | .price_hourly.gross] | first // ""')

        if [ -n "$hourly_gross" ]; then
          obj=$(${pkgs.jq}/bin/jq -nc \
            --arg id "$id" --arg name "$name" --arg server_type "$server_type" \
            --arg created "$created" --argjson age_hours "$age_hours" --arg hourly_gross "$hourly_gross" \
            '{id: ($id | tonumber), name: $name, server_type: $server_type, created: $created, age_hours: $age_hours, estimated_cost_usd: (($hourly_gross | tonumber) * $age_hours)}')
        else
          obj=$(${pkgs.jq}/bin/jq -nc \
            --arg id "$id" --arg name "$name" --arg server_type "$server_type" \
            --arg created "$created" --argjson age_hours "$age_hours" \
            '{id: ($id | tonumber), name: $name, server_type: $server_type, created: $created, age_hours: $age_hours}')
        fi
        outlived_objs+=("$obj")

        remedy="hcloud server create-image --type snapshot --description '$name stray' $name && hcloud server delete $name"
        notify_once "$notifiedDir/$id" "hetzner-watchdog: $name has outlived its run" \
          "Server $name (id $id), age $age_hours h, threshold $threshold_hours h.

    $remedy"
      fi
    done

    # Prune any per-server dedup file whose id is absent from the live list -- this is what
    # satisfies "reports nothing once deleted" for the dedup store, matching outlived.json.
    # Checked against the live server array itself (an exact id match), not a substring test
    # against a flat id list, so one id can never be mistaken for a substring of another.
    for f in "$notifiedDir"/*; do
      [ -e "$f" ] || continue
      base=$(${pkgs.coreutils}/bin/basename "$f")
      [ "$base" = "_check_failed" ] && continue
      if ! printf '%s' "$servers" | ${pkgs.jq}/bin/jq -e --arg id "$base" 'any(.[]; (.id | tostring) == $id)' >/dev/null 2>&1; then
        ${pkgs.coreutils}/bin/rm -f "$f"
      fi
    done

    checked_at=$(${pkgs.coreutils}/bin/date -u +%Y-%m-%dT%H:%M:%SZ)
    if [ "''${#outlived_objs[@]}" -gt 0 ]; then
      outlived_json=$(printf '%s\n' "''${outlived_objs[@]}" | ${pkgs.jq}/bin/jq -s '.')
    else
      outlived_json="[]"
    fi

    ${pkgs.jq}/bin/jq -n --arg checked_at "$checked_at" --argjson outlived "$outlived_json" \
      '{checked_at: $checked_at, outlived: $outlived}' > "$outlivedFile" 2>/dev/null || true

    exit 0
  '';
in
{
  systemd.user.services.hetzner-watchdog = {
    Unit = {
      Description = "Report any Hetzner Cloud server that has outlived its run (notify-only, never deletes)";
      # Re-evaluated on every start; keeps the not-yet-provisioned case out of the active state
      # entirely rather than latching it as a false success. See the header comment above.
      ConditionPathExists = "/run/secrets/hcloud_token";
    };
    Service = {
      Type = "oneshot";
      # Deliberately no RemainAfterExit -- see the header comment's "No RemainAfterExit" note.
      ExecStart = "${script}";
    };
  };

  systemd.user.timers.hetzner-watchdog = {
    Unit = {
      Description = "15-minute timer for the Hetzner stray-server watchdog";
      # Note: no `Requires = [ "hetzner-watchdog.service" ]` here. Requires= stop-propagates, so
      # `systemctl --user stop hetzner-watchdog.service` would also deactivate this timer and
      # silently end the schedule.
    };
    Timer = {
      OnCalendar = "*:0/15";
      Persistent = true;
      RandomizedDelaySec = 120;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };
}
