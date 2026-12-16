param(
    [string]$RunId = "latest",
    [string]$Dest = "$env:USERPROFILE\HypixelRecreation\runtime"
)

$ErrorActionPreference = "Stop"
$repo = "akashwastakenfr/HypixelRecreation"
$zstd = "$env:USERPROFILE\tools\zstd\zstd-v1.6.0-win64\zstd.exe"
$tmp = Join-Path $env:TEMP "hypixel-bundle"

if (-not (Test-Path $zstd)) { throw "zstd not found at $zstd" }

if ($RunId -eq "latest") {
    $RunId = gh run list -R $repo -L 1 --json databaseId --jq '.[0].databaseId'
    if (-not $RunId) { throw "no workflow run found" }
}

Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $tmp | Out-Null

Write-Host "Downloading run $RunId..."
gh run download $RunId -R $repo -n hypixel-bundle-zst -D $tmp
if ($LASTEXITCODE -ne 0) { throw "artifact download failed" }

$zstFile = Get-ChildItem $tmp -Recurse -Filter *.zst | Select-Object -First 1
if (-not $zstFile) { throw "no .zst in artifact" }

Write-Host ("Compressed: {0:N1} MB" -f ($zstFile.Length / 1MB))
& $zstd -d -f -q --long=27 "$($zstFile.FullName)" -o "$tmp\bundle.tar"
if ($LASTEXITCODE -ne 0) { throw "zstd decompression failed" }

New-Item -ItemType Directory -Force $Dest | Out-Null
tar -xf "$tmp\bundle.tar" -C $Dest
if ($LASTEXITCODE -ne 0) { throw "tar extraction failed" }

$inner = Join-Path $Dest "bundle"
if (Test-Path $inner) {
    Get-ChildItem $inner -Force | ForEach-Object { Move-Item $_.FullName -Destination $Dest -Force }
    Remove-Item $inner -Recurse -Force
}

$sums = Join-Path $Dest "SHA256SUMS.txt"
if (Test-Path $sums) {
    $bad = 0
    Get-Content $sums | ForEach-Object {
        if ($_ -match '^([0-9a-f]{64})\s+\*?\.?/?(.+)$') {
            $expected = $Matches[1]
            $file = Join-Path $Dest $Matches[2]
            if (Test-Path $file) {
                $actual = (Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
                if ($actual -ne $expected) { Write-Warning "hash mismatch: $($Matches[2])"; $bad++ }
            }
        }
    }
    if ($bad -eq 0) { Write-Host "Checksums OK" } else { throw "$bad files failed checksum" }
}

$total = (Get-ChildItem $Dest -Recurse -File | Measure-Object Length -Sum).Sum
Write-Host ("Unpacked to {0} - {1:N1} MB, {2} module jars, {3} libs" -f `
    $Dest, ($total / 1MB), `
    (Get-ChildItem (Join-Path $Dest "modules") -File -ErrorAction SilentlyContinue).Count, `
    (Get-ChildItem (Join-Path $Dest "libs") -File -ErrorAction SilentlyContinue).Count)
