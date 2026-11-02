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

# --- QUESTIONS ---
Create-PNG "who" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 49, 27, 146)) 8
    $purple = Get-Brush ([System.Drawing.Color]::FromArgb(255, 123, 31, 162))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Silhouette head & shoulders
    $g.FillEllipse($skin, 110, 80, 85, 90)
    $g.DrawEllipse($pen, 110, 80, 85, 90)
    $g.FillPie($skin, 75, 150, 155, 130, 180, 180)
    $g.DrawArc($pen, 75, 150, 155, 130, 180, 180)

    # Big '?' in foreground
    $qPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $qPath.AddArc(40, 25, 95, 75, 180, 190)
    $qPath.AddLine(135, 62, 100, 95)
    $qPath.AddLine(100, 95, 100, 120)
    $qPath.AddLine(78, 120, 78, 88)
    $qPath.AddLine(78, 88, 108, 60)
    $qPath.AddArc(58, 42, 58, 42, 10, -190)
    $qPath.CloseFigure()
    $g.FillPath($purple, $qPath)
    $g.DrawPath($pen, $qPath)
    $g.FillEllipse($purple, 78, 135, 24, 24)
    $g.DrawEllipse($pen, 78, 135, 24, 24)

    $pen.Dispose(); $purple.Dispose(); $skin.Dispose(); $qPath.Dispose()
}

Create-PNG "where" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) # Map pin red
    $shadow = Get-Brush ([System.Drawing.Color]::FromArgb(100, 0, 0, 0))

    # Ground shadow
    $g.FillEllipse($shadow, 85, 205, 86, 26)

    # Map pin teardrop
    $pin = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pin.AddArc(68, 25, 120, 120, 140, 260)
    $pin.AddLine(175, 115, 128, 215)
    $pin.AddLine(128, 215, 81, 115)
    $pin.CloseFigure()
    $g.FillPath($red, $pin)
    $g.DrawPath($pen, $pin)

    # White inner circle with '?'
    $g.FillEllipse([System.Drawing.Brushes]::White, 98, 55, 60, 60)
    $qPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) 6
    $g.DrawArc($qPen, 116, 65, 24, 20, 180, 190)
    $g.DrawLine($qPen, 128, 85, 128, 95)
    $g.FillEllipse($red, 125, 102, 7, 7)

    $pen.Dispose(); $red.Dispose(); $shadow.Dispose(); $pin.Dispose(); $qPen.Dispose()
}

Create-PNG "when" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 238, 88))
    $handPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7

    # Clock face
    $g.FillEllipse($yellow, 40, 40, 176, 176)
    $g.DrawEllipse($pen, 40, 40, 176, 176)

    # Clock hour tick marks
    $g.FillEllipse([System.Drawing.Brushes]::Black, 124, 52, 8, 8)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 124, 196, 8, 8)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 52, 124, 8, 8)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 196, 124, 8, 8)

    # Clock hands
    $g.DrawLine($handPen, 128, 128, 128, 75)
    $g.DrawLine($handPen, 128, 128, 170, 128)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 120, 120, 16, 16)

    # Question mark accent on top-right
    $qBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 123, 31, 162))
    $qPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 49, 27, 146)) 6
    $g.DrawArc($qPen, 180, 20, 30, 25, 180, 190)
    $g.DrawLine($qPen, 195, 45, 195, 55)
    $g.FillEllipse($qBrush, 192, 62, 8, 8)

    $pen.Dispose(); $yellow.Dispose(); $handPen.Dispose(); $qBrush.Dispose(); $qPen.Dispose()
}

