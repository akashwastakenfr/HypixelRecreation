#!/data/data/com.termux/files/usr/bin/bash
# Shows what the Termux server stack is currently running.
set -uo pipefail

ROOT="${HYPIXEL_RUNTIME:-$HOME/HypixelRuntime}"
DATA="$ROOT/data"

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null && exec 3>&-; }

pid_of() { [ -f "$DATA/$1.pid" ] && cat "$DATA/$1.pid" 2>/dev/null || true; }

echo ""
echo "Service status (runtime: $ROOT)"
for row in \
    "mongod:MongoDB:27017" \
    "redis:Redis:6379" \
    "limbo:PicoLimbo:65535" \
    "velocity:Velocity proxy:25565" \
    "packer:Pack server:7270" \
    "lobby:Prototype Lobby:0" \
    "hub:SkyBlock Hub:0" \
    "island:SkyBlock Island:0"; do
    name="${row%%:*}"
    rest="${row#*:}"
    label="${rest%%:*}"
    port="${rest#*:}"
    pid="$(pid_of "$name")"
    alive=0
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then alive=1; fi
    if [ "$port" != "0" ] && port_open "$port"; then alive=1; fi
    if [ "$alive" -eq 1 ]; then state="RUNNING"; else state="stopped"; fi
    port_text=""
    if [ "$port" != "0" ]; then
        if port_open "$port"; then port_text="port $port open"; else port_text="port $port closed"; fi
    fi
    printf "  %-18s %-8s %-16s pid=%s\n" "$label" "$state" "$port_text" "${pid:--}"
done
running_services=$(pgrep -f "modules/service\." 2>/dev/null | wc -l | tr -d ' ')
printf "  %-18s %s/14\n" "Backend services" "$running_services"
extra_alive=0
for pidfile in "$DATA"/extra-*.pid; do
    [ -f "$pidfile" ] || continue
    p="$(cat "$pidfile" 2>/dev/null || true)"
    if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then extra_alive=$((extra_alive + 1)); fi
done
printf "  %-18s %s\n" "Extra servers" "$extra_alive"
