# Starts (or stops) the two databases the stack needs, tuned for a small machine.
# mongod is cache-capped; redis is memory-capped. Nothing is installed as a service.

param(
    [switch]$Stop,
    [string]$Root = "$env:USERPROFILE\HypixelRuntime",
    [string]$Mongod = "$env:USERPROFILE\tools\mongo\mongod.exe",
    [string]$Redis = "$env:USERPROFILE\tools\redis\redis-server.exe",
    [int]$MongoCacheMb = 256,
    [int]$RedisMaxMb = 96
)

$ErrorActionPreference = "Stop"
$dataDir = Join-Path $Root "data"
$logDir = Join-Path $Root "logs"
New-Item -ItemType Directory -Force $dataDir, $logDir, (Join-Path $dataDir "mongo"), (Join-Path $dataDir "redis") | Out-Null

function Stop-ByPidFile($file, $name) {
    if (-not (Test-Path $file)) { Write-Host "$name not running"; return }
    $procId = [int](Get-Content $file -Raw)
    $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
    if ($p) { Stop-Process -Id $procId -Force; Write-Host "stopped $name (pid $procId)" } else { Write-Host "$name already gone" }
    Remove-Item $file -Force
}

$mongoPid = Join-Path $dataDir "mongod.pid"
$redisPid = Join-Path $dataDir "redis.pid"

if ($Stop) {
    Stop-ByPidFile $mongoPid "mongod"
    Stop-ByPidFile $redisPid "redis"
    return
}

function Test-Port($port, $timeoutSec = 30) {
    $deadline = (Get-Date).AddSeconds($timeoutSec)
    while ((Get-Date) -lt $deadline) {
        try {
            $client = [System.Net.Sockets.TcpClient]::new()
            $client.Connect("127.0.0.1", $port)
            $client.Close()
            return $true
        } catch { Start-Sleep -Milliseconds 400 }
    }
    return $false
}

# --- MongoDB ---
if (-not (Test-Path $Mongod)) { throw "mongod not found at $Mongod" }
if (-not (Test-Port 27017 1)) {
    $cfg = Join-Path $dataDir "mongod.yaml"
    $mongoDb = (Join-Path $dataDir "mongo").Replace('\', '/')
    $mongoLog = (Join-Path $logDir "mongod.log").Replace('\', '/')
    @"
storage:
  dbPath: "$mongoDb"
  wiredTiger:
    engineConfig:
      cacheSizeGB: $([math]::Round($MongoCacheMb / 1024, 3))
    collectionConfig:
      blockCompressor: snappy
systemLog:
  destination: file
  path: "$mongoLog"
  logAppend: true
net:
  bindIp: 127.0.0.1
  port: 27017
  ipv6: false
security:
  javascriptEnabled: false
"@ | Set-Content $cfg -Encoding ascii

    $p = Start-Process -FilePath $Mongod -ArgumentList @("--config", $cfg, "--quiet") -WindowStyle Hidden -PassThru `
        -RedirectStandardError (Join-Path $logDir "mongod.err.log") -RedirectStandardOutput (Join-Path $logDir "mongod.out.log")
    Set-Content $mongoPid $p.Id
    if (-not (Test-Port 27017 40)) { throw "mongod failed to open port 27017 - see $(Join-Path $logDir 'mongod.log')" }
    Write-Host "mongod up (pid $($p.Id), cache ${MongoCacheMb}MB)"
} else {
    Write-Host "mongod already listening on 27017"
    if (-not (Test-Path $mongoPid)) {
        $existing = Get-Process mongod -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existing) { Set-Content $mongoPid $existing.Id }
    }
}

# --- Redis ---
if (-not (Test-Path $Redis)) { throw "redis-server not found at $Redis" }
if (-not (Test-Port 6379 1)) {
    $redisLog = (Join-Path $logDir "redis.log").Replace('\', '/')
    $conf = Join-Path $dataDir "redis\redis.conf"
    @"
bind 127.0.0.1
port 6379
protected-mode yes
maxmemory ${RedisMaxMb}mb
maxmemory-policy allkeys-lru
save ""
appendonly no
databases 16
loglevel notice
logfile "$redisLog"
"@ | Set-Content $conf -Encoding ascii

    $p = Start-Process -FilePath $Redis -ArgumentList @($conf) -WorkingDirectory (Join-Path $dataDir "redis") -WindowStyle Hidden -PassThru `
        -RedirectStandardError (Join-Path $logDir "redis.err.log") -RedirectStandardOutput (Join-Path $logDir "redis.out.log")
    Set-Content $redisPid $p.Id
    if (-not (Test-Port 6379 30)) { throw "redis failed to open port 6379 - see $(Join-Path $logDir 'redis.log')" }
    Write-Host "redis up (pid $($p.Id), maxmemory ${RedisMaxMb}MB)"
} else {
    Write-Host "redis already listening on 6379"
    if (-not (Test-Path $redisPid)) {
        $existing = Get-Process redis-server -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existing) { Set-Content $redisPid $existing.Id }
    }
}

$procs = @()
foreach ($name in @("mongod", "redis-server")) {
    $procs += Get-Process $name -ErrorAction SilentlyContinue
}
$rss = ($procs | Measure-Object WorkingSet64 -Sum).Sum
Write-Host ("databases RSS: {0:N0} MB" -f ($rss / 1MB))
