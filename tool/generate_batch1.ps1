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
    $g.Dispose(); $bmp.Dispose()
    Write-Output "Generated $outPath"
}

function Get-Pen([System.Drawing.Color]$col, [float]$width) {
    $p = New-Object System.Drawing.Pen($col, $width)
    $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $p
}
function Get-Brush([System.Drawing.Color]$col) { return New-Object System.Drawing.SolidBrush($col) }

# ==========================================
# 1. HOME (11 items)
# ==========================================

# again - circular repeat arrows
Create-PNG "again" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,2,136,209)) 16
    $g.DrawArc($pen, 50, 50, 156, 156, 45, 270)
    $brush = Get-Brush ([System.Drawing.Color]::FromArgb(255,2,136,209))
    $g.FillPolygon($brush, @(
        [System.Drawing.Point]::new(175, 40),
        [System.Drawing.Point]::new(215, 75),
        [System.Drawing.Point]::new(165, 95)
    ))
    $pen.Dispose(); $brush.Dispose()
}

# stop - red octagon with STOP palm
Create-PNG "stop" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,211,47,47))
    $white = Get-Brush ([System.Drawing.Color]::White)
    $g.FillPolygon($red, @(
        [System.Drawing.Point]::new(80, 35),
        [System.Drawing.Point]::new(176, 35),
        [System.Drawing.Point]::new(221, 80),
        [System.Drawing.Point]::new(221, 176),
        [System.Drawing.Point]::new(176, 221),
        [System.Drawing.Point]::new(80, 221),
        [System.Drawing.Point]::new(35, 176),
        [System.Drawing.Point]::new(35, 80)
    ))
    $g.DrawPolygon($pen, @(
        [System.Drawing.Point]::new(80, 35),
        [System.Drawing.Point]::new(176, 35),
        [System.Drawing.Point]::new(221, 80),
        [System.Drawing.Point]::new(221, 176),
        [System.Drawing.Point]::new(176, 221),
        [System.Drawing.Point]::new(80, 221),
        [System.Drawing.Point]::new(35, 176),
        [System.Drawing.Point]::new(35, 80)
    ))
    # Raised white palm
    $g.FillEllipse($white, 98, 120, 60, 60)
    $fPen = Get-Pen ([System.Drawing.Color]::White) 12
    $g.DrawLine($fPen, 108, 130, 108, 85)
    $g.DrawLine($fPen, 121, 130, 121, 75)
    $g.DrawLine($fPen, 134, 130, 134, 75)
    $g.DrawLine($fPen, 147, 130, 147, 85)
    $pen.Dispose(); $red.Dispose(); $white.Dispose(); $fPen.Dispose()
}

# go - bright green forward arrow
Create-PNG "go" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))
    $g.FillPolygon($green, @(
        [System.Drawing.Point]::new(35, 95),
        [System.Drawing.Point]::new(135, 95),
        [System.Drawing.Point]::new(135, 55),
        [System.Drawing.Point]::new(220, 128),
        [System.Drawing.Point]::new(135, 201),
        [System.Drawing.Point]::new(135, 161),
        [System.Drawing.Point]::new(35, 161)
    ))
    $g.DrawPolygon($pen, @(
        [System.Drawing.Point]::new(35, 95),
        [System.Drawing.Point]::new(135, 95),
        [System.Drawing.Point]::new(135, 55),
        [System.Drawing.Point]::new(220, 128),
        [System.Drawing.Point]::new(135, 201),
        [System.Drawing.Point]::new(135, 161),
        [System.Drawing.Point]::new(35, 161)
    ))
    $pen.Dispose(); $green.Dispose()
}

# look_core - eyes looking forward attentively
Create-PNG "look_core" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $pupil = Get-Brush ([System.Drawing.Color]::FromArgb(255,2,136,209))
    $black = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    $g.FillEllipse($white, 30, 75, 90, 105)
    $g.DrawEllipse($pen, 30, 75, 90, 105)
    $g.FillEllipse($pupil, 60, 100, 48, 55)
    $g.FillEllipse($black, 72, 112, 24, 30)

    $g.FillEllipse($white, 136, 75, 90, 105)
    $g.DrawEllipse($pen, 136, 75, 90, 105)
    $g.FillEllipse($pupil, 166, 100, 48, 55)
    $g.FillEllipse($black, 178, 112, 24, 30)

    $pen.Dispose(); $white.Dispose(); $pupil.Dispose(); $black.Dispose()
}

