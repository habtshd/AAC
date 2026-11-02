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

# ==========================================
# 1. CORE / HOME VERBS
# ==========================================

# open
Create-PNG "open" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $frameBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72)) # Wood brown
    $insideBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 200, 230, 201)) # Light green opening
    $doorBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 183, 77)) # Warm door

    # Outer door frame
    $g.FillRectangle($frameBrush, 45, 35, 166, 185)
    $g.DrawRectangle($pen, 45, 35, 166, 185)

    # Opening space inside
    $g.FillRectangle($insideBrush, 60, 50, 136, 170)

    # Angled open door
    $doorPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $doorPath.AddLine(60, 50, 115, 65)
    $doorPath.AddLine(115, 65, 115, 210)
    $doorPath.AddLine(115, 210, 60, 220)
    $doorPath.CloseFigure()
    $g.FillPath($doorBrush, $doorPath)
    $g.DrawPath($pen, $doorPath)

    # Door knob
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 215, 0))
    $g.FillEllipse($gold, 102, 132, 8, 8)
    $g.DrawEllipse($pen, 102, 132, 8, 8)

    # Green arrow pointing in
    $arrowBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 125, 50))
    $g.FillPolygon($arrowBrush, @(
        (New-Object System.Drawing.Point(140, 125)),
        (New-Object System.Drawing.Point(175, 125)),
        (New-Object System.Drawing.Point(175, 115)),
        (New-Object System.Drawing.Point(195, 135)),
        (New-Object System.Drawing.Point(175, 155)),
        (New-Object System.Drawing.Point(175, 145)),
        (New-Object System.Drawing.Point(140, 145))
    ))

    $pen.Dispose(); $frameBrush.Dispose(); $insideBrush.Dispose(); $doorBrush.Dispose(); $gold.Dispose(); $arrowBrush.Dispose()
}

# close
Create-PNG "close" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $frameBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $doorBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 183, 77))

    # Frame
    $g.FillRectangle($frameBrush, 45, 35, 166, 185)
    $g.DrawRectangle($pen, 45, 35, 166, 185)

    # Closed door
    $g.FillRectangle($doorBrush, 60, 50, 136, 170)
    $g.DrawRectangle($pen, 60, 50, 136, 170)

    # Door panels
    $panelBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 124, 0))
    $g.FillRectangle($panelBrush, 75, 65, 45, 60)
    $g.DrawRectangle($pen, 75, 65, 45, 60)
    $g.FillRectangle($panelBrush, 135, 65, 45, 60)
    $g.DrawRectangle($pen, 135, 65, 45, 60)
    $g.FillRectangle($panelBrush, 75, 145, 45, 60)
    $g.DrawRectangle($pen, 75, 145, 45, 60)
    $g.FillRectangle($panelBrush, 135, 145, 45, 60)
    $g.DrawRectangle($pen, 135, 145, 45, 60)

    # Knob
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 215, 0))
    $g.FillEllipse($gold, 165, 130, 12, 12)
    $g.DrawEllipse($pen, 165, 130, 12, 12)

    $pen.Dispose(); $frameBrush.Dispose(); $doorBrush.Dispose(); $panelBrush.Dispose(); $gold.Dispose()
}

# more
Create-PNG "more" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $b1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 66, 165, 245))  # Blue
    $b2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 167, 38)) # Orange
    $b3 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 102, 187, 106)) # Green

    # Stack of blocks
    $g.FillRectangle($b1, 40, 135, 75, 75)
    $g.DrawRectangle($pen, 40, 135, 75, 75)
    $g.FillRectangle($b2, 125, 135, 75, 75)
    $g.DrawRectangle($pen, 125, 135, 75, 75)
    $g.FillRectangle($b3, 82, 50, 75, 75)
    $g.DrawRectangle($pen, 82, 50, 75, 75)

    # Bold '+' sign on top block
    $whitePen = Get-Pen ([System.Drawing.Color]::White) 9
    $g.DrawLine($whitePen, 120, 68, 120, 108)
    $g.DrawLine($whitePen, 100, 88, 140, 88)

    $pen.Dispose(); $b1.Dispose(); $b2.Dispose(); $b3.Dispose(); $whitePen.Dispose()
}

# like
Create-PNG "like" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $heart = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) # Pink-red heart

    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc(50, 50, 80, 80, 140, 200)
    $p.AddLine(128, 130, 128, 130)
    $p.AddArc(126, 50, 80, 80, 200, 200)
    $p.AddLine(205, 115, 128, 205)
    $p.AddLine(128, 205, 51, 115)
    $p.CloseFigure()
    $g.FillPath($heart, $p)
    $g.DrawPath($pen, $p)

    # Happy smiley inside heart
    $eyeBrush = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($eyeBrush, 90, 95, 14, 14)
    $g.FillEllipse($eyeBrush, 152, 95, 14, 14)
    $whitePen = Get-Pen ([System.Drawing.Color]::White) 6
    $g.DrawArc($whitePen, 105, 115, 46, 35, 20, 140)

    $pen.Dispose(); $heart.Dispose(); $p.Dispose(); $eyeBrush.Dispose(); $whitePen.Dispose()
}

# dont_like
Create-PNG "dont_like" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $grayHeart = Get-Brush ([System.Drawing.Color]::FromArgb(255, 176, 190, 197)) # Cool gray heart

    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc(50, 50, 80, 80, 140, 200)
    $p.AddLine(128, 130, 128, 130)
    $p.AddArc(126, 50, 80, 80, 200, 200)
    $p.AddLine(205, 115, 128, 205)
    $p.AddLine(128, 205, 51, 115)
    $p.CloseFigure()
    $g.FillPath($grayHeart, $p)
    $g.DrawPath($pen, $p)

    # Sad / unhappy mouth
    $penSad = Get-Pen ([System.Drawing.Color]::FromArgb(255, 69, 90, 100)) 6
    $g.DrawArc($penSad, 105, 145, 46, 35, 200, 140)

    # Cross slash (red NO symbol across)
    $redPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) 10
    $g.DrawLine($redPen, 60, 60, 196, 196)

    $pen.Dispose(); $grayHeart.Dispose(); $p.Dispose(); $penSad.Dispose(); $redPen.Dispose()
}

