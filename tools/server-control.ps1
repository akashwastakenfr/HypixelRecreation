# Starts, stops or reports the whole HypixelRecreation runtime.
# Called by start-server.bat in the repo root:
#   start-server.bat            -> start everything (skips what's already up)
#   start-server.bat stop       -> stop everything
#   start-server.bat status     -> show what is running

param(
    [ValidateSet("start", "stop", "status")]
    [string]$Action = "start",
    [string]$Root = "$env:USERPROFILE\HypixelRuntime",
    [string]$Mongod = "$env:USERPROFILE\tools\mongo\mongod.exe",
    [string]$Redis = "$env:USERPROFILE\tools\redis\redis-server.exe",
    [int]$MongoCacheMb = 256,
    [int]$RedisMaxMb = 96
)

$ErrorActionPreference = "Stop"
$tools = $PSScriptRoot
$dataDir = Join-Path $Root "data"
$logDir = Join-Path $Root "logs"
New-Item -ItemType Directory -Force $dataDir, $logDir | Out-Null

function Resolve-Java {
    $candidates = @()
    if ($env:JAVA_HOME) { $candidates += (Join-Path $env:JAVA_HOME "bin\java.exe") }
    $adoptium = "C:\Program Files\Eclipse Adoptium"
    if (Test-Path $adoptium) {
        $candidates += Get-ChildItem $adoptium -Directory -Filter "jdk-*" |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName "bin\java.exe" }
    }
    foreach ($candidate in $candidates) {
        if (Test-Path $candidate) { return $candidate }
    }
    $cmd = Get-Command java -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "No java.exe found. Install a JDK 25 or set JAVA_HOME."
}

function Test-Port([int]$Port, [int]$TimeoutMs = 800) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) { return $false }
        $client.EndConnect($async)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Get-PidFile([string]$Name) {
    $file = Join-Path $dataDir "$Name.pid"
    if (-not (Test-Path $file)) { return $null }
    try { return [int](Get-Content $file -Raw).Trim() } catch { return $null }
}

function Test-Alive([string]$Name) {
    $procId = Get-PidFile $Name
    if (-not $procId) { return $false }
    return [bool](Get-Process -Id $procId -ErrorAction SilentlyContinue)
}

function Stop-Named([string]$Name, [string]$Label) {
    $procId = Get-PidFile $Name
    $file = Join-Path $dataDir "$Name.pid"
    if ($procId) {
        $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
        if ($proc) {
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            Write-Host "  stopped $Label (pid $procId)"
        }
    }
    if (Test-Path $file) { Remove-Item $file -Force -ErrorAction SilentlyContinue }
}

function Wait-Port([int]$Port, [int]$TimeoutSec, [string]$Label, $Process = $null) {
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if (Test-Port $Port) { return $true }
        if ($Process -and $Process.HasExited) { return $false }
        Start-Sleep -Milliseconds 700
    }
    return (Test-Port $Port)
}

