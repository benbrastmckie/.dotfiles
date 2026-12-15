# Phase 1 Handoff

**Immediate Next Action**: Begin Phase 2 (closure reduction) in hosts/pushpaka/default.nix.

**Current State**: Phase 1 completed and committed (80e7ab3). `nixosConfigurations.pushpaka`
exists via `mkHost`, evaluates under `nix flake check`, hostname confirmed "pushpaka".

**Key Decisions Made**: `boot.loader.grub.devices` is NOT set explicitly in
hosts/pushpaka/default.nix — disko's own gpt module injects it from the EF02 partition's
`device` binding in disko.nix. Setting both fails NixOS's mirroredBoots duplicate-devices
assertion.

**Deviations from Plan**: One, annotated inline on the Phase 1 checklist (the grub.devices
omission above).

**What NOT to Try**: Do not add `boot.loader.grub.devices = [ "/dev/sda" ];` to default.nix —
it duplicates disko's own injection and fails flake check.

**References**: specs/154_rented_solving_machine_as_a_flake_host/plans/01_rented-solving-machine-host.md, Phase 1.
