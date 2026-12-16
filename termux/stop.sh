#!/data/data/com.termux/files/usr/bin/bash
# Stops everything started by termux/start.sh.
set -uo pipefail

ROOT="${HYPIXEL_RUNTIME:-$HOME/HypixelRuntime}"
DATA="$ROOT/data"

stop_named() {
    local name="$1" pid
    if [ -f "$DATA/$name.pid" ]; then
        pid="$(cat "$DATA/$name.pid" 2>/dev/null || true)"
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || true
            sleep 0.3
            kill -9 "$pid" 2>/dev/null || true
            echo "  stopped $name (pid $pid)"
        fi
        rm -f "$DATA/$name.pid"
    fi
}

echo "Stopping game servers, pack server, proxy, limbo, redis and mongod..."
stop_named main
stop_named lobby
stop_named hub
stop_named island
stop_named packer
stop_named velocity
stop_named limbo
for name in api auctionhouse bazaar darkauction elections friend guild itemtracker jacobscontest orchestrator party punishment replay store; do
    stop_named "svc-$name"
done
for pidfile in "$DATA"/extra-*.pid; do
    [ -f "$pidfile" ] || continue
    p="$(cat "$pidfile" 2>/dev/null || true)"
    if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
        kill "$p" 2>/dev/null || true
        sleep 0.1
        kill -9 "$p" 2>/dev/null || true
    fi
    rm -f "$pidfile"
done
stop_named redis
stop_named mongod

# Fallbacks in case a pid file was lost or the proot wrapper left a child behind.
pkill -x redis-server 2>/dev/null || true
pkill -f "mongod --config" 2>/dev/null || true
pkill -f "net.swofty.loader.Hypixel" 2>/dev/null || true
pkill -f "net.swofty.packer.HypixelPackServer" 2>/dev/null || true
pkill -f "PicoLimbo.jar" 2>/dev/null || true
pkill -f "velocity.jar" 2>/dev/null || true
pkill -f "modules/service\." 2>/dev/null || true

echo "Everything stopped."
