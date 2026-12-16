#!/data/data/com.termux/files/usr/bin/bash
# Starts the whole HypixelRecreation stack on Termux.
# Order: MongoDB (proot) -> Redis -> PicoLimbo -> Velocity -> pack server -> Lobby/Hub/Island.
# Re-running skips anything that is already listening/running.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${HYPIXEL_RUNTIME:-$HOME/HypixelRuntime}"
DATA="$ROOT/data"
LOGS="$ROOT/logs"
mkdir -p "$DATA" "$DATA/mongo" "$DATA/redis" "$LOGS"

# Heap / cache caps tuned for an arm64 phone. Override by exporting e.g. HUB_HEAP=896.
REDIS_MB=${REDIS_MB:-64}
MONGO_CACHE_MB=${MONGO_CACHE_MB:-128}
LIMBO_HEAP=${LIMBO_HEAP:-64}
VELOCITY_HEAP=${VELOCITY_HEAP:-256}
PACKER_HEAP=${PACKER_HEAP:-192}
LOBBY_HEAP=${LOBBY_HEAP:-384}
HUB_HEAP=${HUB_HEAP:-768}
ISLAND_HEAP=${ISLAND_HEAP:-576}
JAVA_BIN="${JAVA_BIN:-java}"

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null && exec 3>&-; }

pid_of() { [ -f "$DATA/$1.pid" ] && cat "$DATA/$1.pid" 2>/dev/null || true; }

pid_alive() {
    local p
    p="$(pid_of "$1")"
    [ -n "$p" ] && kill -0 "$p" 2>/dev/null
}

wait_port() {
    local port="$1" timeout="$2" pid="${3:-}" end
    end=$(( $(date +%s) + timeout ))
    while [ "$(date +%s)" -lt "$end" ]; do
        port_open "$port" && return 0
        if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then return 1; fi
        sleep 0.5
    done
    port_open "$port"
}

wait_log() {
    local name="$1" timeout="$2" end pid
    end=$(( $(date +%s) + timeout ))
    while [ "$(date +%s)" -lt "$end" ]; do
        if [ -f "$LOGS/$name.out.log" ] && grep -q "Started server on port" "$LOGS/$name.out.log" 2>/dev/null; then
            return 0
        fi
        pid="$(pid_of "$name")"
        if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then return 1; fi
        sleep 1
    done
    return 1
}

start_proc() {
    local name="$1" workdir="$2"
    shift 2
    ( cd "$workdir" && nohup "$@" > "$LOGS/$name.out.log" 2>&1 & echo $! > "$DATA/$name.pid" )
}

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

# ---- preflight ----
[ -f "$ROOT/velocity.jar" ] || fail "missing $ROOT/velocity.jar (copy the runtime from the PC or run fetch-bundle/setup-runtime)"
[ -f "$ROOT/modules/loader-3.0.jar" ] || fail "missing $ROOT/modules/loader-3.0.jar"
[ -f "$ROOT/main-classes.properties" ] || fail "missing $ROOT/main-classes.properties"
command -v "$JAVA_BIN" >/dev/null 2>&1 || fail "java not found - run: bash termux/install.sh"
if command -v termux-wake-lock >/dev/null 2>&1; then termux-wake-lock; fi

JAVA_VERSION="$("$JAVA_BIN" -version 2>&1 | head -n 1)"
echo "Using $JAVA_VERSION"

export FORWARDING_SECRET="$(tr -d '\r\n' < "$ROOT/forwarding.secret")"
JAVA_COMMON=(-XX:+UseSerialGC -XX:-UsePerfData -XX:+ExitOnOutOfMemoryError -Dfile.encoding=UTF-8 -Duser.timezone=UTC -Djava.net.preferIPv4Stack=true --enable-native-access=ALL-UNNAMED)

# ---- 1. MongoDB (official Linux arm64 binary under Ubuntu proot) ----
echo "[1/7] MongoDB"
if port_open 27017; then
    echo "  already listening on 27017"
else
    MONGOD="$HOME/tools/mongo/mongod"
    [ -x "$MONGOD" ] || fail "mongod missing - run: bash termux/install.sh"
    # proot-distro keeps the Termux paths visible inside the rootfs, so the
    # Termux-side absolute paths work unchanged for mongod's config too.
    IN_PROOT="$ROOT"
    CACHE_GB="$(awk "BEGIN { printf \"%.3f\", ${MONGO_CACHE_MB} / 1024 }")"
    cat > "$DATA/mongod-termux.yaml" <<EOF
storage:
  dbPath: "$IN_PROOT/data/mongo"
  wiredTiger:
    engineConfig:
      cacheSizeGB: $CACHE_GB
    collectionConfig:
      blockCompressor: snappy
systemLog:
  destination: file
  path: "$IN_PROOT/logs/mongod.log"
  logAppend: true
net:
  bindIp: 127.0.0.1
  port: 27017
  ipv6: false
security:
  javascriptEnabled: false
EOF
    ( nohup proot-distro login ubuntu -- "$MONGOD" --config "$IN_PROOT/data/mongod-termux.yaml" --quiet > "$LOGS/mongod.out.log" 2>&1 & echo $! > "$DATA/mongod.pid" )
    if ! wait_port 27017 90 "$(pid_of mongod)"; then
        tail -n 20 "$LOGS/mongod.out.log" 2>/dev/null
        tail -n 20 "$LOGS/mongod.log" 2>/dev/null
        fail "mongod failed to open port 27017"
    fi
    echo "  up (pid $(pid_of mongod))"
