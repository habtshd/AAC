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

# --- Standard Pen & Brush Builders ---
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

# 1. NO (Thumbs Down - rotated from yes or drawn fresh)
Create-PNG "no" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 30, 30, 30)) 8
    $brush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 239, 83, 80)) # Vibrant AAC Red

    # Downward thumb
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    # Fist body on top
    $path.AddArc(75, 45, 115, 95, 180, 180)
    $path.AddLine(190, 92, 190, 155)
    $path.AddLine(190, 155, 140, 155)
    # Thumb pointing down
    $path.AddLine(140, 155, 140, 215)
    $path.AddArc(105, 205, 35, 35, 0, 180)
    $path.AddLine(105, 215, 105, 155)
    $path.AddLine(105, 155, 75, 135)
    $path.AddLine(75, 135, 75, 92)
    $path.CloseFigure()

    $g.FillPath($brush, $path)
    $g.DrawPath($pen, $path)

    # Knuckle folds
    $g.DrawLine($pen, 130, 75, 182, 75)
    $g.DrawLine($pen, 125, 105, 182, 105)
    $g.DrawLine($pen, 125, 135, 182, 135)

    $pen.Dispose(); $brush.Dispose(); $path.Dispose()
}

# 2. DRANK & DRANK_VERB (Child drinking from a glass)
$drawDrank = {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72)) # Darker skin tone
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229)) # Blue shirt
    $cup = Get-Brush ([System.Drawing.Color]::FromArgb(220, 129, 212, 250)) # Translucent cyan cup
    $cupPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 2, 136, 209)) 6

    # Head in profile / semi-profile drinking
    $g.FillEllipse($skin, 55, 55, 100, 110)
    $g.DrawEllipse($pen, 55, 55, 100, 110)

    # Hair
    $g.FillPie($hair, 50, 48, 105, 75, 160, 190)

    # Closed content eye while drinking
    $g.DrawArc($pen, 85, 95, 25, 18, 0, 180)

    # Shirt / Shoulders
    $g.FillPie($shirt, 30, 150, 140, 150, 180, 180)
    $g.DrawArc($pen, 30, 150, 140, 150, 180, 180)

    # Tilted cup at mouth
    $cupPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $cupPath.AddLine(135, 95, 195, 135)
    $cupPath.AddLine(195, 135, 165, 185)
    $cupPath.AddLine(165, 185, 110, 140)
    $cupPath.CloseFigure()
    $g.FillPath($cup, $cupPath)
    $g.DrawPath($cupPen, $cupPath)

    # Hand holding cup
    $g.FillEllipse($skin, 155, 145, 35, 30)
    $g.DrawEllipse($pen, 155, 145, 35, 30)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $shirt.Dispose(); $cup.Dispose(); $cupPen.Dispose()
}
Create-PNG "drank" $drawDrank
Create-PNG "drank_verb" $drawDrank

# 3. ATE (Child eating with spoon from bowl)
Create-PNG "ate" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $bowlBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 152, 0)) # Orange bowl
    $foodBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 198, 40, 40)) # Delicious red food
    $silver = Get-Pen ([System.Drawing.Color]::FromArgb(255, 120, 144, 156)) 7

    # Head
    $g.FillEllipse($skin, 80, 25, 95, 100)
    $g.DrawEllipse($pen, 80, 25, 95, 100)
    $g.FillPie($hair, 75, 20, 105, 65, 180, 180)
    # Happy eyes & open mouth
    $g.DrawArc($pen, 100, 60, 20, 15, 190, 160)
    $g.DrawArc($pen, 135, 60, 20, 15, 190, 160)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 112, 85, 30, 22)

    # Bowl
    $g.FillPie($bowlBrush, 60, 130, 136, 110, 0, 180)
    $g.DrawArc($pen, 60, 130, 136, 110, 0, 180)
    $g.FillEllipse($foodBrush, 65, 125, 126, 35)
    $g.DrawEllipse($pen, 65, 125, 126, 35)

    # Spoon raising up
    $g.DrawLine($silver, 130, 135, 125, 95)
    $g.FillEllipse([System.Drawing.Brushes]::Silver, 120, 88, 16, 12)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $bowlBrush.Dispose(); $foodBrush.Dispose(); $silver.Dispose()
}

