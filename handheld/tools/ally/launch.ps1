# Starts the game on the user's desktop (run in the interactive session). -EnvFile: NAME=VALUE lines set for this start
# only (a probe run: YGO_SAVES, YGO_PROBE); -LogFile: Godot's log for this start.
param([string]$EnvFile = '', [string]$LogFile = '')
$root = Split-Path -Parent $PSScriptRoot
if ($EnvFile) {
	foreach ($line in Get-Content -LiteralPath $EnvFile -Encoding UTF8) {
		$k, $v = $line.Split('=', 2)
		if ($k) { [Environment]::SetEnvironmentVariable($k, $v, 'Process') }
	}
}
$gameArgs = @()
if ($LogFile) { $gameArgs += @('--log-file', "`"$LogFile`"") }
if ($gameArgs.Count) { Start-Process -FilePath "$root\YGO Handheld.exe" -WorkingDirectory $root -ArgumentList $gameArgs }
else { Start-Process -FilePath "$root\YGO Handheld.exe" -WorkingDirectory $root }
