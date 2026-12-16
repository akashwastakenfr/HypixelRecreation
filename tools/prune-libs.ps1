# Collapses libs/ down to one version per artifact.
# The bundle dedupes by name+hash, which keeps 4.24.0 and 5.2.0 of the same
# library side by side; a shared classpath then resolves whichever sorts first
# and throws NoSuchMethodError when the two skew apart.

param(
    [string]$Libs = "$env:USERPROFILE\HypixelRuntime\libs",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function ConvertTo-Parts([string]$text) {
    $text -split '[.\-+]' | ForEach-Object {
        $n = 0
        if ([int]::TryParse($_, [ref]$n)) { $n } else { $_ }
    }
}

function Compare-Version([string]$a, [string]$b) {
    $pa = @(ConvertTo-Parts $a)
    $pb = @(ConvertTo-Parts $b)
    $len = [math]::Max($pa.Count, $pb.Count)
    for ($i = 0; $i -lt $len; $i++) {
        $x = if ($i -lt $pa.Count) { $pa[$i] } else { 0 }
        $y = if ($i -lt $pb.Count) { $pb[$i] } else { 0 }
        if ($x -is [int] -and $y -is [int]) {
            if ($x -ne $y) { return [math]::Sign($x - $y) }
        } elseif ($x -is [int]) {
            return 1
        } elseif ($y -is [int]) {
            return -1
        } elseif ("$x" -ne "$y") {
            return [math]::Sign([string]::CompareOrdinal("$x", "$y"))
        }
    }
    return 0
}

$files = Get-ChildItem $Libs -File -Filter *.jar
$groups = @{}
foreach ($f in $files) {
    $name = $f.Name -replace '\.jar$', ''
    if ($name -match '^(.*?)-(\d+(?:\.\d+)*(?:[-.][A-Za-z0-9]+)*)$') {
        $base = $Matches[1]
        if (-not $groups.ContainsKey($base)) { $groups[$base] = [System.Collections.Generic.List[object]]::new() }
        $groups[$base].Add([pscustomobject]@{ File = $f; Version = $Matches[2] })
    }
}

$removed = 0
foreach ($base in ($groups.Keys | Sort-Object)) {
    $versions = $groups[$base]
    if ($versions.Count -lt 2) { continue }
    $keep = $versions[0]
    foreach ($v in $versions) {
        if ((Compare-Version $v.Version $keep.Version) -gt 0) { $keep = $v }
    }
    foreach ($v in $versions) {
        if ($v.File.Name -eq $keep.File.Name) { continue }
        Write-Host "drop $($v.File.Name)  (keep $($keep.File.Name))"
        if (-not $DryRun) { Remove-Item $v.File.FullName -Force }
        $removed++
    }
}
Write-Host "removed $removed jars, $((Get-ChildItem $Libs -File -Filter *.jar).Count) remain"
