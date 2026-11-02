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
# 8. ACTIONS (11 items)
# ==========================================

# eat_action - hand bringing food to mouth
Create-PNG "eat_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $apple = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Face profile with open mouth
    $fPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $fPath.AddArc(40, 50, 100, 120, 120, 180)
    $fPath.AddLine(100, 170, 115, 145)
    $fPath.AddLine(115, 145, 95, 130)
    $fPath.AddLine(95, 130, 120, 115)
    $fPath.AddLine(120, 115, 105, 55)
    $fPath.CloseFigure()
    $g.FillPath($skin, $fPath)
    $g.DrawPath($pen, $fPath)

    # Eye
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 75, 80, 10, 10)

    # Hand holding red food bite
    $g.FillEllipse($apple, 145, 105, 45, 45)
    $g.DrawEllipse($pen, 145, 105, 45, 45)

    # Hand fingers
    $g.FillEllipse($skin, 175, 120, 45, 40)
    $g.DrawEllipse($pen, 175, 120, 45, 40)

    $pen.Dispose(); $skin.Dispose(); $apple.Dispose(); $dark.Dispose(); $fPath.Dispose()
}

# drink_action - glass tipped drinking
Create-PNG "drink_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(255,179,229,252))
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))

    # Glass tilted 30 deg
    $g.TranslateTransform(128, 128)
    $g.RotateTransform(30)

    $g.FillRectangle($glass, -45, -75, 90, 140)
    $g.DrawRectangle($pen, -45, -75, 90, 140)

    # Water inside tilted
    $g.FillRectangle($water, -40, -20, 80, 80)

    $g.ResetTransform()

    # Flowing drink droplets
    $b = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))
    $g.FillEllipse($b, 80, 150, 15, 20)
    $g.FillEllipse($b, 65, 175, 12, 16)

    $pen.Dispose(); $glass.Dispose(); $water.Dispose(); $b.Dispose()
}

# help_action - two hands clasping each other to help up
Create-PNG "help_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin1 = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $skin2 = Get-Brush ([System.Drawing.Color]::FromArgb(255,215,160,100))

    # Hand 1 coming from top right
    $g.FillRectangle($skin1, 130, 40, 50, 95)
    $g.DrawRectangle($pen, 130, 40, 50, 95)

    # Hand 2 coming from bottom left reaching up
    $g.FillRectangle($skin2, 75, 120, 50, 95)
    $g.DrawRectangle($pen, 75, 120, 50, 95)

    # Clasping fingers overlap
    $g.FillEllipse($skin1, 95, 105, 65, 50)
    $g.DrawEllipse($pen, 95, 105, 65, 50)

    # Star sparkles of helpfulness
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $g.FillEllipse($star, 195, 85, 20, 20)

    $pen.Dispose(); $skin1.Dispose(); $skin2.Dispose(); $star.Dispose()
}

# look_action - magnifying glass looking closely
Create-PNG "look_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(255,224,247,250))
    $handle = Get-Brush ([System.Drawing.Color]::FromArgb(255,141,110,99))

    # Lens circle
    $g.FillEllipse($glass, 50, 45, 120, 120)
    $g.DrawEllipse($pen, 50, 45, 120, 120)

    # Eye inside lens
    $white = Get-Brush ([System.Drawing.Color]::White)
    $pupil = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $g.FillEllipse($white, 75, 80, 70, 50)
    $g.DrawEllipse($pen, 75, 80, 70, 50)
    $g.FillEllipse($pupil, 95, 90, 30, 30)

    # Handle
    $hPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,141,110,99)) 16
    $g.DrawLine($hPen, 150, 145, 210, 205)
    $g.DrawLine($pen, 150, 145, 210, 205)

    $pen.Dispose(); $glass.Dispose(); $handle.Dispose(); $white.Dispose(); $pupil.Dispose(); $hPen.Dispose()
}