# sleep
Create-PNG "sleep" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75))
    $pillow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 224, 242, 254))
    $blanket = Get-Brush ([System.Drawing.Color]::FromArgb(255, 79, 70, 229))

    # Pillow
    $g.FillRectangle($pillow, 40, 110, 176, 80)
    $g.DrawRectangle($pen, 40, 110, 176, 80)

    # Head sleeping on pillow
    $g.FillEllipse($skin, 80, 75, 95, 95)
    $g.DrawEllipse($pen, 80, 75, 95, 95)

    # Closed peaceful eyes
    $g.DrawArc($pen, 100, 115, 22, 16, 20, 140)
    $g.DrawArc($pen, 135, 115, 22, 16, 20, 140)

    # Gentle smile
    $g.DrawArc($pen, 118, 138, 20, 14, 20, 140)

    # Blanket covering body
    $g.FillRectangle($blanket, 35, 150, 186, 70)
    $g.DrawRectangle($pen, 35, 150, 186, 70)

    # Floating 'Z z z'
    $purplePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 124, 58, 237)) 6
    # Big Z
    $g.DrawLine($purplePen, 185, 45, 215, 45)
    $g.DrawLine($purplePen, 215, 45, 185, 75)
    $g.DrawLine($purplePen, 185, 75, 215, 75)

    # Small z
    $purplePen2 = Get-Pen ([System.Drawing.Color]::FromArgb(255, 147, 51, 234)) 4
    $g.DrawLine($purplePen2, 160, 25, 178, 25)
    $g.DrawLine($purplePen2, 178, 25, 160, 43)
    $g.DrawLine($purplePen2, 160, 43, 178, 43)

    $pen.Dispose(); $skin.Dispose(); $pillow.Dispose(); $blanket.Dispose(); $purplePen.Dispose(); $purplePen2.Dispose()
}

# ==========================================
# 2. FEELINGS
# ==========================================

# sick
Create-PNG "sick" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 224, 130)) # Pale sick yellow face

    $g.FillEllipse($face, 40, 40, 176, 176)
    $g.DrawEllipse($pen, 40, 40, 176, 176)

    # Sad / drooping eyebrows and eyes
    $g.DrawLine($pen, 75, 95, 105, 105)
    $g.DrawLine($pen, 181, 95, 151, 105)
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 85, 110, 14, 14)
    $g.FillEllipse($eye, 155, 110, 14, 14)

    # Sad mouth
    $g.DrawArc($pen, 108, 165, 40, 25, 190, 160)

    # Forehead cooling ice pack / cloth
    $cloth = Get-Brush ([System.Drawing.Color]::FromArgb(255, 129, 212, 250))
    $g.FillRectangle($cloth, 75, 55, 106, 26)
    $g.DrawRectangle($pen, 75, 55, 106, 26)

    # Thermometer in mouth
    $thermo = Get-Brush ([System.Drawing.Color]::White)
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))
    $g.FillRectangle($thermo, 130, 150, 60, 14)
    $g.DrawRectangle($pen, 130, 150, 60, 14)
    $g.FillEllipse($red, 180, 146, 22, 22)
    $g.DrawEllipse($pen, 180, 146, 22, 22)
    $g.FillRectangle($red, 155, 153, 30, 8)

    $pen.Dispose(); $face.Dispose(); $eye.Dispose(); $cloth.Dispose(); $thermo.Dispose(); $red.Dispose()
}

# tired
Create-PNG "tired" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79))

    $g.FillEllipse($face, 40, 40, 176, 176)
    $g.DrawEllipse($pen, 40, 40, 176, 176)

    # Sleepy droopy half-closed eyes
    $g.DrawArc($pen, 70, 95, 35, 25, 180, 180)
    $g.DrawArc($pen, 150, 95, 35, 25, 180, 180)
    # Eye bags underneath
    $grayPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 189, 189, 189)) 4
    $g.DrawArc($grayPen, 70, 115, 35, 15, 0, 180)
    $g.DrawArc($grayPen, 150, 115, 35, 15, 0, 180)

    # Yawning mouth (big oval)
    $mouth = Get-Brush ([System.Drawing.Color]::FromArgb(255, 198, 40, 40))
    $g.FillEllipse($mouth, 108, 135, 40, 55)
    $g.DrawEllipse($pen, 108, 135, 40, 55)

    $pen.Dispose(); $face.Dispose(); $grayPen.Dispose(); $mouth.Dispose()
}

# hungry
Create-PNG "hungry" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 224, 130))

    # Hungry face
    $g.FillEllipse($face, 45, 30, 166, 166)
    $g.DrawEllipse($pen, 45, 30, 166, 166)

    # Eyes looking down at food
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 85, 80, 15, 15)
    $g.FillEllipse($eye, 155, 80, 15, 15)

    # Licking lips / mouth open with tongue out
    $tongue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 240, 98, 146))
    $g.FillPie($tongue, 115, 110, 40, 40, 0, 180)
    $g.DrawArc($pen, 115, 110, 40, 40, 0, 180)
    $g.DrawLine($pen, 105, 118, 150, 118)

    # Plate of warm food in front
    $plate = Get-Brush ([System.Drawing.Color]::White)
    $food = Get-Brush ([System.Drawing.Color]::FromArgb(255, 230, 81, 0))
    $g.FillEllipse($plate, 60, 165, 136, 65)
    $g.DrawEllipse($pen, 60, 165, 136, 65)
    $g.FillEllipse($food, 85, 175, 86, 40)

    $pen.Dispose(); $face.Dispose(); $eye.Dispose(); $tongue.Dispose(); $plate.Dispose(); $food.Dispose()
}