# --- ACTIONS & VERBS ---
Create-PNG "came" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $head = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $arrow = Get-Pen ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) 9

    # Figure facing forward, arms spread welcoming
    $g.FillEllipse($head, 104, 35, 48, 52)
    $g.DrawEllipse($pen, 104, 35, 48, 52)
    $g.DrawLine($pen, 128, 87, 128, 150)
    # Waving arms
    $g.DrawLine($pen, 128, 105, 85, 85)
    $g.DrawLine($pen, 128, 105, 171, 85)
    # Legs
    $g.DrawLine($pen, 128, 150, 100, 205)
    $g.DrawLine($pen, 128, 150, 156, 205)

    # Approaching arrow towards viewer / front
    $g.DrawLine($arrow, 60, 175, 60, 215)
    $g.DrawLine($arrow, 50, 198, 60, 215)
    $g.DrawLine($arrow, 70, 198, 60, 215)

    $pen.Dispose(); $head.Dispose(); $arrow.Dispose()
}

Create-PNG "sitting" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $head = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $chairPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 141, 110, 99)) 9

    # Chair (back, seat, legs)
    $g.DrawLine($chairPen, 75, 70, 75, 190)
    $g.DrawLine($chairPen, 75, 150, 155, 150)
    $g.DrawLine($chairPen, 155, 150, 155, 215)
    $g.DrawLine($chairPen, 75, 150, 75, 215)

    # Person sitting
    $g.FillEllipse($head, 95, 40, 46, 50)
    $g.DrawEllipse($pen, 95, 40, 46, 50)
    # Torso
    $g.DrawLine($pen, 118, 90, 118, 148)
    # Lap / Thighs
    $g.DrawLine($pen, 118, 148, 165, 148)
    # Lower legs
    $g.DrawLine($pen, 165, 148, 165, 205)
    # Arms resting on lap
    $g.DrawLine($pen, 118, 112, 145, 138)

    $pen.Dispose(); $head.Dispose(); $chairPen.Dispose()
}

Create-PNG "waited" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(200, 227, 242, 253))
    $sand = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) # Golden sand

    # Hourglass top & bottom caps
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))
    $g.FillRectangle($wood, 55, 30, 146, 18)
    $g.DrawRectangle($pen, 55, 30, 146, 18)
    $g.FillRectangle($wood, 55, 208, 146, 18)
    $g.DrawRectangle($pen, 55, 208, 146, 18)

    # Glass bulbs
    $hg = New-Object System.Drawing.Drawing2D.GraphicsPath
    $hg.AddLine(70, 48, 186, 48)
    $hg.AddLine(186, 48, 138, 128)
    $hg.AddLine(138, 128, 186, 208)
    $hg.AddLine(186, 208, 70, 208)
    $hg.AddLine(70, 208, 118, 128)
    $hg.AddLine(118, 128, 70, 48)
    $hg.CloseFigure()
    $g.FillPath($glass, $hg)
    $g.DrawPath($pen, $hg)

    # Trickling Sand
    # Sand in top
    $g.FillPie($sand, 85, 75, 86, 50, 0, 180)
    # Sand stream
    $g.DrawLine($pen, 128, 125, 128, 175)
    # Sand in bottom
    $g.FillPie($sand, 78, 160, 100, 48, 180, 180)

    $pen.Dispose(); $glass.Dispose(); $sand.Dispose(); $wood.Dispose(); $hg.Dispose()
}

# --- FEELINGS ---
function Draw-Face([string]$slug, [System.Drawing.Color]$col, [scriptblock]$drawFace) {
    Create-PNG $slug {
        param($g, $s)
        $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
        $brush = Get-Brush $col

        $g.FillEllipse($brush, 28, 28, 200, 200)
        $g.DrawEllipse($pen, 28, 28, 200, 200)

        & $drawFace $g $pen
        $pen.Dispose(); $brush.Dispose()
    }
}

