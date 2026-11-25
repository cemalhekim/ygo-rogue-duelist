# Saves a PNG of the whole primary screen at its real resolution (run in the interactive session).
param([Parameter(Mandatory)][string]$Out)
Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class YgoDpi { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
[YgoDpi]::SetProcessDPIAware() | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
