# Documentation

This directory contains comprehensive documentation for the NixOS configuration setup.

## Documentation Files

### Getting Started
- **[installation.md](installation.md)** - Setup and installation guide
- **[usb-installer.md](usb-installer.md)** - Create bootable USB installer with your complete configuration
- **[configuration.md](configuration.md)** - Core configuration details
- **[testing.md](testing.md)** - Testing and validation procedures

### Configuration & Architecture
- **[dual-home-manager.md](dual-home-manager.md)** - Dual home-manager (NixOS-integrated + standalone) architecture, trade-offs, and current recommendation
- **[how-to-add-package.md](how-to-add-package.md)** - Step-by-step guide to adding a new custom package
- **[how-to-add-service.md](how-to-add-service.md)** - Step-by-step guide to adding a new systemd user/system service

### Package Management
- **[packages.md](packages.md)** - Package management and custom packages
- **[unstable-packages.md](unstable-packages.md)** - Managing unstable channel packages

### Applications & Desktop
- **[applications.md](applications.md)** - Application-specific configurations
- **[aerc.md](aerc.md)** - aerc mail client: account tabs, the amber theme, and the full key-mapping cheat sheet
- **[discord-bot.md](discord-bot.md)** - Discord bot infrastructure and secrets management
- **[email-workflow.md](email-workflow.md)** - Wrapper-only AI-assisted email triage workflow
- **[gnome-settings.md](gnome-settings.md)** - GNOME desktop settings and configuration
- **[himalaya.md](himalaya.md)** - Himalaya email client setup and configuration
- **[meeting-recorder.md](meeting-recorder.md)** - Unattended meeting capture: call detection via the shared predicate, per-channel transcription with VAD, and what gets discarded
- **[meetily.md](meetily.md)** - Local AI meeting notes: the PulseAudio-protocol capture requirement, monitor-source routing, summary backends, and the GNOME tray gap
- **[neovim.md](neovim.md)** - Neovim configuration, package choice, and sideloadInitLua gotcha
- **[niri.md](niri.md)** - Niri window manager keybindings and configuration
- **[screen-recording.md](screen-recording.md)** - Screen capture tools, the Mic (Boosted) PipeWire filter chain, and the volume-keys-after-PipeWire-restart gotcha
- **[no-sleep-agents.md](no-sleep-agents.md)** - Keeping the system awake for long-running AI agent sessions (Claude Code inhibitors, GNOME/logind, niri, battery backstop)
- **[claude-session-scopes.md](claude-session-scopes.md)** - Per-session cgroup containment for Claude Code and the orphan reaper (how to keep work alive, escape hatch, rollback)
- **[sapience.md](sapience.md)** - Sapience knowledge vault on NixOS: setup, local Ollama backend, what leaves the machine per backend, and rollback
- **[sf1-lines.md](sf1-lines.md)** - the two SF-1 harness lines: `sf1` from the `main` worktree and `sf1-dev` from `integration/work`, one builder with two instances, the SF1_HOME/SF1_STORE separation and why sharing one breaks both, and `gate-arm`'s headless timeable turn
- **[sf1-dev-memory.md](sf1-dev-memory.md)** - the working line's local KO store and embedder: the two Nix-built Python environments, why engram's code stays live from the checkout, the engram 5.6.0 version gap and what it blocks, and the morning-brief fix
- **[sf1-hub.md](sf1-hub.md)** - SF-1 hub runner: room task cards run in worktrees behind a per-repo rule guard, the manual consent sequence, and the kill switch
- **[terminal.md](terminal.md)** - WezTerm and Kitty terminal configuration
- **[dictation.md](dictation.md)** - Whisper dictation system setup
- **[voxcpm.md](voxcpm.md)** - Zero-shot voice cloning on the Radeon 890M via ROCm: why gfx1150 works, the two-instance nixpkgs arrangement, and the measured (power-capped, bimodal) performance
- **[video-editing.md](video-editing.md)** - Video editing tools and workflow