function Start-Logged([string]$Java, [string[]]$JavaArgs, [string]$WorkDir, [string]$LogName, [string]$PidName) {
    $out = Join-Path $logDir "$LogName.out.log"
    $err = Join-Path $logDir "$LogName.err.log"
    $proc = Start-Process -FilePath $Java -ArgumentList $JavaArgs -WorkingDirectory $WorkDir `
        -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    Set-Content (Join-Path $dataDir "$PidName.pid") $proc.Id
    return $proc
}

function Wait-LogReady($Process, [string]$LogName, [string]$Label, [int]$TimeoutSec) {
    $out = Join-Path $logDir "$LogName.out.log"
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if (Test-Path $out) {
            try {
                $hit = Select-String -Path $out -Pattern "Started server on port" -Quiet -ErrorAction SilentlyContinue
                if ($hit) { return $true }
            } catch { }
        }
        if ($Process.HasExited) { return $false }
        Start-Sleep -Milliseconds 1000
    }
    return $false
}

function Show-Status {
    Write-Host ""
    Write-Host "Service status"
    foreach ($entry in @(
        @{ Name = "mongod";   Port = 27017; Label = "MongoDB" },
        @{ Name = "redis";    Port = 6379;  Label = "Redis" },
        @{ Name = "limbo";    Port = 65535; Label = "PicoLimbo" },
        @{ Name = "velocity"; Port = 25565; Label = "Velocity proxy" },
        @{ Name = "packer";   Port = 7270;  Label = "Pack server" },
        @{ Name = "lobby";    Port = 0;     Label = "Prototype Lobby" },
        @{ Name = "hub";      Port = 0;     Label = "SkyBlock Hub" },
        @{ Name = "island";   Port = 0;     Label = "SkyBlock Island" }
    )) {
        $portOpen = if ($entry.Port -gt 0) { Test-Port $entry.Port } else { $false }
        $alive = (Test-Alive $entry.Name) -or $portOpen
        $portText = if ($entry.Port -gt 0) { if ($portOpen) { "port $($entry.Port) open" } else { "port $($entry.Port) closed" } } else { "" }
        $rss = ""
        $procId = Get-PidFile $entry.Name
        if ($alive -and $procId) {
            $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
            if ($p) { $rss = "{0:N0} MB" -f ($p.WorkingSet64 / 1MB) }
        }
        $state = if ($alive) { "RUNNING" } else { "stopped" }
        Write-Host ("  {0,-18} {1,-8} {2,-18} {3}" -f $entry.Label, $state, $portText, $rss)
    }
    $javaProcs = Get-Process java -ErrorAction SilentlyContinue
    if ($javaProcs) {
        Write-Host ("  Total Java RSS: {0:N0} MB" -f (($javaProcs | Measure-Object WorkingSet64 -Sum).Sum / 1MB))
    }
}

if ($Action -eq "status") {
    Show-Status
    return
}

if ($Action -eq "stop") {
    Write-Host "Stopping game servers, proxy, limbo and pack server..."
    foreach ($name in @(
        @{ Id = "lobby"; Label = "Prototype Lobby" },
        @{ Id = "hub"; Label = "SkyBlock Hub" },
        @{ Id = "island"; Label = "SkyBlock Island" },
        @{ Id = "packer"; Label = "Pack server" },
        @{ Id = "velocity"; Label = "Velocity proxy" },
        @{ Id = "limbo"; Label = "PicoLimbo" }
    )) {
        Stop-Named $name.Id $name.Label
    }
    & (Join-Path $tools "start-db.ps1") -Stop -Root $Root -Mongod $Mongod -Redis $Redis
    if (Test-Port 27017) { Get-Process mongod -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue; Write-Host "  stopped MongoDB (pid $($_.Id))" } }
    if (Test-Port 6379) { Get-Process redis-server -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue; Write-Host "  stopped Redis (pid $($_.Id))" } }
    Write-Host "Everything stopped."
    return
}

# ---- start ----
if (-not (Test-Path (Join-Path $Root "velocity.jar"))) { throw "Missing $Root\velocity.jar - run tools\setup-runtime.ps1 first." }
if (-not (Test-Path (Join-Path $Root "modules\loader-3.0.jar"))) { throw "Missing $Root\modules\loader-3.0.jar - run tools\fetch-bundle.ps1 first." }
if (-not (Test-Path (Join-Path $Root "main-classes.properties"))) { throw "Missing $Root\main-classes.properties - run tools\fetch-bundle.ps1 first." }

$java = Resolve-Java
Write-Host "Using Java: $java"
$env:FORWARDING_SECRET = (Get-Content (Join-Path $Root "forwarding.secret") -Raw).Trim()

# 1. Databases
Write-Host ""
Write-Host "[1/6] Databases (MongoDB cache ${MongoCacheMb}MB, Redis cap ${RedisMaxMb}MB)"
& (Join-Path $tools "start-db.ps1") -Root $Root -Mongod $Mongod -Redis $Redis -MongoCacheMb $MongoCacheMb -RedisMaxMb $RedisMaxMb

# 2. PicoLimbo
Write-Host "[2/6] PicoLimbo (port 65535)"
if (Test-Port 65535) {
    Write-Host "  already listening on 65535"
} else {
    $p = Start-Logged $java @("-Xms32m", "-Xmx128m", "-jar", "PicoLimbo.jar", "--config", "server.toml") (Join-Path $Root "configuration") "limbo" "limbo"
    if (-not (Wait-Port 65535 60 "PicoLimbo" $p)) { throw "PicoLimbo failed to open port 65535 - see $logDir\limbo.out.log" }
    Write-Host "  up (pid $($p.Id))"
}

# 3. Velocity proxy
Write-Host "[3/6] Velocity proxy (port 25565)"
if (Test-Port 25565) {
    Write-Host "  already listening on 25565"
} else {
    $p = Start-Logged $java @("-Xms64m", "-Xmx512m", "-XX:+UseSerialGC", "-XX:-UsePerfData", "-Dfile.encoding=UTF-8", "-jar", "velocity.jar") $Root "velocity" "velocity"
    if (-not (Wait-Port 25565 180 "Velocity" $p)) { throw "Velocity failed to open port 25565 - see $logDir\velocity.out.log" }
    Write-Host "  up (pid $($p.Id))"
}

# 4. Pack server (lobby and skyblock resource packs)
Write-Host "[4/6] Pack server (port 7270)"
if (Test-Port 7270) {
    Write-Host "  already listening on 7270"
} else {
    $p = Start-Logged $java @("-Xms64m", "-Xmx400m", "-XX:+UseSerialGC", "-XX:-UsePerfData", "-Dfile.encoding=UTF-8", "-cp", "libs/*;modules/packer-3.0.jar", "net.swofty.packer.HypixelPackServer") $Root "packer" "packer"
    if (-not (Wait-Port 7270 150 "Pack server" $p)) { throw "Pack server failed to open port 7270 - see $logDir\packer.out.log" }
    Write-Host "  up (pid $($p.Id))"
}

# 5. Game servers
Write-Host "[5/6] Game servers (Lobby, SkyBlock Hub, SkyBlock Island - first boot takes 60-120s)"
$gameServers = @(
    @{ PidName = "lobby";  Type = "PROTOTYPE_LOBBY";  Heap = "700m";  Max = "50"; Label = "Prototype Lobby" },
    @{ PidName = "hub";    Type = "SKYBLOCK_HUB";     Heap = "1100m"; Max = "20"; Label = "SkyBlock Hub" },
    @{ PidName = "island"; Type = "SKYBLOCK_ISLAND";  Heap = "1000m"; Max = "20"; Label = "SkyBlock Island" }
)
$started = @()
foreach ($gs in $gameServers) {
    if (Test-Alive $gs.PidName) {
        Write-Host "  $($gs.Label) already running (pid $(Get-PidFile $gs.PidName))"
        continue
    }
    $args = @(
        "-Xms128m", "-Xmx$($gs.Heap)", "-XX:+UseSerialGC", "-XX:-UsePerfData", "-XX:+ExitOnOutOfMemoryError",
        "-Dfile.encoding=UTF-8", "-Duser.timezone=UTC", "-Djava.net.preferIPv4Stack=true", "--enable-native-access=ALL-UNNAMED",
        "-cp", "libs/*;modules/loader-3.0.jar", "net.swofty.loader.Hypixel", $gs.Type, "--max-players", $gs.Max
    )
    $proc = Start-Logged $java $args $Root $gs.PidName $gs.PidName
    $started += [pscustomobject]@{ Config = $gs; Process = $proc }
    Write-Host "  starting $($gs.Label) (pid $($proc.Id))"
    Start-Sleep -Milliseconds 1500
}

# 6. Wait for each freshly started game server
Write-Host "[6/6] Waiting for game servers to finish loading..."
foreach ($entry in $started) {
    $ready = Wait-LogReady $entry.Process $entry.Config.PidName $entry.Config.Label 240
    if (-not $ready) {
        $log = Join-Path $logDir "$($entry.Config.PidName).out.log"
        Write-Host "  $($entry.Config.Label) did NOT become ready. Last log lines:"
        if (Test-Path $log) { Get-Content $log -Tail 12 | ForEach-Object { Write-Host "    $_" } }
        $errLog = Join-Path $logDir "$($entry.Config.PidName).err.log"
        if (Test-Path $errLog) { Get-Content $errLog -Tail 8 | ForEach-Object { Write-Host "    $_" } }
        throw "$($entry.Config.Label) failed to start - see $log"
    }
    $line = (Select-String -Path (Join-Path $logDir "$($entry.Config.PidName).out.log") -Pattern "Started server on port" | Select-Object -Last 1).Line
    Write-Host "  $($entry.Config.Label): $line"
}

Write-Host ""
Write-Host "Server is up. Connect to localhost:25565 (Minecraft Java, offline mode)."
Show-Status