# give_action - open hand extending gift box outward
Create-PNG "give_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $gift = Get-Brush ([System.Drawing.Color]::FromArgb(255,233,30,99))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Open palm
    $g.FillRectangle($skin, 40, 155, 125, 40)
    $g.DrawRectangle($pen, 40, 155, 125, 40)

    # Gift box resting on hand
    $g.FillRectangle($gift, 105, 75, 80, 80)
    $g.DrawRectangle($pen, 105, 75, 80, 80)

    # Ribbon
    $g.FillRectangle($gold, 138, 75, 14, 80)
    $g.FillRectangle($gold, 105, 108, 80, 14)

    # Arrow forward
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,76,175,80)) 8
    $g.DrawLine($aPen, 185, 115, 225, 115)
    $g.DrawLine($aPen, 215, 100, 225, 115)
    $g.DrawLine($aPen, 215, 130, 225, 115)

    $pen.Dispose(); $skin.Dispose(); $gift.Dispose(); $gold.Dispose(); $aPen.Dispose()
}

# take_action - hand taking / receiving gift box inward
Create-PNG "take_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $gift = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Hand grasping
    $g.FillRectangle($skin, 90, 155, 125, 40)
    $g.DrawRectangle($pen, 90, 155, 125, 40)

    # Gift box
    $g.FillRectangle($gift, 75, 75, 80, 80)
    $g.DrawRectangle($pen, 75, 75, 80, 80)
    $g.FillRectangle($gold, 108, 75, 14, 80)
    $g.FillRectangle($gold, 75, 108, 80, 14)

    # Arrow inward to self
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,112,67)) 8
    $g.DrawLine($aPen, 70, 115, 30, 115)
    $g.DrawLine($aPen, 45, 100, 30, 115)
    $g.DrawLine($aPen, 45, 130, 30, 115)

    $pen.Dispose(); $skin.Dispose(); $gift.Dispose(); $gold.Dispose(); $aPen.Dispose()
}

# open_action - open cardboard box / open door
Create-PNG "open_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $box = Get-Brush ([System.Drawing.Color]::FromArgb(255,215,160,100))

    # Box base
    $g.FillRectangle($box, 60, 115, 136, 95)
    $g.DrawRectangle($pen, 60, 115, 136, 95)

    # Open flaps angled up
    $g.FillPolygon($box, @([System.Drawing.Point]::new(60, 115), [System.Drawing.Point]::new(35, 65), [System.Drawing.Point]::new(95, 85), [System.Drawing.Point]::new(105, 115)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(60, 115), [System.Drawing.Point]::new(35, 65), [System.Drawing.Point]::new(95, 85), [System.Drawing.Point]::new(105, 115)))

    $g.FillPolygon($box, @([System.Drawing.Point]::new(196, 115), [System.Drawing.Point]::new(221, 65), [System.Drawing.Point]::new(161, 85), [System.Drawing.Point]::new(151, 115)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(196, 115), [System.Drawing.Point]::new(221, 65), [System.Drawing.Point]::new(161, 85), [System.Drawing.Point]::new(151, 115)))

    $pen.Dispose(); $box.Dispose()
}

# close_action - closed box securely taped
Create-PNG "close_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $box = Get-Brush ([System.Drawing.Color]::FromArgb(255,215,160,100))
    $tape = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    $g.FillRectangle($box, 55, 85, 146, 125)
    $g.DrawRectangle($pen, 55, 85, 146, 125)

    # Packing tape cross
    $g.FillRectangle($tape, 118, 85, 20, 125)
    $g.FillRectangle($tape, 55, 138, 146, 20)

    $pen.Dispose(); $box.Dispose(); $tape.Dispose()
}