# thirsty
Create-PNG "thirsty" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(180, 227, 242, 253))
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255, 41, 182, 246))

    # Big glass of water
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(65, 55, 191, 55)
    $path.AddLine(191, 55, 175, 215)
    $path.AddLine(175, 215, 81, 215)
    $path.CloseFigure()
    $g.FillPath($glass, $path)

    # Water inside
    $wPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $wPath.AddLine(72, 100, 184, 100)
    $wPath.AddLine(184, 100, 172, 210)
    $wPath.AddLine(172, 210, 84, 210)
    $wPath.CloseFigure()
    $g.FillPath($water, $wPath)

    $g.DrawPath($pen, $path)

    # Straw
    $strawPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 239, 83, 80)) 9
    $g.DrawLine($strawPen, 140, 20, 115, 80)
    $g.DrawLine($strawPen, 115, 80, 100, 190)

    # Water drops splash
    $drop = Get-Brush ([System.Drawing.Color]::FromArgb(255, 3, 169, 244))
    $g.FillEllipse($drop, 190, 75, 16, 22)
    $g.FillEllipse($drop, 210, 115, 14, 18)

    $pen.Dispose(); $glass.Dispose(); $water.Dispose(); $path.Dispose(); $wPath.Dispose(); $strawPen.Dispose(); $drop.Dispose()
}

# hot
Create-PNG "hot" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 138, 101)) # Red-orange warm face

    $g.FillEllipse($face, 35, 45, 176, 176)
    $g.DrawEllipse($pen, 35, 45, 176, 176)

    # Squinting eyes from heat
    $g.DrawArc($pen, 65, 105, 30, 20, 180, 180)
    $g.DrawArc($pen, 135, 105, 30, 20, 180, 180)

    # Exhausted mouth
    $g.DrawArc($pen, 95, 145, 55, 35, 0, 180)

    # Giant sweat droplet dripping from brow
    $sweat = Get-Brush ([System.Drawing.Color]::FromArgb(255, 41, 182, 246))
    $sp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $sp.AddLine(175, 75, 165, 95)
    $sp.AddArc(165, 90, 22, 22, 90, 180)
    $sp.CloseFigure()
    $g.FillPath($sweat, $sp)
    $g.DrawPath($pen, $sp)

    # Blazing sun in top corner
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 193, 7))
    $g.FillEllipse($sun, 185, 25, 50, 50)
    $g.DrawEllipse($pen, 185, 25, 50, 50)

    $pen.Dispose(); $face.Dispose(); $sweat.Dispose(); $sp.Dispose(); $sun.Dispose()
}

# cold
Create-PNG "cold" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 179, 229, 252)) # Light blue freezing face

    $g.FillEllipse($face, 40, 35, 176, 176)
    $g.DrawEllipse($pen, 40, 35, 176, 176)

    # Shivering chattering eyes
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 80, 85, 16, 16)
    $g.FillEllipse($eye, 160, 85, 16, 16)

    # Chattering teeth (zigzag)
    $white = Get-Brush ([System.Drawing.Color]::White)
    $g.FillRectangle($white, 95, 128, 66, 20)
    $g.DrawRectangle($pen, 95, 128, 66, 20)
    $tPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 4
    $g.DrawLine($tPen, 95, 138, 161, 138)
    $g.DrawLine($tPen, 110, 128, 110, 148)
    $g.DrawLine($tPen, 128, 128, 128, 148)
    $g.DrawLine($tPen, 146, 128, 146, 148)

    # Warm striped winter scarf around neck
    $scarf = Get-Brush ([System.Drawing.Color]::FromArgb(255, 211, 47, 47))
    $g.FillRectangle($scarf, 35, 170, 186, 45)
    $g.DrawRectangle($pen, 35, 170, 186, 45)
    # Scarf tail
    $g.FillRectangle($scarf, 60, 205, 45, 40)
    $g.DrawRectangle($pen, 60, 205, 45, 40)

    # Snowflake
    $icePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 2, 136, 209)) 5
    $g.DrawLine($icePen, 195, 25, 225, 55)
    $g.DrawLine($icePen, 225, 25, 195, 55)
    $g.DrawLine($icePen, 210, 20, 210, 60)

    $pen.Dispose(); $face.Dispose(); $eye.Dispose(); $white.Dispose(); $tPen.Dispose(); $scarf.Dispose(); $icePen.Dispose()
}

# ==========================================
# 3. FOOD
# ==========================================

# firfir
Create-PNG "firfir" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 243, 224)) # Ceramic bowl
    $sauce = Get-Brush ([System.Drawing.Color]::FromArgb(255, 183, 28, 28)) # Berbere red stew

    # Bowl
    $g.FillPie($bowl, 30, 60, 196, 160, 0, 180)
    $g.DrawArc($pen, 30, 60, 196, 160, 0, 180)
    $g.DrawLine($pen, 30, 140, 226, 140)

    # Mound of firfir (shredded injera pieces)
    $g.FillPie($sauce, 45, 70, 166, 120, 180, 180)
    $g.DrawArc($pen, 45, 70, 166, 120, 180, 180)

    # Injera rolls / shreds pieces inside
    $shred = Get-Brush ([System.Drawing.Color]::FromArgb(255, 215, 166, 122))
    $g.FillEllipse($shred, 65, 105, 32, 22)
    $g.DrawEllipse($pen, 65, 105, 32, 22)
    $g.FillEllipse($shred, 110, 95, 36, 24)
    $g.DrawEllipse($pen, 110, 95, 36, 24)
    $g.FillEllipse($shred, 155, 108, 30, 20)
    $g.DrawEllipse($pen, 155, 108, 30, 20)

    # Green pepper slice (jalapeno / karia)
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 125, 50))
    $g.FillEllipse($green, 118, 80, 20, 14)
    $g.DrawEllipse($pen, 118, 80, 20, 14)

    $pen.Dispose(); $bowl.Dispose(); $sauce.Dispose(); $shred.Dispose(); $green.Dispose()
}

# kinche
Create-PNG "kinche" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99)) # Clay bowl
    $grain = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79)) # Golden cracked wheat

    # Bowl
    $g.FillPie($bowl, 35, 75, 186, 145, 0, 180)
    $g.DrawArc($pen, 35, 75, 186, 145, 0, 180)
    $g.DrawLine($pen, 35, 147, 221, 147)

    # Kinche mound
    $g.FillPie($grain, 48, 85, 160, 110, 180, 180)
    $g.DrawArc($pen, 48, 85, 160, 110, 180, 180)

    # Grains texture dots
    $darkGrain = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 127, 23))
    $g.FillEllipse($darkGrain, 80, 115, 10, 10)
    $g.FillEllipse($darkGrain, 110, 105, 12, 12)
    $g.FillEllipse($darkGrain, 140, 115, 11, 11)
    $g.FillEllipse($darkGrain, 165, 125, 9, 9)
    $g.FillEllipse($darkGrain, 95, 130, 10, 10)
    $g.FillEllipse($darkGrain, 130, 130, 10, 10)

    # Steam wisps
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(200, 176, 190, 197)) 5
    $g.DrawArc($sPen, 85, 35, 25, 45, 180, 180)
    $g.DrawArc($sPen, 120, 25, 25, 45, 0, 180)
    $g.DrawArc($sPen, 155, 35, 25, 45, 180, 180)

    $pen.Dispose(); $bowl.Dispose(); $grain.Dispose(); $darkGrain.Dispose(); $sPen.Dispose()
}

