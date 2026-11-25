# Hydra Launcher library entry for the handheld build (custom game "Yu-Gi-Oh! Rogue Duelist", the web
# version's artwork). Run it with Hydra CLOSED: it refuses while any Hydra process runs and never closes Hydra itself.
#   powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1            add or correct the entry
#   ... [-Icon <png>]   icon of the entry (copied into the artwork folder; default: ygo-rogue-icon-pixel.png if present)
#   powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1 -Remove    take it out again
#   powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1 -RemoveKey custom:<uuid>
#                                  remove another custom entry by its exact key (library records only, no files)
#   powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1 -Show [-Keys custom:<id>,…]
#                                                                       print only those records (default: this entry)
#   powershell -ExecutionPolicy Bypass -File C:\Tools\ygo-handheld-hydra-entry.ps1 -PruneBackups
#                                                     delete this tool's own backups except the newest three
# Adding and removing first copy %APPDATA%\hydralauncher\hydra-db to hydra-db.bak-ygohandheld-<timestamp>; nothing is
# deleted unless -PruneBackups is given, and that only touches backups with this tool's name. Undo: close Hydra, rename
# hydra-db, copy a backup folder back as hydra-db (or run -Remove). -DbPath works on a copy of the database instead.
param([switch]$Remove, [string]$RemoveKey = '', [switch]$Show, [switch]$PruneBackups, [string[]]$Keys = @(), [string]$Icon = '', [string]$DbPath = '')
$ErrorActionPreference = 'Stop'
# powershell -File passes "-Keys a,b" as one string.
$Keys = @($Keys | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$live = "$env:APPDATA\hydralauncher\hydra-db"
if (-not $DbPath) { $DbPath = $live }
$game = 'C:\Games\YGO Handheld'
$exe = "$game\YGO Handheld.exe"
$node = "$game\runtime\node\node.exe"
$tool = "$game\tools\hydra\add-entry.mjs"
$art = "$env:APPDATA\hydralauncher\Assets\custom-games"
# Icon of the entry: -Icon <png> (copied into the artwork folder), else the pixel icon if it is there, else the web version's.
if (-not $Icon -and (Test-Path -LiteralPath "$game\ygo-rogue-icon-pixel.png")) { $Icon = "$game\ygo-rogue-icon-pixel.png" }
if (-not $Icon -and (Test-Path -LiteralPath "$art\ygo-rogue-icon-pixel.png")) { $Icon = "$art\ygo-rogue-icon-pixel.png" }
if (Get-Process | Where-Object { $_.ProcessName -like 'hydra*' }) {
	Write-Host 'Hydra Launcher is running: close it (tray icon > Quit) and run this again.'
	exit 1
}
foreach ($p in @($node, $tool, $DbPath)) {
	if (-not (Test-Path -LiteralPath $p)) { Write-Host "missing: $p"; exit 1 }
}
$backups = { Get-ChildItem -LiteralPath (Split-Path -Parent $DbPath) -Directory -Filter "$(Split-Path -Leaf $DbPath).bak-ygohandheld-*" | Sort-Object Name -Descending }
if ($PruneBackups) {
	& $backups | Select-Object -Skip 3 | ForEach-Object {
		Remove-Item -LiteralPath $_.FullName -Recurse -Force
		Write-Host "old backup removed: $($_.Name)"
	}
	exit 0
}
if ($Show) {
	& $node $tool show $DbPath @Keys
	exit $LASTEXITCODE
}
if (-not $Remove -and -not $RemoveKey) {
	foreach ($p in @($exe, "$art\ygo-rogue-cover.png")) {
		if (-not (Test-Path -LiteralPath $p)) { Write-Host "missing: $p"; exit 1 }
	}
}
$backup = "$DbPath.bak-ygohandheld-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
Copy-Item -LiteralPath $DbPath -Destination $backup -Recurse
Write-Host "backup: $backup ($(@(& $backups).Count) backups of this tool; -PruneBackups keeps the newest three)"
if ($RemoveKey) { & $node $tool removekey $DbPath $RemoveKey } elseif ($Remove) { & $node $tool remove $DbPath } else { 
	$iconName = ''
	if ($Icon) {
		$iconName = Split-Path -Leaf $Icon
		if ((Resolve-Path -LiteralPath $Icon).Path -ne (Join-Path $art $iconName)) { Copy-Item -LiteralPath $Icon -Destination "$art\$iconName" -Force }
	}
	& $node $tool add $DbPath $exe $art $iconName
}
if ($LASTEXITCODE -ne 0) { Write-Host "failed (exit $LASTEXITCODE); the backup is $backup"; exit $LASTEXITCODE }
Write-Host 'done: start Hydra Launcher again.'
