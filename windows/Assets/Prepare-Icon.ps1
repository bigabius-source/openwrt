$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$outDir = Join-Path $PSScriptRoot "."
$outFile = Join-Path $outDir "Sulfat.ico"
$size = 256
$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)

function New-RoundedPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

try {
    $bg = New-RoundedPath 5 5 246 246 48
    $background = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Rectangle(0,0,$size,$size)),
        [System.Drawing.Color]::FromArgb(34,30,54),
        [System.Drawing.Color]::FromArgb(8,8,18),
        45)
    $g.FillPath($background, $bg)
    $background.Dispose()

    $shine = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Rectangle(0,0,$size,100)),
        [System.Drawing.Color]::FromArgb(75,160,130,255),
        [System.Drawing.Color]::FromArgb(0,160,130,255),
        90)
    $g.FillPath($shine, $bg)
    $shine.Dispose()

    $sPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $sPath.AddBezier(184,76,165,57,139,49,111,52)
    $sPath.AddBezier(111,52,75,55,59,76,61,101)
    $sPath.AddBezier(61,101,63,128,88,137,123,141)
    $sPath.AddBezier(123,141,158,145,185,151,188,177)
    $sPath.AddBezier(188,177,192,210,164,225,126,226)
    $sPath.AddBezier(126,226,98,227,75,218,58,200)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255,199,164,255), 29)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $g.DrawPath($pen, $sPath)
    $pen.Dispose()
    $sPath.Dispose()

    $handle = $bmp.GetHicon()
    try {
        $icon = [System.Drawing.Icon]::FromHandle($handle)
        $stream = [System.IO.File]::Create($outFile)
        try { $icon.Save($stream) } finally { $stream.Dispose(); $icon.Dispose() }
    } finally {
        [System.Runtime.InteropServices.Marshal]::DestroyIcon($handle)
    }
}
finally {
    $g.Dispose()
    $bmp.Dispose()
}
if (-not (Test-Path $outFile) -or (Get-Item $outFile).Length -lt 1000) {
    throw "Failed to generate Sulfat.ico"
}
Write-Host "Generated $outFile"
