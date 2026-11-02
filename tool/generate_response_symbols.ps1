Add-Type -AssemblyName System.Drawing

$outDir = "assets\symbols"
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }

function Create-PNG([string]$name, [scriptblock]$draw) {
    $size = 256
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    & $draw $g $size

    $outPath = Join-Path $outDir "$name.png"
    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()
    Write-Output "Generated $outPath"
}

function Get-Pen([System.Drawing.Color]$col, [float]$width) {
    $p = New-Object System.Drawing.Pen($col, $width)
    $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $p
}

function Get-Brush([System.Drawing.Color]$col) {
    return New-Object System.Drawing.SolidBrush($col)
}

# emergency_help
Create-PNG "emergency_help" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 211, 47, 47))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))

    # Warning triangle
    $tri = New-Object System.Drawing.Drawing2D.GraphicsPath
    $tri.AddLine(128, 35, 225, 210)
    $tri.AddLine(225, 210, 31, 210)
    $tri.CloseFigure()
    $g.FillPath($yellow, $tri)
    $g.DrawPath($pen, $tri)

    # Exclamation mark '!'
    $g.FillRectangle([System.Drawing.Brushes]::Black, 118, 85, 20, 65)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 117, 165, 22, 22)

    $pen.Dispose(); $red.Dispose(); $yellow.Dispose(); $tri.Dispose()
}

# pain
Create-PNG "pain" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 183, 77)) # Ouch face

    $g.FillEllipse($face, 28, 28, 200, 200)
    $g.DrawEllipse($pen, 28, 28, 200, 200)

    # Bandage on forehead
    $band = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 245, 157))
    $g.FillRectangle($band, 55, 55, 75, 28)
    $g.DrawRectangle($pen, 55, 55, 75, 28)

    # Squeezed shut eyes
    $g.DrawLine($pen, 65, 105, 95, 115)
    $g.DrawLine($pen, 65, 125, 95, 115)
    $g.DrawLine($pen, 191, 105, 161, 115)
    $g.DrawLine($pen, 191, 125, 161, 115)

    # Wavy pain mouth
    $m = New-Object System.Drawing.Drawing2D.GraphicsPath
    $m.AddBezier(85, 165, 105, 150, 125, 180, 145, 160)
    $m.AddBezier(145, 160, 160, 175, 170, 160, 175, 165)
    $g.DrawPath($pen, $m)

    $pen.Dispose(); $face.Dispose(); $band.Dispose(); $m.Dispose()
}

# resp_is (Checkmark)
Create-PNG "resp_is" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 46, 125, 50)) 24
    $g.DrawLine($pen, 50, 135, 105, 195)
    $g.DrawLine($pen, 105, 195, 215, 65)
    $pen.Dispose()
}

# resp_is_not (Cross X)
Create-PNG "resp_is_not" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 211, 47, 47)) 24
    $g.DrawLine($pen, 55, 55, 201, 201)
    $g.DrawLine($pen, 201, 55, 55, 201)
    $pen.Dispose()
}

# resp_ok (OK Hand sign)
Create-PNG "resp_ok" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))

    # Circle formed by thumb and index
    $g.FillEllipse($skin, 65, 75, 70, 70)
    $g.DrawEllipse($pen, 65, 75, 70, 70)
    $g.FillEllipse([System.Drawing.Brushes]::Transparent, 85, 95, 30, 30)

    # 3 upright fingers
    $g.FillRectangle($skin, 125, 45, 18, 70)
    $g.DrawRectangle($pen, 125, 45, 18, 70)
    $g.FillRectangle($skin, 148, 55, 18, 65)
    $g.DrawRectangle($pen, 148, 55, 18, 65)
    $g.FillRectangle($skin, 171, 70, 18, 55)
    $g.DrawRectangle($pen, 171, 70, 18, 55)

    $pen.Dispose(); $skin.Dispose()
}

# resp_why (Question mark)
Create-PNG "resp_why" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 123, 31, 162)) 20
    $brush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 123, 31, 162))

    $g.DrawArc($pen, 85, 35, 86, 75, 180, 190)
    $g.DrawLine($pen, 128, 110, 128, 150)
    $g.FillEllipse($brush, 116, 175, 24, 24)

    $pen.Dispose(); $brush.Dispose()
}

Write-Output "Response panel symbols generated!"

