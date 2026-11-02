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
# 5. PEOPLE (11 items)
# ==========================================

# boy - smiling young boy with short hair and t-shirt
Create-PNG "boy" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,50,30,20))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))

    # Hair back
    $g.FillEllipse($hair, 78, 30, 100, 80)

    # Face
    $g.FillEllipse($skin, 83, 45, 90, 95)
    $g.DrawEllipse($pen, 83, 45, 90, 95)

    # Hair front fringe
    $g.FillPie($hair, 83, 35, 90, 50, 180, 180)

    # Eyes & Smile
    $g.FillEllipse($hair, 105, 80, 10, 10)
    $g.FillEllipse($hair, 141, 80, 10, 10)
    $g.DrawArc($pen, 113, 95, 30, 20, 0, 180)

    # Torso
    $g.FillRectangle($shirt, 75, 140, 106, 85)
    $g.DrawRectangle($pen, 75, 140, 106, 85)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $shirt.Dispose()
}

# girl - smiling girl with pigtails
Create-PNG "girl" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,50,30,20))
    $dress = Get-Brush ([System.Drawing.Color]::FromArgb(255,233,30,99))

    # Pigtails on sides
    $g.FillEllipse($hair, 45, 60, 45, 45)
    $g.DrawEllipse($pen, 45, 60, 45, 45)
    $g.FillEllipse($hair, 166, 60, 45, 45)
    $g.DrawEllipse($pen, 166, 60, 45, 45)

    # Head
    $g.FillEllipse($skin, 83, 45, 90, 95)
    $g.DrawEllipse($pen, 83, 45, 90, 95)

    # Bangs
    $g.FillPie($hair, 83, 35, 90, 55, 180, 180)

    # Eyes & Smile
    $g.FillEllipse($hair, 105, 80, 10, 10)
    $g.FillEllipse($hair, 141, 80, 10, 10)
    $g.DrawArc($pen, 113, 95, 30, 20, 0, 180)

    # Dress
    $g.FillPolygon($dress, @([System.Drawing.Point]::new(110, 140), [System.Drawing.Point]::new(146, 140), [System.Drawing.Point]::new(186, 225), [System.Drawing.Point]::new(70, 225)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(110, 140), [System.Drawing.Point]::new(146, 140), [System.Drawing.Point]::new(186, 225), [System.Drawing.Point]::new(70, 225)))

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $dress.Dispose()
}

# man - adult man figure with collar
Create-PNG "man" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,50,30,20))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))

    $g.FillEllipse($hair, 85, 30, 86, 65)
    $g.FillEllipse($skin, 85, 45, 86, 95)
    $g.DrawEllipse($pen, 85, 45, 86, 95)

    # Eyes & smile
    $g.FillEllipse($hair, 105, 78, 10, 10)
    $g.FillEllipse($hair, 141, 78, 10, 10)
    $g.DrawArc($pen, 113, 95, 30, 20, 0, 180)

    # Torso
    $g.FillRectangle($shirt, 65, 140, 126, 85)
    $g.DrawRectangle($pen, 65, 140, 126, 85)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $shirt.Dispose()
}

# woman - adult woman figure with styled hair
Create-PNG "woman" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,50,30,20))
    $dress = Get-Brush ([System.Drawing.Color]::FromArgb(255,142,36,170))

    # Long hair backdrop
    $g.FillEllipse($hair, 70, 30, 116, 125)

    $g.FillEllipse($skin, 85, 45, 86, 95)
    $g.DrawEllipse($pen, 85, 45, 86, 95)

    # Bangs
    $g.FillPie($hair, 85, 35, 86, 50, 180, 180)

    # Eyes & smile
    $g.FillEllipse($hair, 105, 80, 10, 10)
    $g.FillEllipse($hair, 141, 80, 10, 10)
    $g.DrawArc($pen, 113, 95, 30, 20, 0, 180)

    # Torso
    $g.FillRectangle($dress, 75, 140, 106, 85)
    $g.DrawRectangle($pen, 75, 140, 106, 85)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $dress.Dispose()
}