# how - thinking gears / mechanism
Create-PNG "how" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))

    $g.FillEllipse($yellow, 50, 75, 100, 100)
    $g.DrawEllipse($pen, 50, 75, 100, 100)
    $w = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($w, 80, 105, 40, 40)
    $g.DrawEllipse($pen, 80, 105, 40, 40)

    $g.FillEllipse($blue, 125, 45, 80, 80)
    $g.DrawEllipse($pen, 125, 45, 80, 80)
    $g.FillEllipse($w, 150, 70, 30, 30)
    $g.DrawEllipse($pen, 150, 70, 30, 30)

    $pen.Dispose(); $yellow.Dispose(); $blue.Dispose(); $w.Dispose()
}

# why - large questioning face / question symbol
Create-PNG "why" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,152,0))
    $qPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,156,39,176)) 18
    $qBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255,156,39,176))

    # Big question mark
    $g.DrawArc($qPen, 80, 35, 95, 85, 180, 200)
    $g.DrawLine($qPen, 138, 120, 128, 160)
    $g.FillEllipse($qBrush, 118, 185, 24, 24)

    $pen.Dispose(); $orange.Dispose(); $qPen.Dispose(); $qBrush.Dispose()
}

# all_core - complete group circle of happy dots
Create-PNG "all_core" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))
    $cBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255,129,212,250))

    $g.FillEllipse($cBrush, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)

    # 4 dots inside representing everyone
    $colors = @([System.Drawing.Color]::FromArgb(255,229,57,53), [System.Drawing.Color]::FromArgb(255,76,175,80), [System.Drawing.Color]::FromArgb(255,255,214,0), [System.Drawing.Color]::FromArgb(255,156,39,176))
    $pts = @([System.Drawing.Point]::new(90,90), [System.Drawing.Point]::new(145,90), [System.Drawing.Point]::new(90,145), [System.Drawing.Point]::new(145,145))
    for ($i=0; $i -lt 4; $i++) {
        $b = Get-Brush $colors[$i]
        $g.FillEllipse($b, $pts[$i].X, $pts[$i].Y, 28, 28)
        $g.DrawEllipse($pen, $pts[$i].X, $pts[$i].Y, 28, 28)
        $b.Dispose()
    }
    $pen.Dispose(); $blue.Dispose(); $cBrush.Dispose()
}

# good - green thumbs up
Create-PNG "good" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(50, 130, 85, 130)
    $path.AddLine(105, 80, 125, 45)
    $path.AddArc(120, 35, 30, 30, 180, 180)
    $path.AddLine(145, 60, 135, 115)
    $path.AddLine(135, 115, 195, 115)
    $path.AddArc(185, 115, 30, 30, 270, 90)
    $path.AddLine(205, 145, 195, 185)
    $path.AddLine(195, 185, 105, 185)
    $path.AddLine(85, 185, 50, 185)
    $path.CloseFigure()
    $g.FillPath($green, $path)
    $g.DrawPath($pen, $path)
    $pen.Dispose(); $green.Dispose(); $path.Dispose()
}

# bad - red thumbs down
Create-PNG "bad" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(50, 125, 85, 125)
    $path.AddLine(105, 175, 125, 210)
    $path.AddArc(120, 190, 30, 30, 0, 180)
    $path.AddLine(145, 195, 135, 140)
    $path.AddLine(135, 140, 195, 140)
    $path.AddArc(185, 110, 30, 30, 0, 90)
    $path.AddLine(205, 110, 195, 70)
    $path.AddLine(195, 70, 105, 70)
    $path.AddLine(85, 70, 50, 70)
    $path.CloseFigure()
    $g.FillPath($red, $path)
    $g.DrawPath($pen, $path)
    $pen.Dispose(); $red.Dispose(); $path.Dispose()
}

# now_core - red clock with active hands pointing directly at noon
Create-PNG "now_core" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88))
    $g.FillEllipse($yellow, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)
    $hPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,211,47,47)) 12
    $g.DrawLine($hPen, 128, 128, 128, 65)
    $g.DrawLine($hPen, 128, 128, 175, 128)
    $dot = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dot, 120, 120, 16, 16)
    $pen.Dispose(); $yellow.Dispose(); $hPen.Dispose(); $dot.Dispose()
}

# help_me - SOS life preserver ring
Create-PNG "help_me" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,112,67))
    $white = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($orange, 40, 40, 176, 176)
    $g.DrawEllipse($pen, 40, 40, 176, 176)
    # White stripes
    $g.FillPie($white, 40, 40, 176, 176, 35, 40)
    $g.FillPie($white, 40, 40, 176, 176, 125, 40)
    $g.FillPie($white, 40, 40, 176, 176, 215, 40)
    $g.FillPie($white, 40, 40, 176, 176, 305, 40)
    # Inner hole
    $hole = Get-Brush ([System.Drawing.Color]::FromArgb(255,224,242,241))
    $g.FillEllipse($hole, 90, 90, 76, 76)
    $g.DrawEllipse($pen, 90, 90, 76, 76)
    $pen.Dispose(); $orange.Dispose(); $white.Dispose(); $hole.Dispose()
}

