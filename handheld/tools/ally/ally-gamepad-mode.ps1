# EXPERIMENT, not used by the game: asks the ROG Ally's controller (its ASUS HID interface) to switch the built-in pad
# to a mode, the way the open-source G-Helper does for the Ally (an original implementation of the same protocol):
# the ASUS HID interface (vendor 0x0B05, the Ally 0x1ABE or Ally X 0x1B4C) whose descriptor has feature report 0x5A
# gets the feature report 5A D1 01 01 <mode> (1 gamepad, 2 WASD, 3 mouse), padded to the interface's feature report
# length, after the wake-up report 5A "ASUS Tech.Inc.". Armoury Crate may switch the pad back when it re-applies its
# own mode (for example when the foreground app changes).
#   powershell -ExecutionPolicy Bypass -File ally-gamepad-mode.ps1                 list the matching HID interface only
#   powershell -ExecutionPolicy Bypass -File ally-gamepad-mode.ps1 -Apply -Mode Gamepad   send the mode (Gamepad/WASD/Mouse)
param([switch]$Apply, [ValidateSet('Gamepad', 'WASD', 'Mouse')][string]$Mode = 'Gamepad')
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class YgoAllyHid {
	[StructLayout(LayoutKind.Sequential)] public struct Attributes { public int Size; public ushort VendorID; public ushort ProductID; public ushort Version; }
	[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sec, uint disposition, uint flags, IntPtr template);
	[DllImport("hid.dll")] static extern bool HidD_GetAttributes(SafeFileHandle h, ref Attributes a);
	[DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle h, out IntPtr data);
	[DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr data);
	[DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr data, ushort[] caps);
	[DllImport("hid.dll")] static extern int HidP_GetButtonCaps(int type, byte[] caps, ref ushort length, IntPtr data);
	[DllImport("hid.dll")] static extern int HidP_GetValueCaps(int type, byte[] caps, ref ushort length, IntPtr data);
	[DllImport("hid.dll", SetLastError = true)] static extern bool HidD_SetFeature(SafeFileHandle h, byte[] buffer, int length);
	const int HIDP_FEATURE = 2, CAPS_SIZE = 72, HIDP_SUCCESS = 0x00110000;

	// "vid pid featureLength hasReport" for one interface path, or null when it cannot be queried.
	public static string Describe(string path, byte reportId) {
		using (var h = CreateFile(path, 0, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
			if (h.IsInvalid) return null;
			var a = new Attributes(); a.Size = Marshal.SizeOf(a);
			if (!HidD_GetAttributes(h, ref a)) return null;
			IntPtr pre;
			if (!HidD_GetPreparsedData(h, out pre)) return null;
			try {
				var caps = new ushort[32];
				if (HidP_GetCaps(pre, caps) != HIDP_SUCCESS) return null;
				bool has = HasReport(pre, caps[29], true, reportId) || HasReport(pre, caps[30], false, reportId);
				return string.Format("{0:X4} {1:X4} {2} {3} usagepage={4:X4} usage={5:X4}", a.VendorID, a.ProductID, caps[4], has, caps[1], caps[0]);
			} finally { HidD_FreePreparsedData(pre); }
		}
	}

	static bool HasReport(IntPtr pre, ushort count, bool buttons, byte reportId) {
		if (count == 0) return false;
		var buf = new byte[count * CAPS_SIZE];
		ushort n = count;
		int status = buttons ? HidP_GetButtonCaps(HIDP_FEATURE, buf, ref n, pre) : HidP_GetValueCaps(HIDP_FEATURE, buf, ref n, pre);
		if (status != HIDP_SUCCESS) return false;
		for (int i = 0; i < n; i++) if (buf[i * CAPS_SIZE + 2] == reportId) return true;  // ReportID follows UsagePage
		return false;
	}

	public static int Send(string path, byte[] report, int length) {
		using (var h = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
			if (h.IsInvalid) return Marshal.GetLastWin32Error();
			var payload = new byte[length];
			Array.Copy(report, payload, report.Length);
			return HidD_SetFeature(h, payload, length) ? 0 : Marshal.GetLastWin32Error();
		}
	}
}
'@
$hidInterface = '{4d1e55b2-f16f-11cf-88cb-001111000030}'
$pids = @('1ABE', '1B4C')
$found = @()
foreach ($dev in Get-PnpDevice -PresentOnly -Class HIDClass | Where-Object { $_.InstanceId -match '^HID\\VID_0B05&PID_([0-9A-F]{4})' }) {
	$path = '\\?\' + $dev.InstanceId.Replace('\', '#') + '#' + $hidInterface
	$info = [YgoAllyHid]::Describe($path, 0x5A)
	"$($dev.InstanceId)  ->  $(if ($info) { "vid pid featureLength report5A: $info" } else { 'not queryable' })"
	if ($info) {
		$f = $info.Split(' ')
		if ($pids -contains $f[1] -and [int]$f[2] -gt 0 -and $f[3] -eq 'True') { $found += [pscustomobject]@{ Path = $path; Length = [int]$f[2] } }
	}
}
if (-not $found) { 'No Ally controller interface with feature report 0x5A found.'; exit 1 }
foreach ($f in $found) { "match: $($f.Path) (feature report length $($f.Length))" }
if (-not $Apply) { 'Dry run: nothing was sent (add -Apply to send).'; exit 0 }
$code = @{ Gamepad = 1; WASD = 2; Mouse = 3 }[$Mode]
foreach ($f in $found) {
	$wake = [byte[]](@(0x5A) + [Text.Encoding]::ASCII.GetBytes('ASUS Tech.Inc.'))
	"wake-up: error $([YgoAllyHid]::Send($f.Path, $wake, $f.Length))"
	"mode $Mode (5A D1 01 01 0$code): error $([YgoAllyHid]::Send($f.Path, [byte[]](0x5A, 0xD1, 0x01, 0x01, $code), $f.Length))"
}