# child - happy toddler/child
Create-PNG "child" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,50,30,20))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))

    # Big round kid head
    $g.FillEllipse($skin, 78, 40, 100, 105)
    $g.DrawEllipse($pen, 78, 40, 100, 105)

    # Little tuft of hair
    $g.FillEllipse($hair, 115, 25, 26, 26)

    # Big round playful eyes
    $g.FillEllipse($hair, 100, 75, 14, 16)
    $g.FillEllipse($hair, 142, 75, 14, 16)
    $g.DrawArc($pen, 110, 95, 36, 25, 0, 180)

    # Small body
    $g.FillRectangle($shirt, 85, 145, 86, 80)
    $g.DrawRectangle($pen, 85, 145, 86, 80)

    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $shirt.Dispose()
}

# classmate - two friendly students side-by-side
Create-PNG "classmate" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $bShirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $gShirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,233,30,99))

    # Student 1
    $g.FillEllipse($skin, 50, 50, 65, 70)
    $g.DrawEllipse($pen, 50, 50, 65, 70)
    $g.FillRectangle($bShirt, 45, 120, 75, 100)
    $g.DrawRectangle($pen, 45, 120, 75, 100)

    # Student 2
    $g.FillEllipse($skin, 141, 50, 65, 70)
    $g.DrawEllipse($pen, 141, 50, 65, 70)
    $g.FillRectangle($gShirt, 136, 120, 75, 100)
    $g.DrawRectangle($pen, 136, 120, 75, 100)

    # Arms on shoulders
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $g.DrawLine($aPen, 115, 135, 140, 135)

    $pen.Dispose(); $skin.Dispose(); $bShirt.Dispose(); $gShirt.Dispose(); $aPen.Dispose()
}

# cook_person - chef in tall white hat and apron
Create-PNG "cook_person" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $apron = Get-Brush ([System.Drawing.Color]::FromArgb(255,239,83,80))

    # Chef Hat
    $g.FillEllipse($white, 90, 15, 45, 45)
    $g.FillEllipse($white, 120, 15, 45, 45)
    $g.DrawArc($pen, 90, 15, 45, 45, 180, 180)
    $g.DrawArc($pen, 120, 15, 45, 45, 180, 180)
    $g.FillRectangle($white, 92, 45, 72, 25)
    $g.DrawRectangle($pen, 92, 45, 72, 25)

    # Head
    $g.FillEllipse($skin, 92, 70, 72, 75)
    $g.DrawEllipse($pen, 92, 70, 72, 75)

    # Apron / Torso
    $g.FillRectangle($apron, 75, 145, 106, 80)
    $g.DrawRectangle($pen, 75, 145, 106, 80)

    $pen.Dispose(); $white.Dispose(); $skin.Dispose(); $apron.Dispose()
}

# farmer - farmer in wide straw hat holding wheat stalk
Create-PNG "farmer" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $straw = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,224,130))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $overalls = Get-Brush ([System.Drawing.Color]::FromArgb(255,46,125,50))

    # Straw hat brim
    $g.FillEllipse($straw, 50, 45, 156, 40)
    $g.DrawEllipse($pen, 50, 45, 156, 40)
    # Hat crown
    $g.FillRectangle($straw, 95, 20, 66, 35)
    $g.DrawRectangle($pen, 95, 20, 66, 35)

    # Face
    $g.FillEllipse($skin, 95, 65, 66, 75)
    $g.DrawEllipse($pen, 95, 65, 66, 75)

    # Overalls
    $g.FillRectangle($overalls, 75, 140, 106, 85)
    $g.DrawRectangle($pen, 75, 140, 106, 85)

    $pen.Dispose(); $straw.Dispose(); $skin.Dispose(); $overalls.Dispose()
}

