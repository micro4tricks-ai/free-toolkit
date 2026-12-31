<#
  Draws the disc icon (a toolkit bag with a green check) and writes app/icon.ico + app/logo.png.
  Windows PowerShell 5.1 or 7 on Windows (System.Drawing).
#>
param([string]$OutDir = "$PSScriptRoot\..\app")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); $p
}

function New-IconBitmap([int]$s) {
    $bmp = New-Object System.Drawing.Bitmap $s, $s, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $u = $s / 256.0
    # Handle
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 30, 58, 95)), ([Math]::Max(1.5, 18 * $u))
    $g.DrawPath($pen, (New-RoundRect (88 * $u) (30 * $u) (80 * $u) (70 * $u) (22 * $u)))
    # Bag body
    $body = New-RoundRect (20 * $u) (72 * $u) (216 * $u) (160 * $u) (30 * $u)
    $rect = New-Object System.Drawing.RectangleF 0, (72 * $u), $s, (160 * $u)
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(255, 44, 82, 130)), ([System.Drawing.Color]::FromArgb(255, 26, 50, 84)), 90
    $g.FillPath($brush, $body)
    # Strap line
    $strap = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(70, 255, 255, 255))
    $g.FillRectangle($strap, 20 * $u, 118 * $u, 216 * $u, [Math]::Max(1, 8 * $u))
    # Green check badge
    $badge = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 34, 170, 92))
    $g.FillEllipse($badge, 82 * $u, 116 * $u, 92 * $u, 92 * $u)
    $ck = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), ([Math]::Max(1.5, 14 * $u))
    $ck.StartCap = 'Round'; $ck.EndCap = 'Round'; $ck.LineJoin = 'Round'
    $pts = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF (106 * $u), (163 * $u)),
        (New-Object System.Drawing.PointF (122 * $u), (180 * $u)),
        (New-Object System.Drawing.PointF (152 * $u), (142 * $u)))
    $g.DrawLines($ck, $pts)
    $g.Dispose()
    $bmp
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$sizes = 16, 24, 32, 48, 64, 128, 256
$pngs = foreach ($s in $sizes) {
    $b = New-IconBitmap $s
    $ms = New-Object System.IO.MemoryStream
    $b.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    if ($s -eq 256) { $b.Save((Join-Path $OutDir 'logo.png'), [System.Drawing.Imaging.ImageFormat]::Png) }
    $b.Dispose()
    , $ms.ToArray()
}

# ICO container with PNG-compressed entries.
$out = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $out
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]; $len = $pngs[$i].Length
    $w.Write([byte]($s % 256)); $w.Write([byte]($s % 256)); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$len); $w.Write([uint32]$offset)
    $offset += $len
}
foreach ($p in $pngs) { $w.Write($p) }
$w.Flush()
[System.IO.File]::WriteAllBytes((Join-Path $OutDir 'icon.ico'), $out.ToArray())
Write-Host "Icon written to $OutDir\icon.ico"