# genfo
Create-PNG "genfo" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $plate = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 238, 238))
    $genfoPorridge = Get-Brush ([System.Drawing.Color]::FromArgb(255, 210, 161, 106)) # Porridge mound
    $butterWell = Get-Brush ([System.Drawing.Color]::FromArgb(255, 216, 27, 96)) # Berbere / spiced butter well

    # Plate
    $g.FillEllipse($plate, 28, 150, 200, 65)
    $g.DrawEllipse($pen, 28, 150, 200, 65)

    # Genfo dome
    $mound = New-Object System.Drawing.Drawing2D.GraphicsPath
    $mound.AddArc(48, 70, 160, 140, 180, 180)
    $mound.CloseFigure()
    $g.FillPath($genfoPorridge, $mound)
    $g.DrawPath($pen, $mound)

    # Center well filled with spiced melted butter & berbere
    $g.FillEllipse($butterWell, 98, 95, 60, 36)
    $g.DrawEllipse($pen, 98, 95, 60, 36)

    # Yellow butter melt highlight inside center
    $yellowButter = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $g.FillEllipse($yellowButter, 115, 105, 26, 16)

    $pen.Dispose(); $plate.Dispose(); $genfoPorridge.Dispose(); $butterWell.Dispose(); $yellowButter.Dispose(); $mound.Dispose()
}

# kolo
Create-PNG "kolo" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $clayCup = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75)) # Clay cup

    # Cup
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(55, 100, 201, 100)
    $path.AddLine(201, 100, 181, 215)
    $path.AddLine(181, 215, 75, 215)
    $path.CloseFigure()
    $g.FillPath($clayCup, $path)
    $g.DrawPath($pen, $path)

    # Cup rim
    $g.FillEllipse($clayCup, 55, 85, 146, 32)
    $g.DrawEllipse($pen, 55, 85, 146, 32)

    # Kolo roasted grains heap on top
    $grainDark = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))
    $grainLight = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 202, 40))
    $g.FillEllipse($grainLight, 68, 70, 24, 20)
    $g.DrawEllipse($pen, 68, 70, 24, 20)
    $g.FillEllipse($grainDark, 95, 60, 26, 22)
    $g.DrawEllipse($pen, 95, 60, 26, 22)
    $g.FillEllipse($grainLight, 125, 58, 28, 22)
    $g.DrawEllipse($pen, 125, 58, 28, 22)
    $g.FillEllipse($grainDark, 155, 68, 24, 20)
    $g.DrawEllipse($pen, 155, 68, 24, 20)
    $g.FillEllipse($grainLight, 110, 42, 26, 22)
    $g.DrawEllipse($pen, 110, 42, 26, 22)

    $pen.Dispose(); $clayCup.Dispose(); $path.Dispose(); $grainDark.Dispose(); $grainLight.Dispose()
}

# banana
Create-PNG "banana" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $stem = Get-Brush ([System.Drawing.Color]::FromArgb(255, 104, 159, 56))

    # Curved banana body
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc(40, 50, 175, 175, 45, 180)
    $path.AddArc(50, 65, 155, 155, 225, -170)
    $path.CloseFigure()
    $g.FillPath($yellow, $path)
    $g.DrawPath($pen, $path)

    # Green tip / stem
    $g.FillRectangle($stem, 185, 65, 20, 20)
    $g.DrawRectangle($pen, 185, 65, 20, 20)
    # Bottom tip
    $brown = Get-Brush ([System.Drawing.Color]::FromArgb(255, 62, 39, 35))
    $g.FillEllipse($brown, 65, 180, 14, 14)

    # Highlight curve line
    $hPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 245, 157)) 5
    $g.DrawArc($hPen, 52, 70, 150, 150, 60, 120)

    $pen.Dispose(); $yellow.Dispose(); $stem.Dispose(); $brown.Dispose(); $hPen.Dispose(); $path.Dispose()
}

# apple
Create-PNG "apple" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255, 67, 160, 71))
    $brown = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))

    # Apple lobes
    $g.FillEllipse($red, 50, 70, 95, 125)
    $g.FillEllipse($red, 110, 70, 95, 125)
    $g.FillEllipse($red, 70, 80, 115, 115)

    # Outline
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc(50, 70, 95, 125, 90, 180)
    $path.AddArc(110, 70, 95, 125, 270, 180)
    $path.CloseFigure()
    $g.DrawArc($pen, 50, 70, 95, 125, 90, 180)
    $g.DrawArc($pen, 110, 70, 95, 125, 270, 180)
    $g.DrawArc($pen, 70, 65, 115, 40, 0, 180)
    $g.DrawArc($pen, 85, 175, 86, 30, 180, 180)

    # Stem
    $g.FillRectangle($brown, 124, 38, 8, 35)
    $g.DrawRectangle($pen, 124, 38, 8, 35)

    # Leaf
    $leaf = New-Object System.Drawing.Drawing2D.GraphicsPath
    $leaf.AddArc(132, 35, 40, 25, 0, 180)
    $leaf.AddArc(132, 20, 40, 25, 180, -180)
    $leaf.CloseFigure()
    $g.FillPath($green, $leaf)
    $g.DrawPath($pen, $leaf)

    # White shine reflection
    $shine = Get-Brush ([System.Drawing.Color]::FromArgb(160, 255, 255, 255))
    $g.FillEllipse($shine, 75, 95, 22, 45)

    $pen.Dispose(); $red.Dispose(); $green.Dispose(); $brown.Dispose(); $shine.Dispose(); $path.Dispose(); $leaf.Dispose()
}

