# Lists the visible top-level windows on the user's desktop (run in the interactive session): process, class, title and
# rectangle, one per line, into a text file. Shows whether the game is full screen and that no console window is open.
param([Parameter(Mandatory)][string]$Out)
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class YgoWin {
	[StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
	public delegate bool EnumProc(IntPtr h, IntPtr p);
	[DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr p);
	[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
	[DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
	[DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
	[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
	[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
	[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
	public static List<string> List() {
		var rows = new List<string>();
		EnumWindows((h, p) => {
			if (!IsWindowVisible(h)) return true;
			var t = new StringBuilder(256); GetWindowText(h, t, 256);
			var c = new StringBuilder(256); GetClassName(h, c, 256);
			uint pid; GetWindowThreadProcessId(h, out pid);
			RECT r; GetWindowRect(h, out r);
			rows.Add(pid + "\t" + c + "\t" + t + "\t" + r.L + "," + r.T + "," + r.R + "," + r.B);
			return true;
		}, IntPtr.Zero);
		return rows;
	}
}
'@
[YgoWin]::SetProcessDPIAware() | Out-Null
$rows = foreach ($row in [YgoWin]::List()) {
	$id, $rest = $row.Split("`t", 2)
	"$((Get-Process -Id $id -ErrorAction SilentlyContinue).ProcessName)`t$id`t$rest"
}
$rows | Set-Content -Path $Out -Encoding UTF8