# 4. WANT (Open hand reaching with thought/heart)
Create-PNG "want" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $handBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79)) # Warm open hand
    $heartBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) # Pink-red heart of desire

    # Open reaching palm facing upwards
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(40, 210, 120, 195)
    $path.AddArc(120, 175, 80, 40, 20, 140) # fingers curling up gently
    $path.AddLine(195, 180, 160, 150)
    $path.AddLine(160, 150, 75, 165)
    $path.AddLine(75, 165, 40, 210)
    $path.CloseFigure()
    $g.FillPath($handBrush, $path)
    $g.DrawPath($pen, $path)

    # Glowing heart above hand
    $heart = New-Object System.Drawing.Drawing2D.GraphicsPath
    $heart.AddArc(85, 45, 45, 45, 135, 225)
    $heart.AddArc(125, 45, 45, 45, 180, 225)
    $heart.AddLine(168, 80, 127, 130)
    $heart.AddLine(127, 130, 86, 80)
    $heart.CloseFigure()
    $g.FillPath($heartBrush, $heart)
    $g.DrawPath($pen, $heart)

    # Radiating thought sparkles
    $sparklePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 193, 7)) 6
    $g.DrawLine($sparklePen, 127, 20, 127, 35)
    $g.DrawLine($sparklePen, 65, 55, 75, 65)
    $g.DrawLine($sparklePen, 190, 55, 180, 65)

    $pen.Dispose(); $handBrush.Dispose(); $heartBrush.Dispose(); $sparklePen.Dispose(); $path.Dispose(); $heart.Dispose()
}

# 5. STOPPED (Raised palm stop gesture)
Create-PNG "stopped" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $redBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) # Stop Red

    # Red stop sign octagonal backdrop
    $stopSign = New-Object System.Drawing.Drawing2D.GraphicsPath
    $stopSign.AddPolygon(@(
        (New-Object System.Drawing.PointF(80, 25)),
        (New-Object System.Drawing.PointF(176, 25)),
        (New-Object System.Drawing.PointF(231, 80)),
        (New-Object System.Drawing.PointF(231, 176)),
        (New-Object System.Drawing.PointF(176, 231)),
        (New-Object System.Drawing.PointF(80, 231)),
        (New-Object System.Drawing.PointF(25, 176)),
        (New-Object System.Drawing.PointF(25, 80))
    ))
    $g.FillPath($redBrush, $stopSign)
    $g.DrawPath($pen, $stopSign)

    # White raised palm in center
    $whiteBrush = Get-Brush ([System.Drawing.Color]::White)
    $whitePen = Get-Pen ([System.Drawing.Color]::White) 6
    # Palm
    $g.FillEllipse($whiteBrush, 92, 120, 72, 65)
    # 4 Fingers
    $g.FillRectangle($whiteBrush, 92, 65, 14, 60)
    $g.FillRectangle($whiteBrush, 110, 55, 15, 70)
    $g.FillRectangle($whiteBrush, 129, 58, 15, 67)
    $g.FillRectangle($whiteBrush, 148, 70, 14, 55)
    # Thumb
    $g.FillEllipse($whiteBrush, 75, 122, 25, 16)

    $pen.Dispose(); $redBrush.Dispose(); $whiteBrush.Dispose(); $whitePen.Dispose(); $stopSign.Dispose()
}

# 6. RECEIVED (Two open cupped hands receiving)
Create-PNG "received" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79))
    $boxBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 103, 58, 183)) # Gift box
    $arrowPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) 8

    # Gift box floating into hands
    $g.FillRectangle($boxBrush, 98, 45, 60, 50)
    $g.DrawRectangle($pen, 98, 45, 60, 50)
    # Gift ribbon
    $g.DrawLine($pen, 128, 45, 128, 95)
    $g.DrawLine($pen, 98, 70, 158, 70)

    # Downward arrow showing receiving
    $g.DrawLine($arrowPen, 128, 105, 128, 135)
    $g.DrawLine($arrowPen, 115, 122, 128, 135)
    $g.DrawLine($arrowPen, 141, 122, 128, 135)

    # Two cupped hands below
    $g.FillEllipse($skin, 45, 150, 85, 45)
    $g.DrawEllipse($pen, 45, 150, 85, 45)
    $g.FillEllipse($skin, 126, 150, 85, 45)
    $g.DrawEllipse($pen, 126, 150, 85, 45)

    $pen.Dispose(); $skin.Dispose(); $boxBrush.Dispose(); $arrowPen.Dispose()
}