fi

# ---- 2. Redis ----
echo "[2/7] Redis"
if port_open 6379; then
    echo "  already listening on 6379"
else
    start_proc redis "$DATA/redis" redis-server --bind 127.0.0.1 --port 6379 --protected-mode yes \
        --maxmemory "${REDIS_MB}mb" --maxmemory-policy allkeys-lru --save "" --appendonly no \
        --dir "$DATA/redis" --logfile "$LOGS/redis.log" --daemonize no
    wait_port 6379 30 "$(pid_of redis)" || fail "redis failed to open port 6379 - see $LOGS/redis.log"
    echo "  up (pid $(pid_of redis))"
fi

# ---- 2b. Backend services ----
echo "[services] Backend services (bazaar, auction house, elections, party, ...)"
HYPIXEL_RUNTIME="$ROOT" bash "$SCRIPT_DIR/start-services.sh"

# ---- 3. PicoLimbo (inside Ubuntu proot; JNA needs glibc) ----
echo "[3/7] PicoLimbo"
if port_open 65535; then
    echo "  already listening on 65535"
else
    ( cd "$ROOT" && HYPIXEL_RUNTIME="$ROOT" nohup proot-distro login ubuntu -- bash "$SCRIPT_DIR/run-limbo-inside.sh" > "$LOGS/limbo.out.log" 2>&1 & echo $! > "$DATA/limbo.pid" )
    wait_port 65535 90 "$(pid_of limbo)" || fail "PicoLimbo failed to open port 65535 - see $LOGS/limbo.out.log"
    echo "  up (pid $(pid_of limbo))"
fi

# ---- 4. Velocity proxy ----
echo "[4/7] Velocity proxy"
if port_open 25565; then
    echo "  already listening on 25565"
else
    start_proc velocity "$ROOT" "$JAVA_BIN" "${JAVA_COMMON[@]}" -Xms64m -Xmx${VELOCITY_HEAP}m -jar velocity.jar
    wait_port 25565 240 "$(pid_of velocity)" || fail "Velocity failed to open port 25565 - see $LOGS/velocity.out.log"
    echo "  up (pid $(pid_of velocity))"
fi

# ---- 5. Pack server ----
echo "[5/7] Pack server"
if port_open 7270; then
    echo "  already listening on 7270"
else
    start_proc packer "$ROOT" "$JAVA_BIN" "${JAVA_COMMON[@]}" -Xms32m -Xmx${PACKER_HEAP}m \
        -cp "libs/*:modules/packer-3.0.jar" net.swofty.packer.HypixelPackServer
    wait_port 7270 240 "$(pid_of packer)" || fail "Pack server failed to open port 7270 - see $LOGS/packer.out.log"
    echo "  up (pid $(pid_of packer))"
fi

# ---- 6. Game servers ----
echo "[6/7] Game servers (Lobby, SkyBlock Hub, SkyBlock Island - first boot takes 1-3 min on a phone)"
start_game() {
    local name="$1" type="$2" heap="$3" max="$4"
    if pid_alive "$name"; then
        echo "  $name already running (pid $(pid_of "$name"))"
        return 0
    fi
    # Game servers run inside the Ubuntu proot rootfs with a Linux arm64 JDK:
    # .polar world loading needs zstd-jni's glibc shared library.
    ( cd "$ROOT" && HYPIXEL_RUNTIME="$ROOT" nohup proot-distro login ubuntu -- bash "$SCRIPT_DIR/run-game-inside.sh" "$type" "$heap" "$max" \
        > "$LOGS/$name.out.log" 2>&1 & echo $! > "$DATA/$name.pid" )
    echo "  starting $name (pid $(pid_of "$name"))"
}
start_game main MAIN_LOBBY "$LOBBY_HEAP" 50
start_game hub SKYBLOCK_HUB "$HUB_HEAP" 20
start_game island SKYBLOCK_ISLAND "$ISLAND_HEAP" 20

# ---- 7. Wait for readiness ----
echo "[7/7] Waiting for game servers to finish loading..."
for entry in "main:Main Lobby" "hub:SkyBlock Hub" "island:SkyBlock Island"; do
    name="${entry%%:*}"
    label="${entry#*:}"
    if wait_log "$name" 420; then
        line="$(grep "Started server on port" "$LOGS/$name.out.log" | tail -n 1)"
        echo "  $label: $line"
    else
        echo "  $label did NOT become ready. Last log lines:"
        tail -n 12 "$LOGS/$name.out.log" 2>/dev/null | sed 's/^/    /'
        tail -n 8 "$LOGS/$name.err.log" 2>/dev/null | sed 's/^/    /'
        fail "$label failed to start - see $LOGS/$name.out.log"
    fi
done

# ---- 8. Remaining server types ----
if [ "${SKIP_EXTRA:-0}" != "1" ]; then
    echo "[extra] Starting SkyBlock areas and BedWars/SkyWars servers..."
    bash "$SCRIPT_DIR/start-extra.sh"
fi

echo ""
echo "Server is up. Connect your Minecraft client to <phone-ip>:25565 (offline mode)."
echo "Tip: if the phone is on Tailscale, use the phone's Tailscale IP or MagicDNS name."