# egg
Create-PNG "egg" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $white = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 245, 245))
    $yolk = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) # Golden egg yolk

    # Egg slice outer white
    $g.FillEllipse($white, 50, 45, 156, 176)
    $g.DrawEllipse($pen, 50, 45, 156, 176)

    # Egg yolk in center
    $g.FillEllipse($yolk, 88, 98, 80, 80)
    $g.DrawEllipse($pen, 88, 98, 80, 80)

    # Yolk reflection
    $shine = Get-Brush ([System.Drawing.Color]::FromArgb(180, 255, 255, 255))
    $g.FillEllipse($shine, 105, 112, 22, 16)

    $pen.Dispose(); $white.Dispose(); $yolk.Dispose(); $shine.Dispose()
}

# ==========================================
# 4. OBJECTS
# ==========================================

# book
Create-PNG "book" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $cover = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229)) # Blue cover
    $pages = Get-Brush ([System.Drawing.Color]::White)

    # Left page
    $g.FillRectangle($pages, 45, 65, 80, 125)
    $g.DrawRectangle($pen, 45, 65, 80, 125)

    # Right page
    $g.FillRectangle($pages, 131, 65, 80, 125)
    $g.DrawRectangle($pen, 131, 65, 80, 125)

    # Book spine & cover bottom edge
    $g.FillRectangle($cover, 40, 190, 176, 15)
    $g.DrawRectangle($pen, 40, 190, 176, 15)

    # Spine center
    $g.DrawLine($pen, 128, 65, 128, 190)

    # Page text lines
    $linePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 189, 189, 189)) 4
    $g.DrawLine($linePen, 58, 85, 112, 85)
    $g.DrawLine($linePen, 58, 105, 112, 105)
    $g.DrawLine($linePen, 58, 125, 112, 125)
    $g.DrawLine($linePen, 58, 145, 95, 145)

    $g.DrawLine($linePen, 144, 85, 198, 85)
    $g.DrawLine($linePen, 144, 105, 198, 105)
    $g.DrawLine($linePen, 144, 125, 198, 125)
    $g.DrawLine($linePen, 144, 145, 180, 145)

    $pen.Dispose(); $cover.Dispose(); $pages.Dispose(); $linePen.Dispose()
}

# bed
Create-PNG "bed" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))
    $blanket = Get-Brush ([System.Drawing.Color]::FromArgb(255, 67, 160, 71)) # Green blanket
    $pillow = Get-Brush ([System.Drawing.Color]::White)

    # Headboard
    $g.FillRectangle($wood, 40, 60, 24, 145)
    $g.DrawRectangle($pen, 40, 60, 24, 145)

    # Footboard
    $g.FillRectangle($wood, 192, 110, 24, 95)
    $g.DrawRectangle($pen, 192, 110, 24, 95)

    # Mattress & blanket
    $g.FillRectangle($blanket, 64, 125, 128, 65)
    $g.DrawRectangle($pen, 64, 125, 128, 65)

    # Pillow
    $g.FillRectangle($pillow, 66, 95, 45, 30)
    $g.DrawRectangle($pen, 66, 95, 45, 30)

    $pen.Dispose(); $wood.Dispose(); $blanket.Dispose(); $pillow.Dispose()
}

# blanket
Create-PNG "blanket" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $teal = Get-Brush ([System.Drawing.Color]::FromArgb(255, 0, 150, 136))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))

    # Folded blanket stack
    # Bottom fold
    $g.FillRectangle($teal, 45, 150, 166, 45)
    $g.DrawRectangle($pen, 45, 150, 166, 45)

    # Middle fold
    $g.FillRectangle($yellow, 55, 110, 150, 45)
    $g.DrawRectangle($pen, 55, 110, 150, 45)

    # Top fold
    $g.FillRectangle($teal, 65, 70, 135, 45)
    $g.DrawRectangle($pen, 65, 70, 135, 45)

    # Stitch lines
    $dashPen = Get-Pen ([System.Drawing.Color]::White) 4
    $dashPen.DashStyle = [System.Drawing.Drawing2D.DashStyle]::Dash
    $g.DrawLine($dashPen, 75, 92, 190, 92)
    $g.DrawLine($dashPen, 55, 172, 200, 172)

    $pen.Dispose(); $teal.Dispose(); $yellow.Dispose(); $dashPen.Dispose()
}

# cup
Create-PNG "cup" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $cupColor = Get-Brush ([System.Drawing.Color]::FromArgb(255, 239, 83, 80)) # Red ceramic cup
    $plateColor = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 238, 238))

    # Saucer plate
    $g.FillEllipse($plateColor, 40, 185, 176, 40)
    $g.DrawEllipse($pen, 40, 185, 176, 40)

    # Cup body
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(65, 95, 185, 95)
    $path.AddLine(185, 95, 165, 190)
    $path.AddLine(165, 190, 85, 190)
    $path.CloseFigure()
    $g.FillPath($cupColor, $path)
    $g.DrawPath($pen, $path)

    # Handle
    $g.DrawArc($pen, 165, 105, 50, 65, 270, 180)

    # Steam swirls
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(200, 176, 190, 197)) 5
    $g.DrawArc($sPen, 95, 45, 20, 40, 180, 180)
    $g.DrawArc($sPen, 130, 35, 20, 40, 0, 180)

    $pen.Dispose(); $cupColor.Dispose(); $plateColor.Dispose(); $path.Dispose(); $sPen.Dispose()
}

# spoon
Create-PNG "spoon" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $silver = Get-Brush ([System.Drawing.Color]::FromArgb(255, 207, 216, 220)) # Silver gray

    # Diagonal spoon
    # Handle
    $handlePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $handlePath.AddLine(65, 205, 50, 190)
    $handlePath.AddLine(50, 190, 135, 105)
    $handlePath.AddLine(135, 105, 150, 120)
    $handlePath.CloseFigure()
    $g.FillPath($silver, $handlePath)
    $g.DrawPath($pen, $handlePath)

    # Spoon bowl (oval)
    $g.TranslateTransform(175, 75)
    $g.RotateTransform(45)
    $g.FillEllipse($silver, -35, -20, 70, 40)
    $g.DrawEllipse($pen, -35, -20, 70, 40)

    # Shine highlight
    $shine = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($shine, -20, -12, 35, 14)
    $g.ResetTransform()

    $pen.Dispose(); $silver.Dispose(); $handlePath.Dispose(); $shine.Dispose()
}

