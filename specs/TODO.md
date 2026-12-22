---
next_project_number: 159
---

# TODO

## Task Order

*Updated 2026-12-22. Generated from state.json dependency graph.*

**Dependency Waves**:
| Wave | Tasks | Blocked by | Topics |
|------|-------|------------|--------|
| 1 | 15,19,23,41,42,43,46,67,68,124,125,126,148,156,157,158 | -- | nixos-config, nix-infrastructure, services, ... |
| 2 | 117,133 | 124,126 | nixos-config |
| 3 | 77 | 117 | desktop |
| 4 | 120,155 | 77 | nix-infrastructure, desktop |
| 5 | 78 | 120 | desktop |

**Grouped by Topic** (indented = depends on parent):

### Nixos Config

124 [PARTIAL] — Fix the battery-backstop wake-mark resume hook, which has...
  └─ 117 [PARTIAL] — Configure laptop lid-close to blank screen but not sleep...
125 [PARTIAL] — Contain every Claude Code session in its own systemd user...
126 [NOT STARTED] — Run the flake formatter over the whole tree and commit the...
  └─ 133 [NOT STARTED] — Conduct systematic research, both locally (audit current...

### Nix Infrastructure

67 [NOT STARTED] — Migrate R environment back to stable nixpkgs once nixos-26.05...
68 [NOT STARTED] — The iso and usb-installer nixosConfigurations fail to build...
155 [NOT STARTED] — Give mkHost a headless host profile so a non-desktop host...

### Services

19 [RESEARCHED] — install\_setup\_mcp\_servers\_web\_development
23 [PLANNED] — install\_simple\_webcam\_recording\_software
43 [RESEARCHED] — install\_forgejo\_self\_hosted\_git
46 [RESEARCHED] — Investigate and fix Gmail OAuth2 token expiry - tokens keep...

### Desktop

77 [NOT STARTED] — Verify and reconcile background-service behavior in the...
  └─ 120 [NOT STARTED] — Give the niri session AC/battery-conditional idle suspend...
    └─ 78 [NOT STARTED] — Rewrite docs/niri.md to match the actual, settled...

### Maintenance

15 [RESEARCHED] — configure\_timezone\_location\_based

### Packaging

41 [BLOCKED] — reenable\_pdf2docx\_nixpkgs\_fix
42 [BLOCKED] — reenable\_jupytext\_nixpkgs\_fix

### Agent System

156 [NOT STARTED] — Backfill the missing task\_type field on the active\_projects...

### Sapience

148 [HOLD] — Bring this machine's Sapience client up to the repo-link...
158 [NOT STARTED] — Make sapience-dev open the real hosted account instead of the...

### Email

157 [NOT STARTED] — Relocate the ~/Mail maildir tree to the /storage partition...

## Tasks

### 158. Sapience dev real hosted account
- **Status**: [NOT STARTED]
- **Task Type**: nix
- **Topic**: sapience
- **Dependencies**: None

**Description**: Make sapience-dev open the real hosted account instead of the empty fixture brain. packages/sapience-dev.nix already passes DEV_UPSTREAM=https://app.spnc.ai through to the app's scripts/dev.sh for real-brain mode, which forwards /v1/* to the hosted brain, but on that path the wrapper deliberately skips its healthz poller and prints the fixture-riva token, which does not open a real brain -- so the URL is left for the operator to assemble by hand and the launcher lands on an empty account. Wire the hosted-account path end to end: resolve the real brain token (the sops-nix secret /run/secrets/sapience_token, already declared owner-readable in modules/system/secrets.nix and consumed by programs.sapience.tokenFile) at run time into the one launch process, the same in-memory read the wrapper already performs for /run/secrets/anthropic_api_key so the token reaches neither the Nix store, argv, nor shell history; restore or replace the readiness probe for the upstream path so the browser is not opened before the forwarding server answers, keeping the existing guard that refuses to open onto a DIFFERENT server's healthz; and assemble and open the authenticated URL automatically. Keep the local-fixture path exactly as it is and default to it -- the hosted path must be opt-in, since it points a development build at live account data -- and confirm whether scripts/dev.sh's upstream forwarding needs the token supplied to the server as well as in the opened URL, since the wrapper's own comment says the shim is unused on this path. Landing target: packages/sapience-dev.nix in this repository; verify with nix flake check and one real launch on each path

---

### 157. Relocate mail to storage per account
- **Status**: [NOT STARTED]
- **Task Type**: nix
- **Topic**: email
- **Dependencies**: None

**Description**: Relocate the ~/Mail maildir tree to the /storage partition via a bind-mount and restructure the mail configuration so each account is stored and indexed separately while remaining fully available to both the aerc and nvim/himalaya integrations. Edit the home-manager source under modules/home/email/ (mbsync.nix, notmuch.nix, aerc.nix, mail-sync.nix, protonmail.nix, the four agent-tools/*.nix) and modules/home/misc.nix, plus the fileSystems block in hosts/hamsa/default.nix; the generated ~/.mbsyncrc, ~/.notmuch-config, ~/.config/aerc/accounts.conf and ~/.config/himalaya/config.toml are home-manager outputs and must not be hand-edited. Follow the established bind-mount precedent already in hosts/hamsa/default.nix (device under /storage, fsType "none", options ["bind" "nofail"], depends ["/storage"]) rather than a symlink, matching the existing protonmail/voxcpm/whisper/ollama entries. Current state to preserve or deliberately change: the two maildir trees ~/Mail/Gmail and ~/Mail/Logos are already physically separate, but notmuch indexes both from a single database rooted at ~/Mail and both aerc accounts point at that one notmuch://~/Mail source, separated only by per-account query-map files and folders-exclude patterns, whereas himalaya already addresses per-account maildir roots directly; decide and implement whether per-account notmuch databases or a single shared database with stricter per-account scoping better serves aerc and nvim, and justify the choice. Account for the facts that /storage is a different filesystem so the 27G move is a copy-and-verify rather than a rename, that notmuch stores absolute maildir paths so the 2.6G existing index is invalidated by the move and must be rebuilt or reindexed, that the mail-sync-timer.nix user timer fires every 15 minutes and must be stopped for the duration, and that mbsync channels carry Expunge Both so any local path or state mishandling can propagate deletions upstream to the mail providers. Preserve the ~/Mail/Gmail/.All_Mail folder: a Message-ID comparison measured 36975 of its 65652 messages existing in no other local folder, so it is not a redundant duplicate of the other folders. Verify with nix flake check, a dry-run mbsync reconcile per account, a notmuch count matching the pre-move message total, and confirmation that both aerc accounts and the nvim himalaya picker open every account's INBOX, Sent and archive folders after the switch.

---

### 156. Backfill missing task type fields
- **Status**: [NOT STARTED]
- **Task Type**: meta
- **Topic**: agent-system
- **Dependencies**: None

**Description**: Backfill the missing task_type field on the active_projects entries in specs/state.json that have none, so dependency-aware dispatch can route them. The orchestration batch gate (gate 10) reports project_number 46, 43, 42, 41, 23, 19 and 15 with a missing or empty task_type; an entry with no task_type falls through routing to the general default rather than its real domain agent. Landing target: specs/state.json, each of those entries carrying a task_type resolved from its own description via scripts/lib/task-type-detect.sh rather than hand-assigned, written through state-write.sh.

---

### 155. Mkhost headless host profile
- **Status**: [BLOCKED]
- **Dependency-blocked**: resting status is NOT STARTED, held by task #117 (partial)
- **Task Type**: nix
- **Topic**: nix-infrastructure
- **Dependencies**: Task 117, Task 77

**Description**: Give mkHost a headless host profile so a non-desktop host does not inherit the desktop package closure, the per-user sops age key, or laptop-only hardware units. Three always-on assumptions bite every new headless host: modules/system/packages.nix pulls GNOME, browsers and texlive.combined.scheme-full through mkHost unconditionally; modules/system/secrets.nix points sops.age.keyFile at a per-user path (~/.config/sops/age/keys.txt), so a fresh host fails sops activation on first boot; and modules/system/audio.nix plus modules/system/power.nix install laptop-only units (disable-speaker-amp.service, init-power-profile.service) that fail on any VM, making systemctl --failed useless as a health check. hosts/pushpaka worked around all three per-host rather than fixing the factory. Landing target: a headless profile option on lib/mkHost.nix plus the three module guards, with hosts/pushpaka reduced to consume it. Also document, in hosts/README.md where a future host author will see it, that lib.mkForce on environment.systemPackages is the wrong mechanism -- it discards every module contribution at normal priority, including nixpkgs own corePackages/defaultPackages and systemd.nix systemctl, and the closure-size delta barely moves so size checks do not catch it; disabledModules on the one module by path is the correct tool.

---

### 154. The rented solving machine as a host in this flake, at this machine's own nixpkgs pin
- **Status**: [COMPLETED]
- **Task Type**: nix
- **Topic**: nix-infrastructure
- **Dependencies**: Task 153
- **Research**: [154_rented_solving_machine_as_a_flake_host/reports/01_rented-solving-machine-host.md]
- **Plan**: [154_rented_solving_machine_as_a_flake_host/plans/01_rented-solving-machine-host.md]
- **Summary**: [154_rented_solving_machine_as_a_flake_host/summaries/01_rented-solving-machine-host-summary.md]

**Description**: Define the rented solving machine declaratively, as a host of this flake, so that its environment is reviewable and reproducible rather than a snapshot nobody can describe. GROUND (measured 2026-12-08 on this machine): elan's own Lean binary and a Lake-built native library BOTH resolve their libc to `/nix/store/pagq7gjgxqbi09g0091x2cxwq2kwxyx8-glibc-2.42-103`, and the elan toolchain runs here at all only because `programs.nix-ld` is enabled at `modules/system/nix.nix` line 38. A machine built on another distribution therefore produces native objects referencing a libc path that does not exist here, while a NixOS machine at the same nixpkgs pin produces the identical store path. `flake.nix` line 21 already records that the `lean4` input floats on upstream's default branch and is NOT the toolchain: elan owns the toolchain (six are installed) and Lake owns the build cache, which it separates per toolchain version. `lib/mkHost.nix` takes a hostname plus `extraModules`, and the `usb-installer` entry already builds an image from this flake, so a further host is a known operation rather than a new one. nixpkgs carries `nixos-anywhere` 1.13.0 and `hcloud-upload-image` 1.5.0. WORK: (1) A host for the rented machine, built through the existing factory rather than beside it, carrying `programs.nix-ld` so that an elan toolchain runs there as it does here, and carrying elan itself -- never a Nix-provided Lean, which would key Lake's cache to a different toolchain and miss every module. (2) Choose the route onto the provider, an SSH install or an uploaded image, and record why the other was not taken. (3) The pin: state exactly what must match for the store paths to match, and what happens when this machine's pin moves ahead of the rented machine's. (4) VERIFY THE PRIZE RATHER THAN ASSUME IT. That a machine at the same pin reproduces the libc path above is reasoning, not a measurement. Build one native object on the rented machine, resolve its libc path, and record both paths side by side. If they differ, say so and say what it costs. LEFT OUT: the offload transport and its scripts, which belong to the agent system's own source store; the account, the credential and the stray-machine guard, which are settled separately; and any widening of what the transport carries, which is a decision to take deliberately after the comparison in (4) and is not a consequence of this host existing. ORDER: nothing here depends mechanically on work in another repository, but building this host before a control has been shown to round-trip buys nothing, so expect to do it second. DONE WHEN: the host evaluates under `nix flake check`; a machine built from it runs the toolchain its target repository declares, under elan; one real module builds on it; the libc comparison of (4) is recorded with both paths quoted; and the pin-drift behaviour is written down

---

### 153. Operate a rented cloud machine from this configuration, and never leave one running
- **Status**: [COMPLETED]
- **Task Type**: nix
- **Topic**: nix-infrastructure
- **Dependencies**: None
- **Research**: [153_operate_rented_hetzner_machine_and_never_leave_one_running/reports/01_hetzner-stray-server-watchdog.md]
- **Plan**: [153_operate_rented_hetzner_machine_and_never_leave_one_running/plans/01_hetzner-stray-server-watchdog.md]
- **Summary**: [153_operate_rented_hetzner_machine_and_never_leave_one_running/summaries/01_hetzner-stray-server-watchdog-summary.md]

**Description**: Guard this configuration against forgetting a rented machine, which is the one part of safe cloud operation still missing here. ALREADY LANDED (commit a47ae6d, verified under `nix flake check`): `hcloud` 1.70.0 sits in `home.packages` under a Cloud Infrastructure group in `modules/home/packages/dev-tools.nix`; `hcloud_token` is an age-encrypted entry in `secrets/secrets.yaml`, declared in `modules/system/secrets.nix` beside the other three secrets at owner `benjamin` and mode `0400`; `HCLOUD_TOKEN` is exported from `/run/secrets/hcloud_token` in both the fish and bash blocks of `modules/system/shell.nix`, mirroring the Zotero pattern; and `docs/hetzner.md`, indexed in `docs/README.md`, carries the credential map, the post-rebuild verification, the rotation procedure and the delete-not-power-off rule. The token appears in no tracked file in plaintext and never in the Nix store. The only unconfirmed clause of that work is that `hcloud` is on PATH after a rebuild, which is one `nixos-rebuild switch` away and is not work. CORRECTED GROUND: the earlier reading that the provider's pages say NOTHING about a powered-off server is WRONG, and the rule no longer rests on inference from silence. Hetzner's own billing documentation states that a product on the account is invoiced for as long as it exists, whether or not it is running or in use, because the resources stay reserved; its billing FAQ recommends taking a snapshot and deleting the server for a long pause, noting snapshots are not free but are cheaper than a switched-off server. Delete-and-snapshot is therefore a documented rule, and `docs/hetzner.md` states it as one. PRICES: the EUR figures read from the provider's web pages on 2026-12-08 were in the wrong currency throughout and are superseded -- the account bills in USD at `vat_rate: 0.000000`, read from its own `GET /v1/pricing` on `api.hetzner.cloud` on 2026-12-09. Do not reuse the EUR figures; read the API. There is also NO billing or spend endpoint (`GET /v1/invoices` and `GET /v1/billing` both return 404), so this timer's own report is the only automated signal that a machine is still costing money, which raises rather than lowers what it is worth. REMAINING WORK, the whole of it: a user-level timer that lists the account's servers and reports, loudly, any that has outlived its run -- built on the pattern of the fourteen existing modules in `modules/home/services/`, among them `claude-session-reaper.nix`, `screen-blank-watchdog.nix` and `cache-cleanup.nix`. It must still work when whatever created the server has already crashed, which is the reason it lives here and not in the repository whose scripts create them. Decide and state what outlived means (a label carrying a run identifier or a creation time, a maximum age, or both) and what the timer does: it REPORTS, and does not delete, unless the design argues otherwise and records why. TWO MECHANICAL CONSTRAINTS, both measured on this machine. First, `HCLOUD_TOKEN` is exported from `interactiveShellInit`, so a systemd `--user` unit does NOT inherit it: the timer must read `/run/secrets/hcloud_token` itself, or follow the `systemctl --user set-environment` pattern in `modules/home/services/zotero-env.nix`. Second, that same file's header records the latch hazard this timer can repeat -- a `oneshot` with `RemainAfterExit = true` whose skip path exits 0 is recorded by systemd as `active (exited)`, indistinguishable from a real success, and it was observed succeeding at 09:32 against a secret that did not exist until 13:56. Split the not-yet-provisioned case (a re-evaluated `ConditionPathExists`) from the unreadable-secret case (a non-zero exit) so neither can masquerade as success. TEST SHAPE: the live check needs a server but NOT an expensive one. A shared-vCPU CX size at a fraction of a cent an hour is enough to show the timer reporting a real server and then reporting nothing once it is deleted; the recorded-fixture fallback is no longer needed, because the account exists and its API answers. LEFT OUT: the rented machine's own system configuration, which is settled separately; the offload transport, its scripts and its cost model, which belong to the agent system's own source store; and the question of which provider, which is settled. DONE WHEN: the timer is shown reporting a deliberately created server and then reporting nothing once that server is deleted; its report reaches somewhere an operator will actually see it; it is shown surviving the two failure modes above rather than latching either as success; what outlived means is written down; and `hcloud` is confirmed on PATH after a rebuild

---

### 152. Package an sf1-room command and turn on room tools in sf1-dev
- **Status**: [COMPLETED]
- **Task Type**: nix
- **Topic**: sapience
- **Dependencies**: None
- **Research**: [152_sf1_room_command_and_sf1_dev_room_tools/reports/01_sf1-room-seed.md]
- **Plan**: [152_sf1_room_command_and_sf1_dev_room_tools/plans/01_sf1-room-packaging.md]
- **Summary**: [packages/sf1-room.nix]

**Description**: Give this machine a permanent `sf1-room` command (the oliver-ben shared room in a terminal) and turn on the room tools inside sf1-dev, without changing anything for Oliver. Recommended shape (see the seed report): a new packages/sf1-room.nix (writeShellApplication that runs the sf1-engine checkout's hub/room-terminal/sf1_room.py with SF1_ROOM_ME defaulting to benjamin and SF1_ROOM_NO_NOTIFY to 1), wired through overlays/unstable-packages.nix next to sf1-dev and listed in modules/home/packages/dev-tools.nix; plus two default exports in packages/sf1-dev.nix, SF1_ROOM=on and SF1_ROOM_ME=benjamin (explicit values win), so the launcher adds its opt-in `room` bridge server (room_read, two-step room_post). Remove the interim ~/.local/bin/sf1-room after the switch. Precondition: the sf1-engine checkout carries the SF1_ROOM support in sf1-v2/bin/sf1.ts and the SF1_ROOM_ME-aware sf1_room.py (done locally on branch sf1-task-engine-1205, not yet pushed). Done when, after the rebuild: `sf1-room status` prints the room and "token ... (present)" without printing the token; `sf1-room read 3` prints the latest messages; a fresh sf1-dev launch lists room_read/room_post tools and room_post's description says AS BENJAMIN, never Oliver; and nothing outside these files changed. Leave the unrelated uncommitted changes in dev-tools.nix, unstable-packages.nix, packages/README.md and packages/sapience-dev.nix out of this task's commits.

---

### 148. Sapience client repo link update and verification
- **Status**: [HOLD]
- **Held**: 2026-11-26
- **Task Type**: nix
- **Topic**: sapience
- **Dependencies**: Task 147
- **Parent**: Task 145

**Description**: Bring this machine's Sapience client up to the repo-link feature once the vendor serves it, and verify it end to end. BLOCKED UNTIL the deployed host serves a client carrying the link resolver: today neither mcp.py nor sapience_cli.py fetched from the configured host contains resolve_repo_link or project_cid; the code exists only on sapience-app's integration branch, and the sapience-app task that ships it (repo_link_code_onto_release_line) is on hold. Entry check, to run before any work: fetch mcp.py from the host in ~/.sapience/config.json and grep for resolve_repo_link; if absent, stop and leave the task held. Once present: (1) Confirm the new client arrives by the existing route (the vendor's daily self-update, or `sapience update`; sapience_cli.py is outside the vendor's CLIENT_FILES and refreshes itself by digest) and that the installed mcp.py and sapience_cli.py carry the resolver. If the release adds or renames payload files, update requiredPayload/optionalPayload in both modules/home/services/sapience.nix and packages/sapience-flake/modules/sapience.nix. The module must keep seeding only when absent; do not pin the payload. (2) Verify project scoping in a linked repository on this machine: one must exist first (no .sapience/project.json exists under ~/Projects today), so either the owner links one with the client's own link tool or the task names that as its remaining owner action. Show that a sapience_search from that repository sends project_cid. (3) Re-check that the per-project MCP registration SessionStart hook still writes a correct ~/.claude.json entry after the payload update and that no machine path leaks into a committed file. (4) Confirm the documented capture policy still holds against the new client: a link file does not imply capture, so a linked repository absent from capture.projects must still send nothing from its hooks and be skipped by sync; if the new client changes that behaviour, report it rather than adapt to it. (5) Update docs/sapience.md for the feature as installed. Done when sapience_search in a linked repository on this machine sends project_cid, the registration hook is re-verified, and a session in an owner-enabled linked repository is extracted on the next owner-run sync.

---

### 145. Sapience client payload with repo link and capture map
- **Status**: [EXPANDED]
- **Task Type**: nix
- **Topic**: sapience
- **Dependencies**: None

**Description**: Bring this machine's Sapience client up to the repo-link feature. The vendor payload installed in ~/.sapience by the home-manager module (the ten Python files; docs/sapience.md lines 14-18 and 47-59) predates it: mcp.py and sapience_cli.py contain neither project_cid nor resolve_repo_link, so no MCP write, search or hook call from this machine carries a project id even in a repo that holds .sapience/project.json. (1) Establish how the module pins the payload and why the installed copy lags the app's mvp branch (pinned source versus the vendor's daily self-update), then update it to the first released client that carries the link resolver; the client is served by the deployed app, so it arrives when the sapience-app task repo_link_code_onto_release_line lands, and until then record the interim (a pinned build from that branch, or waiting). (2) Add the linked repositories to the capture map (capture.projects in ~/.sapience/config.json, written by this module): today only sapience-app under ~/Projects/Sapience is listed, so sf1-engine transcripts are never extracted and the prompt and tool hooks return early through folder_allowed. Whether a link file should imply capture opt-in is ruled in the nvim extension's linked-repo write policy task; implement whichever it rules. (3) Re-check that the per-project MCP registration hook still writes a correct entry after the payload update and that no machine path leaks into a committed file. (4) Correct docs/sapience.md where it states eleven tool grants (the fragment grants seven). Done when sapience_search in a linked repo on this machine sends project_cid and a session in sf1-engine is captured.

---

### 133. Restructure nix configuration layout
- **Status**: [BLOCKED]
- **Dependency-blocked**: resting status is NOT STARTED, held by task #126 (not_started)
- **Task Type**: nix
- **Topic**: nixos-config
- **Dependencies**: Task 126, Task 131, Task 154

**Description**: Conduct systematic research, both locally (audit current split between configuration.nix, home.nix, lib/mkHost.nix, modules/, hosts, flake.nix outputs) and online (NixOS/Home Manager/flake structuring best practices, e.g. flake-parts, dendritic/aspect-oriented patterns, NixOS-integrated vs standalone home-manager, system vs home package placement), to rethink how this Nix configuration is structured; identify the best, most maintainable structure going forward, then design and implement a systematic refactor

---

### 131. Install claude-refresh timer via home-manager and make mako idle-Lean-tree prompts actionable
- **Status**: [COMPLETED]
- **Task Type**: nix
- **Topic**: services
- **Dependencies**: None
- **Research**:
  - [131_install_claude_refresh_timer_and_mako_prompt_rule/reports/01_claude-refresh-timer-mako-rule.md]
  - [131_install_claude_refresh_timer_and_mako_prompt_rule/reports/01_claude-refresh-timer-mako-rule.md]
- **Plan**: [131_install_claude_refresh_timer_and_mako_prompt_rule/plans/01_claude-refresh-timer-mako-rule.md]
- **Summary**: [modules/home/services/claude-refresh.nix]

**Description**: Install the claude-refresh hourly timer via home-manager and configure mako so its idle Lean LSP tree Kill/Keep prompts are actionable and do not auto-expire.

BACKGROUND. On 2026-09-15 /refresh found a 22h-idle Lean LSP process tree (lake serve -> lean --server -> 4-5 lean --worker) left alive by a still-open Logos/Theory Claude session; lean-lsp-mcp has no idle timeout. The agent-system side (~/.config/nvim, agent-system/extensions/core/scripts/claude-refresh.sh) is being reworked in sibling nvim tasks: PSS-based memory accounting (Pss_Anon + SwapPss via /proc/PID/smaps_rollup), CPU-delta idle tracking in ~/.local/state/claude-refresh/lean-trees.json, a 1 GB reclaimable-memory floor, and a desktop-notification prompt. The hourly run stays --dry-run; when a tree is idle >= 240 min AND >= 1 GB reclaimable it launches a detached `systemd-run --user --unit=claude-refresh-prompt-<rootpid>-<starttime>` that calls `notify-send -a claude-refresh -u critical -t 0 -A default=Kill ...`. Clicking (mako invoke-default-action) runs a re-verified targeted kill; dismissing snoozes 4h.

FINDINGS ON THIS HOST (measured 2026-09-15).
  - claude-refresh.timer is NOT installed at all (`systemctl --user list-timers` shows only claude-session-reaper.timer). The /refresh docs' "hourly cadence" therefore never runs here.
  - The generic unit shipped in ~/.config/nvim/agent-system/extensions/core/systemd/claude-refresh.service sets `Environment=PATH=/usr/bin:/bin`, which is broken on NixOS (no procps/jq/gawk/notify-send/systemd-run there) and `User=%u` is invalid in a user unit.
  - modules/home/desktop/mako.nix sets default-timeout = 5000, which would auto-dismiss the prompt after 5 s (read as "Keep"), and no dmenu-style launcher exists for `makoctl menu`, so only the default action is clickable.

WORK.
  (a) New home-manager module modules/home/services/claude-refresh.nix modeled on services/claude-session-reaper.nix (oneshot service + calendar timer, OnCalendar=hourly, RandomizedDelaySec=300, Persistent=true). ExecStart = %h/.config/nvim/.claude/scripts/claude-refresh.sh --dry-run guarded by ConditionPathExists on the same path. Export a PATH containing ~/.nix-profile/bin and /run/current-system/sw/bin (procps, gawk, jq, coreutils, libnotify, systemd). The service must never end up `failed` (see the gmail-oauth2.nix precedent). Import it in modules/home/default.nix.
  (b) The service needs the graphical session's DBus for the spawned notification: ensure DBUS_SESSION_BUS_ADDRESS / WAYLAND_DISPLAY reach the transient unit (systemd --user environment import under niri is the likely mechanism; verify, do not assume).
  (c) mako: add a criteria section for app-name=claude-refresh with default-timeout = 0 (and optionally a distinct border colour), keeping left-click = invoke-default-action and right-click = dismiss. Verify with `makoctl` and a real `notify-send -a claude-refresh -A default=Kill` round trip that the action name prints on click and nothing prints on dismiss.
  (d) Confirm the transient prompt unit name does not match `claude-*.scope`, so claude-session-reaper never stops it.

DEPENDENCY. The prompt-launching logic lands in the nvim-side notification-prompt task; (a), (c) and (d) can land first (the timer is useful for dry-run logging on its own), but end-to-end acceptance of (b) waits on it.

ACCEPTANCE.
  - After a home-manager switch, `systemctl --user list-timers` shows claude-refresh.timer; a manual `systemctl --user start claude-refresh.service` succeeds and journal output contains the Lean LSP pass report.
  - A notify-send with app-name claude-refresh stays on screen until clicked; click prints the default action, dismiss prints nothing.
  - No regression to claude-session-reaper or memory-monitor units.

---

### 126. Nix fmt whole tree formatter drift
- **Status**: [NOT STARTED]
- **Task Type**: nix
- **Topic**: nixos-config
- **Dependencies**: Task 131, Task 154

**Description**: Run the flake formatter over the whole tree and commit the resulting drift so the repo is fmt-clean, making future formatter output a no-op and keeping unrelated reflow out of unrelated content commits. The drift is confirmed, not hypothetical: a repo-wide `nix fmt .` run during the task-reference cleanup reflowed the `mkQuerymap` argument list in modules/home/email/aerc.nix from a single-line attrset pattern to the multi-line form, on a line nobody had edited. That hunk was deliberately reverted to keep the cleanup commit scoped, so the drift is still present in the tree. Other files very likely carry the same class of drift and were NEVER surveyed: the cleanup pass ran the formatter once and inspected the diff only for non-comment changes, so any file it did not otherwise touch went unchecked. Scope: run the formatter over the tree, then review the ENTIRE resulting diff hunk by hunk before committing. A formatter is not a licence to skip review -- confirm specifically that no string literal, heredoc, or embedded shell block inside a nix string had its content or semantics changed, since several modules under modules/home/email/ carry substantial shell scripts inside nix strings (mail-sync.nix, mbsync.nix) whose echo output is user-visible. Commit as a single formatting-only change with no content edits mixed in. Verification (all four required): a second formatter run after committing must produce ZERO further changes -- this idempotence check is the actual proof the tree is fmt-clean and must not be skipped; `nix flake check` must pass; `nixos-rebuild build --flake .#hamsa` must succeed; `home-manager build --flake .#benjamin` must succeed. Invocation caveat: the formatter is nixfmt 1.4.0 exposed via the flake `formatter` output, and invoking it as `nix fmt .` emits a deprecation warning that passing directories or non-Nix files is going away, recommending the pkgs.nixfmt-tree wrapper or treefmt-nix instead. Determine the intended invocation BEFORE scripting the sweep so the committed result matches what a future formatter run (and CI, if it ever checks) would produce -- otherwise the idempotence check will pass locally and drift will reappear. Finally, check whether CI enforces formatting at all: .github/workflows/ci.yml currently runs statix and deadnix but the tree was found already drifted, which suggests no fmt gate exists. Decide whether adding one belongs in this task or a follow-up, and say which.

---

### 125. Claude session scope containment and reaper
- **Status**: [PARTIAL]
- **Task Type**: nix
- **Topic**: nixos-config
- **Dependencies**: None
- **Research**: [125_claude_session_scope_containment_and_reaper/reports/01_scope-containment-reaper.md]
- **Plan**: [125_claude_session_scope_containment_and_reaper/plans/01_scope-containment-reaper.md]
- **Summary**: [125_claude_session_scope_containment_and_reaper/summaries/01_scope-containment-reaper-summary.md]

**Description**: Contain every Claude Code session in its own systemd user scope and reap abandoned scopes, so a detached child process can never outlive the session that spawned it. Root cause confirmed live: all claude sessions AND their children currently share one cgroup (app-gnome-org.wezfurlong.wezterm-3725.scope), so there is no per-session boundary to clean up. This produced a runaway `python3 -u search_world_bound.py` that survived its dead session for 2d3h, burned 50h47m of CPU, and held the package at 99C (k10temp Tctl) with the fan pinned at max; a parallel case leaked ~5GB of orphaned lean-lsp workers. Mechanism is empirically proven on this host, not assumed: (1) `systemd-run --user --scope --unit=claude-<id>` contains even a `setsid nohup` double-forked child in the scope cgroup -- verified by reading cgroup.procs; (2) `systemctl --user stop <scope>` SIGKILLs everything in it -- verified the escaped child died; (3) an abandoned scope is detectable by enumerating the scope cgroup.procs and finding no live process named `claude`. BINDING SAFETY CONSTRAINT (user-stated): the reaper MUST NOT interrupt long-running work the user legitimately wants. Therefore the reap predicate MUST be liveness-based ONLY -- "the claude session that owns this scope is gone" -- and MUST NOT use any CPU-time, memory, or wall-clock threshold as a kill criterion; a child running for hours must survive untouched as long as its owning session lives. The reaper MUST only ever act on units matching the claude scope naming pattern, MUST never touch a scope containing a live claude process, and MUST NOT enumerate or kill arbitrary user processes. Implementation surface: add the scope wrapper to packages/claude-code.nix (currently a thin `exec npx @anthropic-ai/claude-code@latest`), verifying an interactive TTY session still works correctly inside a --scope; add a home-manager systemd user timer + service for the reaper; provide a documented opt-out for deliberately detaching work meant to outlive a session. Verify by launching a real claude session, confirming its children land in a distinct per-session cgroup, killing the session, and observing the orphan actually die -- never by inspecting unit files alone.

---

### 124. Fix wake mark resume hook wiring
- **Status**: [PARTIAL]
- **Task Type**: nix
- **Topic**: nixos-config
- **Dependencies**: None
- **Research**: [124_fix_wake_mark_resume_hook_wiring/reports/01_wake-mark-resume-hook.md]
- **Plan**: [124_fix_wake_mark_resume_hook_wiring/plans/01_wake-mark-resume-rewiring.md]
- **Summary**: [124_fix_wake_mark_resume_hook_wiring/summaries/01_wake-mark-resume-rewiring-summary.md]

**Description**: Fix the battery-backstop wake-mark resume hook, which has never fired. battery-backstop-wake-mark.service declares only WantedBy=post-resume.target, but post-resume.target does not exist on this system (systemctl show reports LoadState=not-found and no matching unit file), so nothing ever pulls the unit in. Confirmed against a real suspend/resume cycle: ActiveEnterTimestamp empty, no /var/lib/battery-suspend-backstop/wake-mark file. Consequence: the backstop wake-grace window is permanently inert, so a wake at <=10% to plug in a charger is re-suspended within ~60s -- the exact HIGH-severity behavior the grace window was added to prevent. Two false proofs must not be repeated: the populated post-resume.target.wants/ directory is orphaned (systemd never loads a wants dir whose target unit is absent) and is not evidence of wiring, and the cited precedent disable-speaker-amp in audio.nix actually activates via multi-user.target at boot, not on resume. Rewire to a mechanism that exists here (After=/WantedBy=suspend.target, or powerManagement.resumeCommands -- powerManagement.enable is already true at modules/system/power.nix:122) and verify by an actual suspend/resume cycle producing a wake-mark file, never by inspecting .wants/ symlinks or by a test harness that writes the wake-mark itself

---

### 120. Niri ac battery conditional idle suspend
- **Status**: [BLOCKED]
- **Dependency-blocked**: resting status is NOT STARTED, held by task #77 (not_started)
- **Task Type**: nix
- **Topic**: desktop
- **Dependencies**: Task 77, Task 117, Task 119
- **Parent**: Task 119

**Description**: Give the niri session AC/battery-conditional idle suspend (12h on AC, 1h on battery) to match the GNOME session. niri currently has zero idle auto-suspend on any power state (removed in task 117), and swayidle has no native AC/battery-conditional timeout: the single "timeout N command" clause spawned at config/config.kdl:271 applies unconditionally regardless of power source. Two candidate designs from the task 119 research: (Option A) a power-state-aware supervisor that respawns swayidle -w timeout <43200|3600> on /sys/class/power_supply/ACAD/online transitions, structurally mirroring the udev idiom already in modules/system/power.nix; (Option B) two mutually-exclusive systemd user units (swayidle-ac / swayidle-battery) gated on AC power. Known hazards either way: respawn races, two idle timers armed simultaneously, and a supervisor dying silently and leaving no idle policy at all. Must reuse the existing session-scoped systemd-inhibit mechanism from tasks 117/118 for Claude-activity awareness rather than building new detection. DO NOT resurrect the commented-out services.swayidle block in modules/home/desktop/swaylock.nix verbatim: its unconditional "timeout 600 -> systemctl suspend" example predates the AC/battery split requirement. Verification must read LIVE state after activation, not just the committed source, per the activation-lag bug class documented in task 119. Related: task 117 (partial) still owns lid-close and multi-monitor behavior; coordinate on docs/no-sleep-agents.md.

---

### 117. Laptop lid close no sleep headless
- **Status**: [BLOCKED]
- **Dependency-blocked**: resting status is PARTIAL, held by task #124 (partial)
- **Task Type**: nix
- **Topic**: nixos-config
- **Dependencies**: Task 124
- **Plan**: [117_laptop_lid_close_no_sleep_headless/plans/05_backstop-grace-and-live-verification.md]
- **Research**:
  - [117_laptop_lid_close_no_sleep_headless/reports/01_lid-close-no-sleep.md]
  - [117_laptop_lid_close_no_sleep_headless/reports/02_lid-close-screen-off-mechanism.md]
  - [117_laptop_lid_close_no_sleep_headless/reports/03_battery-level-backstop.md]
- **Summary**:
  - [117_laptop_lid_close_no_sleep_headless/summaries/01_lid-close-no-sleep-summary.md]
  - [117_laptop_lid_close_no_sleep_headless/summaries/02_battery-level-backstop-summary.md]
  - [117_laptop_lid_close_no_sleep_headless/summaries/05_backstop-grace-and-live-verification-summary.md]

**Description**: Configure laptop lid-close to blank screen but not sleep (keep AI agents running headless), preserving existing multi-monitor window distribution when monitors are attached, and document the setup in docs/ and relevant README.md files

---

### 78. Niri documentation rewrite
- **Status**: [BLOCKED]
- **Dependency-blocked**: resting status is NOT STARTED, held by task #77 (not_started)
- **Task Type**: nix
- **Topic**: desktop
- **Dependencies**: Task 74, Task 75, Task 76, Task 77, Task 120

**Description**: Rewrite docs/niri.md to match the actual, settled niri+GNOME-stack configuration after tasks 74-77 land. The current doc is ~60% stale/aspirational: it is dominated by PaperWM material, cross-references archived specs (specs/reports/012_niri_with_gnome_integration.md and specs/plans/010_niri_gnome_portal_integration.md) that no longer drive the config, and its keybinding tables contradict config/config.kdl — e.g. the doc claims Mod+m = maximize and Mod+r = resize mode, but the config binds Mod+M = spotify and Mod+R = switch-preset-column-width; the doc's window-rule examples also use the old match{} block syntax instead of the current top-level window-rule blocks. Fix: (a) trim or clearly quarantine the PaperWM content so it is not presented as the active setup; (b) regenerate the keybinding reference directly from config/config.kdl so it is accurate; (c) remove dead spec cross-references; (d) add a concise 'GNOME-stack hybrid architecture' section documenting the two-layer model — GNOME services/backends (gnome-keyring, polkit-gnome, xdg portals, gnome-settings-daemon, gnome-control-center, Nautilus) vs niri surface tools (waybar, swaybg, mako, swaylock/swayidle, brightnessctl) — and how they compose. Depends on 74-77 so it documents the final state (including whatever reconciliation task 77 decides).

---

### 77. Niri gnome service reconciliation
- **Status**: [BLOCKED]
- **Dependency-blocked**: resting status is NOT STARTED, held by task #117 (partial)
- **Task Type**: nix
- **Topic**: desktop
- **Dependencies**: Task 74, Task 75, Task 76, Task 117

**Description**: Verify and reconcile background-service behavior in the niri+GNOME hybrid session, resolving overlaps rather than leaving gaps. Depends on tasks 74-76 being applied so the session reflects its intended final state. (1) xwayland-satellite: pkgs.xwayland-satellite is installed (modules/system/packages.nix:19; the inline comment claims auto-detection since niri 25.08). Confirm it actually auto-spawns and exports DISPLAY in the niri session — run 'echo $DISPLAY' in a niri terminal and launch an X11 app (e.g. zoom-us). If DISPLAY is empty, add an explicit xwayland-satellite spawn and DISPLAY export. (2) NOTIFICATIONS: services.mako (modules/home/desktop/mako.nix) is enabled and is expected to D-Bus-activate on org.freedesktop.Notifications without explicit startup. Confirm with 'notify-send test' in the niri session; if nothing appears, add an explicit mako startup. (3) gsd/swayidle OVERLAP: gnome-settings-daemon is enabled system-wide (services.gnome.gnome-settings-daemon in modules/system/desktop.nix) while swayidle is spawned in config.kdl:261 for idle-lock/suspend/before-sleep. Some gsd helpers (notably gsd-power for lid-close and idle) may partially run under niri and double-act with swayidle/logind (e.g. double-suspend, or fighting over lid events). Confirm there is no double-suspend or conflicting idle/lid behavior; if there is, disable the overlapping gsd component for the niri session or reconcile logind/swayidle timeouts. Document findings inline and adjust configuration as needed.

---

### 68. Fix broken zfs kernel installer builds
- **Status**: [NOT STARTED]
- **Task Type**: nix
- **Topic**: nix-infrastructure
- **Dependencies**: None
- **Parent**: Task 66

**Description**: The iso and usb-installer nixosConfigurations fail to build because zfs-kernel is broken on the current kernel (7.1.1): installation-cd-minimal.nix pulls in ZFS via supportedFilesystems. Restore buildable installer images by one of: disabling ZFS in the installer (boot.supportedFilesystems exclude zfs), pinning a kernel that ZFS supports for the installer only, or waiting for upstream zfs compatibility then bumping. Pre-existing issue surfaced during task 66 final audit; affects both pre- and post-refactor trees equally (not a regression).

---

### 67. Migrate r env back to stable nixpkgs
- **Status**: [NOT STARTED]
- **Task Type**: nix
- **Topic**: nix-infrastructure
- **Dependencies**: None
- **Parent**: Task 61

**Description**: Migrate R environment back to stable nixpkgs once nixos-26.05 fixes r-V8. The R wrapper in configuration.nix (rWrapper with survival/tidyverse/gtsummary/mice/languageserver/styler/lintr etc.) is currently sourced from pkgs-unstable as a workaround: stable nixpkgs-26.05 ships r-V8 8.0.1 which expects ICU 78 but stable provides ICU 76.1, with no standalone v8 package to bridge it, causing a link failure (undefined icu_78 symbols) that cascades through gt -> gtsummary -> R-wrapper -> system-path and breaks the whole hamsa build. The fix gate is upstream: nixpkgs-26.05 must align r-V8/nodejs-slim libv8/ICU (version bump or backport). Test procedure: after a ./update.sh --update advances the 26.05 pin, flip two lines in configuration.nix back (pkgs-unstable.rWrapper -> rWrapper, pkgs-unstable.rPackages -> rPackages) and run nixos-rebuild build --flake .#hamsa; if r-V8 builds, migrate back and keep it, otherwise revert the flip and wait for the next stable advance. Restores the binary-cache-hit benefit of the task 61 stable pin for the heavy R+texlive stack. Follow-up of task 61.

---

### 46. Investigate fix gmail oauth2 token expiry
- **Status**: [RESEARCHED]
- **Task Type**: general
- **Topic**: services
- **Dependencies**: None
- **Research_report**: [046_investigate_fix_gmail_oauth2_token_expiry/reports/01_gmail-oauth2-token-expiry.md]

**Description**: Investigate and fix Gmail OAuth2 token expiry - tokens keep expiring requiring repeated re-authentication with himalaya account configure gmail

---

### 43. Install forgejo self hosted git
- **Status**: [RESEARCHED]
- **Task Type**: general
- **Topic**: services
- **Dependencies**: None
- **Research**: [43_install_forgejo_self_hosted_git/reports/research-001.md]

---

### 42. Reenable jupytext nixpkgs fix
- **Status**: [BLOCKED]
- **Task Type**: general
- **Topic**: packaging
- **Dependencies**: None

---

### 41. Reenable pdf2docx nixpkgs fix
- **Status**: [BLOCKED]
- **Task Type**: general
- **Topic**: packaging
- **Dependencies**: None

---

### 23. Install simple webcam recording software
- **Status**: [PLANNED]
- **Task Type**: general
- **Topic**: services
- **Dependencies**: None
- **Research**: [23_install_simple_webcam_recording_software/reports/research-001.md]
- **Plan**: [23_install_simple_webcam_recording_software/plans/implementation-001.md]

---

### 19. Install setup mcp servers web development
- **Status**: [RESEARCHED]
- **Task Type**: general
- **Topic**: services
- **Dependencies**: None
- **Research**: [19_install_setup_mcp_servers_web_development/reports/research-001.md]

---

### 15. Configure timezone location based
- **Status**: [RESEARCHED]
- **Task Type**: general
- **Topic**: maintenance
- **Dependencies**: None
- **Research**: [15_configure_timezone_location_based/reports/research-001.md]