# 7. GAVE (Hands giving a gift forward)
Create-PNG "gave" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79))
    $box = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 87, 34)) # Orange gift
    $arrowPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 150, 243)) 8

    # Hand extending from left
    $g.FillEllipse($skin, 35, 135, 95, 45)
    $g.DrawEllipse($pen, 35, 135, 95, 45)

    # Gift box being offered
    $g.FillRectangle($box, 130, 90, 65, 55)
    $g.DrawRectangle($pen, 130, 90, 65, 55)
    $g.DrawLine($pen, 162, 90, 162, 145)
    $g.DrawLine($pen, 130, 118, 195, 118)

    # Forward giving arrow
    $g.DrawLine($arrowPen, 80, 80, 120, 80)
    $g.DrawLine($arrowPen, 108, 68, 120, 80)
    $g.DrawLine($arrowPen, 108, 92, 120, 80)

    $pen.Dispose(); $skin.Dispose(); $box.Dispose(); $arrowPen.Dispose()
}

# 8. HELPED (Helping hands clasping / lift)
Create-PNG "helped" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $hand1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99)) # Brown hand
    $hand2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79)) # Golden hand
    $heart = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80))

    # Hand 1 reaching down from top-left
    $g.FillRectangle($hand1, 40, 45, 85, 45)
    $g.DrawRectangle($pen, 40, 45, 85, 45)

    # Hand 2 reaching up from bottom-right clasping wrist
    $g.FillRectangle($hand2, 130, 165, 85, 45)
    $g.DrawRectangle($pen, 130, 165, 85, 45)

    # Clasping hands in center
    $g.FillEllipse($hand1, 100, 85, 60, 50)
    $g.DrawEllipse($pen, 100, 85, 60, 50)
    $g.FillEllipse($hand2, 95, 125, 65, 50)
    $g.DrawEllipse($pen, 95, 125, 65, 50)

    # Green heart of care
    $g.FillEllipse($heart, 190, 45, 35, 35)

    $pen.Dispose(); $hand1.Dispose(); $hand2.Dispose(); $heart.Dispose()
}

# 9. SAW (Wide clear eye)
Create-PNG "saw" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $iris = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229)) # Vibrant blue iris
    $pupil = Get-Brush ([System.Drawing.Color]::Black)

    # Eye shape
    $eye = New-Object System.Drawing.Drawing2D.GraphicsPath
    $eye.AddArc(35, 55, 186, 146, 205, 130)
    $eye.AddArc(35, 55, 186, 146, 25, 130)
    $eye.CloseFigure()
    $g.FillPath($white, $eye)
    $g.DrawPath($pen, $eye)

    # Iris & Pupil
    $g.FillEllipse($iris, 95, 95, 66, 66)
    $g.DrawEllipse($pen, 95, 95, 66, 66)
    $g.FillEllipse($pupil, 113, 113, 30, 30)
    $g.FillEllipse($white, 128, 105, 12, 12) # glint

    # Looking rays
    $rayPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) 6
    $g.DrawLine($rayPen, 215, 100, 240, 90)
    $g.DrawLine($rayPen, 220, 128, 245, 128)
    $g.DrawLine($rayPen, 215, 156, 240, 166)

    $pen.Dispose(); $white.Dispose(); $iris.Dispose(); $pupil.Dispose(); $rayPen.Dispose(); $eye.Dispose()
}

# 10. PLACED (Hand putting block on surface)
Create-PNG "placed" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79))
    $block = Get-Brush ([System.Drawing.Color]::FromArgb(255, 239, 83, 80)) # Red toy block
    $floorPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 66, 66, 66)) 8

    # Table / surface
    $g.DrawLine($floorPen, 30, 215, 226, 215)

    # Toy block being placed
    $g.FillRectangle($block, 95, 145, 66, 66)
    $g.DrawRectangle($pen, 95, 145, 66, 66)
    $letterFont = New-Object System.Drawing.Font("Arial", 28, [System.Drawing.FontStyle]::Bold)
    $g.DrawString("A", $letterFont, [System.Drawing.Brushes]::White, 108, 155)

    # Hand from top holding/placing block
    $g.FillRectangle($skin, 105, 35, 46, 85)
    $g.DrawRectangle($pen, 105, 35, 46, 85)
    # Fingers holding block
    $g.FillEllipse($skin, 85, 115, 35, 35)
    $g.DrawEllipse($pen, 85, 115, 35, 35)
    $g.FillEllipse($skin, 136, 115, 35, 35)
    $g.DrawEllipse($pen, 136, 115, 35, 35)

    # Downward placement arrow
    $arrow = Get-Pen ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) 6
    $g.DrawLine($arrow, 55, 110, 55, 160)
    $g.DrawLine($arrow, 45, 148, 55, 160)
    $g.DrawLine($arrow, 65, 148, 55, 160)

    $pen.Dispose(); $skin.Dispose(); $block.Dispose(); $floorPen.Dispose(); $letterFont.Dispose(); $arrow.Dispose()
}

