# Seed Report: sf1-room command and sf1-dev room tools

- **Task**: 152 - Package an sf1-room command and turn on room tools in sf1-dev
- **Date**: 2026-12-06
- **Source**: SF-1 session in ~/Projects/Sapience/sf1-engine (user request, typed)
- **Status**: seed (research input for /orchestrate)

## Goal

Ben shares a project room with Oliver on app.spnc.ai (room `mEdYrFW_qClSGDfx`, "oliver-ben"). He wants:

1. A permanent terminal command to read and post in that room.
2. The same room available as agent tools inside his sf1-dev session.
3. No change to Oliver's setup or behaviour.

## What exists (verified 2026-12-06)

- **Room client**: `~/Projects/Sapience/sf1-engine/hub/room-terminal/sf1_room.py` (stdlib only, never prints the
  token). Subcommands: live view (no args), `read [N]`, `post "text"` (y/N), `status`, `unpause`, `mcp` (stdio MCP
  server: `room_read`, two-step `room_post`), `notice` (Claude Code hook).
- **Identity**: the token comes from `~/.sapience/config.json#token` (Ben's own; present). Posts go through the app's
  own route with that token, so they appear as Ben. `SF1_ROOM_ME` (default `oliver`) is the handle that counts as
  "addressed to me"; `SF1_ROOM_NAME` (default `SF1_ROOM_ME` capitalised) is the name used in agent-facing text.
- **Interim wrapper**: `~/.local/bin/sf1-room` (created 2026-12-06) sets `SF1_ROOM_ME=benjamin`,
  `SF1_ROOM_NO_NOTIFY=1` and execs the client. `~/.local/bin` is not on PATH here, so it is called by full path.
  `sf1-room read 1` works.
- **sf1-engine changes (local, branch `sf1-task-engine-1205`, not yet pushed)**:
  - `sf1_room.py`: agent-facing text (MCP tool descriptions, confirm prompt, "posted as", pause message, notice
    hook) names `SF1_ROOM_NAME`/`SF1_ROOM_ME` instead of a hardcoded "Oliver". With neither set, the text is
    byte-identical to before (checked against HEAD).
  - `sf1-v2/bin/sf1.ts`: an opt-in `room` bridge server (`sf1_room.py mcp`), added only when `SF1_ROOM=on` at launch.
    Its environment passes `SF1_ROOM_ME`, `SF1_ROOM_NAME`, `SF1_ROOM_ID`, `SF1_ROOM_BASE`, `SF1_ROOM_TOKEN`,
    `SF1_ROOM_STATE`, `SF1_ROOM_NO_NOTIFY` by `{env:...}` reference only. Without `SF1_ROOM=on` the generated
    config is unchanged.
- **sf1-dev**: `packages/sf1-dev.nix` (writeShellApplication over the mutable checkout; defaults exported as
  `export X="''${X:-default}"`), installed via `overlays/unstable-packages.nix` and
  `modules/home/packages/dev-tools.nix`. The launcher regenerates `~/.sf1/opencode/opencode.jsonc` on each launch,
  so the env change takes effect on the next sf1-dev start; no rebuild of the engine is needed.

## Recommendation

Do both, kept separate:

1. **New `packages/sf1-room.nix`** (preferred over folding into sf1-dev.nix: one command per package, matching the
   tree's pattern, and the room view must work without starting sf1-dev):
   ```nix
   { writeShellApplication, python3 }:
   writeShellApplication {
     name = "sf1-room";
     runtimeInputs = [ python3 ];
     text = ''
       checkout="''${SF1_DEV_CHECKOUT:-$HOME/Projects/Sapience/sf1-engine}"
       client="$checkout/hub/room-terminal/sf1_room.py"
       if [ ! -f "$client" ]; then
         echo "sf1-room: no room client at $client (set SF1_DEV_CHECKOUT)" >&2
         exit 1
       fi
       export SF1_ROOM_ME="''${SF1_ROOM_ME:-benjamin}"
       export SF1_ROOM_NO_NOTIFY="''${SF1_ROOM_NO_NOTIFY:-1}"
       exec python3 "$client" "$@"
     '';
   }
   ```
   Add `sf1-room = final.callPackage ../packages/sf1-room.nix { };` beside `sf1-dev` in the overlay (check where
   sf1-dev is actually defined first), list it in `dev-tools.nix`, and document it in `packages/README.md`.
2. **`packages/sf1-dev.nix`**: add two defaults next to `SF1_BRIEF`:
   ```sh
   export SF1_ROOM="''${SF1_ROOM:-on}"
   export SF1_ROOM_ME="''${SF1_ROOM_ME:-benjamin}"
   ```
   and a header comment paragraph explaining them (`SF1_ROOM=off` disables the room tools).
   `SF1_ROOM_NO_NOTIFY` should also default to `1` here: the client's notification path targets macOS.

Why this does not touch Oliver: both changes live only in Ben's dotfiles. The engine defaults stay Oliver's
(`SF1_ROOM_ME=oliver`, room server off unless `SF1_ROOM=on`).

## Hazards

- **The working tree is dirty**: `modules/home/packages/dev-tools.nix`, `overlays/unstable-packages.nix`,
  `packages/README.md` and `packages/sapience-dev.nix` (staged) hold unrelated, uncommitted work. Stage only this
  task's hunks (`git add -p`); do not commit or revert the others.
- **Engine precondition**: if the checkout lacks the `SF1_ROOM` support, `SF1_ROOM=on` is silently ignored (no
  room tools). Check with `grep -c roomScript ~/Projects/Sapience/sf1-engine/sf1-v2/bin/sf1.ts` (expect 4).
- **Posting**: `room_post` only posts after the person confirms the exact text (a confirm code). Do not test it
  against the live room without Ben's typed approval of a message; use `status` and `read` for verification.
- **Stop rule**: on a 503/504/429 or timeouts the client pauses itself. Never loop retries; `sf1-room unpause`
  clears it.

## Verification (after the rebuild)

1. `command -v sf1-room` resolves into the Nix profile.
2. `sf1-room status` shows room `mEdYrFW_qClSGDfx`, token "(present)", and no token text.
3. `sf1-room read 3` prints the latest room messages.
4. Launch sf1-dev fresh; `~/.sf1/opencode/opencode.jsonc` contains a bridge server named `room`; asking SF-1 to list
   its room tools shows `room_room_read`/`room_room_post` (or the bridge's naming), and `room_post`'s description
   says "AS BENJAMIN".
5. `SF1_ROOM=off sf1-dev` launches without the room server.
6. Remove `~/.local/bin/sf1-room`.
