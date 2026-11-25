# Adds the handheld build to Hydra Launcher's library (custom game "Yu-Gi-Oh! Rogue Duelist (Handheld)", the web
# version's artwork). Run it with Hydra CLOSED; it never closes Hydra itself. Keeps a backup of the library database
# (%APPDATA%\hydralauncher\hydra-db.bak-<timestamp>) and prints the entry as read back. Running it again only corrects
# the same entry.
#   powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1 [-DbPath <copy of hydra-db>]
param([string]$DbPath = '')
$live = "$env:APPDATA\hydralauncher\hydra-db"
if (-not $DbPath) { $DbPath = $live }
$ErrorActionPreference = 'Stop'
$game = 'C:\Games\YGO Handheld'
$exe = "$game\YGO Handheld.exe"
$art = "$env:APPDATA\hydralauncher\Assets\custom-games"
# -DbPath <copy> tries the tool on a copy of the database; the live one is only written while Hydra is closed.
if ($DbPath -eq $live -and (Get-Process | Where-Object { $_.ProcessName -like 'hydra*' })) {
	Write-Host 'Hydra Launcher is running: close it (tray icon > Quit) and run this again.'
	exit 1
}
foreach ($p in @($exe, "$game\runtime\node\node.exe", "$game\tools\hydra\add-entry.mjs", $DbPath, "$art\ygo-rogue-cover.png")) {
	if (-not (Test-Path -LiteralPath $p)) { Write-Host "missing: $p"; exit 1 }
}
$backup = "$DbPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
Copy-Item -LiteralPath $DbPath -Destination $backup -Recurse
Write-Host "backup: $backup"
& "$game\runtime\node\node.exe" "$game\tools\hydra\add-entry.mjs" $DbPath $exe $art
if ($LASTEXITCODE -ne 0) { Write-Host "failed (exit $LASTEXITCODE); the backup is $backup"; exit $LASTEXITCODE }
Write-Host 'done: start Hydra Launcher, the game is in the library.'