# swim - person swimming with goggles in blue water waves
Create-PNG "swim" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Swimmer head with cap
    $cap = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,87,34))
    $g.FillEllipse($skin, 105, 65, 55, 55)
    $g.FillPie($cap, 105, 60, 55, 45, 180, 180)
    $g.DrawEllipse($pen, 105, 65, 55, 55)

    # Arm stroke
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,204,128)) 16
    $g.DrawArc($aPen, 70, 75, 95, 85, 180, 140)

    # Water ripples
    $g.FillRectangle($water, 35, 135, 186, 75)
    $wPen = Get-Pen ([System.Drawing.Color]::White) 6
    $g.DrawArc($wPen, 50, 155, 45, 25, 0, 180)
    $g.DrawArc($wPen, 115, 155, 45, 25, 0, 180)
    $g.DrawArc($wPen, 175, 155, 45, 25, 0, 180)

    $pen.Dispose(); $water.Dispose(); $skin.Dispose(); $cap.Dispose(); $aPen.Dispose(); $wPen.Dispose()
}

# climb - figure climbing wooden ladder
Create-PNG "climb" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255,141,110,99))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))

    # Ladder uprights
    $g.FillRectangle($wood, 75, 30, 14, 195)
    $g.DrawRectangle($pen, 75, 30, 14, 195)
    $g.FillRectangle($wood, 167, 30, 14, 195)
    $g.DrawRectangle($pen, 167, 30, 14, 195)

    # Ladder rungs
    for ($y=55; $y -le 195; $y+=35) {
        $g.FillRectangle($wood, 89, $y, 78, 12)
        $g.DrawRectangle($pen, 89, $y, 78, 12)
    }

    # Climbing person
    $g.FillEllipse($skin, 108, 60, 40, 40)
    $g.DrawEllipse($pen, 108, 60, 40, 40)
    $g.FillRectangle($blue, 110, 100, 36, 55)

    # Upward arrow
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,76,175,80)) 8
    $g.DrawLine($aPen, 195, 120, 195, 60)
    $g.DrawLine($aPen, 185, 75, 195, 60)
    $g.DrawLine($aPen, 205, 75, 195, 60)

    $pen.Dispose(); $wood.Dispose(); $skin.Dispose(); $blue.Dispose(); $aPen.Dispose()
}

# push - figure pushing against heavy block
Create-PNG "push" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,230,81,0))
    $block = Get-Brush ([System.Drawing.Color]::FromArgb(255,120,144,156))

    # Heavy block being pushed
    $g.FillRectangle($block, 145, 80, 75, 125)
    $g.DrawRectangle($pen, 145, 80, 75, 125)

    # Person leaning into push
    $g.FillEllipse($skin, 65, 55, 42, 42)
    $g.DrawEllipse($pen, 65, 55, 42, 42)

    # Torso angled forward
    $g.DrawLine($pen, 86, 97, 105, 155)

    # Arms pushing against block
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $g.DrawLine($aPen, 90, 110, 145, 110)

    # Legs braced
    $g.DrawLine($aPen, 105, 155, 60, 205)
    $g.DrawLine($aPen, 105, 155, 125, 205)

    $pen.Dispose(); $skin.Dispose(); $shirt.Dispose(); $block.Dispose(); $aPen.Dispose()
}

# ==========================================
# 9. BODY (10 items)
# ==========================================

# face - smiling clear human face
Create-PNG "face" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,50,30,20))

    $g.FillEllipse($skin, 50, 45, 156, 166)
    $g.DrawEllipse($pen, 50, 45, 156, 166)

    # Hair fringe
    $g.FillPie($hair, 50, 35, 156, 75, 180, 180)

    # Eyes
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 85, 100, 14, 14)
    $g.FillEllipse($dark, 157, 100, 14, 14)

    # Nose & Big Smile
    $g.DrawLine($pen, 128, 105, 128, 125)
    $g.DrawArc($pen, 95, 130, 66, 35, 0, 180)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $dark.Dispose()
}