# guard - security guard in uniform cap and badge
Create-PNG "guard" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $cap = Get-Brush ([System.Drawing.Color]::FromArgb(255,38,50,56))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $uniform = Get-Brush ([System.Drawing.Color]::FromArgb(255,55,71,79))
    $badge = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Cap
    $g.FillRectangle($cap, 85, 30, 86, 30)
    $g.DrawRectangle($pen, 85, 30, 86, 30)
    $g.FillEllipse($cap, 75, 52, 106, 18)
    $g.DrawLine($pen, 75, 60, 181, 60)

    # Face
    $g.FillEllipse($skin, 90, 60, 76, 80)
    $g.DrawEllipse($pen, 90, 60, 76, 80)

    # Uniform & Badge
    $g.FillRectangle($uniform, 70, 140, 116, 85)
    $g.DrawRectangle($pen, 70, 140, 116, 85)
    $g.FillEllipse($badge, 95, 155, 18, 22)

    $pen.Dispose(); $cap.Dispose(); $skin.Dispose(); $uniform.Dispose(); $badge.Dispose()
}

# priest - Ethiopian Orthodox priest in black robe holding cross
Create-PNG "priest" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $black = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Priest cap (Koba)
    $g.FillRectangle($black, 95, 25, 66, 40)
    $g.DrawRectangle($pen, 95, 25, 66, 40)

    # Face with beard
    $g.FillEllipse($skin, 95, 60, 66, 75)
    $g.DrawEllipse($pen, 95, 60, 66, 75)
    $beard = Get-Brush ([System.Drawing.Color]::FromArgb(255,238,238,238))
    $g.FillPie($beard, 100, 95, 56, 50, 0, 180)

    # Robe
    $g.FillRectangle($black, 75, 135, 106, 90)
    $g.DrawRectangle($pen, 75, 135, 106, 90)

    # Hand cross
    $g.FillRectangle($gold, 155, 120, 14, 50)
    $g.FillRectangle($gold, 142, 132, 40, 14)

    $pen.Dispose(); $black.Dispose(); $skin.Dispose(); $gold.Dispose(); $beard.Dispose()
}

# sheikh - Islamic Sheikh with white turban and green vest
Create-PNG "sheikh" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,46,125,50))

    # White Turban wrap
    $g.FillEllipse($white, 80, 25, 96, 50)
    $g.DrawEllipse($pen, 80, 25, 96, 50)

    # Face
    $g.FillEllipse($skin, 95, 60, 66, 75)
    $g.DrawEllipse($pen, 95, 60, 66, 75)
    # Neat beard
    $beard = Get-Brush ([System.Drawing.Color]::FromArgb(255,60,60,60))
    $g.FillPie($beard, 100, 95, 56, 50, 0, 180)

    # Vest
    $g.FillRectangle($green, 75, 135, 106, 90)
    $g.DrawRectangle($pen, 75, 135, 106, 90)

    $pen.Dispose(); $white.Dispose(); $skin.Dispose(); $green.Dispose(); $beard.Dispose()
}

# ==========================================
# 6. GREETINGS (11 items)
# ==========================================

# how_are_you - waving hand with friendly smile (male)
Create-PNG "how_are_you" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    $g.FillEllipse($yellow, 45, 65, 126, 126)
    $g.DrawEllipse($pen, 45, 65, 126, 126)
    $g.DrawArc($pen, 80, 130, 56, 35, 0, 180)

    # Waving hand
    $g.FillEllipse($skin, 170, 70, 50, 65)
    $g.DrawEllipse($pen, 170, 70, 50, 65)
    $wPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,152,0)) 5
    $g.DrawArc($wPen, 215, 60, 25, 45, 300, 120)

    $pen.Dispose(); $skin.Dispose(); $yellow.Dispose(); $wPen.Dispose()
}