# 11. WENT (Child walking with forward footprints)
Create-PNG "went" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $head = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 125, 50)) # Green shirt
    $arrowPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 150, 243)) 8

    # Walking figure
    # Head
    $g.FillEllipse($head, 95, 30, 48, 52)
    $g.DrawEllipse($pen, 95, 30, 48, 52)

    # Body
    $g.DrawLine($pen, 119, 82, 119, 145)

    # Arms (walking swing)
    $g.DrawLine($pen, 119, 100, 85, 125)
    $g.DrawLine($pen, 119, 100, 155, 115)

    # Legs (stride)
    $g.DrawLine($pen, 119, 145, 80, 205)
    $g.DrawLine($pen, 119, 145, 160, 200)

    # Dynamic motion arrow pointing right
    $g.DrawLine($arrowPen, 165, 95, 215, 95)
    $g.DrawLine($arrowPen, 198, 80, 215, 95)
    $g.DrawLine($arrowPen, 198, 110, 215, 95)

    $pen.Dispose(); $head.Dispose(); $shirt.Dispose(); $arrowPen.Dispose()
}

# 12. PLAYED (Child kicking soccer ball)
Create-PNG "played" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $head = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $ballBrush = Get-Brush ([System.Drawing.Color]::White)

    # Head
    $g.FillEllipse($head, 65, 35, 50, 54)
    $g.DrawEllipse($pen, 65, 35, 50, 54)

    # Body
    $g.DrawLine($pen, 90, 89, 85, 150)

    # Cheerful waving arms
    $g.DrawLine($pen, 88, 105, 45, 80)
    $g.DrawLine($pen, 88, 105, 125, 95)

    # Kicking leg
    $g.DrawLine($pen, 85, 150, 65, 210) # standing
    $g.DrawLine($pen, 85, 150, 145, 175) # kicking forward

    # Soccer ball flying
    $g.FillEllipse($ballBrush, 160, 130, 65, 65)
    $g.DrawEllipse($pen, 160, 130, 65, 65)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 180, 150, 25, 25)

    # Motion swoosh
    $swoosh = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) 6
    $g.DrawArc($swoosh, 125, 155, 50, 50, 140, 80)

    $pen.Dispose(); $head.Dispose(); $ballBrush.Dispose(); $swoosh.Dispose()
}

# 13. FINISHED (Big green checkmark with victory stars)
Create-PNG "finished" {
    param($g, $s)
    $checkPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 46, 125, 50)) 22
    $checkBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) # Vibrant green
    $starBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Golden star

    # Big Checkmark
    $checkPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $checkPath.AddLine(50, 135, 105, 195)
    $checkPath.AddLine(105, 195, 215, 65)
    $g.DrawPath($checkPen, $checkPath)

    # Sparkle stars
    function Draw-Star($cx, $cy, $r) {
        $pts = @()
        for ($i = 0; $i -lt 10; $i++) {
            $ang = $i * [Math]::PI / 5
            $rad = if ($i % 2 -eq 0) { $r } else { $r * 0.45 }
            $pts += New-Object System.Drawing.PointF(($cx + $rad * [Math]::Cos($ang)), ($cy + $rad * [Math]::Sin($ang)))
        }
        $g.FillPolygon($starBrush, $pts)
    }

    Draw-Star 55 55 20
    Draw-Star 215 175 18
    Draw-Star 125 35 15

    $checkPen.Dispose(); $checkBrush.Dispose(); $starBrush.Dispose(); $checkPath.Dispose()
}

# 14. THANK_YOU (Two hands pressed in gratitude)
Create-PNG "thank_you" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79))
    $gold = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) 6

    # Two hands together vertically
    $leftHand = New-Object System.Drawing.Drawing2D.GraphicsPath
    $leftHand.AddLine(70, 210, 110, 180)
    $leftHand.AddLine(110, 180, 128, 65) # fingers touching in middle
    $leftHand.AddLine(128, 65, 120, 55)
    $leftHand.AddLine(120, 55, 75, 150)
    $leftHand.CloseFigure()
    $g.FillPath($skin, $leftHand)
    $g.DrawPath($pen, $leftHand)

    $rightHand = New-Object System.Drawing.Drawing2D.GraphicsPath
    $rightHand.AddLine(186, 210, 146, 180)
    $rightHand.AddLine(146, 180, 128, 65)
    $rightHand.AddLine(128, 65, 136, 55)
    $rightHand.AddLine(136, 55, 181, 150)
    $rightHand.CloseFigure()
    $g.FillPath($skin, $rightHand)
    $g.DrawPath($pen, $rightHand)

    # Warm gratitude rays
    $g.DrawLine($gold, 128, 20, 128, 40)
    $g.DrawLine($gold, 80, 30, 95, 45)
    $g.DrawLine($gold, 176, 30, 161, 45)

    $pen.Dispose(); $skin.Dispose(); $gold.Dispose(); $leftHand.Dispose(); $rightHand.Dispose()
}