# ==========================================
# 2. FEELINGS (11 items)
# ==========================================

# surprised - wide eyes and open round mouth
Create-PNG "surprised" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($yellow, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)
    # Big wide eyes
    $w = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($w, 75, 85, 36, 45)
    $g.DrawEllipse($pen, 75, 85, 36, 45)
    $g.FillEllipse($dark, 87, 98, 16, 20)
    $g.FillEllipse($w, 145, 85, 36, 45)
    $g.DrawEllipse($pen, 145, 85, 36, 45)
    $g.FillEllipse($dark, 157, 98, 16, 20)
    # Open 'O' mouth
    $g.FillEllipse($dark, 110, 145, 36, 48)
    $pen.Dispose(); $yellow.Dispose(); $dark.Dispose(); $w.Dispose()
}

# proud - beaming smile with medal/ribbon
Create-PNG "proud" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,193,7))
    $ribbon = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Face
    $g.FillEllipse($yellow, 60, 35, 136, 136)
    $g.DrawEllipse($pen, 60, 35, 136, 136)
    # Eyes happy arcs
    $g.DrawArc($pen, 85, 75, 25, 20, 180, 180)
    $g.DrawArc($pen, 145, 75, 25, 20, 180, 180)
    # Smile
    $g.DrawArc($pen, 100, 105, 55, 35, 0, 180)

    # Ribbon & Medal below
    $g.FillPolygon($ribbon, @([System.Drawing.Point]::new(115, 165), [System.Drawing.Point]::new(100, 225), [System.Drawing.Point]::new(115, 215), [System.Drawing.Point]::new(130, 225)))
    $g.FillPolygon($ribbon, @([System.Drawing.Point]::new(140, 165), [System.Drawing.Point]::new(125, 225), [System.Drawing.Point]::new(140, 215), [System.Drawing.Point]::new(155, 225)))
    $g.FillEllipse($gold, 110, 160, 36, 36)
    $g.DrawEllipse($pen, 110, 160, 36, 36)

    $pen.Dispose(); $yellow.Dispose(); $gold.Dispose(); $ribbon.Dispose()
}

# nervous - wavy trembling mouth and sweat bead
Create-PNG "nervous" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,224,130))
    $g.FillEllipse($yellow, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)
    # Eyes looking sideways
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 75, 95, 20, 20)
    $g.FillEllipse($dark, 135, 95, 20, 20)
    # Wavy mouth
    $wPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 6
    $g.DrawBezier($wPen, 85, 155, 105, 145, 120, 165, 140, 150)
    # Sweat drop
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))
    $g.FillEllipse($blue, 180, 75, 20, 28)

    $pen.Dispose(); $yellow.Dispose(); $dark.Dispose(); $wPen.Dispose(); $blue.Dispose()
}

# brave - superhero shield / cape emblem
Create-PNG "brave" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,25,118,210))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,211,47,47))

    # Shield
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(50, 45, 206, 45)
    $path.AddLine(206, 45, 206, 135)
    $path.AddArc(50, 65, 156, 145, 0, 90)
    $path.AddLine(128, 215, 50, 135)
    $path.CloseFigure()
    $g.FillPath($blue, $path)
    $g.DrawPath($pen, $path)

    # Star on shield
    $g.FillPolygon($gold, @(
        [System.Drawing.Point]::new(128, 65),
        [System.Drawing.Point]::new(140, 100),
        [System.Drawing.Point]::new(175, 100),
        [System.Drawing.Point]::new(145, 120),
        [System.Drawing.Point]::new(158, 155),
        [System.Drawing.Point]::new(128, 135),
        [System.Drawing.Point]::new(98, 155),
        [System.Drawing.Point]::new(111, 120),
        [System.Drawing.Point]::new(81, 100),
        [System.Drawing.Point]::new(116, 100)
    ))
    $pen.Dispose(); $blue.Dispose(); $gold.Dispose(); $red.Dispose(); $path.Dispose()
}

# confused - raised spiral question over head
Create-PNG "confused" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $g.FillEllipse($yellow, 55, 65, 146, 146)
    $g.DrawEllipse($pen, 55, 65, 146, 146)
    # One eye big, one small
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 85, 105, 28, 28)
    $g.FillEllipse($dark, 145, 112, 16, 16)
    # Tilted crooked mouth
    $g.DrawLine($pen, 95, 170, 155, 155)
    # Little spiral above
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,156,39,176)) 6
    $g.DrawArc($sPen, 110, 20, 35, 35, 0, 300)

    $pen.Dispose(); $yellow.Dispose(); $dark.Dispose(); $sPen.Dispose()
}