# how_are_you_f - waving hand with friendly smile (female)
Create-PNG "how_are_you_f" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,244,143,177))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    $g.FillEllipse($pink, 45, 65, 126, 126)
    $g.DrawEllipse($pen, 45, 65, 126, 126)
    $g.DrawArc($pen, 80, 130, 56, 35, 0, 180)

    # Hair flower
    $flower = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88))
    $g.FillEllipse($flower, 45, 55, 25, 25)

    # Waving hand
    $g.FillEllipse($skin, 170, 70, 50, 65)
    $g.DrawEllipse($pen, 170, 70, 50, 65)

    $pen.Dispose(); $pink.Dispose(); $skin.Dispose(); $flower.Dispose()
}

# peace - peace dove / olive branch
Create-PNG "peace" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))

    # Dove body & wings
    $dPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $dPath.AddArc(65, 95, 90, 75, 180, 180)
    $dPath.AddLine(155, 132, 215, 75)
    $dPath.AddLine(215, 75, 165, 155)
    $dPath.AddLine(165, 155, 125, 185)
    $dPath.AddLine(125, 185, 45, 185)
    $dPath.CloseFigure()
    $g.FillPath($white, $dPath)
    $g.DrawPath($pen, $dPath)

    # Olive leaf in beak
    $g.FillEllipse($green, 40, 85, 25, 15)

    $pen.Dispose(); $white.Dispose(); $green.Dispose(); $dPath.Dispose()
}

# take_care - caring protective hands holding a heart
Create-PNG "take_care" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Heart
    $hPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $hPath.AddArc(80, 45, 50, 50, 180, 180)
    $hPath.AddArc(126, 45, 50, 50, 180, 180)
    $hPath.AddLine(176, 70, 128, 145)
    $hPath.AddLine(128, 145, 80, 70)
    $hPath.CloseFigure()
    $g.FillPath($red, $hPath)
    $g.DrawPath($pen, $hPath)

    # Cupped protective hands below
    $g.DrawArc($pen, 50, 115, 156, 95, 0, 180)
    $g.DrawLine($pen, 50, 162, 75, 140)
    $g.DrawLine($pen, 206, 162, 181, 140)

    $pen.Dispose(); $red.Dispose(); $skin.Dispose(); $hPath.Dispose()
}

# excuse_me - polite nodding bow gesture
Create-PNG "excuse_me" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,66,165,245))

    # Leaning polite head
    $g.FillEllipse($skin, 105, 55, 65, 70)
    $g.DrawEllipse($pen, 105, 55, 65, 70)

    # Hand on chest politely
    $g.FillRectangle($blue, 80, 130, 96, 85)
    $g.DrawRectangle($pen, 80, 130, 96, 85)
    $g.FillEllipse($skin, 110, 145, 36, 25)
    $g.DrawEllipse($pen, 110, 145, 36, 25)

    $pen.Dispose(); $skin.Dispose(); $blue.Dispose()
}

# no_problem - OK hand sign
Create-PNG "no_problem" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))

    # Palm & OK circle between index and thumb
    $g.FillEllipse($skin, 65, 95, 85, 95)
    $g.DrawEllipse($pen, 65, 95, 85, 95)

    # Ring hole
    $w = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($w, 90, 120, 30, 30)
    $g.DrawEllipse($pen, 90, 120, 30, 30)

    # 3 upright fingers
    $fPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 10
    $g.DrawLine($fPen, 135, 100, 145, 45)
    $g.DrawLine($fPen, 150, 110, 168, 55)
    $g.DrawLine($fPen, 160, 125, 185, 75)

    $pen.Dispose(); $skin.Dispose(); $w.Dispose(); $fPen.Dispose()
}