# soap
Create-PNG "soap" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $soapColor = Get-Brush ([System.Drawing.Color]::FromArgb(255, 77, 208, 225)) # Cyan soap bar
    $bubbleColor = Get-Brush ([System.Drawing.Color]::FromArgb(180, 178, 235, 242))

    # Bar of soap
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc(45, 110, 40, 40, 90, 180)
    $path.AddLine(65, 110, 175, 110)
    $path.AddArc(155, 110, 40, 40, 270, 180)
    $path.AddLine(175, 190, 65, 190)
    $path.CloseFigure()
    $g.FillPath($soapColor, $path)
    $g.DrawPath($pen, $path)

    # Inner indentation
    $iPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 0, 172, 193)) 5
    $g.DrawArc($iPen, 80, 130, 80, 40, 0, 360)

    # Bubbles floating
    $g.FillEllipse($bubbleColor, 60, 45, 35, 35)
    $g.DrawEllipse($pen, 60, 45, 35, 35)
    $g.FillEllipse($bubbleColor, 125, 35, 45, 45)
    $g.DrawEllipse($pen, 125, 35, 45, 45)
    $g.FillEllipse($bubbleColor, 185, 60, 30, 30)
    $g.DrawEllipse($pen, 185, 60, 30, 30)

    $pen.Dispose(); $soapColor.Dispose(); $bubbleColor.Dispose(); $path.Dispose(); $iPen.Dispose()
}

# toothbrush
Create-PNG "toothbrush" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $handle = Get-Brush ([System.Drawing.Color]::FromArgb(255, 92, 107, 192)) # Blue handle
    $bristles = Get-Brush ([System.Drawing.Color]::White)
    $paste = Get-Brush ([System.Drawing.Color]::FromArgb(255, 0, 229, 255)) # Aqua toothpaste

    # Diagonal toothbrush handle
    $hPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $hPath.AddLine(45, 215, 60, 200)
    $hPath.AddLine(60, 200, 155, 105)
    $hPath.AddLine(155, 105, 140, 120)
    $hPath.CloseFigure()
    $g.FillRectangle($handle, 40, 170, 110, 24)
    $g.DrawRectangle($pen, 40, 170, 110, 24)

    # Brush head
    $g.FillRectangle($handle, 150, 170, 60, 24)
    $g.DrawRectangle($pen, 150, 170, 60, 24)

    # Bristles
    $g.FillRectangle($bristles, 152, 140, 56, 30)
    $g.DrawRectangle($pen, 152, 140, 56, 30)

    # Toothpaste dollop
    $g.FillEllipse($paste, 155, 130, 50, 18)
    $g.DrawEllipse($pen, 155, 130, 50, 18)

    $pen.Dispose(); $handle.Dispose(); $bristles.Dispose(); $paste.Dispose(); $hPath.Dispose()
}

# ==========================================
# 5. PEOPLE
# ==========================================

# teacher
Create-PNG "teacher" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $board = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 125, 50)) # Green blackboard
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229))

    # Blackboard behind teacher
    $g.FillRectangle($board, 30, 35, 130, 110)
    $g.DrawRectangle($pen, 30, 35, 130, 110)

    # "ABC" or "ሀ ለ ሐ" chalk markings on board
    $chalkPen = Get-Pen ([System.Drawing.Color]::White) 4
    $g.DrawLine($chalkPen, 45, 60, 65, 60)
    $g.DrawLine($chalkPen, 55, 60, 55, 80)
    $g.DrawLine($chalkPen, 80, 60, 100, 60)
    $g.DrawLine($chalkPen, 80, 70, 100, 70)
    $g.DrawLine($chalkPen, 80, 80, 100, 80)

    # Teacher figure (head and torso)
    $g.FillEllipse($skin, 140, 55, 75, 75)
    $g.DrawEllipse($pen, 140, 55, 75, 75)

    # Friendly smile & eyes
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 155, 85, 10, 10)
    $g.FillEllipse($eye, 185, 85, 10, 10)
    $g.DrawArc($pen, 162, 100, 25, 16, 20, 140)

    # Glasses / specs
    $g.DrawEllipse($pen, 150, 78, 20, 20)
    $g.DrawEllipse($pen, 180, 78, 20, 20)
    $g.DrawLine($pen, 170, 88, 180, 88)

    # Shirt & shoulders
    $g.FillRectangle($shirt, 125, 130, 105, 90)
    $g.DrawRectangle($pen, 125, 130, 105, 90)

    # Pointer stick
    $woodPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 121, 85, 72)) 6
    $g.DrawLine($woodPen, 135, 145, 75, 90)

    $pen.Dispose(); $board.Dispose(); $skin.Dispose(); $shirt.Dispose(); $chalkPen.Dispose(); $eye.Dispose(); $woodPen.Dispose()
}

# student
Create-PNG "student" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) # Yellow shirt
    $pack = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) # Red backpack

    # Backpack straps / backpack sticking out
    $g.FillRectangle($pack, 55, 120, 40, 70)
    $g.DrawRectangle($pen, 55, 120, 40, 70)

    # Head
    $g.FillEllipse($skin, 85, 40, 86, 86)
    $g.DrawEllipse($pen, 85, 40, 86, 86)

    # Hair
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillPie($hair, 85, 35, 86, 60, 180, 180)

    # Smiling face
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 105, 75, 11, 11)
    $g.FillEllipse($eye, 140, 75, 11, 11)
    $g.DrawArc($pen, 115, 90, 26, 18, 20, 140)

    # Torso
    $g.FillRectangle($shirt, 80, 126, 96, 85)
    $g.DrawRectangle($pen, 80, 126, 96, 85)

    # Book held in arms
    $book = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229))
    $g.FillRectangle($book, 95, 155, 66, 50)
    $g.DrawRectangle($pen, 95, 155, 66, 50)

    $pen.Dispose(); $skin.Dispose(); $shirt.Dispose(); $pack.Dispose(); $hair.Dispose(); $eye.Dispose(); $book.Dispose()
}