# excited - big star eyes and joyful open mouth
Create-PNG "excited" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255,230,81,0))
    $mouth = Get-Brush ([System.Drawing.Color]::FromArgb(255,216,27,96))

    $g.FillEllipse($yellow, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)

    # Star Eyes
    $g.FillEllipse($star, 75, 85, 30, 30)
    $g.FillEllipse($star, 151, 85, 30, 30)

    # Joyful grin
    $g.FillPie($mouth, 85, 115, 86, 70, 0, 180)
    $g.DrawArc($pen, 85, 115, 86, 70, 0, 180)
    $g.DrawLine($pen, 85, 150, 171, 150)

    $pen.Dispose(); $yellow.Dispose(); $star.Dispose(); $mouth.Dispose()
}

# embarrassed - pink blush cheeks looking down
Create-PNG "embarrassed" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,244,143,177))
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    $g.FillEllipse($yellow, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)

    # Eyes closed looking down
    $g.DrawArc($pen, 75, 100, 30, 18, 0, 180)
    $g.DrawArc($pen, 151, 100, 30, 18, 0, 180)

    # Big rosy blush circles
    $g.FillEllipse($pink, 65, 125, 38, 25)
    $g.FillEllipse($pink, 153, 125, 38, 25)

    # Shy small smile
    $g.DrawArc($pen, 110, 150, 36, 20, 0, 180)

    $pen.Dispose(); $yellow.Dispose(); $pink.Dispose(); $dark.Dispose()
}

# lonely - single small figure under rainy grey cloud
Create-PNG "lonely" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $grey = Get-Brush ([System.Drawing.Color]::FromArgb(255,176,190,197))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,100,181,246))

    # Cloud
    $g.FillEllipse($grey, 55, 40, 70, 50)
    $g.FillEllipse($grey, 105, 30, 80, 60)
    $g.FillEllipse($grey, 150, 45, 60, 45)
    $g.DrawArc($pen, 55, 40, 70, 50, 140, 180)
    $g.DrawArc($pen, 105, 30, 80, 60, 180, 160)
    $g.DrawArc($pen, 150, 45, 60, 45, 270, 160)

    # Rain drops
    $rPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,3,169,244)) 5
    $g.DrawLine($rPen, 85, 100, 80, 120)
    $g.DrawLine($rPen, 135, 105, 130, 125)
    $g.DrawLine($rPen, 180, 100, 175, 120)

    # Small sad face sitting
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $g.FillEllipse($skin, 108, 145, 40, 40)
    $g.DrawEllipse($pen, 108, 145, 40, 40)
    $g.DrawArc($pen, 118, 172, 20, 14, 180, 180)

    $pen.Dispose(); $grey.Dispose(); $blue.Dispose(); $rPen.Dispose(); $skin.Dispose()
}

# tomorrow - sunrise over the green horizon
Create-PNG "tomorrow" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))
    $hill = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))

    # Sun rising
    $g.FillPie($sun, 68, 55, 120, 120, 180, 180)
    $g.DrawArc($pen, 68, 55, 120, 120, 180, 180)

    # Sun rays
    $rPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,179,0)) 8
    $g.DrawLine($rPen, 128, 45, 128, 20)
    $g.DrawLine($rPen, 75, 75, 50, 55)
    $g.DrawLine($rPen, 181, 75, 206, 55)

    # Horizon hill
    $g.FillRectangle($hill, 30, 130, 196, 90)
    $g.DrawLine($pen, 30, 130, 226, 130)

    $pen.Dispose(); $sun.Dispose(); $hill.Dispose(); $rPen.Dispose()
}

# tonight - dark blue sky with crescent moon and stars
Create-PNG "tonight" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $night = Get-Brush ([System.Drawing.Color]::FromArgb(255,40,53,147))
    $moon = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88))
    $star = Get-Brush ([System.Drawing.Color]::White)

    # Night disk
    $g.FillEllipse($night, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)

    # Crescent moon
    $mPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $mPath.AddArc(80, 75, 80, 80, 45, 270)
    $mPath.AddArc(100, 75, 60, 80, 290, -230)
    $mPath.CloseFigure()
    $g.FillPath($moon, $mPath)

    # Little twinkling stars
    $g.FillEllipse($star, 165, 80, 10, 10)
    $g.FillEllipse($star, 175, 130, 8, 8)
    $g.FillEllipse($star, 95, 65, 8, 8)

    $pen.Dispose(); $night.Dispose(); $moon.Dispose(); $star.Dispose(); $mPath.Dispose()
}

