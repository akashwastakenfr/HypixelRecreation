#!/data/data/com.termux/files/usr/bin/bash
# Termux bootstrap for HypixelRecreation (run once inside Termux).
set -euo pipefail

pkg update -y
pkg install -y openjdk-25 redis aria2 zstd tar curl proot-distro

echo "java: $(java -version 2>&1 | head -n 1)"
echo "redis: $(redis-server --version)"

# MongoDB has no Termux package. Run the official Linux arm64 build inside an
# Ubuntu proot rootfs; only mongod executes there.
if ! proot-distro list --installed 2>/dev/null | grep -q ubuntu; then
    proot-distro install ubuntu
fi
proot-distro login ubuntu -- bash -lc "apt-get update -y && apt-get install -y libssl3t64 libcurl4t64 ca-certificates"

MONGOD="$HOME/tools/mongo/mongod"
if [ ! -x "$MONGOD" ]; then
    mkdir -p "$HOME/tools/mongo" "$HOME/tools/downloads"
    TGZ="$HOME/tools/downloads/mongodb-linux-aarch64-ubuntu2404-8.0.14.tgz"
    if [ ! -f "$TGZ" ]; then
        echo "Downloading MongoDB arm64 build (this is the big one, ~400 MB)..."
        curl -fL --retry 5 -C - -o "$TGZ" \
            "https://fastdl.mongodb.org/linux/mongodb-linux-aarch64-ubuntu2404-8.0.14.tgz"
    fi
    TMP="$(mktemp -d)"
    tar -xzf "$TGZ" -C "$TMP"
    BIN="$(find "$TMP" -path '*/bin/mongod' -type f | head -n 1)"
    [ -n "$BIN" ] || { echo "mongod binary not found in archive"; exit 1; }
    cp "$BIN" "$MONGOD"
    chmod +x "$MONGOD"
    rm -rf "$TMP"
fi

echo "Termux dependencies installed."
echo "Next: copy the runtime to ~/HypixelRuntime and run: bash termux/start.sh"