# friend
Create-PNG "friend" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75))
    $skin2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 188, 137, 102))
    $shirt1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 67, 160, 71)) # Green shirt
    $shirt2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 239, 83, 80)) # Red shirt

    # Friend 1 (left)
    $g.FillEllipse($skin1, 48, 55, 68, 68)
    $g.DrawEllipse($pen, 48, 55, 68, 68)
    $g.FillRectangle($shirt1, 40, 123, 80, 85)
    $g.DrawRectangle($pen, 40, 123, 80, 85)

    # Friend 2 (right)
    $g.FillEllipse($skin2, 140, 55, 68, 68)
    $g.DrawEllipse($pen, 140, 55, 68, 68)
    $g.FillRectangle($shirt2, 136, 123, 80, 85)
    $g.DrawRectangle($pen, 136, 123, 80, 85)

    # Smiles & eyes
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 65, 80, 9, 9)
    $g.FillEllipse($eye, 88, 80, 9, 9)
    $g.DrawArc($pen, 70, 95, 22, 14, 20, 140)

    $g.FillEllipse($eye, 157, 80, 9, 9)
    $g.FillEllipse($eye, 180, 80, 9, 9)
    $g.DrawArc($pen, 162, 95, 22, 14, 20, 140)

    # Arms embracing / high five in middle
    $armPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 161, 110, 75)) 12
    $g.DrawLine($armPen, 100, 140, 156, 140)

    $pen.Dispose(); $skin1.Dispose(); $skin2.Dispose(); $shirt1.Dispose(); $shirt2.Dispose(); $eye.Dispose(); $armPen.Dispose()
}

# nurse
Create-PNG "nurse" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75))
    $scrubs = Get-Brush ([System.Drawing.Color]::FromArgb(255, 0, 172, 193)) # Medical teal scrubs
    $white = Get-Brush ([System.Drawing.Color]::White)
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    # Nurse cap with red cross
    $g.FillRectangle($white, 88, 30, 80, 35)
    $g.DrawRectangle($pen, 88, 30, 80, 35)
    # Red cross
    $g.FillRectangle($red, 123, 37, 10, 22)
    $g.FillRectangle($red, 117, 43, 22, 10)

    # Face
    $g.FillEllipse($skin, 90, 60, 76, 76)
    $g.DrawEllipse($pen, 90, 60, 76, 76)

    # Friendly eyes & smile
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 108, 90, 10, 10)
    $g.FillEllipse($eye, 138, 90, 10, 10)
    $g.DrawArc($pen, 115, 108, 26, 16, 20, 140)

    # Scrubs torso
    $g.FillRectangle($scrubs, 70, 136, 116, 80)
    $g.DrawRectangle($pen, 70, 136, 116, 80)

    # Stethoscope around neck
    $stethPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 69, 90, 100)) 6
    $g.DrawArc($stethPen, 100, 128, 56, 45, 0, 180)
    $g.FillEllipse($white, 122, 172, 12, 12)
    $g.DrawEllipse($pen, 122, 172, 12, 12)

    $pen.Dispose(); $skin.Dispose(); $scrubs.Dispose(); $white.Dispose(); $red.Dispose(); $eye.Dispose(); $stethPen.Dispose()
}

# driver
Create-PNG "driver" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 110, 75))
    $cap = Get-Brush ([System.Drawing.Color]::FromArgb(255, 40, 53, 147)) # Blue driver cap
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 120, 144, 156))

    # Driver cap
    $g.FillPie($cap, 85, 35, 86, 60, 180, 180)
    $g.FillRectangle($cap, 75, 60, 105, 12)
    $g.DrawRectangle($pen, 75, 60, 105, 12)

    # Face
    $g.FillEllipse($skin, 90, 68, 76, 76)
    $g.DrawEllipse($pen, 90, 68, 76, 76)

    # Eyes & focused smile
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 108, 98, 10, 10)
    $g.FillEllipse($eye, 138, 98, 10, 10)
    $g.DrawArc($pen, 116, 116, 24, 14, 20, 140)

    # Shirt
    $g.FillRectangle($shirt, 70, 144, 116, 75)
    $g.DrawRectangle($pen, 70, 144, 116, 75)

    # Steering wheel in front
    $wheelPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 10
    $g.DrawEllipse($wheelPen, 90, 155, 76, 76)
    $g.DrawLine($wheelPen, 90, 193, 166, 193)
    $g.DrawLine($wheelPen, 128, 193, 128, 231)

    $pen.Dispose(); $skin.Dispose(); $cap.Dispose(); $shirt.Dispose(); $eye.Dispose(); $wheelPen.Dispose()
}

# ==========================================
# 6. GREETINGS
# ==========================================

# good_evening
Create-PNG "good_evening" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 112, 67)) # Sunset orange-red sun
    $sea = Get-Brush ([System.Drawing.Color]::FromArgb(255, 57, 73, 171)) # Twilight blue horizon

    # Sunset horizon line
    $g.FillRectangle($sea, 35, 140, 186, 75)
    $g.DrawRectangle($pen, 35, 140, 186, 75)

    # Sun setting half under horizon
    $g.FillPie($sun, 78, 65, 100, 100, 180, 180)
    $g.DrawArc($pen, 78, 65, 100, 100, 180, 180)

    # Sun rays
    $sunPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 167, 38)) 6
    $g.DrawLine($sunPen, 128, 35, 128, 55)
    $g.DrawLine($sunPen, 68, 60, 82, 74)
    $g.DrawLine($sunPen, 188, 60, 174, 74)

    # Evening stars in twilight
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 238, 88))
    $g.FillEllipse($star, 50, 45, 12, 12)
    $g.FillEllipse($star, 195, 45, 14, 14)

    # Water reflections
    $refPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 171, 145)) 4
    $g.DrawLine($refPen, 100, 155, 156, 155)
    $g.DrawLine($refPen, 110, 170, 146, 170)
    $g.DrawLine($refPen, 118, 185, 138, 185)

    $pen.Dispose(); $sun.Dispose(); $sea.Dispose(); $sunPen.Dispose(); $star.Dispose(); $refPen.Dispose()
}

