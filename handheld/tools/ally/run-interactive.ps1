# Runs a PowerShell script on the user's desktop (the interactive session): programs started over SSH land in session 0
# and are invisible. A one-off scheduled task with an Interactive principal runs the script, then it is unregistered.
#   run-interactive.ps1 -Script <path.ps1> [-Arguments '<args>'] [-TimeoutSec 120] [-User <name>]
param([Parameter(Mandatory)][string]$Script, [string]$Arguments = '', [int]$TimeoutSec = 120, [string]$User = $env:USERNAME)
$ErrorActionPreference = 'Stop'
$name = 'YGO-Handheld-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
# conhost --headless: no console window (Windows 11 would open Windows Terminal for powershell.exe, even when hidden).
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Script`" $Arguments"
$principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Settings $settings | Out-Null
try {
	Start-ScheduledTask -TaskName $name
	$deadline = (Get-Date).AddSeconds($TimeoutSec)
	Start-Sleep -Milliseconds 500
	while ((Get-ScheduledTask -TaskName $name).State -eq 'Running' -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 300 }
	$info = Get-ScheduledTaskInfo -TaskName $name
	"task result $($info.LastTaskResult)"
} finally {
	Unregister-ScheduledTask -TaskName $name -Confirm:$false
}