# 15. MOM (Ethiopian Mother)
Create-PNG "mom" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72)) # Rich brown skin
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $dress = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) # Vibrant dress
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Gold earrings

    # Head
    $g.FillEllipse($skin, 82, 50, 92, 100)
    $g.DrawEllipse($pen, 82, 50, 92, 100)

    # Braided hair & crown buns
    $g.FillPie($hair, 72, 35, 112, 70, 180, 180)
    $g.FillEllipse($hair, 58, 85, 28, 28)
    $g.FillEllipse($hair, 170, 85, 28, 28)

    # Earrings
    $g.FillEllipse($gold, 74, 112, 12, 16)
    $g.FillEllipse($gold, 170, 112, 12, 16)

    # Eyes & Warm Smile
    $g.FillEllipse([System.Drawing.Brushes]::Black, 102, 92, 10, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 144, 92, 10, 10)
    $g.DrawArc($pen, 108, 105, 40, 25, 10, 160)

    # Dress / Shoulders
    $g.FillPie($dress, 45, 145, 166, 150, 180, 180)
    $g.DrawArc($pen, 45, 145, 166, 150, 180, 180)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $dress.Dispose(); $gold.Dispose()
}

# 16. DAD (Ethiopian Father)
Create-PNG "dad" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 21, 101, 192)) # Blue collared shirt

    # Head
    $g.FillEllipse($skin, 80, 48, 96, 105)
    $g.DrawEllipse($pen, 80, 48, 96, 105)

    # Short clean hair
    $g.FillPie($hair, 75, 38, 106, 65, 180, 180)

    # Eyes & Warm Smile
    $g.FillEllipse([System.Drawing.Brushes]::Black, 102, 90, 10, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 144, 90, 10, 10)
    $g.DrawArc($pen, 108, 108, 40, 25, 10, 160)

    # Shoulders / Shirt
    $g.FillPie($shirt, 40, 145, 176, 150, 180, 180)
    $g.DrawArc($pen, 40, 145, 176, 150, 180, 180)

    # Collar
    $g.DrawLine($pen, 128, 148, 105, 180)
    $g.DrawLine($pen, 128, 148, 151, 180)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $shirt.Dispose()
}

# 17. COFFEE (Ethiopian Jebena & Sini Cup)
Create-PNG "coffee" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 30, 20, 10)) 7
    $clay = Get-Brush ([System.Drawing.Color]::FromArgb(255, 62, 39, 35)) # Dark Ethiopian Jebena clay
    $white = Get-Brush ([System.Drawing.Color]::White)
    $coffeeLiquid = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 26, 15))
    $steamPen = Get-Pen ([System.Drawing.Color]::FromArgb(180, 180, 180, 180)) 5

    # Jebena spherical body
    $g.FillEllipse($clay, 45, 105, 100, 100)
    $g.DrawEllipse($pen, 45, 105, 100, 100)

    # Jebena tall neck
    $neck = New-Object System.Drawing.Drawing2D.GraphicsPath
    $neck.AddLine(85, 115, 88, 40)
    $neck.AddLine(88, 40, 102, 40)
    $neck.AddLine(102, 40, 105, 115)
    $neck.CloseFigure()
    $g.FillPath($clay, $neck)
    $g.DrawPath($pen, $neck)

    # Jebena spout
    $g.DrawLine($pen, 58, 115, 30, 75)

    # Jebena handle
    $g.DrawArc($pen, 95, 80, 50, 70, -90, 180)

    # Sini (traditional small cup) on side
    $g.FillPie($white, 160, 140, 60, 60, 0, 180)
    $g.DrawArc($pen, 160, 140, 60, 60, 0, 180)
    $g.FillEllipse($coffeeLiquid, 160, 135, 60, 20)
    $g.DrawEllipse($pen, 160, 135, 60, 20)

    # Steam rising from sini
    $g.DrawArc($steamPen, 180, 95, 20, 35, 270, 180)
    $g.DrawArc($steamPen, 190, 70, 20, 35, 90, 180)

    $pen.Dispose(); $clay.Dispose(); $white.Dispose(); $coffeeLiquid.Dispose(); $steamPen.Dispose(); $neck.Dispose()
}

Write-Output "Core AAC symbol generation batch 1 complete!"

