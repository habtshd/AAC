Add-Type -AssemblyName System.Drawing

function Draw-AacIcon([System.Drawing.Graphics]$g, [int]$size, [bool]$isRound) {
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $scale = [float]($size / 108.0)

    # 1. Background (Rich Blue #1565C0)
    $bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 21, 101, 192))
    $inset = [float](3.0 * $scale)
    $w = [float]($size - 2 * $inset)
    $h = [float]($size - 2 * $inset)

    if ($isRound) {
        $g.FillEllipse($bgBrush, $inset, $inset, $w, $h)
    }
    else {
        $corner = [float](22.0 * $scale)
        $rect = New-Object System.Drawing.RectangleF($inset, $inset, $w, $h)
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.AddArc($rect.X, $rect.Y, $corner, $corner, 180, 90)
        $path.AddArc([float]($rect.Right - $corner), $rect.Y, $corner, $corner, 270, 90)
        $path.AddArc([float]($rect.Right - $corner), [float]($rect.Bottom - $corner), $corner, $corner, 0, 90)
        $path.AddArc($rect.X, [float]($rect.Bottom - $corner), $corner, $corner, 90, 90)
        $path.CloseFigure()
        $g.FillPath($bgBrush, $path)
        $path.Dispose()
    }
    $bgBrush.Dispose()

    # 2. Secondary Speech Bubble (Amber #FFA000)
    $secBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 160, 0))
    $secPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $sCorner = [float](8.0 * $scale)
    $sRect = New-Object System.Drawing.RectangleF([float](52.0 * $scale), [float](22.0 * $scale), [float](34.0 * $scale), [float](24.0 * $scale))
    $secPath.AddArc($sRect.X, $sRect.Y, $sCorner, $sCorner, 180, 90)
    $secPath.AddArc([float]($sRect.Right - $sCorner), $sRect.Y, $sCorner, $sCorner, 270, 90)
    $secPath.AddArc([float]($sRect.Right - $sCorner), [float]($sRect.Bottom - $sCorner), $sCorner, $sCorner, 0, 90)
    $secPath.AddArc($sRect.X, [float]($sRect.Bottom - $sCorner), $sCorner, $sCorner, 90, 90)
    $secPath.CloseFigure()
    $g.FillPath($secBrush, $secPath)

    # Secondary tail
    $p1 = New-Object System.Drawing.PointF([float](72.0 * $scale), [float](44.0 * $scale))
    $p2 = New-Object System.Drawing.PointF([float](82.0 * $scale), [float](52.0 * $scale))
    $p3 = New-Object System.Drawing.PointF([float](64.0 * $scale), [float](44.0 * $scale))
    $secTail = [System.Drawing.PointF[]]@($p1, $p2, $p3)
    $g.FillPolygon($secBrush, $secTail)
    $secBrush.Dispose()
    $secPath.Dispose()

    # Two white dots inside secondary bubble
    $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $g.FillEllipse($whiteBrush, [float](62.0 * $scale), [float](30.0 * $scale), [float](4.0 * $scale), [float](4.0 * $scale))
    $g.FillEllipse($whiteBrush, [float](72.0 * $scale), [float](30.0 * $scale), [float](4.0 * $scale), [float](4.0 * $scale))

    # 3. Primary Main Speech Bubble (White)
    $mainPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $mCorner = [float](14.0 * $scale)
    $mRect = New-Object System.Drawing.RectangleF([float](22.0 * $scale), [float](34.0 * $scale), [float](52.0 * $scale), [float](38.0 * $scale))
    $mainPath.AddArc($mRect.X, $mRect.Y, $mCorner, $mCorner, 180, 90)
    $mainPath.AddArc([float]($mRect.Right - $mCorner), $mRect.Y, $mCorner, $mCorner, 270, 90)
    $mainPath.AddArc([float]($mRect.Right - $mCorner), [float]($mRect.Bottom - $mCorner), $mCorner, $mCorner, 0, 90)
    $mainPath.AddArc($mRect.X, [float]($mRect.Bottom - $mCorner), $mCorner, $mCorner, 90, 90)
    $mainPath.CloseFigure()
    $g.FillPath($whiteBrush, $mainPath)

    # Main tail
    $mp1 = New-Object System.Drawing.PointF([float](34.0 * $scale), [float](70.0 * $scale))
    $mp2 = New-Object System.Drawing.PointF([float](22.0 * $scale), [float](84.0 * $scale))
    $mp3 = New-Object System.Drawing.PointF([float](46.0 * $scale), [float](70.0 * $scale))
    $mainTail = [System.Drawing.PointF[]]@($mp1, $mp2, $mp3)
    $g.FillPolygon($whiteBrush, $mainTail)
    $mainPath.Dispose()
    $whiteBrush.Dispose()

    # 4. Three AAC Symbol Tiles inside Main Bubble (Core Orange, Blue, Eat Green)
    $orangeBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 196, 74, 0)) # #C44A00
    $blueBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 21, 101, 192))   # #1565C0
    $greenBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 46, 125, 50))  # #2E7D32

    $tileCorner = [float](3.0 * $scale)
    $tileW = [float](10.0 * $scale)
    $tileH = [float](12.0 * $scale)
    $yPos = [float](47.0 * $scale)

    function Draw-Tile([System.Drawing.Brush]$brush, [float]$x) {
        $tPath = New-Object System.Drawing.Drawing2D.GraphicsPath
        $tRect = New-Object System.Drawing.RectangleF($x, $yPos, $tileW, $tileH)
        $tPath.AddArc($tRect.X, $tRect.Y, $tileCorner, $tileCorner, 180, 90)
        $tPath.AddArc([float]($tRect.Right - $tileCorner), $tRect.Y, $tileCorner, $tileCorner, 270, 90)
        $tPath.AddArc([float]($tRect.Right - $tileCorner), [float]($tRect.Bottom - $tileCorner), $tileCorner, $tileCorner, 0, 90)
        $tPath.AddArc($tRect.X, [float]($tRect.Bottom - $tileCorner), $tileCorner, $tileCorner, 90, 90)
        $tPath.CloseFigure()
        $g.FillPath($brush, $tPath)
        $tPath.Dispose()
    }

    Draw-Tile $orangeBrush ([float](31.0 * $scale))
    Draw-Tile $blueBrush ([float](44.0 * $scale))
    Draw-Tile $greenBrush ([float](57.0 * $scale))

    $orangeBrush.Dispose()
    $blueBrush.Dispose()
    $greenBrush.Dispose()
}

$densities = @{
    "mdpi"    = 48
    "hdpi"    = 72
    "xhdpi"   = 96
    "xxhdpi"  = 144
    "xxxhdpi" = 192
}

foreach ($d in $densities.Keys) {
    $dim = $densities[$d]
    $dir = "android\app\src\main\res\mipmap-$d"
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

    # Square / squircle icon
    $bmp = New-Object System.Drawing.Bitmap($dim, $dim, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    Draw-AacIcon $g $dim $false
    $bmp.Save((Join-Path $dir "ic_launcher.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()

    # Round icon
    $bmpRound = New-Object System.Drawing.Bitmap($dim, $dim, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gRound = [System.Drawing.Graphics]::FromImage($bmpRound)
    Draw-AacIcon $gRound $dim $true
    $bmpRound.Save((Join-Path $dir "ic_launcher_round.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $gRound.Dispose()
    $bmpRound.Dispose()

    Write-Host "Generated mipmap-$d ($dim x $dim)"
}

Write-Host "Done generating launcher icons successfully!"
