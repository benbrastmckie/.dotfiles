# Phase 1 Handoff: Author the watchdog module and wire it in

**Immediate Next Action**: Begin Phase 2 — `home-manager switch --flake .#benjamin`, then
activate and prove the three failure modes.

**Current State**: Phase 1 completed and committed (`24460a9`). Plan file is current, Phase 1
heading `[COMPLETED]`, all task checklist items checked.

**Key Decisions Made**:
- Script written exclusively against absolute store-path binaries (no PATH export), per the
  plan's Decisions section.
- Secret-unreadable (mode 2) and check-failed (mode 3) share one notification dedup file
  (`notified/_check_failed`) with distinct journal messages, per the plan's task bullet (this
  reading is slightly more permissive than the plan's terser Decisions-section summary, which
  only states mode 2 as "log to stderr and exit 1" with no notification — the per-task bullet
  under Phase 1 explicitly says "send the deduped critical check-failed notification" for mode 2
  too, and that bullet was followed as the operative instruction).
- Per-server dedup pruning checks exact id membership against the live `hcloud server list`
  JSON array directly (`jq -e 'any(.[]; (.id|tostring)==$id)'`), not a substring match against a
  flat id list, to avoid one numeric id being mistaken for a substring of another.

**Deviations from Plan**: None substantive. Two small additions beyond the literal task text,
both strictly defensive and non-conflicting: (a) an explicit "secret read as empty" sub-case
distinct from "unreadable", using the same check-failed dedup/notify path; (b) `local` variables
inside `notify_once` for shellcheck/style cleanliness.

**What NOT to Try**: Do not try to shellcheck the `.nix` file directly — the flake's `shellcheck`
check does not reach a `writeShellScript` body embedded in a `.nix` file. Extract the real
script via `nix build .#homeConfigurations.benjamin.activationPackage --no-link` (forces
realization of the referenced derivations) and locate the `.drv` named
`hetzner-watchdog.drv` among the build plan, then `nix-store --realise` it to get the output
path to read/shellcheck directly. A bare `nix eval ...Service.ExecStart --raw` fails (it's a
list, not a string) but its error message usefully prints the store path anyway.

**References**: Plan at
`specs/153_operate_rented_hetzner_machine_and_never_leave_one_running/plans/01_hetzner-stray-server-watchdog.md`,
Phase 1 (lines ~217-335). Module at `modules/home/services/hetzner-watchdog.nix`.
