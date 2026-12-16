#!/data/data/com.termux/files/usr/bin/bash
# Starts the backend service JVMs (bazaar, auction house, elections, party, etc.).
# They talk to each other and the game servers only through Redis/MongoDB.
set -uo pipefail

ROOT="${HYPIXEL_RUNTIME:-$HOME/HypixelRuntime}"
DATA="$ROOT/data"
LOGS="$ROOT/logs"
mkdir -p "$DATA" "$LOGS"

JAVA_BIN="${JAVA_BIN:-java}"
SERVICE_HEAP="${SERVICE_HEAP:-96}"
HEAVY_SERVICE_HEAP="${HEAVY_SERVICE_HEAP:-128}"
SERVICES="api auctionhouse bazaar darkauction elections friend guild itemtracker jacobscontest orchestrator party punishment replay store"

pid_alive() {
    local p
    p="$(cat "$DATA/svc-$1.pid" 2>/dev/null || true)"
    [ -n "$p" ] && kill -0 "$p" 2>/dev/null
}

main_for() {
    grep "^service.$1-3.0.jar=" "$ROOT/main-classes.properties" | head -n 1 | cut -d= -f2
}

for name in $SERVICES; do
    if pid_alive "$name"; then
        echo "  $name already running"
        continue
    fi
    jar="modules/service.$name-3.0.jar"
    if [ ! -f "$ROOT/$jar" ]; then
        echo "  $name: missing $jar, skipping"
        continue
    fi
    main="$(main_for "$name")"
    if [ -z "$main" ]; then
        echo "  $name: no main class, skipping"
        continue
    fi
    heap="$SERVICE_HEAP"
    case "$name" in
        bazaar|auctionhouse) heap="$HEAVY_SERVICE_HEAP" ;;
    esac
    ( cd "$ROOT" && nohup "$JAVA_BIN" -Xms16m -Xmx${heap}m -XX:+UseSerialGC -XX:-UsePerfData \
        -XX:MaxMetaspaceSize=128m -XX:+ExitOnOutOfMemoryError -Dfile.encoding=UTF-8 \
        -Duser.timezone=UTC -Djava.net.preferIPv4Stack=true --enable-native-access=ALL-UNNAMED \
        -cp "libs/*:$jar" "$main" > "$LOGS/svc-$name.out.log" 2>&1 & echo $! > "$DATA/svc-$name.pid" )
    echo "  started $name (heap ${heap}m)"
done