# very_happy
Draw-Face "very_happy" ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) {
    param($g, $pen)
    # Star eyes
    function Star($cx, $cy) {
        $p = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
        $g.DrawLine($p, $cx-14, $cy, $cx+14, $cy)
        $g.DrawLine($p, $cx, $cy-14, $cx, $cy+14)
        $g.DrawLine($p, $cx-10, $cy-10, $cx+10, $cy+10)
        $g.DrawLine($p, $cx-10, $cy+10, $cx+10, $cy-10)
        $p.Dispose()
    }
    Star 85 95; Star 171 95
    # Laughing mouth
    $m = New-Object System.Drawing.Drawing2D.GraphicsPath
    $m.AddArc(65, 105, 126, 95, 0, 180)
    $m.CloseFigure()
    $g.FillPath([System.Drawing.Brushes]::Black, $m)
    $g.DrawPath($pen, $m)
    # Tongue
    $g.FillPie([System.Drawing.Brushes]::IndianRed, 98, 150, 60, 50, 0, 180)
    $m.Dispose()
}

# sad
Draw-Face "sad" ([System.Drawing.Color]::FromArgb(255, 144, 202, 249)) {
    param($g, $pen)
    # Downward mouth
    $g.DrawArc($pen, 80, 150, 96, 60, 190, 160)
    # Sad eyes
    $g.FillEllipse([System.Drawing.Brushes]::Black, 80, 95, 18, 24)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 158, 95, 18, 24)
    # Teardrop
    $tear = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 150, 243))
    $g.FillEllipse($tear, 165, 125, 14, 22)
    $tear.Dispose()
}

# angry
Draw-Face "angry" ([System.Drawing.Color]::FromArgb(255, 239, 83, 80)) {
    param($g, $pen)
    # Furrowed brows
    $g.DrawLine($pen, 65, 75, 105, 95)
    $g.DrawLine($pen, 191, 75, 151, 95)
    # Angry staring eyes
    $g.FillEllipse([System.Drawing.Brushes]::Black, 75, 100, 18, 18)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 163, 100, 18, 18)
    # Grimace teeth
    $g.FillRectangle([System.Drawing.Brushes]::White, 85, 145, 86, 32)
    $g.DrawRectangle($pen, 85, 145, 86, 32)
    $g.DrawLine($pen, 85, 161, 171, 161)
}

# scared
Draw-Face "scared" ([System.Drawing.Color]::FromArgb(255, 179, 157, 219)) {
    param($g, $pen)
    # Wide round eyes
    $g.FillEllipse([System.Drawing.Brushes]::White, 70, 75, 35, 35)
    $g.DrawEllipse($pen, 70, 75, 35, 35)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 84, 89, 12, 12)

    $g.FillEllipse([System.Drawing.Brushes]::White, 151, 75, 35, 35)
    $g.DrawEllipse($pen, 151, 75, 35, 35)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 165, 89, 12, 12)

    # Shivering wavy mouth
    $m = New-Object System.Drawing.Drawing2D.GraphicsPath
    $m.AddBezier(75, 155, 95, 145, 115, 165, 135, 150)
    $m.AddBezier(135, 150, 155, 165, 170, 150, 180, 158)
    $g.DrawPath($pen, $m)
    $m.Dispose()
}

# sleepy
Draw-Face "sleepy" ([System.Drawing.Color]::FromArgb(255, 200, 230, 201)) {
    param($g, $pen)
    # Closed curved peaceful eyes
    $g.DrawArc($pen, 75, 95, 32, 20, 0, 180)
    $g.DrawArc($pen, 149, 95, 32, 20, 0, 180)
    # Small O mouth
    $g.FillEllipse([System.Drawing.Brushes]::Black, 116, 145, 24, 28)

    # Floating 'Zzz'
    $font = New-Object System.Drawing.Font("Arial", 22, [System.Drawing.FontStyle]::Bold)
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 150, 243))
    $g.DrawString("Z", $font, $blue, 185, 35)
    $fontSmall = New-Object System.Drawing.Font("Arial", 16, [System.Drawing.FontStyle]::Bold)
    $g.DrawString("z", $fontSmall, $blue, 170, 60)
    $font.Dispose(); $fontSmall.Dispose(); $blue.Dispose()
}

