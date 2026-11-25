# Writes what is in front on the user's desktop (process, title, whether it covers the whole screen) to a text file.
param([Parameter(Mandatory)][string]$Out)
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class YgoFg {
	[StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
	[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
	[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
	[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
	[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
	[DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
}
'@
[YgoFg]::SetProcessDPIAware() | Out-Null
$h = [YgoFg]::GetForegroundWindow()
$sb = New-Object System.Text.StringBuilder 512
[YgoFg]::GetWindowText($h, $sb, 512) | Out-Null
$fgPid = 0; [YgoFg]::GetWindowThreadProcessId($h, [ref]$fgPid) | Out-Null
$r = New-Object YgoFg+RECT; [YgoFg]::GetWindowRect($h, [ref]$r) | Out-Null
$w = [YgoFg]::GetSystemMetrics(0); $hh = [YgoFg]::GetSystemMetrics(1)
$proc = (Get-Process -Id $fgPid -ErrorAction SilentlyContinue).ProcessName
$full = ($r.L -le 0 -and $r.T -le 0 -and $r.R -ge $w -and $r.B -ge $hh)
"process=$proc`ntitle=$($sb.ToString())`nrect=$($r.L),$($r.T),$($r.R),$($r.B)`nscreen=$w x $hh`nfullscreen=$full" | Set-Content -Path $Out -Encoding UTF8