# soon - hourglass with flowing sand
Create-PNG "soon" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $sand = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,193,7))
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))

    # Wooden caps
    $g.FillRectangle($wood, 60, 35, 136, 18)
    $g.DrawRectangle($pen, 60, 35, 136, 18)
    $g.FillRectangle($wood, 60, 203, 136, 18)
    $g.DrawRectangle($pen, 60, 203, 136, 18)

    # Hourglass body
    $hPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $hPath.AddLine(75, 53, 181, 53)
    $hPath.AddLine(181, 53, 138, 128)
    $hPath.AddLine(138, 128, 181, 203)
    $hPath.AddLine(181, 203, 75, 203)
    $hPath.AddLine(75, 203, 118, 128)
    $hPath.CloseFigure()
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(160,225,245,254))
    $g.FillPath($glass, $hPath)
    $g.DrawPath($pen, $hPath)

    # Sand
    $g.FillPolygon($sand, @([System.Drawing.Point]::new(95, 75), [System.Drawing.Point]::new(161, 75), [System.Drawing.Point]::new(128, 125)))
    $g.FillPolygon($sand, @([System.Drawing.Point]::new(128, 145), [System.Drawing.Point]::new(165, 200), [System.Drawing.Point]::new(91, 200)))

    $pen.Dispose(); $sand.Dispose(); $wood.Dispose(); $hPath.Dispose(); $glass.Dispose()
}

# ==========================================
# 3. FOOD (11 items)
# ==========================================

# kitfo - traditional Ethiopian clay pot with minced seasoned beef and butter
Create-PNG "kitfo" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $clay = Get-Brush ([System.Drawing.Color]::FromArgb(255,141,110,99))
    $beef = Get-Brush ([System.Drawing.Color]::FromArgb(255,198,40,40))
    $butter = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88))

    # Clay pan (Mitad / Dest)
    $g.FillEllipse($clay, 45, 100, 166, 100)
    $g.DrawEllipse($pen, 45, 100, 166, 100)

    # Minced meat inside
    $g.FillEllipse($beef, 60, 115, 136, 70)

    # Golden niter kibbeh (spiced butter) pool
    $g.FillEllipse($butter, 110, 135, 36, 25)

    $pen.Dispose(); $clay.Dispose(); $beef.Dispose(); $butter.Dispose()
}

# ayib - fresh white Ethiopian cheese bowl with herb sprinkle
Create-PNG "ayib" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,112,67))
    $cheese = Get-Brush ([System.Drawing.Color]::White)
    $herb = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))

    # Bowl
    $g.FillPie($bowl, 45, 90, 166, 120, 0, 180)
    $g.DrawArc($pen, 45, 90, 166, 120, 0, 180)
    $g.DrawLine($pen, 45, 150, 211, 150)

    # Heaping white mound of ayib
    $g.FillEllipse($cheese, 65, 95, 126, 65)
    $g.DrawArc($pen, 65, 95, 126, 65, 180, 180)

    # Green herb flecks
    $g.FillEllipse($herb, 105, 115, 8, 8)
    $g.FillEllipse($herb, 125, 110, 8, 8)
    $g.FillEllipse($herb, 145, 120, 8, 8)

    $pen.Dispose(); $bowl.Dispose(); $cheese.Dispose(); $herb.Dispose()
}

# misir - rich red-brown lentil stew bowl
Create-PNG "misir" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))
    $lentil = Get-Brush ([System.Drawing.Color]::FromArgb(255,183,28,28))

    $g.FillPie($bowl, 45, 90, 166, 120, 0, 180)
    $g.DrawArc($pen, 45, 90, 166, 120, 0, 180)
    $g.DrawLine($pen, 45, 150, 211, 150)

    # Stew surface
    $g.FillEllipse($lentil, 55, 125, 146, 45)
    $g.DrawEllipse($pen, 55, 125, 146, 45)

    $pen.Dispose(); $bowl.Dispose(); $lentil.Dispose()
}

# kik - vibrant yellow split pea alicha stew bowl
Create-PNG "kik" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255,93,64,55))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    $g.FillPie($bowl, 45, 90, 166, 120, 0, 180)
    $g.DrawArc($pen, 45, 90, 166, 120, 0, 180)
    $g.DrawLine($pen, 45, 150, 211, 150)

    $g.FillEllipse($yellow, 55, 125, 146, 45)
    $g.DrawEllipse($pen, 55, 125, 146, 45)

    $pen.Dispose(); $bowl.Dispose(); $yellow.Dispose()
}

