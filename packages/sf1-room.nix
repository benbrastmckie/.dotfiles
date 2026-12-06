# sf1-room - Ben's terminal view of the oliver-ben shared SF-1 project room.
#
# Wraps the sf1-engine checkout's hub/room-terminal/sf1_room.py directly from a mutable
# checkout, the same way packages/sf1-dev.nix wraps the launcher: whatever branch is checked
# out is what runs, with no rebuild after a commit. This is a separate package from sf1-dev on
# purpose -- one command per package, and the room view must work without starting sf1-dev.
#
# Overrides (all optional):
#   SF1_DEV_CHECKOUT     the sf1-engine checkout         (default ~/Projects/Sapience/sf1-engine)
#   SF1_ROOM_ME           the agent-facing identity       (default benjamin)
#   SF1_ROOM_NO_NOTIFY     disable the client's notifier   (default 1)
#     an explicit value wins
#
# SF1_ROOM_ME defaults to benjamin here (the engine's own default is oliver), so this machine's
# view of the room always presents as Ben without needing a per-invocation override.
# SF1_ROOM_NO_NOTIFY defaults to 1 because the client's notification path targets macOS.
{
  writeShellApplication,
  python3,
}:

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

    exec python3 -I "$client" "$@"
  '';
}
