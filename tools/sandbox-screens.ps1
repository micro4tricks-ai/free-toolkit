# Runs inside Windows Sandbox: saves a screenshot of the desktop every 20 seconds (overwrites one file).
param([string]$Path)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
while ($true) {
    try {
        $b = [Windows.Forms.SystemInformation]::VirtualScreen
        $bmp = New-Object Drawing.Bitmap $b.Width, $b.Height
        $g = [Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
        $bmp.Save("$Path.tmp", [Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
        Move-Item "$Path.tmp" $Path -Force
    } catch {}
    Start-Sleep -Seconds 20
}