### Development & Hardware
- **[development.md](development.md)** - Development notes and workflows
- **[decision-models.md](decision-models.md)** - SubQ (Savant, Snap) and TypeSafe Jev: the sops key paths, why a `GET /v1/models` 200 does not verify a key, which models have no chat surface, and where a model that returns no reasoning belongs
- **[hetzner.md](hetzner.md)** - Hetzner Cloud CLI and API credential: the sops token path, the delete-never-power-off billing rule, and the automated stray-server watchdog
- **[memory-monitoring.md](memory-monitoring.md)** - Three-tier memory monitoring (earlyoom, aggregate logging, per-process attribution), log schemas, and analysis recipes
- **[wifi.md](wifi.md)** - **CRITICAL:** WiFi configuration requirements and troubleshooting
- **[ryzen-ai-300.md](ryzen-ai-300.md)** - AMD Ryzen AI 300 series hardware support and installation guide
- **[thermal-ceiling.md](thermal-ceiling.md)** - What limits hamsa under sustained build load (firmware power clamps at 25 W and 15 W, two core classes), the measured evidence, and why the power configuration is unchanged

## Reading Order

For new users, we recommend reading in this order:
1. [installation.md](installation.md) - Get the system running
2. [configuration.md](configuration.md) - Understand the configuration structure
3. [applications.md](applications.md) - Configure applications
4. [packages.md](packages.md) - Manage packages

For creating a portable installer:
1. [usb-installer.md](usb-installer.md) - Complete USB installer guide

## Quick Reference

### System Management
- **System rebuild**: `sudo nixos-rebuild switch --flake .#hostname`
- **User config**: `home-manager switch --flake .#benjamin`
- **Update flake**: `nix flake update`
- **Full update**: `./scripts/update.sh`

### USB Installer
- **Build ISO**: `nix build .#nixosConfigurations.usb-installer.config.system.build.isoImage`
- **Write to USB**: `sudo dd if=result/iso/nixos-*.iso of=/dev/sdX bs=4M conv=fsync status=progress`

## Documentation Conventions

### Inline comments in nix files

Keep inline comments to 1-4 lines explaining **why** a decision was made or why a
workaround exists -- not what the code does (that is visible from the code itself).

Use consistent severity prefixes:
- `# Note:` -- for implementation notes, rationale, and context
- `# Critical:` -- for must-know warnings and footguns

Avoid ALL_CAPS variants (`NOTE:`, `WARNING:`, `IMPORTANT:`).

### Cross-references to docs/

When an inline comment touches on a decision, gotcha, or workaround with fuller
context in a `docs/` file, append a cross-reference trailer:

```nix
# Note: jsregexp is required by LuaSnip for snippet expansion.
# See docs/neovim.md.
```

The `# See docs/X.md.` pattern is the standard cross-reference format.

### Inline vs. docs/

| Context | Goes inline | Goes in docs/ |
|---------|-------------|---------------|
| Why a specific option is set | Brief rationale (1-4 lines) | Full context, alternatives considered |
| Gotchas and workarounds | Summary and severity | Step-by-step explanation, history |
| Config values | Not needed (visible in code) | Not needed |
| Architecture decisions | Brief pointer | Full explanation with trade-offs |
| How-to guides and workflows | Not inline | Full procedure in docs/ |

### Adding new docs/ files

When a topic outgrows inline comments, create a new `docs/` file:
1. Add the file to `docs/README.md` under the appropriate category
2. Add a cross-reference to root `README.md` if the topic is user-facing
3. Add a `# See docs/X.md.` trailer to the relevant inline comment in the nix file

### Docs verified against source, not fixed once

Documentation drift is expected as the repository evolves -- a doc that was accurate when
written can silently go stale (deleted files, renamed directories, completed "(planned: ...)"
markers) without anyone noticing until a verification pass looks. The convention this repo
follows is: **each verification pass re-checks doc claims directly against the current tree
(`find`, `ls`, `grep`) rather than trusting the doc's own prior "last verified" state or a
previous pass's fix list.** A one-time fix is not a durable guarantee; the next capstone/sync
pass re-verifies from scratch. This convention was established during the `config/`
reorganization capstone and is recorded here so other documentation work (e.g. the niri
documentation rewrite) can adopt the same practice by citing this subsection -- adoption does
not require merging with or depending on that reorganization, only following the same
verify-against-source discipline.

### Prohibited practices

- **No `NOTES.md`** -- `docs/` is the single authoritative home for documentation.
  Do not use a catch-all file as a staging area.
- **No emojis** in documentation files.
- **No "Quick Reference" documents** -- quick-reference content belongs within the
  authoritative topic file.

[← Back to main README](../README.md)