# have_a_nice_day - radiant smiling sun
Create-PNG "have_a_nice_day" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))

    # Sun rays
    for ($a=0; $a -lt 360; $a+=45) {
        $rad = $a * [Math]::PI / 180
        $x1 = 128 + (65 * [Math]::Cos($rad))
        $y1 = 128 + (65 * [Math]::Sin($rad))
        $x2 = 128 + (95 * [Math]::Cos($rad))
        $y2 = 128 + (95 * [Math]::Sin($rad))
        $rPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,179,0)) 8
        $g.DrawLine($rPen, $x1, $y1, $x2, $y2)
        $rPen.Dispose()
    }

    $g.FillEllipse($yellow, 68, 68, 120, 120)
    $g.DrawEllipse($pen, 68, 68, 120, 120)

    # Smile & Eyes
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 98, 105, 12, 12)
    $g.FillEllipse($dark, 146, 105, 12, 12)
    $g.DrawArc($pen, 105, 122, 46, 30, 0, 180)

    $pen.Dispose(); $yellow.Dispose(); $gold.Dispose(); $dark.Dispose()
}

# see_you_tomorrow - waving goodbye at calendar page
Create-PNG "see_you_tomorrow" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $cal = Get-Brush ([System.Drawing.Color]::White)
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Calendar base
    $g.FillRectangle($cal, 50, 50, 156, 156)
    $g.DrawRectangle($pen, 50, 50, 156, 156)

    # Header
    $g.FillRectangle($red, 50, 50, 156, 40)
    $g.DrawRectangle($pen, 50, 50, 156, 40)

    # Arrow forward to next day
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,30,136,229)) 12
    $g.DrawLine($aPen, 90, 145, 155, 145)
    $g.DrawLine($aPen, 135, 125, 155, 145)
    $g.DrawLine($aPen, 135, 165, 155, 145)

    $pen.Dispose(); $cal.Dispose(); $red.Dispose(); $aPen.Dispose()
}

# god_bless_you - ray of heavenly light with blessings
Create-PNG "god_bless_you" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $light = Get-Brush ([System.Drawing.Color]::FromArgb(180,255,249,196))

    # Light beams triangle
    $g.FillPolygon($light, @([System.Drawing.Point]::new(128, 30), [System.Drawing.Point]::new(50, 220), [System.Drawing.Point]::new(206, 220)))

    # Cross / Star of blessing
    $g.FillRectangle($gold, 121, 55, 14, 55)
    $g.FillRectangle($gold, 103, 72, 50, 14)
    $g.DrawRectangle($pen, 121, 55, 14, 55)
    $g.DrawRectangle($pen, 103, 72, 50, 14)

    $pen.Dispose(); $gold.Dispose(); $light.Dispose()
}

# praise_god - prayer hands lifted with golden halo
Create-PNG "praise_god" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,204,128))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Golden halo
    $g.DrawEllipse($pen, 68, 35, 120, 120)
    $g.FillEllipse($gold, 73, 40, 110, 110)

    # Prayer hands together
    $pPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pPath.AddLine(100, 215, 128, 90)
    $pPath.AddLine(128, 90, 156, 215)
    $pPath.CloseFigure()
    $g.FillPath($skin, $pPath)
    $g.DrawPath($pen, $pPath)
    $g.DrawLine($pen, 128, 90, 128, 215)

    $pen.Dispose(); $skin.Dispose(); $gold.Dispose(); $pPath.Dispose()
}

# happy_holiday - festive Ethiopian holiday candle / celebratory ribbon
Create-PNG "happy_holiday" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $flame = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,87,34))
    $ribbon = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))

    # Holiday candle (Tuaf)
    $g.FillRectangle($yellow, 110, 95, 36, 120)
    $g.DrawRectangle($pen, 110, 95, 36, 120)

    # Flame
    $g.FillEllipse($flame, 118, 45, 20, 45)
    $g.DrawEllipse($pen, 118, 45, 20, 45)

    # Holiday celebration sparkles
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255,233,30,99))
    $g.FillEllipse($star, 65, 80, 20, 20)
    $g.FillEllipse($star, 175, 80, 20, 20)

    $pen.Dispose(); $yellow.Dispose(); $flame.Dispose(); $ribbon.Dispose(); $star.Dispose()
}

# ==========================================
# 7. PLACES (11 items)
# ==========================================

