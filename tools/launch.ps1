# Runs one module against the shared libs/ classpath, with a heap cap.
#   tools\launch.ps1 loader SKYBLOCK_HUB
#   tools\launch.ps1 service.api
#   tools\launch.ps1 service.api -HeapMb 128
# Thin module jars need `-cp`, not `-jar`, because dependencies live in runtime\libs.

param(
    [Parameter(Mandatory, Position = 0)][string]$Module,
    [int]$HeapMb = 0,
    [string]$Runtime = "$env:USERPROFILE\HypixelRecreation\runtime",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)

$ErrorActionPreference = "Stop"

$propsFile = Join-Path $Runtime "main-classes.properties"
if (-not (Test-Path $propsFile)) { throw "missing $propsFile - run fetch-bundle.ps1 first" }

$map = @{}
Get-Content $propsFile | Where-Object { $_ -and -not $_.StartsWith("#") } | ForEach-Object {
    $name, $class = $_ -split "=", 2
    if ($name -and $class) { $map[$name.Trim()] = $class.Trim() }
}

$jar = if ($Module.EndsWith(".jar")) { $Module } else {
    $map.Keys | Where-Object { $_ -like "$Module-*.jar" -or $_ -like "$Module.jar" } |
        Sort-Object | Select-Object -First 1
}
if (-not $jar) { throw "no module matches '$Module'. Known: $($map.Keys -join ', ')" }

$jarPath = Join-Path $Runtime "modules\$jar"
if (-not (Test-Path $jarPath)) { throw "missing $jarPath" }

$mainClass = $map[$jar]
if (-not $mainClass) { throw "no main class recorded for $jar" }

if ($HeapMb -le 0) {
    $HeapMb = switch -Wildcard ($Module) {
        "loader"  { 1400 }
        "packer"  { 192 }
        default   { 96 }
    }
}

$direct = [math]::Max(32, [int]($HeapMb / 8))
$gc = if ($HeapMb -le 640) { "-XX:+UseSerialGC" } else { "-XX:+UseG1GC" }

$jvm = @(
    "-Xms${HeapMb}m",
    "-Xmx${HeapMb}m",
    $gc,
    "-XX:MaxMetaspaceSize=256m",
    "-XX:MaxDirectMemorySize=${direct}m",
    "-XX:+ExitOnOutOfMemoryError",
    "-XX:-UsePerfData",
    "-Dfile.encoding=UTF-8",
    "-Duser.timezone=UTC",
    "-Djava.net.preferIPv4Stack=true",
    "--enable-native-access=ALL-UNNAMED"
)

$classpath = "$Runtime\libs\*;$jarPath"

Write-Host "module   : $jar"
Write-Host "main     : $mainClass"
Write-Host "heap     : ${HeapMb}m ($gc)"
Write-Host "args     : $($Rest -join ' ')"
Write-Host ""

Push-Location $Runtime
try {
    & java @jvm -cp $classpath $mainClass @Rest
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