# shoulder - shoulder and neck contour
Create-PNG "shoulder" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Upper torso & shoulder curve
    $sPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $sPath.AddLine(128, 45, 128, 95)
    $sPath.AddLine(128, 95, 195, 125)
    $sPath.AddLine(195, 125, 205, 205)
    $sPath.AddLine(205, 205, 51, 205)
    $sPath.AddLine(51, 205, 61, 125)
    $sPath.AddLine(61, 125, 128, 95)
    $sPath.CloseFigure()
    $g.FillPath($skin, $sPath)
    $g.DrawPath($pen, $sPath)

    # Shoulder focus ring
    $fPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,229,57,53)) 6
    $g.DrawEllipse($fPen, 160, 110, 45, 45)

    $pen.Dispose(); $skin.Dispose(); $sPath.Dispose(); $fPen.Dispose()
}

# back_body - spine and back contour
Create-PNG "back_body" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Back silhouette
    $g.FillRectangle($skin, 65, 55, 126, 155)
    $g.DrawRectangle($pen, 65, 55, 126, 155)

    # Spine line
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,216,67,21)) 6
    $g.DrawLine($sPen, 128, 55, 128, 210)

    # Shoulder blade contours
    $g.DrawArc($sPen, 80, 80, 30, 45, 180, 140)
    $g.DrawArc($sPen, 146, 80, 30, 45, 220, 140)

    $pen.Dispose(); $skin.Dispose(); $sPen.Dispose()
}

# chest - torso chest contour
Create-PNG "chest" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    $g.FillRectangle($skin, 65, 55, 126, 155)
    $g.DrawRectangle($pen, 65, 55, 126, 155)

    # Pectoral lines
    $cPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,216,67,21)) 6
    $g.DrawArc($cPen, 75, 95, 45, 35, 0, 180)
    $g.DrawArc($cPen, 136, 95, 45, 35, 0, 180)

    $pen.Dispose(); $skin.Dispose(); $cPen.Dispose()
}

# toe - human foot showing 5 toes
Create-PNG "toe" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Foot base
    $g.FillEllipse($skin, 65, 95, 126, 115)
    $g.DrawEllipse($pen, 65, 95, 126, 115)

    # Big toe
    $g.FillEllipse($skin, 75, 50, 36, 45)
    $g.DrawEllipse($pen, 75, 50, 36, 45)

    # 4 little toes
    $g.FillEllipse($skin, 110, 58, 22, 35)
    $g.DrawEllipse($pen, 110, 58, 22, 35)
    $g.FillEllipse($skin, 132, 65, 20, 30)
    $g.DrawEllipse($pen, 132, 65, 20, 30)
    $g.FillEllipse($skin, 152, 72, 18, 26)
    $g.DrawEllipse($pen, 152, 72, 18, 26)

    $pen.Dispose(); $skin.Dispose()
}

# tongue - mouth with sticking out pink tongue
Create-PNG "tongue" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $lips = Get-Brush ([System.Drawing.Color]::FromArgb(255,194,24,91))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,98,146))

    # Lips opening
    $g.FillEllipse($lips, 55, 75, 146, 75)
    $g.DrawEllipse($pen, 55, 75, 146, 75)

    # Tongue sticking out
    $tPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $tPath.AddLine(100, 115, 100, 175)
    $tPath.AddArc(100, 150, 56, 50, 0, 180)
    $tPath.AddLine(156, 175, 156, 115)
    $tPath.CloseFigure()
    $g.FillPath($pink, $tPath)
    $g.DrawPath($pen, $tPath)

    # Center tongue crease
    $g.DrawLine($pen, 128, 115, 128, 175)

    $pen.Dispose(); $lips.Dispose(); $pink.Dispose(); $tPath.Dispose()
}

# neck - neck profile between chin and collar
Create-PNG "neck" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Head chin above
    $g.FillEllipse($skin, 80, 25, 96, 75)
    $g.DrawEllipse($pen, 80, 25, 96, 75)

    # Neck
    $g.FillRectangle($skin, 100, 85, 56, 75)
    $g.DrawRectangle($pen, 100, 85, 56, 75)

    # Shoulders below
    $g.FillRectangle($skin, 65, 160, 126, 55)
    $g.DrawRectangle($pen, 65, 160, 126, 55)

    $pen.Dispose(); $skin.Dispose()
}