# honey - honey jar with wooden dipper
Create-PNG "honey" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $amber = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))
    $lid = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Jar
    $g.FillRectangle($amber, 70, 95, 116, 110)
    $g.DrawRectangle($pen, 70, 95, 116, 110)

    # Lid
    $g.FillRectangle($lid, 60, 75, 136, 22)
    $g.DrawRectangle($pen, 60, 75, 136, 22)

    # Honeycomb label
    $w = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($w, 100, 125, 56, 50)
    $g.DrawEllipse($pen, 100, 125, 56, 50)

    $pen.Dispose(); $amber.Dispose(); $lid.Dispose(); $w.Dispose()
}

# biscuit - crispy round golden biscuit with fork punctures
Create-PNG "biscuit" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $biscuit = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,136,127))

    $g.FillEllipse($biscuit, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)

    # Punctures in grid
    for ($x=85; $x -le 165; $x+=25) {
        for ($y=85; $y -le 165; $y+=25) {
            $g.FillEllipse($dark, $x, $y, 8, 8)
        }
    }
    $pen.Dispose(); $biscuit.Dispose(); $dark.Dispose()
}

# soup - hot steaming soup bowl with spoon
Create-PNG "soup" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255,38,166,154))
    $soup = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,138,101))

    $g.FillPie($bowl, 45, 100, 166, 115, 0, 180)
    $g.DrawArc($pen, 45, 100, 166, 115, 0, 180)
    $g.DrawLine($pen, 45, 157, 211, 157)

    $g.FillEllipse($soup, 55, 135, 146, 45)

    # Steam
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,112,67)) 5
    $g.DrawArc($sPen, 95, 45, 20, 45, 90, 180)
    $g.DrawArc($sPen, 140, 45, 20, 45, 270, 180)

    $pen.Dispose(); $bowl.Dispose(); $soup.Dispose(); $sPen.Dispose()
}

# orange - juicy orange fruit with leaf
Create-PNG "orange" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,112,67))
    $leaf = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))

    $g.FillEllipse($orange, 50, 65, 156, 156)
    $g.DrawEllipse($pen, 50, 65, 156, 156)

    # Leaf & stem
    $g.FillEllipse($leaf, 125, 30, 45, 25)
    $g.DrawEllipse($pen, 125, 30, 45, 25)
    $g.DrawLine($pen, 128, 65, 128, 45)

    $pen.Dispose(); $orange.Dispose(); $leaf.Dispose()
}

# mango - ripe golden-orange tropical mango
Create-PNG "mango" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $mango = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,160,0))
    $leaf = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))

    $mPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $mPath.AddArc(65, 55, 120, 150, 270, 180)
    $mPath.AddArc(75, 75, 100, 130, 90, 180)
    $mPath.CloseFigure()
    $g.FillPath($mango, $mPath)
    $g.DrawPath($pen, $mPath)

    # Green leaf
    $g.FillEllipse($leaf, 80, 35, 45, 22)
    $g.DrawEllipse($pen, 80, 35, 45, 22)

    $pen.Dispose(); $mango.Dispose(); $leaf.Dispose(); $mPath.Dispose()
}

# papaya - sliced open papaya with black round seeds
Create-PNG "papaya" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,152,0))
    $flesh = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,87,34))
    $seed = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    $g.FillEllipse($skin, 65, 40, 126, 176)
    $g.DrawEllipse($pen, 65, 40, 126, 176)

    $g.FillEllipse($flesh, 80, 55, 96, 146)

    # Black seeds in center cavity
    for ($i=0; $i -lt 12; $i++) {
        $x = 115 + ($i % 3 * 10)
        $y = 95 + ([Math]::Floor($i / 3) * 15)
        $g.FillEllipse($seed, $x, $y, 8, 8)
    }
    $pen.Dispose(); $skin.Dispose(); $flesh.Dispose(); $seed.Dispose()
}

# soda - refreshing glass bottle with bubble sparkles
Create-PNG "soda" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $drink = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $cap = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Bottle body
    $g.FillRectangle($drink, 80, 105, 96, 115)
    $g.DrawRectangle($pen, 80, 105, 96, 115)

    # Bottle neck
    $g.FillRectangle($drink, 105, 55, 46, 50)
    $g.DrawRectangle($pen, 105, 55, 46, 50)

    # Cap
    $g.FillRectangle($cap, 100, 42, 56, 15)
    $g.DrawRectangle($pen, 100, 42, 56, 15)

    # Straw
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,238,88)) 8
    $g.DrawLine($sPen, 128, 42, 170, 15)

    $pen.Dispose(); $drink.Dispose(); $cap.Dispose(); $sPen.Dispose()
}

# ==========================================
# 4. OBJECTS (11 items)
# ==========================================