# shy
Draw-Face "shy" ([System.Drawing.Color]::FromArgb(255, 255, 224, 178)) {
    param($g, $pen)
    # Big blush cheeks
    $blush = Get-Brush ([System.Drawing.Color]::FromArgb(200, 244, 143, 177))
    $g.FillEllipse($blush, 45, 120, 40, 25)
    $g.FillEllipse($blush, 171, 120, 40, 25)
    # Looking down bashful eyes
    $g.DrawArc($pen, 80, 95, 28, 16, 180, 180)
    $g.DrawArc($pen, 148, 95, 28, 16, 180, 180)
    # Small shy smile
    $g.DrawArc($pen, 110, 140, 36, 20, 10, 160)
    $blush.Dispose()
}

# bored
Draw-Face "bored" ([System.Drawing.Color]::FromArgb(255, 224, 224, 224)) {
    param($g, $pen)
    # Half-lidded eyes
    $g.FillEllipse([System.Drawing.Brushes]::Black, 80, 90, 20, 20)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 156, 90, 20, 20)
    $g.DrawLine($pen, 70, 95, 110, 95)
    $g.DrawLine($pen, 146, 95, 186, 95)
    # Flat straight line mouth
    $g.DrawLine($pen, 95, 155, 161, 155)
}

# calm
Draw-Face "calm" ([System.Drawing.Color]::FromArgb(255, 225, 190, 231)) {
    param($g, $pen)
    # Zen closed smiling eyes
    $g.DrawArc($pen, 75, 95, 34, 22, 190, 160)
    $g.DrawArc($pen, 147, 95, 34, 22, 190, 160)
    # Gentle serene smile
    $g.DrawArc($pen, 105, 135, 46, 26, 10, 160)
}

# thinking
Draw-Face "thinking" ([System.Drawing.Color]::FromArgb(255, 255, 238, 88)) {
    param($g, $pen)
    # Looking up sideways eyes
    $g.FillEllipse([System.Drawing.Brushes]::Black, 85, 75, 16, 16)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 155, 75, 16, 16)
    # Thoughtful mouth
    $g.DrawLine($pen, 100, 155, 150, 145)
    # Hand resting on chin
    $hand = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $g.FillEllipse($hand, 140, 175, 45, 35)
    $g.DrawEllipse($pen, 140, 175, 45, 35)
    $hand.Dispose()
}

# dont_understand
Draw-Face "dont_understand" ([System.Drawing.Color]::FromArgb(255, 255, 204, 128)) {
    param($g, $pen)
    # One raised eyebrow, one lowered
    $g.DrawLine($pen, 70, 70, 105, 80)
    $g.DrawLine($pen, 150, 90, 185, 75)
    # One big eye, one small
    $g.FillEllipse([System.Drawing.Brushes]::Black, 80, 90, 22, 22)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 160, 95, 14, 14)
    # Tilted crooked mouth
    $g.DrawLine($pen, 95, 155, 155, 140)
}

# fell (Tripping figure with impact burst)
Create-PNG "fell" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $head = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0))

    # Tilted falling body
    $g.FillEllipse($head, 150, 95, 45, 45)
    $g.DrawEllipse($pen, 150, 95, 45, 45)
    # Torso
    $g.DrawLine($pen, 150, 125, 95, 145)
    # Legs kicking up
    $g.DrawLine($pen, 95, 145, 55, 105)
    $g.DrawLine($pen, 95, 145, 45, 140)
    # Arms flailing
    $g.DrawLine($pen, 130, 132, 145, 180)
    $g.DrawLine($pen, 130, 132, 115, 85)

    # Impact stars on floor
    $floorPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 100, 100, 100)) 7
    $g.DrawLine($floorPen, 25, 205, 231, 205)

    $pen.Dispose(); $head.Dispose(); $star.Dispose(); $floorPen.Dispose()
}

Write-Output "Batch 2 complete!"

