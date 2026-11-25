# Prints the XInput state of the four controller slots: connected or not, the packet counter (it changes with every
# input change), buttons, triggers and sticks. Works from any session (XInput is not tied to the desktop).
#   xinput-state.ps1 [-Out <txt>]
param([string]$Out = '')
Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class YgoXInput {
	[StructLayout(LayoutKind.Sequential)] public struct State { public uint Packet; public ushort Buttons; public byte LT, RT; public short LX, LY, RX, RY; }
	[DllImport("xinput1_4.dll")] public static extern uint XInputGetState(uint user, out State s);
}
'@
$rows = foreach ($i in 0..3) {
	$s = New-Object YgoXInput+State
	$r = [YgoXInput]::XInputGetState($i, [ref]$s)
	if ($r -eq 0) { "slot $i connected packet=$($s.Packet) buttons=0x$('{0:X4}' -f $s.Buttons) lt=$($s.LT) rt=$($s.RT) left=($($s.LX),$($s.LY)) right=($($s.RX),$($s.RY))" }
	else { "slot $i not connected (error $r)" }
}
if ($Out) { $rows | Set-Content -Path $Out -Encoding UTF8 } else { $rows }
