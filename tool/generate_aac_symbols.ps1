Add-Type -AssemblyName System.Drawing

function Create-Symbol([string]$name, [scriptblock]$drawAction) {
    $size = 256
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    & $drawAction $g $size

    $outDir = "assets\symbols"
    if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
    $outPath = Join-Path $outDir "$name.png"
    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()
    Write-Output "Generated $outPath"
}

# --- NO (Thumbs Down) ---
Create-Symbol "no" {
    param($g, $s)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 30, 30, 30), 8)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) # vibrant AAC red

    # Thumbs down hand silhouette
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    # Palm and fist
    $path.AddArc(60, 40, 110, 110, 180, 180) # top of fist
    $path.AddLine(170, 95, 170, 150)         # right side
    $path.AddArc(120, 130, 50, 40, 0, 90)     # bottom right knuckle
    # Thumb pointing DOWN
    $path.AddLine(135, 170, 135, 220)
    $path.AddArc(100, 205, 35, 35, 0, 180)    # thumb tip
    $path.AddLine(100, 220, 100, 160)        # inner thumb
    $path.AddLine(100, 160, 60, 140)         # base of thumb
    $path.AddLine(60, 140, 60, 95)           # left side
    $path.CloseFigure()

    $g.FillPath($brush, $path)
    $g.DrawPath($pen, $path)

    # Knuckle lines
    $g.DrawLine($pen, 115, 65, 165, 65)
    $g.DrawLine($pen, 110, 95, 165, 95)
    $g.DrawLine($pen, 110, 125, 165, 125)

    $brush.Dispose()
    $pen.Dispose()
    $path.Dispose()
}

# --- WATER (Glass of water with droplets) ---
Create-Symbol "water" {
    param($g, $s)
    $outlinePen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 21, 101, 192), 7)
    $outlinePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $outlinePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $glassPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 66, 165, 245), 6)
    $waterBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 41, 182, 246))
    $dropBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 3, 169, 244))

    # Glass trapezoid
    # Top rim: (70, 60) to (186, 60)
    # Bottom: (90, 215) to (166, 215)
    $waterPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $waterPath.AddLine(76, 100, 180, 100)
    $waterPath.AddLine(180, 100, 164, 210)
    $waterPath.AddArc(92, 200, 72, 20, 0, 180)
    $waterPath.AddLine(92, 210, 76, 100)
    $waterPath.CloseFigure()
    $g.FillPath($waterBrush, $waterPath)

    # Water surface ellipse
    $g.FillEllipse($dropBrush, 76, 90, 104, 20)

    # Glass outline
    $glassPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $glassPath.AddLine(70, 60, 90, 215)
    $glassPath.AddArc(90, 205, 76, 20, 180, -180)
    $glassPath.AddLine(166, 215, 186, 60)
    $g.DrawPath($glassPen, $glassPath)
    $g.DrawEllipse($glassPen, 70, 50, 116, 20)

    # Water drops splashing
    $dropPath1 = New-Object System.Drawing.Drawing2D.GraphicsPath
    $dropPath1.AddArc(120, 15, 16, 16, 0, 180)
    $dropPath1.AddLine(120, 23, 128, 8)
    $dropPath1.AddLine(128, 8, 136, 23)
    $dropPath1.CloseFigure()
    $g.FillPath($dropBrush, $dropPath1)
    $g.DrawPath($outlinePen, $dropPath1)

    $dropPath2 = New-Object System.Drawing.Drawing2D.GraphicsPath
    $dropPath2.AddArc(45, 80, 14, 14, 0, 180)
    $dropPath2.AddLine(45, 87, 52, 73)
    $dropPath2.AddLine(52, 73, 59, 87)
    $dropPath2.CloseFigure()
    $g.FillPath($dropBrush, $dropPath2)

    # Glass reflection highlight
    $whitePen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(180, 255, 255, 255), 5)
    $whitePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $whitePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLine($whitePen, 88, 115, 100, 195)

    $waterBrush.Dispose()
    $dropBrush.Dispose()
    $glassPen.Dispose()
    $outlinePen.Dispose()
    $whitePen.Dispose()
}

# --- HAPPY (Cheerful Face) ---
Create-Symbol "happy" {
    param($g, $s)
    $blackPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 33, 33, 33), 8)
    $blackPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $blackPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $yellowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # warm AAC yellow
    $pinkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 255, 138, 128))
    $blackBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)

    # Face circle
    $g.FillEllipse($yellowBrush, 28, 28, 200, 200)
    $g.DrawEllipse($blackPen, 28, 28, 200, 200)

    # Cheeks
    $g.FillEllipse($pinkBrush, 45, 125, 36, 24)
    $g.FillEllipse($pinkBrush, 175, 125, 36, 24)

    # Happy eyes (upward arcs)
    $eyePen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 33, 33, 33), 9)
    $eyePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $eyePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawArc($eyePen, 65, 80, 42, 36, 190, 160)
    $g.DrawArc($eyePen, 149, 80, 42, 36, 190, 160)

    # Big open smile
    $mouthPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $mouthPath.AddArc(68, 110, 120, 85, 0, 180)
    $mouthPath.CloseFigure()
    $g.FillPath($blackBrush, $mouthPath)
    $g.DrawPath($blackPen, $mouthPath)

    # Tongue
    $tongueBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 239, 83, 80))
    $g.FillPie($tongueBrush, 98, 145, 60, 48, 0, 180)

    $blackPen.Dispose()
    $eyePen.Dispose()
    $yellowBrush.Dispose()
    $pinkBrush.Dispose()
    $blackBrush.Dispose()
    $whiteBrush.Dispose()
    $tongueBrush.Dispose()
}