# garden - colorful flower garden with picket fence
Create-PNG "garden" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))
    $fence = Get-Brush ([System.Drawing.Color]::White)
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Green bushes
    $g.FillEllipse($green, 45, 85, 75, 75)
    $g.FillEllipse($green, 136, 85, 75, 75)
    $g.FillEllipse($green, 90, 70, 75, 75)

    # Flowers
    $g.FillEllipse($red, 70, 95, 24, 24)
    $g.FillEllipse($yellow, 160, 95, 24, 24)

    # White picket fence
    for ($i=0; $i -lt 5; $i++) {
        $x = 55 + ($i * 32)
        $g.FillRectangle($fence, $x, 145, 20, 70)
        $g.DrawRectangle($pen, $x, 145, 20, 70)
    }
    $g.FillRectangle($fence, 45, 165, 166, 14)
    $g.DrawRectangle($pen, 45, 165, 166, 14)

    $pen.Dispose(); $green.Dispose(); $fence.Dispose(); $red.Dispose(); $yellow.Dispose()
}

# stadium - sports stadium with field and seating arena
Create-PNG "stadium" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $arena = Get-Brush ([System.Drawing.Color]::FromArgb(255,207,216,220))
    $pitch = Get-Brush ([System.Drawing.Color]::FromArgb(255,76,175,80))

    # Outer arena oval
    $g.FillEllipse($arena, 35, 55, 186, 146)
    $g.DrawEllipse($pen, 35, 55, 186, 146)

    # Field pitch inside
    $g.FillEllipse($pitch, 65, 80, 126, 96)
    $g.DrawEllipse($pen, 65, 80, 126, 96)

    # Center circle
    $wPen = Get-Pen ([System.Drawing.Color]::White) 5
    $g.DrawEllipse($wPen, 110, 110, 36, 36)
    $g.DrawLine($wPen, 128, 80, 128, 176)

    $pen.Dispose(); $arena.Dispose(); $pitch.Dispose(); $wPen.Dispose()
}

# airport - airplane flying above runway tower
Create-PNG "airport" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $plane = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $tower = Get-Brush ([System.Drawing.Color]::FromArgb(255,120,144,156))

    # Airplane flying
    $pPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pPath.AddLine(128, 40, 145, 75)
    $pPath.AddLine(145, 75, 205, 95)
    $pPath.AddLine(205, 95, 145, 105)
    $pPath.AddLine(145, 105, 140, 140)
    $pPath.AddLine(140, 140, 160, 155)
    $pPath.AddLine(160, 155, 128, 148)
    $pPath.AddLine(128, 148, 96, 155)
    $pPath.AddLine(96, 155, 116, 140)
    $pPath.AddLine(116, 140, 111, 105)
    $pPath.AddLine(111, 105, 51, 95)
    $pPath.AddLine(51, 95, 111, 75)
    $pPath.CloseFigure()
    $g.FillPath($plane, $pPath)
    $g.DrawPath($pen, $pPath)

    # Runway tarmac
    $tarmac = Get-Brush ([System.Drawing.Color]::FromArgb(255,69,90,100))
    $g.FillRectangle($tarmac, 45, 185, 166, 35)
    $g.DrawRectangle($pen, 45, 185, 166, 35)
    $wPen = Get-Pen ([System.Drawing.Color]::White) 4
    $g.DrawLine($wPen, 65, 202, 105, 202)
    $g.DrawLine($wPen, 145, 202, 185, 202)

    $pen.Dispose(); $plane.Dispose(); $tower.Dispose(); $tarmac.Dispose(); $pPath.Dispose(); $wPen.Dispose()
}

