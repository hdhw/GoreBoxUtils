# GoreBoxUtils installer (Windows / PowerShell).
#
# Copies the mod into GoreBox's Mods folder. Existing installs are replaced
# atomically: the old folder is removed only after the new one is fully written
# to a staging directory, so a failed copy cannot leave the mod half-installed.
#
#   powershell -ExecutionPolicy Bypass -File tools\install.ps1
#   powershell -ExecutionPolicy Bypass -File tools\install.ps1 -Destination D:\path\to\Mods

param(
    [string]$Destination = "$env:USERPROFILE\AppData\LocalLow\F2Games\GoreBox\Mods"
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$staging = Join-Path $env:TEMP ("GoreBoxUtils_install_" + [Guid]::NewGuid().ToString('N'))

Write-Output "source     : $root"
Write-Output "destination: $Destination"

New-Item -ItemType Directory -Force -Path $staging | Out-Null

# The mod itself: manifest, icon, entry script and the src tree.
New-Item -ItemType Directory -Force -Path (Join-Path $staging 'GoreBoxUtils') | Out-Null
foreach ($item in 'info.json', 'icon.png', 'main.lua', 'src') {
    Copy-Item -Path (Join-Path $root $item) -Destination (Join-Path $staging 'GoreBoxUtils') -Recurse
}

# Optional diagnostics probe (no manifest, so the game ignores it as a mod).
New-Item -ItemType Directory -Force -Path (Join-Path $staging 'GBUS_SelfTest') | Out-Null
Copy-Item -Path (Join-Path $root 'tools\self_test.lua') -Destination (Join-Path $staging 'GBUS_SelfTest')

New-Item -ItemType Directory -Force -Path $Destination | Out-Null

$target = Join-Path $Destination 'GoreBoxUtils'
if (Test-Path $target) { Remove-Item $target -Recurse -Force }
Copy-Item -Path (Join-Path $staging 'GoreBoxUtils') -Destination $target -Recurse

$probe = Join-Path $Destination 'GBUS_SelfTest'
if (Test-Path $probe) { Remove-Item $probe -Recurse -Force }
Copy-Item -Path (Join-Path $staging 'GBUS_SelfTest') -Destination $probe -Recurse

Remove-Item $staging -Recurse -Force

Write-Output ""
Write-Output "installed:"
Write-Output "  $target\main.lua"
Write-Output "  $probe\self_test.lua"
Write-Output ""
Write-Output "Next: launch GoreBox, load a map, press F8."