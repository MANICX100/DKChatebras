param(
    [ValidateSet('Release','Debug')]
    [string]$Configuration = 'Release',
    [switch]$Clean,
    [switch]$Test
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Build = Join-Path $Root 'build'
$OutBinDir = Join-Path $Build 'bin'

$Zig = Get-Command zig -ErrorAction SilentlyContinue
if (-not $Zig) { throw 'Zig 0.15.2+ (zig.exe) was not found on PATH.' }

Push-Location $Root
try {
    if ($Clean) {
        foreach ($dir in @($Build, (Join-Path $Root 'zig-out'), (Join-Path $Root '.zig-cache'))) {
            if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
        }
    }

    $OptFlag = if ($Configuration -eq 'Debug') { '-Doptimize=Debug' } else { '-Doptimize=ReleaseFast' }
    & zig build $OptFlag
    if ($LASTEXITCODE -ne 0) { throw 'Zig build failed.' }

    if ($Test) {
        & zig build test
        if ($LASTEXITCODE -ne 0) { throw 'Zig tests failed.' }
    }

    $BuiltExe = Join-Path $Root 'zig-out\bin\DKChatebras.exe'
    if (-not (Test-Path $BuiltExe)) { throw "Expected output was not produced: $BuiltExe" }

    New-Item -ItemType Directory -Force -Path $OutBinDir | Out-Null
    $DestExe = Join-Path $OutBinDir 'DKChatebras.exe'
    Copy-Item -Force $BuiltExe $DestExe
    Write-Host ("Built: {0} ({1:N1} KiB)" -f $DestExe, ((Get-Item $DestExe).Length / 1024))
} finally {
    Pop-Location
}