# elbow - bent arm with elbow circle highlight
Create-PNG "elbow" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Arm bent 90 degrees
    $ePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,204,128)) 28
    $g.DrawLine($ePen, 65, 65, 65, 160)
    $g.DrawLine($ePen, 65, 160, 185, 160)

    $g.DrawLine($pen, 50, 65, 50, 175)
    $g.DrawLine($pen, 50, 175, 185, 175)
    $g.DrawLine($pen, 80, 65, 80, 145)
    $g.DrawLine($pen, 80, 145, 185, 145)

    # Elbow joint focus circle
    $fPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,229,57,53)) 6
    $g.DrawEllipse($fPen, 40, 135, 45, 45)

    $pen.Dispose(); $skin.Dispose(); $ePen.Dispose(); $fPen.Dispose()
}

# fever - forehead with thermometer showing red heat
Create-PNG "fever" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $white = Get-Brush ([System.Drawing.Color]::White)

    # Face with flushed cheeks
    $g.FillEllipse($skin, 45, 55, 135, 145)
    $g.DrawEllipse($pen, 45, 55, 135, 145)

    # Thermometer
    $g.FillRectangle($white, 145, 40, 24, 130)
    $g.DrawRectangle($pen, 145, 40, 24, 130)
    $g.FillEllipse($red, 137, 155, 40, 40)
    $g.DrawEllipse($pen, 137, 155, 40, 40)
    # Red mercury line
    $g.FillRectangle($red, 151, 85, 12, 75)

    $pen.Dispose(); $skin.Dispose(); $red.Dispose(); $white.Dispose()
}

# injection - medical syringe needle with vaccine droplet
Create-PNG "injection" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $clear = Get-Brush ([System.Drawing.Color]::FromArgb(255,224,247,250))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,150,243))

    # Tilted 45 deg
    $g.TranslateTransform(128, 128)
    $g.RotateTransform(-45)

    # Barrel
    $g.FillRectangle($clear, -25, -55, 50, 110)
    $g.DrawRectangle($pen, -25, -55, 50, 110)

    # Fluid inside
    $g.FillRectangle($blue, -20, -15, 40, 65)

    # Plunger
    $g.FillRectangle($pen.Brush, -8, -100, 16, 45)
    $g.FillRectangle($pen.Brush, -30, -105, 60, 12)

    # Needle
    $nPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,144,164,174)) 6
    $g.DrawLine($nPen, 0, 55, 0, 115)

    $g.ResetTransform()

    $pen.Dispose(); $clear.Dispose(); $blue.Dispose(); $nPen.Dispose()
}

# ==========================================
# 10. ANIMALS (11 items)
# ==========================================

# camel - desert camel with proud hump and curved neck
Create-PNG "camel" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $tan = Get-Brush ([System.Drawing.Color]::FromArgb(255,215,160,100))

    # Body with hump
    $cPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $cPath.AddArc(90, 45, 65, 75, 180, 180)
    $cPath.AddLine(155, 82, 185, 105)
    $cPath.AddLine(185, 105, 175, 165)
    $cPath.AddLine(175, 165, 65, 165)
    $cPath.AddLine(65, 165, 65, 95)
    $cPath.CloseFigure()
    $g.FillPath($tan, $cPath)
    $g.DrawPath($pen, $cPath)

    # Long neck & head
    $g.FillPolygon($tan, @([System.Drawing.Point]::new(65, 130), [System.Drawing.Point]::new(40, 60), [System.Drawing.Point]::new(70, 50), [System.Drawing.Point]::new(85, 115)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(65, 130), [System.Drawing.Point]::new(40, 60), [System.Drawing.Point]::new(70, 50), [System.Drawing.Point]::new(85, 115)))
    $g.FillEllipse($tan, 30, 45, 45, 25)
    $g.DrawEllipse($pen, 30, 45, 45, 25)

    # Legs
    $lPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 10
    $g.DrawLine($lPen, 75, 165, 75, 225)
    $g.DrawLine($lPen, 100, 165, 100, 225)
    $g.DrawLine($lPen, 150, 165, 150, 225)
    $g.DrawLine($lPen, 170, 165, 170, 225)

    $pen.Dispose(); $tan.Dispose(); $cPath.Dispose(); $lPen.Dispose()
}