# --- WHAT (Question mark with curious expression) ---
Create-Symbol "what" {
    param($g, $s)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 49, 27, 146), 9)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 123, 31, 162))
    $faceBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 224, 130))

    # Bold stylized '?'
    $qPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    # Top curve of question mark
    $qPath.AddArc(65, 20, 126, 100, 180, 190)
    $qPath.AddLine(191, 70, 145, 115)
    $qPath.AddLine(145, 115, 145, 150)
    $qPath.AddLine(115, 150, 115, 105)
    $qPath.AddLine(115, 105, 155, 68)
    $qPath.AddArc(90, 42, 76, 56, 10, -190)
    $qPath.CloseFigure()
    $g.FillPath($brush, $qPath)
    $g.DrawPath($pen, $qPath)

    # Dot of '?'
    $g.FillEllipse($brush, 113, 172, 34, 34)
    $g.DrawEllipse($pen, 113, 172, 34, 34)

    # Curious eyes on the question mark curve
    $g.FillEllipse([System.Drawing.Brushes]::White, 95, 45, 24, 28)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 102, 53, 14, 16)
    $g.FillEllipse([System.Drawing.Brushes]::White, 135, 45, 24, 28)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 142, 53, 14, 16)

    $pen.Dispose()
    $brush.Dispose()
    $faceBrush.Dispose()
}

# --- INJERA (Traditional Ethiopian Mesob & Injera) ---
Create-Symbol "injera" {
    param($g, $s)
    $blackPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 40, 20, 10), 6)
    $blackPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $blackPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round

    # Mesob base basket (woven warm brown)
    $basketBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 141, 110, 99))
    $g.FillEllipse($basketBrush, 28, 140, 200, 90)
    $g.DrawEllipse($blackPen, 28, 140, 200, 90)

    # Mesob rim pattern (red & green traditional accents)
    $redBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 211, 47, 47))
    $greenBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 56, 142, 60))
    for ($i = 0; $i -lt 8; $i++) {
        $x = 42 + ($i * 22)
        $b = if ($i % 2 -eq 0) { $redBrush } else { $greenBrush }
        $g.FillRectangle($b, $x, 175, 14, 18)
    }

    # Injera plate (creamy beige honeycomb texture)
    $injeraBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 222, 211, 197))
    $g.FillEllipse($injeraBrush, 40, 75, 176, 110)
    $g.DrawEllipse($blackPen, 40, 75, 176, 110)

    # Injera texture 'eyes' / dots
    $dotBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 188, 170, 164))
    $g.FillEllipse($dotBrush, 60, 105, 8, 8)
    $g.FillEllipse($dotBrush, 85, 95, 7, 7)
    $g.FillEllipse($dotBrush, 170, 105, 8, 8)
    $g.FillEllipse($dotBrush, 150, 95, 7, 7)
    $g.FillEllipse($dotBrush, 65, 135, 8, 8)
    $g.FillEllipse($dotBrush, 175, 135, 8, 8)

    # Rolled injera rolls on side
    $rollBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 238, 232, 225))
    $rollPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 90, 70, 60), 4)
    # Roll 1
    $g.FillEllipse($rollBrush, 50, 118, 55, 22)
    $g.DrawEllipse($rollPen, 50, 118, 55, 22)
    # Roll 2
    $g.FillEllipse($rollBrush, 150, 118, 55, 22)
    $g.DrawEllipse($rollPen, 150, 118, 55, 22)

    # Center Doro Wat (rich red stew) and Shiro (warm orange stew)
    $watBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 183, 28, 28))
    $shiroBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 230, 81, 0))
    $eggBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 245, 157))

    $g.FillEllipse($watBrush, 105, 95, 48, 38)
    $g.FillEllipse($shiroBrush, 90, 125, 42, 32)
    $g.FillEllipse($eggBrush, 122, 105, 20, 16) # hardboiled egg

    $blackPen.Dispose()
    $basketBrush.Dispose()
    $injeraBrush.Dispose()
    $watBrush.Dispose()
    $shiroBrush.Dispose()
    $eggBrush.Dispose()
}

# --- TOILET (Restroom) ---
Create-Symbol "toilet" {
    param($g, $s)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 13, 71, 161), 7)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $porcelainBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 245, 245, 245))
    $waterBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 66, 165, 245))
    $seatBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 2, 136, 209))

    # Toilet tank
    $g.FillRectangle($porcelainBrush, 45, 40, 60, 95)
    $g.DrawRectangle($pen, 45, 40, 60, 95)
    # Tank lid
    $g.FillRectangle($porcelainBrush, 40, 32, 70, 16)
    $g.DrawRectangle($pen, 40, 32, 70, 16)
    # Flush lever
    $g.DrawLine($pen, 50, 52, 62, 52)

    # Toilet bowl
    $bowlPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $bowlPath.AddLine(105, 105, 195, 105)
    $bowlPath.AddArc(120, 105, 80, 80, 0, 90)
    $bowlPath.AddLine(160, 185, 130, 220)
    $bowlPath.AddLine(130, 220, 80, 220)
    $bowlPath.AddLine(80, 220, 80, 135)
    $bowlPath.CloseFigure()
    $g.FillPath($porcelainBrush, $bowlPath)
    $g.DrawPath($pen, $bowlPath)

    # Water inside bowl
    $g.FillEllipse($waterBrush, 120, 115, 60, 25)

    # Toilet seat
    $g.DrawArc($pen, 105, 96, 95, 22, 0, 360)

    $pen.Dispose()
    $porcelainBrush.Dispose()
    $waterBrush.Dispose()
    $seatBrush.Dispose()
}

