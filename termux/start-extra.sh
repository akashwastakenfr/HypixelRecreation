#!/data/data/com.termux/files/usr/bin/bash
# Starts the remaining server types: SkyBlock areas, minigame lobbies and replay viewer.
# Override the list with EXTRA_SERVERS="SKYBLOCK_GARDEN MAIN_LOBBY" or heap with EXTRA_HEAP_MB=256.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HYPIXEL_RUNTIME:-$HOME/HypixelRuntime}"
DATA="$ROOT/data"
LOGS="$ROOT/logs"
mkdir -p "$DATA" "$LOGS"

EXTRA_HEAP_MB="${EXTRA_HEAP_MB:-160}"
SERVERS="${EXTRA_SERVERS:-SKYBLOCK_DUNGEON_HUB SKYBLOCK_GARDEN SKYBLOCK_THE_FARMING_ISLANDS SKYBLOCK_THE_PARK MAIN_LOBBY}"

for type in $SERVERS; do
    pidfile="$DATA/extra-$type.pid"
    if [ -f "$pidfile" ]; then
        p="$(cat "$pidfile" 2>/dev/null || true)"
        if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
            echo "  $type already running"
            continue
        fi
    fi
    ( cd "$ROOT" && nohup proot-distro login ubuntu -- bash "$ROOT/run-game-inside.sh" "$type" "$EXTRA_HEAP_MB" 20 \
        > "$LOGS/extra-$type.out.log" 2>&1 & echo $! > "$pidfile" )
    echo "  started $type"
    sleep 0.2
done