# zebra - black and white striped zebra face
Create-PNG "zebra" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $black = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    # Head oval
    $g.FillEllipse($white, 80, 55, 96, 140)
    $g.DrawEllipse($pen, 80, 55, 96, 140)

    # Ears
    $g.FillEllipse($white, 70, 25, 30, 55)
    $g.DrawEllipse($pen, 70, 25, 30, 55)
    $g.FillEllipse($white, 156, 25, 30, 55)
    $g.DrawEllipse($pen, 156, 25, 30, 55)

    # Black Zebra stripes across face
    $g.FillRectangle($black, 85, 80, 86, 12)
    $g.FillRectangle($black, 82, 110, 92, 12)
    $g.FillRectangle($black, 88, 140, 80, 12)

    # Black muzzle
    $g.FillEllipse($black, 95, 165, 66, 35)

    $pen.Dispose(); $white.Dispose(); $black.Dispose()
}

# giraffe - tall yellow giraffe with brown patches and ossicones
Create-PNG "giraffe" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $brown = Get-Brush ([System.Drawing.Color]::FromArgb(255,141,110,99))

    # Long neck
    $g.FillRectangle($yellow, 105, 55, 46, 155)
    $g.DrawRectangle($pen, 105, 55, 46, 155)

    # Head
    $g.FillEllipse($yellow, 95, 40, 66, 45)
    $g.DrawEllipse($pen, 95, 40, 66, 45)

    # Horns (Ossicones)
    $g.DrawLine($pen, 110, 40, 105, 20)
    $g.FillEllipse($brown, 100, 15, 12, 12)
    $g.DrawLine($pen, 146, 40, 151, 20)
    $g.FillEllipse($brown, 146, 15, 12, 12)

    # Brown spots on neck
    $g.FillEllipse($brown, 112, 70, 25, 20)
    $g.FillEllipse($brown, 120, 110, 22, 22)
    $g.FillEllipse($brown, 112, 150, 28, 25)

    $pen.Dispose(); $yellow.Dispose(); $brown.Dispose()
}

# frog - green smiling frog with big eyes
Create-PNG "frog" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))
    $light = Get-Brush ([System.Drawing.Color]::FromArgb(255,165,214,167))

    # Frog head
    $g.FillEllipse($green, 50, 75, 156, 115)
    $g.DrawEllipse($pen, 50, 75, 156, 115)

    # Big raised eye bumps
    $g.FillEllipse($green, 65, 45, 48, 48)
    $g.DrawEllipse($pen, 65, 45, 48, 48)
    $g.FillEllipse($green, 143, 45, 48, 48)
    $g.DrawEllipse($pen, 143, 45, 48, 48)

    # Eyes
    $w = Get-Brush ([System.Drawing.Color]::White)
    $pupil = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($w, 75, 55, 28, 28)
    $g.FillEllipse($pupil, 83, 63, 14, 14)
    $g.FillEllipse($w, 153, 55, 28, 28)
    $g.FillEllipse($pupil, 161, 63, 14, 14)

    # Wide frog smile
    $g.DrawArc($pen, 85, 110, 86, 45, 0, 180)

    $pen.Dispose(); $green.Dispose(); $light.Dispose(); $w.Dispose(); $pupil.Dispose()
}