# cinema - movie screen with popcorn box
Create-PNG "cinema" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $screen = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,150,243))
    $corn = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88))
    $cup = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))

    # Movie screen
    $g.FillRectangle($screen, 40, 45, 176, 100)
    $g.DrawRectangle($pen, 40, 45, 176, 100)

    # Popcorn tub
    $g.FillPolygon($cup, @([System.Drawing.Point]::new(100, 155), [System.Drawing.Point]::new(156, 155), [System.Drawing.Point]::new(146, 215), [System.Drawing.Point]::new(110, 215)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(100, 155), [System.Drawing.Point]::new(156, 155), [System.Drawing.Point]::new(146, 215), [System.Drawing.Point]::new(110, 215)))

    # Popcorn puffs
    $g.FillEllipse($corn, 100, 138, 22, 22)
    $g.FillEllipse($corn, 118, 132, 22, 22)
    $g.FillEllipse($corn, 136, 138, 22, 22)

    $pen.Dispose(); $screen.Dispose(); $corn.Dispose(); $cup.Dispose()
}

# bank - classic bank building with columns and dollar/currency symbol
Create-PNG "bank" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $stone = Get-Brush ([System.Drawing.Color]::FromArgb(255,238,238,238))
    $roof = Get-Brush ([System.Drawing.Color]::FromArgb(255,46,125,50))

    # Triangular pediment
    $g.FillPolygon($roof, @([System.Drawing.Point]::new(128, 40), [System.Drawing.Point]::new(35, 95), [System.Drawing.Point]::new(221, 95)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(128, 40), [System.Drawing.Point]::new(35, 95), [System.Drawing.Point]::new(221, 95)))

    # 3 Columns
    for ($i=0; $i -lt 3; $i++) {
        $x = 55 + ($i * 60)
        $g.FillRectangle($stone, $x, 95, 26, 100)
        $g.DrawRectangle($pen, $x, 95, 26, 100)
    }

    # Base steps
    $g.FillRectangle($roof, 30, 195, 196, 25)
    $g.DrawRectangle($pen, 30, 195, 196, 25)

    $pen.Dispose(); $stone.Dispose(); $roof.Dispose()
}

# post_office - postal envelope with postage stamp and mailbox
Create-PNG "post_office" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $env = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,248,225))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,211,47,47))

    # Envelope
    $g.FillRectangle($env, 40, 75, 176, 115)
    $g.DrawRectangle($pen, 40, 75, 176, 115)

    # Flap lines
    $g.DrawLine($pen, 40, 75, 128, 140)
    $g.DrawLine($pen, 216, 75, 128, 140)

    # Stamp
    $g.FillRectangle($red, 175, 85, 30, 35)
    $g.DrawRectangle($pen, 175, 85, 30, 35)

    $pen.Dispose(); $env.Dispose(); $red.Dispose()
}

# swimming_pool - pool with water waves and diving board
Create-PNG "swimming_pool" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))
    $tile = Get-Brush ([System.Drawing.Color]::FromArgb(255,224,247,250))
    $board = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))

    # Pool rim
    $g.FillRectangle($tile, 40, 95, 176, 120)
    $g.DrawRectangle($pen, 40, 95, 176, 120)

    # Blue water
    $g.FillRectangle($water, 50, 105, 156, 100)

    # Diving board
    $g.FillRectangle($board, 25, 65, 85, 18)
    $g.DrawRectangle($pen, 25, 65, 85, 18)
    $g.DrawLine($pen, 35, 83, 35, 130)

    # Water wave ripples
    $wPen = Get-Pen ([System.Drawing.Color]::White) 5
    $g.DrawArc($wPen, 70, 135, 45, 20, 0, 180)
    $g.DrawArc($wPen, 135, 145, 45, 20, 0, 180)

    $pen.Dispose(); $water.Dispose(); $tile.Dispose(); $board.Dispose(); $wPen.Dispose()
}