# good_night
Create-PNG "good_night" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $moon = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Golden crescent moon
    $cloud = Get-Brush ([System.Drawing.Color]::FromArgb(240, 179, 229, 252)) # Soft night cloud

    # Crescent Moon
    $moonPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $moonPath.AddArc(65, 45, 130, 130, 90, 180)
    $moonPath.AddArc(95, 45, 100, 130, 270, -180)
    $moonPath.CloseFigure()
    $g.FillPath($moon, $moonPath)
    $g.DrawPath($pen, $moonPath)

    # Sleeping eye on moon
    $g.DrawArc($pen, 95, 100, 18, 14, 20, 140)

    # Soft cloud beneath moon
    $g.FillEllipse($cloud, 45, 145, 65, 55)
    $g.FillEllipse($cloud, 95, 135, 80, 65)
    $g.FillEllipse($cloud, 155, 145, 65, 55)
    $g.DrawArc($pen, 45, 145, 65, 55, 90, 180)
    $g.DrawArc($pen, 95, 135, 80, 65, 180, 180)
    $g.DrawArc($pen, 155, 145, 65, 55, 270, 180)
    $g.DrawLine($pen, 45, 195, 220, 195)

    # Twinkling stars
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 238, 88))
    $g.FillEllipse($star, 185, 45, 14, 14)
    $g.FillEllipse($star, 165, 85, 10, 10)
    $g.FillEllipse($star, 205, 105, 12, 12)

    $pen.Dispose(); $moon.Dispose(); $cloud.Dispose(); $moonPath.Dispose(); $star.Dispose()
}

# goodbye
Create-PNG "goodbye" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $hand = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 183, 77)) # Hand waving

    # Palm
    $g.FillRectangle($hand, 85, 110, 86, 80)
    $g.DrawRectangle($pen, 85, 110, 86, 80)

    # Fingers
    $g.FillRectangle($hand, 85, 55, 18, 60)
    $g.DrawRectangle($pen, 85, 55, 18, 60)
    $g.FillRectangle($hand, 107, 45, 18, 70)
    $g.DrawRectangle($pen, 107, 45, 18, 70)
    $g.FillRectangle($hand, 129, 48, 18, 67)
    $g.DrawRectangle($pen, 129, 48, 18, 67)
    $g.FillRectangle($hand, 151, 60, 18, 55)
    $g.DrawRectangle($pen, 151, 60, 18, 55)

    # Thumb
    $g.FillRectangle($hand, 55, 125, 35, 20)
    $g.DrawRectangle($pen, 55, 125, 35, 20)

    # Waving breeze / motion marks
    $wavePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 66, 165, 245)) 5
    $g.DrawArc($wavePen, 185, 50, 30, 45, 270, 180)
    $g.DrawArc($wavePen, 195, 95, 30, 45, 270, 180)
    $g.DrawArc($wavePen, 35, 50, 30, 45, 90, 180)

    $pen.Dispose(); $hand.Dispose(); $wavePen.Dispose()
}

# see_you
Create-PNG "see_you" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $clock = Get-Brush ([System.Drawing.Color]::FromArgb(255, 224, 242, 254))
    $hand = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 183, 77))

    # Clock circle representing time / "see you later"
    $g.FillEllipse($clock, 35, 55, 130, 130)
    $g.DrawEllipse($pen, 35, 55, 130, 130)

    # Clock hands pointing to future
    $cPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 6
    $g.DrawLine($cPen, 100, 120, 100, 80)
    $g.DrawLine($cPen, 100, 120, 130, 120)

    # Waving hand overlapping
    $g.FillEllipse($hand, 145, 105, 75, 75)
    $g.DrawEllipse($pen, 145, 105, 75, 75)

    # Waving fingers
    $g.FillRectangle($hand, 145, 65, 16, 45)
    $g.DrawRectangle($pen, 145, 65, 16, 45)
    $g.FillRectangle($hand, 165, 55, 16, 55)
    $g.DrawRectangle($pen, 165, 55, 16, 55)
    $g.FillRectangle($hand, 185, 60, 16, 50)
    $g.DrawRectangle($pen, 185, 60, 16, 50)
    $g.FillRectangle($hand, 205, 70, 16, 40)
    $g.DrawRectangle($pen, 205, 70, 16, 40)

    $pen.Dispose(); $clock.Dispose(); $hand.Dispose(); $cPen.Dispose()
}

# congratulations
Create-PNG "congratulations" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $cone = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 167, 38)) # Orange party popper
    $star1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) # Pink
    $star2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Gold
    $star3 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229)) # Blue
    $star4 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80))  # Green

    # Party popper cone
    $conePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $conePath.AddLine(45, 210, 115, 140)
    $conePath.AddArc(90, 115, 55, 55, 315, 90)
    $conePath.CloseFigure()
    $g.FillPath($cone, $conePath)
    $g.DrawPath($pen, $conePath)

    # Popper stripes
    $stripePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) 6
    $g.DrawLine($stripePen, 65, 190, 85, 170)
    $g.DrawLine($stripePen, 85, 170, 105, 150)

    # Confetti bursts / ribbons
    $g.FillEllipse($star1, 160, 45, 18, 18)
    $g.FillEllipse($star2, 195, 75, 22, 22)
    $g.FillEllipse($star3, 140, 95, 16, 16)
    $g.FillEllipse($star4, 185, 130, 20, 20)
    $g.FillEllipse($star2, 125, 40, 20, 20)

    # Confetti ribbons
    $ribbonPen1 = Get-Pen ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) 5
    $g.DrawArc($ribbonPen1, 155, 60, 40, 60, 180, 180)
    $ribbonPen2 = Get-Pen ([System.Drawing.Color]::FromArgb(255, 30, 136, 229)) 5
    $g.DrawArc($ribbonPen2, 120, 70, 50, 40, 0, 180)

    $pen.Dispose(); $cone.Dispose(); $conePath.Dispose(); $stripePen.Dispose(); $star1.Dispose(); $star2.Dispose(); $star3.Dispose(); $star4.Dispose(); $ribbonPen1.Dispose(); $ribbonPen2.Dispose()
}

Write-Output "Successfully finished generating 36 new symbols!"

