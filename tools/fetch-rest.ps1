# Downloads the remaining runtime pieces with aria2 (multi-connection),
# because single-stream throughput on this link is ~160 KB/s while 16
# connections reach ~1.3 MB/s.

param(
    [string]$Root = "$env:USERPROFILE\HypixelRuntime",
    [string]$Aria = "$env:USERPROFILE\tools\aria2\aria2-1.37.0-win-64bit-build1\aria2c.exe",
    [string]$MongoDir = "$env:USERPROFILE\tools\mongo"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
New-Item -ItemType Directory -Force $Root, $MongoDir | Out-Null

function Get-Aria($url, $outFile, $dir) {
    if ((Test-Path $outFile) -and (Get-Item $outFile).Length -gt 0) {
        Write-Host "cached: $outFile"
        return
    }
    & $Aria -x 16 -s 16 -k 1M --file-allocation=none --max-tries=10 --retry-wait=2 `
        --timeout=20 --console-log-level=warn --summary-interval=30 -c `
        -d $dir -o (Split-Path $outFile -Leaf) --header="User-Agent: aria2" $url
    if ($LASTEXITCODE -ne 0) { throw "aria2 failed for $url (exit $LASTEXITCODE)" }
}

# --- Velocity ---
$velocity = Join-Path $Root "velocity.jar"
if (-not (Test-Path $velocity)) {
    $ua = @{ "User-Agent" = "HypixelRecreation-local/1.0" }
    $project = Invoke-RestMethod "https://fill.papermc.io/v3/projects/velocity" -Headers $ua
    $version = $project.versions.PSObject.Properties.Value |
        ForEach-Object { $_ } | Where-Object { $_ -match '^\d+\.\d+\.\d+$' } | Select-Object -First 1
    $builds = Invoke-RestMethod "https://fill.papermc.io/v3/projects/velocity/versions/$version/builds" -Headers $ua
    $build = $builds | Where-Object { $_.channel -eq "STABLE" } | Select-Object -First 1
    $dl = $build.downloads."server:default"
    Get-Aria $dl.url $velocity $Root
    $actual = (Get-FileHash $velocity -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $dl.checksums.sha256) { throw "velocity sha256 mismatch" }
    Write-Host "velocity $version build $($build.id) verified"
} else { Write-Host "velocity.jar present" }

# --- World assets (needed by the game server) ---
$worldZip = Join-Path $env:TEMP "world-assets.zip"
$config = Join-Path $Root "configuration"
$worldDir = Join-Path $config "world"
if (-not (Test-Path $worldDir)) {
    Get-Aria "https://github.com/Swofty-Developments/HypixelRecreation/releases/download/world-assets/world-assets.zip" $worldZip $env:TEMP
    $tmp = Join-Path $env:TEMP "world-assets"
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $worldZip -DestinationPath $tmp -Force
    New-Item -ItemType Directory -Force $config | Out-Null
    $src = if (Test-Path (Join-Path $tmp "world")) { $tmp } else { (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName }
    Copy-Item (Join-Path $src "*") $config -Recurse -Force
    Remove-Item $tmp -Recurse -Force
    Remove-Item $worldZip -Force
    Write-Host "world assets installed: $((Get-ChildItem $worldDir -File | Measure-Object).Count) files"
} else { Write-Host "world assets present" }

# --- mongod ---
$mongod = Join-Path $MongoDir "mongod.exe"
if (-not (Test-Path $mongod)) {
    $zip = Join-Path $env:TEMP "mongodb-4.4.29.zip"
    Get-Aria "https://fastdl.mongodb.org/windows/mongodb-windows-x86_64-4.4.29.zip" $zip $env:TEMP
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    $entry = $z.Entries | Where-Object { $_.FullName -match 'bin/mongod\.exe$' } | Select-Object -First 1
    if (-not $entry) { $z.Dispose(); throw "mongod.exe not in archive" }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $mongod, $true)
    $z.Dispose()
    Remove-Item $zip -Force
    Write-Host "mongod extracted: $([math]::Round((Get-Item $mongod).Length/1MB,1)) MB"
} else { Write-Host "mongod present" }

Write-Host "all downloads complete"