# zoo - zoo entrance gates with giraffe and lion silhouette
Create-PNG "zoo" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))

    # Archway
    $g.FillRectangle($wood, 45, 60, 26, 155)
    $g.DrawRectangle($pen, 45, 60, 26, 155)
    $g.FillRectangle($wood, 185, 60, 26, 155)
    $g.DrawRectangle($pen, 185, 60, 26, 155)

    # Sign Banner
    $g.FillRectangle($yellow, 40, 45, 176, 40)
    $g.DrawRectangle($pen, 40, 45, 176, 40)

    # Animal paw prints inside
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($dark, 115, 125, 26, 20)
    $g.FillEllipse($dark, 105, 110, 10, 10)
    $g.FillEllipse($dark, 122, 105, 10, 10)
    $g.FillEllipse($dark, 140, 110, 10, 10)

    $pen.Dispose(); $wood.Dispose(); $yellow.Dispose(); $dark.Dispose()
}

# village - traditional Ethiopian tukul / circular thatched house with trees
Create-PNG "village" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $mud = Get-Brush ([System.Drawing.Color]::FromArgb(255,215,204,200))
    $thatch = Get-Brush ([System.Drawing.Color]::FromArgb(255,141,110,99))
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255,62,39,35))

    # Cone thatch roof
    $g.FillPolygon($thatch, @([System.Drawing.Point]::new(128, 35), [System.Drawing.Point]::new(50, 120), [System.Drawing.Point]::new(206, 120)))
    $g.DrawPolygon($pen, @([System.Drawing.Point]::new(128, 35), [System.Drawing.Point]::new(50, 120), [System.Drawing.Point]::new(206, 120)))

    # Circular mud wall
    $g.FillRectangle($mud, 65, 120, 126, 95)
    $g.DrawRectangle($pen, 65, 120, 126, 95)

    # Wooden door
    $g.FillRectangle($door, 110, 150, 36, 65)
    $g.DrawRectangle($pen, 110, 150, 36, 65)

    $pen.Dispose(); $mud.Dispose(); $thatch.Dispose(); $door.Dispose()
}

# city - modern urban skyline with tall buildings
Create-PNG "city" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $b1 = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $b2 = Get-Brush ([System.Drawing.Color]::FromArgb(255,92,107,115))
    $b3 = Get-Brush ([System.Drawing.Color]::FromArgb(255,142,36,170))
    $win = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88))

    # Tall Center Tower
    $g.FillRectangle($b1, 95, 45, 66, 175)
    $g.DrawRectangle($pen, 95, 45, 66, 175)

    # Left Building
    $g.FillRectangle($b2, 45, 95, 50, 125)
    $g.DrawRectangle($pen, 45, 95, 50, 125)

    # Right Building
    $g.FillRectangle($b3, 161, 80, 50, 140)
    $g.DrawRectangle($pen, 161, 80, 50, 140)

    # Windows on Center
    for ($y=65; $y -le 185; $y+=30) {
        $g.FillRectangle($win, 110, $y, 14, 16)
        $g.FillRectangle($win, 132, $y, 14, 16)
    }

    $pen.Dispose(); $b1.Dispose(); $b2.Dispose(); $b3.Dispose(); $win.Dispose()
}

# bridge - stone arch bridge over flowing water
Create-PNG "bridge" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $stone = Get-Brush ([System.Drawing.Color]::FromArgb(255,158,158,158))
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))

    # Water below
    $g.FillRectangle($water, 35, 175, 186, 45)

    # Bridge structure
    $bPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $bPath.AddLine(35, 110, 221, 110)
    $bPath.AddLine(221, 175, 180, 175)
    $bPath.AddArc(76, 125, 104, 100, 0, -180)
    $bPath.AddLine(76, 175, 35, 175)
    $bPath.CloseFigure()
    $g.FillPath($stone, $bPath)
    $g.DrawPath($pen, $bPath)

    # Bridge railing
    $g.DrawLine($pen, 35, 95, 221, 95)
    for ($x=55; $x -le 205; $x+=30) {
        $g.DrawLine($pen, $x, 95, $x, 110)
    }

    $pen.Dispose(); $stone.Dispose(); $water.Dispose(); $bPath.Dispose()
}

Write-Output "Batch 2 complete (33 symbols generated)!"