# jacket - warm winter jacket with zipper
Create-PNG "jacket" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,21,101,192))
    $collar = Get-Brush ([System.Drawing.Color]::FromArgb(255,13,71,161))

    # Torso
    $g.FillRectangle($blue, 75, 75, 106, 135)
    $g.DrawRectangle($pen, 75, 75, 106, 135)

    # Sleeves
    $g.FillPolygon($blue, @([System.Drawing.Point]::new(75, 75), [System.Drawing.Point]::new(35, 145), [System.Drawing.Point]::new(60, 155), [System.Drawing.Point]::new(75, 110)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(75, 75), [System.Drawing.Point]::new(35, 145), [System.Drawing.Point]::new(60, 155), [System.Drawing.Point]::new(75, 110)))
    $g.FillPolygon($blue, @([System.Drawing.Point]::new(181, 75), [System.Drawing.Point]::new(221, 145), [System.Drawing.Point]::new(196, 155), [System.Drawing.Point]::new(181, 110)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(181, 75), [System.Drawing.Point]::new(221, 145), [System.Drawing.Point]::new(196, 155), [System.Drawing.Point]::new(181, 110)))

    # Zipper line
    $zPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,214,0)) 6
    $g.DrawLine($zPen, 128, 75, 128, 210)

    $pen.Dispose(); $blue.Dispose(); $collar.Dispose(); $zPen.Dispose()
}

# hat - stylish baseball cap
Create-PNG "hat" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Cap dome
    $g.FillPie($red, 55, 65, 135, 120, 180, 180)
    $g.DrawArc($pen, 55, 65, 135, 120, 180, 180)
    $g.DrawLine($pen, 55, 125, 190, 125)

    # Visor bill pointing right
    $g.FillEllipse($red, 135, 120, 85, 25)
    $g.DrawArc($pen, 135, 120, 85, 25, 270, 180)

    # Top button
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $g.FillEllipse($gold, 118, 58, 18, 14)

    $pen.Dispose(); $red.Dispose(); $gold.Dispose()
}

# scissors - sharp craft scissors
Create-PNG "scissors" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $silver = Get-Pen ([System.Drawing.Color]::FromArgb(255,144,164,174)) 14
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Blades crossed
    $g.DrawLine($silver, 80, 50, 160, 160)
    $g.DrawLine($silver, 175, 50, 95, 160)

    # Pivot pin
    $pin = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($pin, 122, 100, 14, 14)

    # Red finger loops
    $g.FillEllipse($red, 60, 155, 45, 55)
    $g.DrawEllipse($pen, 60, 155, 45, 55)
    $w = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($w, 72, 170, 20, 26)

    $g.FillEllipse($red, 150, 155, 45, 55)
    $g.DrawEllipse($pen, 150, 155, 45, 55)
    $g.FillEllipse($w, 162, 170, 20, 26)

    $pen.Dispose(); $silver.Dispose(); $red.Dispose(); $pin.Dispose(); $w.Dispose()
}

# ruler - yellow metric measuring ruler
Create-PNG "ruler" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    $g.FillRectangle($yellow, 40, 100, 176, 55)
    $g.DrawRectangle($pen, 40, 100, 176, 55)

    # Tick marks
    $mPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 4
    for ($x=55; $x -le 205; $x+=15) {
        $h = if ($x % 30 -eq 10 -or $x % 30 -eq 25) { 25 } else { 15 }
        $g.DrawLine($mPen, $x, 100, $x, (100 + $h))
    }
    $pen.Dispose(); $yellow.Dispose(); $mPen.Dispose()
}

# clock - wall clock showing 3:00
Create-PNG "clock" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,255,255))
    $frame = Get-Brush ([System.Drawing.Color]::FromArgb(255,142,36,170))

    $g.FillEllipse($frame, 40, 40, 176, 176)
    $g.DrawEllipse($pen, 40, 40, 176, 176)

    $g.FillEllipse($face, 55, 55, 146, 146)
    $g.DrawEllipse($pen, 55, 55, 146, 146)

    # Hands at 3:00
    $hPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $g.DrawLine($hPen, 128, 128, 128, 75)
    $g.DrawLine($hPen, 128, 128, 175, 128)

    $dot = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $g.FillEllipse($dot, 122, 122, 14, 14)

    $pen.Dispose(); $face.Dispose(); $frame.Dispose(); $hPen.Dispose(); $dot.Dispose()
}

# plate - dining plate with blue decorative rim
Create-PNG "plate" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $rim = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $center = Get-Brush ([System.Drawing.Color]::White)

    $g.FillEllipse($rim, 40, 55, 176, 146)
    $g.DrawEllipse($pen, 40, 55, 176, 146)

    $g.FillEllipse($center, 65, 75, 126, 106)
    $g.DrawEllipse($pen, 65, 75, 126, 106)

    $pen.Dispose(); $rim.Dispose(); $center.Dispose()
}

