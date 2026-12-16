#!/data/data/com.termux/files/usr/bin/bash
# Starts the remaining server types: SkyBlock areas, minigame lobbies and replay viewer.
# Override the list with EXTRA_SERVERS="SKYBLOCK_GARDEN MAIN_LOBBY" or heap with EXTRA_HEAP_MB=256.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HYPIXEL_RUNTIME:-$HOME/HypixelRuntime}"
DATA="$ROOT/data"
LOGS="$ROOT/logs"
mkdir -p "$DATA" "$LOGS"

EXTRA_HEAP_MB="${EXTRA_HEAP_MB:-128}"
SERVERS="${EXTRA_SERVERS:-SKYBLOCK_SPIDERS_DEN SKYBLOCK_THE_END SKYBLOCK_CRIMSON_ISLE SKYBLOCK_DUNGEON_HUB SKYBLOCK_THE_FARMING_ISLANDS SKYBLOCK_GOLD_MINE SKYBLOCK_DEEP_CAVERNS SKYBLOCK_DWARVEN_MINES SKYBLOCK_THE_PARK SKYBLOCK_GALATEA SKYBLOCK_BACKWATER_BAYOU SKYBLOCK_JERRYS_WORKSHOP SKYBLOCK_GARDEN BEDWARS_LOBBY BEDWARS_GAME SKYWARS_LOBBY SKYWARS_GAME}"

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