# butterfly - colorful symmetrical butterfly wings
Create-PNG "butterfly" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,112,67))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $body = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    # Top Wings
    $g.FillEllipse($orange, 40, 45, 80, 85)
    $g.DrawEllipse($pen, 40, 45, 80, 85)
    $g.FillEllipse($orange, 136, 45, 80, 85)
    $g.DrawEllipse($pen, 136, 45, 80, 85)

    # Bottom Wings
    $g.FillEllipse($yellow, 55, 115, 65, 75)
    $g.DrawEllipse($pen, 55, 115, 65, 75)
    $g.FillEllipse($yellow, 136, 115, 65, 75)
    $g.DrawEllipse($pen, 136, 115, 65, 75)

    # Center Body
    $g.FillEllipse($body, 120, 50, 16, 135)

    # Antennae
    $g.DrawLine($pen, 125, 50, 105, 25)
    $g.DrawLine($pen, 131, 50, 151, 25)

    $pen.Dispose(); $orange.Dispose(); $yellow.Dispose(); $body.Dispose()
}

# snake - coiled green snake with playful tongue
Create-PNG "snake" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # S-curved body
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,67,160,71)) 24
    $g.DrawBezier($sPen, 65, 185, 135, 195, 115, 125, 175, 125)
    $g.DrawBezier($sPen, 175, 125, 215, 125, 175, 65, 125, 65)

    # Head
    $g.FillEllipse($green, 95, 45, 50, 40)
    $g.DrawEllipse($pen, 95, 45, 50, 40)

    # Eye
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 110, 55, 10, 10)

    # Forked tongue
    $tPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,229,57,53)) 4
    $g.DrawLine($tPen, 95, 65, 75, 65)
    $g.DrawLine($tPen, 75, 65, 65, 55)
    $g.DrawLine($tPen, 75, 65, 65, 75)

    $pen.Dispose(); $green.Dispose(); $red.Dispose(); $sPen.Dispose(); $dark.Dispose(); $tPen.Dispose()
}

# turtle - friendly turtle with green patterned shell
Create-PNG "turtle" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $shell = Get-Brush ([System.Drawing.Color]::FromArgb(255,46,125,50))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,129,199,132))

    # Shell dome
    $g.FillPie($shell, 45, 65, 156, 130, 180, 180)
    $g.DrawArc($pen, 45, 65, 156, 130, 180, 180)
    $g.DrawLine($pen, 45, 130, 201, 130)

    # Head sticking out right
    $g.FillEllipse($skin, 185, 110, 40, 30)
    $g.DrawEllipse($pen, 185, 110, 40, 30)

    # Feet
    $g.FillEllipse($skin, 65, 130, 35, 25)
    $g.DrawEllipse($pen, 65, 130, 35, 25)
    $g.FillEllipse($skin, 145, 130, 35, 25)
    $g.DrawEllipse($pen, 145, 130, 35, 25)

    # Shell scutes lines
    $g.DrawArc($pen, 85, 80, 75, 50, 180, 180)

    $pen.Dispose(); $shell.Dispose(); $skin.Dispose()
}

# ant - hardworking cute red/black ant with 6 legs
Create-PNG "ant" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $body = Get-Brush ([System.Drawing.Color]::FromArgb(255,198,40,40))

    # 3 body segments
    $g.FillEllipse($body, 45, 105, 55, 45) # abdomen
    $g.FillEllipse($body, 105, 112, 40, 35) # thorax
    $g.FillEllipse($body, 155, 105, 45, 40) # head

    # 6 Legs
    $lPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 6
    $g.DrawLine($lPen, 115, 135, 95, 185)
    $g.DrawLine($lPen, 125, 135, 125, 185)
    $g.DrawLine($lPen, 135, 135, 155, 185)

    # Antennae
    $g.DrawLine($lPen, 185, 108, 210, 80)
    $g.DrawLine($lPen, 185, 115, 215, 100)

    $pen.Dispose(); $body.Dispose(); $lPen.Dispose()
}