# fork - shiny dinner fork with 4 tines
Create-PNG "fork" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $silver = Get-Brush ([System.Drawing.Color]::FromArgb(255,176,190,197))

    # Handle
    $g.FillRectangle($silver, 120, 110, 16, 115)
    $g.DrawRectangle($pen, 120, 110, 16, 115)

    # Base of tines
    $g.FillRectangle($silver, 95, 80, 66, 35)
    $g.DrawRectangle($pen, 95, 80, 66, 35)

    # 4 tines
    $tPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $g.DrawLine($tPen, 102, 80, 102, 35)
    $g.DrawLine($tPen, 119, 80, 119, 35)
    $g.DrawLine($tPen, 137, 80, 137, 35)
    $g.DrawLine($tPen, 154, 80, 154, 35)

    $pen.Dispose(); $silver.Dispose(); $tPen.Dispose()
}

# towel - folded plush bathroom towel
Create-PNG "towel" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $cyan = Get-Brush ([System.Drawing.Color]::FromArgb(255,0,188,212))

    $g.FillRectangle($cyan, 50, 75, 156, 105)
    $g.DrawRectangle($pen, 50, 75, 156, 105)

    # Folds
    $fPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,0,131,143)) 8
    $g.DrawLine($fPen, 50, 115, 206, 115)
    $g.DrawLine($fPen, 50, 145, 206, 145)

    $pen.Dispose(); $cyan.Dispose(); $fPen.Dispose()
}

# comb - hair comb with row of fine teeth
Create-PNG "comb" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $purple = Get-Brush ([System.Drawing.Color]::FromArgb(255,142,36,170))

    # Spine
    $g.FillRectangle($purple, 45, 75, 166, 35)
    $g.DrawRectangle($pen, 45, 75, 166, 35)

    # Teeth
    $tPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,142,36,170)) 6
    for ($x=55; $x -le 200; $x+=12) {
        $g.DrawLine($tPen, $x, 110, $x, 175)
    }

    $pen.Dispose(); $purple.Dispose(); $tPen.Dispose()
}

# ball - colorful soccer/play ball
Create-PNG "ball" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $black = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    $g.FillEllipse($white, 45, 45, 166, 166)
    $g.DrawEllipse($pen, 45, 45, 166, 166)

    # Center pentagon
    $g.FillPolygon($black, @(
        [System.Drawing.Point]::new(128, 95),
        [System.Drawing.Point]::new(155, 115),
        [System.Drawing.Point]::new(145, 145),
        [System.Drawing.Point]::new(111, 145),
        [System.Drawing.Point]::new(101, 115)
    ))

    # Spokes to edges
    $g.DrawLine($pen, 128, 95, 128, 45)
    $g.DrawLine($pen, 155, 115, 205, 100)
    $g.DrawLine($pen, 145, 145, 185, 190)
    $g.DrawLine($pen, 111, 145, 71, 190)
    $g.DrawLine($pen, 101, 115, 51, 100)

    $pen.Dispose(); $white.Dispose(); $black.Dispose()
}

# car - cute red toy car
Create-PNG "car" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(255,179,229,252))
    $wheel = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    # Car body
    $cPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $cPath.AddLine(40, 160, 40, 125)
    $cPath.AddLine(40, 125, 80, 125)
    $cPath.AddLine(80, 125, 110, 80)
    $cPath.AddLine(110, 80, 175, 80)
    $cPath.AddLine(175, 80, 205, 125)
    $cPath.AddLine(205, 125, 220, 125)
    $cPath.AddLine(220, 125, 220, 160)
    $cPath.CloseFigure()
    $g.FillPath($red, $cPath)
    $g.DrawPath($pen, $cPath)

    # Windows
    $g.FillPolygon($glass, @([System.Drawing.Point]::new(115, 88), [System.Drawing.Point]::new(140, 88), [System.Drawing.Point]::new(140, 120), [System.Drawing.Point]::new(90, 120)))
    $g.FillPolygon($glass, @([System.Drawing.Point]::new(148, 88), [System.Drawing.Point]::new(170, 88), [System.Drawing.Point]::new(195, 120), [System.Drawing.Point]::new(148, 120)))

    # Wheels
    $g.FillEllipse($wheel, 65, 145, 45, 45)
    $g.DrawEllipse($pen, 65, 145, 45, 45)
    $g.FillEllipse($wheel, 155, 145, 45, 45)
    $g.DrawEllipse($pen, 155, 145, 45, 45)

    $pen.Dispose(); $red.Dispose(); $glass.Dispose(); $wheel.Dispose(); $cPath.Dispose()
}

Write-Output "Batch 1 complete (44 symbols generated)!"

