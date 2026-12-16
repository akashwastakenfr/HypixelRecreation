# HypixelRecreation on Termux (Android)

Runs the same Java artifacts as the Windows setup; only the launchers and database binaries differ.

## What runs where

| Service | Source | Port |
|---|---|---|
| Java (proxy, limbo, packer, game servers) | `pkg install openjdk-25` (Termux package, 25.0.5.1) | 25565, 65535, 7270, 20000+ |
| Redis | `pkg install redis` (Termux package, 8.12.x) | 6379 |
| MongoDB | Official Linux arm64 `mongod` inside an Ubuntu `proot-distro` rootfs (no Termux package exists) | 27017 |
| Packer/limbo assets | Bundle/`configuration/` from the PC runtime | - |

The build stays on GitHub Actions (x86_64 Linux compiling architecture-neutral Java bytecode), so no cross-compilation is needed.

## Phone requirements

- 6 GB+ physical RAM recommended (a 6 GB + "virtual RAM extension" phone works; the extension is flash swap, don't count it).
- Run the Minecraft **client on another device** (PC), server only on the phone.
- Install Termux from F-Droid or GitHub, not the stale Play Store build.
- Keep the phone on charger; Android suspends background apps aggressively.

## One-time setup (in Termux)

```bash
pkg install -y git
git clone -b termux https://github.com/akashwastakenfr/HypixelRecreation.git
cd HypixelRecreation
bash termux/install.sh
```

`install.sh` installs `openjdk-25 redis aria2 zstd tar curl proot-distro`, sets up Ubuntu proot with OpenSSL/curl libs, and drops the arm64 `mongod` at `~/tools/mongo/mongod`.

Then copy the runtime from the PC to `~/HypixelRuntime` on the phone. Easiest over USB:

```powershell
# Windows, phone in File Transfer mode
adb push C:\Users\akash\HypixelRuntime /sdcard/HypixelRuntime
```

```bash
# Termux
termux-setup-storage
cp -r /sdcard/HypixelRuntime ~/HypixelRuntime
rm -rf ~/HypixelRuntime/data ~/HypixelRuntime/logs   # optional fresh start
```

(You can delete `~/HypixelRuntime/proxy` and `~/HypixelRuntime/plugins` duplicates and the Windows-only `data/*.pid` files; `libs/`, `modules/`, `configuration/`, `velocity.jar`, `velocity.toml`, `forwarding.secret`, `main-classes.properties` are what matter.)

## Start / stop / status

```bash
bash termux/start.sh      # MongoDB -> Redis -> Limbo -> Velocity -> Packer -> Lobby/Hub/Island
bash termux/status.sh
bash termux/stop.sh
```

`start.sh` acquires `termux-wake-lock`, skips anything already listening/running, writes logs to `~/HypixelRuntime/logs/` and pid files to `~/HypixelRuntime/data/`. Heaps default to phone-friendly sizes (`HUB_HEAP=768`, `ISLAND_HEAP=576`, `LOBBY_HEAP=384`, `VELOCITY_HEAP=256`, `PACKER_HEAP=192`, `LIMBO_HEAP=64`, `REDIS_MB=64`, `MONGO_CACHE_MB=128`) and can be overridden per run, e.g. `HUB_HEAP=896 bash termux/start.sh`.

## Android quirks

- Disable battery optimisation for Termux (Settings -> Apps -> Termux -> Battery -> Unrestricted).
- Android 12+ has a "phantom process killer". Six Java processes are usually under the default limit of 32, but if processes disappear with no Java exception, run once over adb: `adb shell settings put global settings_enable_monitor_phantom_procs false`.
- If Netty native transports fail on Android, Minestom/Velocity fall back to NIO automatically; no extra flags needed.
- Tailscale: install the Tailscale Android app on the phone, join your tailnet, then connect Minecraft from the PC to the phone's Tailscale IP (`100.x.y.z:25565`).
