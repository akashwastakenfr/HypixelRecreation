#!/data/data/com.termux/files/usr/bin/bash
# Termux bootstrap for HypixelRecreation (run once inside Termux).
set -euo pipefail

pkg update -y
pkg install -y openjdk-25 redis aria2 zstd tar curl proot-distro git

echo "java: $(java -version 2>&1 | head -n 1)"
echo "redis: $(redis-server --version)"

# Ubuntu proot rootfs (glibc userland for MongoDB and the game servers).
if ! proot-distro list --installed 2>/dev/null | grep -q ubuntu; then
    proot-distro install ubuntu
fi
proot-distro login ubuntu -- bash -lc "apt-get update -y && apt-get install -y libssl3t64 libcurl4t64 ca-certificates"

# MongoDB has no Termux package. Official arm64 builds >= 4.4.19 require
# ARMv8.2-A LSE atomics, which many Android big.LITTLE CPUs do not expose.
# 4.4.18 is the last ARMv8.0-compatible build; it needs libssl1.1.
MONGOD="$HOME/tools/mongo/mongod"
if [ ! -x "$MONGOD" ]; then
    mkdir -p "$HOME/tools/mongo" "$HOME/tools/downloads"
    cd "$HOME/tools/downloads"
    aria2c -x 16 -s 16 -k 1M --file-allocation=none --max-tries=15 --timeout=20 --console-log-level=warn \
        -o mongod4418.tgz --header="User-Agent: aria2" \
        "https://fastdl.mongodb.org/linux/mongodb-linux-aarch64-ubuntu2004-4.4.18.tgz"
    rm -rf ext && mkdir -p ext
    tar -xzf mongod4418.tgz -C ext --wildcards '*/bin/mongod' 2>/dev/null || tar -xzf mongod4418.tgz -C ext
    BIN="$(find ext -path '*/bin/mongod' -type f | head -n 1)"
    [ -n "$BIN" ] || { echo "mongod binary not found in archive"; exit 1; }
    cp "$BIN" "$MONGOD" && chmod +x "$MONGOD"
    rm -rf ext mongod4418.tgz
fi

DEB="libssl1.1_1.1.1f-1ubuntu4.4_arm64.deb"
if [ ! -f "$HOME/tools/downloads/$DEB" ]; then
    curl -fL --retry 5 -o "$HOME/tools/downloads/$DEB" \
        "https://old-releases.ubuntu.com/ubuntu/pool/main/o/openssl/$DEB"
fi
proot-distro login ubuntu -- bash -lc "dpkg -i '$HOME/tools/downloads/$DEB'"

# Linux arm64 JDK 25 for the game servers: .polar worlds load zstd-jni's
# glibc shared library, which cannot be dlopen'd under Android bionic.
if [ ! -x "$HOME/tools/jdk25/bin/java" ]; then
    mkdir -p "$HOME/tools/jdk25" "$HOME/tools/downloads"
    cd "$HOME/tools/downloads"
    aria2c -x 16 -s 16 -k 1M --file-allocation=none --max-tries=15 --timeout=20 --console-log-level=warn \
        -o jdk25.tar.gz --header="User-Agent: aria2" \
        "https://api.adoptium.net/v3/binary/latest/25/ga/linux/aarch64/jdk/hotspot/normal/eclipse"
    tar -xzf jdk25.tar.gz -C "$HOME/tools/jdk25" --strip-components=1
    rm -f jdk25.tar.gz
fi

echo "Termux dependencies installed."
echo "Next: copy the runtime (including plugins/SkyBlockProxy.jar) to ~/HypixelRuntime and run: bash termux/start.sh"
