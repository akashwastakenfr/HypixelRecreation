# Lays out a local runtime directory without Docker.
#   runtime/libs, runtime/modules, runtime/proxy  <- fetch-bundle.ps1
#   runtime/configuration                         <- this repo + world assets
#   runtime/velocity.jar, runtime/plugins/        <- fetched here

param(
    [string]$Dest = "$env:USERPROFILE\HypixelRecreation\runtime",
    [string]$Repo = "C:\Users\akash\HypixelRecreation"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
New-Item -ItemType Directory -Force $Dest | Out-Null

function Get-File($Uri, $OutFile, $Header = @{}) {
    if ((Test-Path $OutFile) -and (Get-Item $OutFile).Length -gt 0) {
        Write-Host "cached: $OutFile"
        return
    }
    Write-Host "downloading: $Uri"
    Invoke-WebRequest -Uri $Uri -OutFile "$OutFile.part" -UseBasicParsing -Headers $Header
    Move-Item "$OutFile.part" $OutFile -Force
}

# --- Velocity (stock, the project only adds a plugin) ---
$velocity = Join-Path $Dest "velocity.jar"
if (-not (Test-Path $velocity)) {
    $ua = @{ "User-Agent" = "HypixelRecreation-local/1.0" }
    $project = Invoke-RestMethod "https://fill.papermc.io/v3/projects/velocity" -Headers $ua
    $version = $project.versions.PSObject.Properties.Value |
        ForEach-Object { $_ } | Where-Object { $_ -match '^\d+\.\d+\.\d+$' } | Select-Object -First 1
    if (-not $version) { throw "no stable Velocity version found" }

    $builds = Invoke-RestMethod "https://fill.papermc.io/v3/projects/velocity/versions/$version/builds" -Headers $ua
    $build = $builds | Where-Object { $_.channel -eq "STABLE" } | Select-Object -First 1
    if (-not $build) { throw "no stable Velocity build for $version" }

    $download = $build.downloads."server:default"
    Get-File $download.url $velocity $ua

    $actual = (Get-FileHash $velocity -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $download.checksums.sha256) {
        Remove-Item $velocity
        throw "velocity sha256 mismatch (got $actual)"
    }
    Write-Host "velocity $version build $($build.id) verified"
}

# --- SkyBlockProxy plugin ---
$plugins = Join-Path $Dest "plugins"
New-Item -ItemType Directory -Force $plugins | Out-Null
$proxyJar = Join-Path $Dest "proxy\SkyBlockProxy.jar"
if (Test-Path $proxyJar) {
    Copy-Item $proxyJar (Join-Path $plugins "SkyBlockProxy.jar") -Force
    Write-Host "SkyBlockProxy.jar installed into plugins/"
} else {
    Write-Warning "runtime/proxy/SkyBlockProxy.jar missing - run fetch-bundle.ps1 first"
}

# --- Worlds (not in git) ---
$worldZip = Join-Path $env:TEMP "world-assets.zip"
$config = Join-Path $Dest "configuration"
$worldDir = Join-Path $config "world"
if (-not (Test-Path (Join-Path $worldDir "*"))) {
    New-Item -ItemType Directory -Force $config | Out-Null
    Get-File "https://github.com/Swofty-Developments/HypixelRecreation/releases/download/world-assets/world-assets.zip" $worldZip
    $tmp = Join-Path $env:TEMP "world-assets"
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $worldZip -DestinationPath $tmp -Force
    # archive root may or may not be nested
    $src = if (Test-Path (Join-Path $tmp "world")) { $tmp } else { (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName }
    Copy-Item (Join-Path $src "*") $config -Recurse -Force
    Remove-Item $tmp -Recurse -Force
    Write-Host "world assets extracted into configuration/"
} else {
    Write-Host "world assets already present"
}

# --- Configuration from this repo ---
if (Test-Path (Join-Path $Repo "configuration")) {
    Copy-Item (Join-Path $Repo "configuration\*") $config -Recurse -Force
    Write-Host "configuration/ synced from repo"
} else {
    Write-Warning "repo configuration/ not found at $Repo"
}

# Local overrides: container hostnames -> localhost.
$configYml = Join-Path $config "config.yml"
if (-not (Test-Path $configYml)) {
    Copy-Item (Join-Path $config "config.docker.yml") $configYml -Force
}
(Get-Content $configYml -Raw) `
    -replace 'mongodb://mongodb', 'mongodb://127.0.0.1' `
    -replace 'redis://redis:6379', 'redis://127.0.0.1:6379' `
    -replace 'host-name: pico_limbo', 'host-name: 127.0.0.1' `
    | Set-Content $configYml -NoNewline

$secret = (Select-String -Path $configYml -Pattern '^velocity-secret:\s*(.+)$').Matches.Groups[1].Value.Trim()
if (-not $secret) { throw "velocity-secret missing from $configYml" }
[IO.File]::WriteAllText((Join-Path $Dest "forwarding.secret"), $secret)

if (-not (Test-Path (Join-Path $Dest "velocity.toml")) -and (Test-Path (Join-Path $config "velocity.toml"))) {
    Copy-Item (Join-Path $config "velocity.toml") (Join-Path $Dest "velocity.toml")
}

$limbo = (Get-ChildItem (Join-Path $config "limbo.schem") -ErrorAction SilentlyContinue)
if (-not $limbo) { Write-Warning "configuration/limbo.schem missing - game server will refuse to start" }

$total = (Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum
Write-Host ("runtime ready: {0} ({1:N0} MB)" -f $Dest, ($total / 1MB))
