#!/bin/bash
# PicoLimbo inside the Ubuntu proot rootfs: its JNA native loader needs glibc.
ROOT="${HYPIXEL_RUNTIME:-/data/data/com.termux/files/home/HypixelRuntime}"
JAVA="${JAVA_BIN:-/data/data/com.termux/files/home/tools/jdk25/bin/java}"
export FORWARDING_SECRET="$(tr -d '\r\n' < "$ROOT/forwarding.secret")"
cd "$ROOT/configuration" || exit 1
exec "$JAVA" -Xms16m -Xmx80m -XX:+UseSerialGC -Dfile.encoding=UTF-8 \
  -jar PicoLimbo.jar --config server.toml
