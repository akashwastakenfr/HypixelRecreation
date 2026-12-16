#!/bin/bash
# Runs a game server inside the Ubuntu proot rootfs.
# Native Android (bionic) cannot load zstd-jni's glibc library used by .polar worlds.
TYPE="$1"
HEAP="$2"
MAX="$3"
ROOT="${HYPIXEL_RUNTIME:-/data/data/com.termux/files/home/HypixelRuntime}"
JAVA="${JAVA_BIN:-/data/data/com.termux/files/home/tools/jdk25/bin/java}"
cd "$ROOT" || exit 1
export FORWARDING_SECRET="$(tr -d '\r\n' < forwarding.secret)"
exec "$JAVA" \
  -Xms64m -Xmx${HEAP}m -XX:+UseSerialGC -XX:-UsePerfData -XX:+ExitOnOutOfMemoryError \
  -Dfile.encoding=UTF-8 -Duser.timezone=UTC -Djava.net.preferIPv4Stack=true \
  --enable-native-access=ALL-UNNAMED \
  -cp "libs/*:modules/loader-3.0.jar" net.swofty.loader.Hypixel "$TYPE" --max-players "$MAX"