# mouse - cute grey mouse with pink ears and cheese
Create-PNG "mouse" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $grey = Get-Brush ([System.Drawing.Color]::FromArgb(255,176,190,197))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,248,187,208))

    # Ears
    $g.FillEllipse($grey, 55, 45, 50, 50)
    $g.DrawEllipse($pen, 55, 45, 50, 50)
    $g.FillEllipse($pink, 67, 57, 26, 26)

    $g.FillEllipse($grey, 135, 45, 50, 50)
    $g.DrawEllipse($pen, 135, 45, 50, 50)
    $g.FillEllipse($pink, 147, 57, 26, 26)

    # Head
    $g.FillEllipse($grey, 75, 75, 90, 105)
    $g.DrawEllipse($pen, 75, 75, 90, 105)

    # Eyes & pink nose
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 98, 110, 10, 10)
    $g.FillEllipse($dark, 132, 110, 10, 10)
    $g.FillEllipse($pink, 115, 145, 12, 12)

    # Whiskers
    $wPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 4
    $g.DrawLine($wPen, 70, 140, 110, 148)
    $g.DrawLine($wPen, 70, 155, 110, 152)
    $g.DrawLine($wPen, 170, 140, 130, 148)
    $g.DrawLine($wPen, 170, 155, 130, 152)

    $pen.Dispose(); $grey.Dispose(); $pink.Dispose(); $dark.Dispose(); $wPen.Dispose()
}

# pig - pink pig face with round snout and floppy ears
Create-PNG "pig" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,248,187,208))
    $snout = Get-Brush ([System.Drawing.Color]::FromArgb(244,143,177))

    # Face
    $g.FillEllipse($pink, 55, 55, 146, 146)
    $g.DrawEllipse($pen, 55, 55, 146, 146)

    # Floppy ears
    $g.FillPolygon($pink, @([System.Drawing.Point]::new(65, 75), [System.Drawing.Point]::new(40, 35), [System.Drawing.Point]::new(95, 55)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(65, 75), [System.Drawing.Point]::new(40, 35), [System.Drawing.Point]::new(95, 55)))
    $g.FillPolygon($pink, @([System.Drawing.Point]::new(191, 75), [System.Drawing.Point]::new(216, 35), [System.Drawing.Point]::new(161, 55)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(191, 75), [System.Drawing.Point]::new(216, 35), [System.Drawing.Point]::new(161, 55)))

    # Eyes
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 90, 100, 12, 12)
    $g.FillEllipse($dark, 154, 100, 12, 12)

    # Snout
    $g.FillEllipse($snout, 98, 125, 60, 42)
    $g.DrawEllipse($pen, 98, 125, 60, 42)
    $g.FillEllipse($dark, 114, 137, 8, 14)
    $g.FillEllipse($dark, 134, 137, 8, 14)

    $pen.Dispose(); $pink.Dispose(); $snout.Dispose(); $dark.Dispose()
}

# leopard - golden cheetah/leopard with black rosette spots
Create-PNG "leopard" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))
    $spot = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))

    # Face
    $g.FillEllipse($gold, 65, 55, 126, 126)
    $g.DrawEllipse($pen, 65, 55, 126, 126)

    # Ears
    $g.FillEllipse($gold, 55, 45, 35, 35)
    $g.DrawEllipse($pen, 55, 45, 35, 35)
    $g.FillEllipse($gold, 166, 45, 35, 35)
    $g.DrawEllipse($pen, 166, 45, 35, 35)

    # Eyes
    $g.FillEllipse($spot, 95, 95, 12, 12)
    $g.FillEllipse($spot, 149, 95, 12, 12)

    # Spots
    $g.FillEllipse($spot, 80, 75, 10, 10)
    $g.FillEllipse($spot, 166, 75, 10, 10)
    $g.FillEllipse($spot, 124, 70, 8, 8)
    $g.FillEllipse($spot, 78, 130, 10, 10)
    $g.FillEllipse($spot, 168, 130, 10, 10)

    # Muzzle
    $white = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($white, 108, 130, 40, 30)
    $g.FillEllipse($spot, 123, 132, 10, 8)

    $pen.Dispose(); $gold.Dispose(); $spot.Dispose(); $white.Dispose()
}

Write-Output "Batch 3 complete (32 symbols generated)!"

