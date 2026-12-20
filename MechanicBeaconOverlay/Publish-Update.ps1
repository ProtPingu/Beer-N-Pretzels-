# Run this on your dev machine to package a release.
# Usage: .\Publish-Update.ps1 -Version 1.0.2 -DownloadUrl "https://github.com/ProtPingu/Beer-N-Pretzels-/releases/download/v1.0.2/MechanicBeaconOverlay-1.0.2.zip" -Notes "What changed"
param(
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$DownloadUrl,
    [string]$Notes = ''
)
$ErrorActionPreference = 'Stop'
$here  = $PSScriptRoot
$stage = Join-Path ([IO.Path]::GetTempPath()) "RaidAssist-$Version"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory $stage | Out-Null

# Stamp the new version into the script that ships in the zip.
$script = Get-Content (Join-Path $here 'MechanicBeaconOverlay.ps1') -Raw
$script = $script -replace "\`$AppVersion\s*=\s*'[^']*'", "`$AppVersion        = '$Version'"
[IO.File]::WriteAllText((Join-Path $stage 'MechanicBeaconOverlay.ps1'), $script, (New-Object Text.UTF8Encoding($true)))
foreach ($f in 'LICENSE','PretzelWatermark-preview.png','README.md','DispellableDebuffs.tsv','MechanicBeaconCombatData.tsv','Start Mechanic Beacon Overlay.bat','Install Piper Voices.bat','Install WoW DBM and LittleWigs Voices.bat') { if (Test-Path (Join-Path $here $f)) { Copy-Item (Join-Path $here $f) $stage } }

$zip = Join-Path $here "MechanicBeaconOverlay-$Version.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash

[ordered]@{ version = $Version; url = $DownloadUrl; sha256 = $hash; notes = $Notes } |
    ConvertTo-Json | Set-Content (Join-Path $here 'update.json') -Encoding UTF8
Write-Host "Built $zip"
Write-Host "Upload the zip to $DownloadUrl, then commit update.json."
