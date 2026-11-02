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

# ==================================================
# 1. PLACES (8 items)
# ==================================================

# pharmacy (መድኃኒት ቤት) - Building with prominent green cross
Create-PNG "pharmacy" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 242, 246))
    $roof = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 125, 50))
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80))
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(255, 179, 229, 252))
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255, 100, 181, 246))

    # Building base
    $g.FillRectangle($wall, 40, 95, 176, 130)
    $g.DrawRectangle($pen, 40, 95, 176, 130)

    # Roof banner
    $g.FillRectangle($roof, 30, 65, 196, 35)
    $g.DrawRectangle($pen, 30, 65, 196, 35)

    # Door
    $g.FillRectangle($door, 103, 145, 50, 80)
    $g.DrawRectangle($pen, 103, 145, 50, 80)

    # Windows
    $g.FillRectangle($glass, 52, 145, 40, 45)
    $g.DrawRectangle($pen, 52, 145, 40, 45)
    $g.FillRectangle($glass, 164, 145, 40, 45)
    $g.DrawRectangle($pen, 164, 145, 40, 45)

    # Green Medical Cross in center
    $crossPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 27, 94, 32)) 4
    $g.FillRectangle($green, 116, 102, 24, 38)
    $g.FillRectangle($green, 109, 109, 38, 24)
    $g.DrawRectangle($crossPen, 116, 102, 24, 38)
    $g.DrawRectangle($crossPen, 109, 109, 38, 24)

    $pen.Dispose(); $wall.Dispose(); $roof.Dispose(); $green.Dispose(); $glass.Dispose(); $door.Dispose(); $crossPen.Dispose()
}

# park (መናፈሻ) - Big leafy park tree with bench
Create-PNG "park" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $trunk = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $leaves1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80))
    $leaves2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 102, 187, 106))
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 136, 127))
    $ground = Get-Brush ([System.Drawing.Color]::FromArgb(255, 139, 195, 74))

    # Ground curve
    $g.FillEllipse($ground, 15, 205, 226, 45)
    $g.DrawArc($pen, 15, 205, 226, 45, 180, 180)

    # Tree trunk
    $g.FillRectangle($trunk, 80, 110, 36, 100)
    $g.DrawRectangle($pen, 80, 110, 36, 100)

    # Tree foliage
    $g.FillEllipse($leaves1, 35, 40, 85, 85)
    $g.FillEllipse($leaves1, 80, 25, 95, 95)
    $g.FillEllipse($leaves2, 50, 45, 90, 80)
    $g.DrawEllipse($pen, 35, 40, 85, 85)
    $g.DrawEllipse($pen, 80, 25, 95, 95)

    # Park Bench
    $bPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 6
    $g.FillRectangle($wood, 140, 170, 75, 14)
    $g.DrawRectangle($bPen, 140, 170, 75, 14)
    $g.FillRectangle($wood, 140, 150, 75, 14)
    $g.DrawRectangle($bPen, 140, 150, 75, 14)
    $g.DrawLine($bPen, 145, 184, 145, 215)
    $g.DrawLine($bPen, 210, 184, 210, 215)

    $pen.Dispose(); $trunk.Dispose(); $leaves1.Dispose(); $leaves2.Dispose(); $wood.Dispose(); $ground.Dispose(); $bPen.Dispose()
}

# shop (ሱቅ) - Store with red/white striped awning
Create-PNG "shop" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 248, 225))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))
    $white = Get-Brush ([System.Drawing.Color]::White)
    $window = Get-Brush ([System.Drawing.Color]::FromArgb(255, 179, 229, 252))
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))

    # Building base
    $g.FillRectangle($wall, 40, 95, 176, 130)
    $g.DrawRectangle($pen, 40, 95, 176, 130)

    # Awning stripes
    for ($i = 0; $i -lt 6; $i++) {
        $b = if ($i % 2 -eq 0) { $red } else { $white }
        $g.FillRectangle($b, 34 + ($i * 31), 60, 31, 40)
    }
    $g.DrawRectangle($pen, 34, 60, 186, 40)

    # Window
    $g.FillRectangle($window, 52, 125, 65, 70)
    $g.DrawRectangle($pen, 52, 125, 65, 70)

    # Door
    $g.FillRectangle($door, 135, 125, 65, 100)
    $g.DrawRectangle($pen, 135, 125, 65, 100)

    $pen.Dispose(); $wall.Dispose(); $red.Dispose(); $white.Dispose(); $window.Dispose(); $door.Dispose()
}

# restaurant (ምግብ ቤት) - Covered platter (cloche) with fork and spoon
Create-PNG "restaurant" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $silver = Get-Brush ([System.Drawing.Color]::FromArgb(255, 207, 216, 220))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0))
    $plate = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 245, 245))

    # Plate/Tray
    $g.FillEllipse($plate, 35, 165, 186, 45)
    $g.DrawEllipse($pen, 35, 165, 186, 45)

    # Cloche dome
    $g.FillPie($silver, 55, 70, 146, 140, 180, 180)
    $g.DrawArc($pen, 55, 70, 146, 140, 180, 180)
    $g.DrawLine($pen, 55, 140, 201, 140)

    # Handle on top
    $g.FillEllipse($gold, 116, 56, 24, 24)
    $g.DrawEllipse($pen, 116, 56, 24, 24)

    # Steam lines
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 152, 0)) 5
    $g.DrawArc($sPen, 95, 25, 20, 25, 90, 180)
    $g.DrawArc($sPen, 140, 25, 20, 25, 270, 180)

    $pen.Dispose(); $silver.Dispose(); $gold.Dispose(); $plate.Dispose(); $sPen.Dispose()
}

# room (ክፍል) - Cozy bedroom with bed, lamp, and window
Create-PNG "room" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255, 243, 229, 245))
    $bed = Get-Brush ([System.Drawing.Color]::FromArgb(255, 142, 36, 170))
    $pillow = Get-Brush ([System.Drawing.Color]::White)
    $lamp = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 193, 7))
    $table = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Wall background panel
    $g.FillRectangle($wall, 35, 45, 186, 175)
    $g.DrawRectangle($pen, 35, 45, 186, 175)

    # Picture frame on wall
    $pBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 129, 199, 132))
    $g.FillRectangle($pBrush, 60, 65, 50, 40)
    $g.DrawRectangle($pen, 60, 65, 50, 40)

    # Lamp
    $g.FillPolygon($lamp, @(
            [System.Drawing.Point]::new(175, 80),
            [System.Drawing.Point]::new(195, 80),
            [System.Drawing.Point]::new(205, 110),
            [System.Drawing.Point]::new(165, 110)
        ))
    $g.DrawPolygon($pen, @(
            [System.Drawing.Point]::new(175, 80),
            [System.Drawing.Point]::new(195, 80),
            [System.Drawing.Point]::new(205, 110),
            [System.Drawing.Point]::new(165, 110)
        ))
    $g.FillRectangle($table, 170, 110, 30, 45)
    $g.DrawRectangle($pen, 170, 110, 30, 45)

    # Bed
    $g.FillRectangle($bed, 45, 145, 120, 60)
    $g.DrawRectangle($pen, 45, 145, 120, 60)
    # Pillow
    $g.FillRectangle($pillow, 50, 130, 35, 20)
    $g.DrawRectangle($pen, 50, 130, 35, 20)

    $pen.Dispose(); $wall.Dispose(); $bed.Dispose(); $pillow.Dispose(); $lamp.Dispose(); $table.Dispose(); $pBrush.Dispose()
}

# kitchen (ማብሰያ ቤት) - Stove with burner, pot, and frying pan
Create-PNG "kitchen" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $stove = Get-Brush ([System.Drawing.Color]::FromArgb(255, 236, 239, 241))
    $pot = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(255, 69, 90, 100))

    # Stove Body
    $g.FillRectangle($stove, 45, 100, 166, 125)
    $g.DrawRectangle($pen, 45, 100, 166, 125)

    # Oven window
    $g.FillRectangle($glass, 65, 135, 126, 75)
    $g.DrawRectangle($pen, 65, 135, 126, 75)

    # Pot on top
    $g.FillRectangle($pot, 85, 55, 86, 45)
    $g.DrawRectangle($pen, 85, 55, 86, 45)
    # Lid
    $g.FillRectangle($pot, 78, 48, 100, 12)
    $g.DrawRectangle($pen, 78, 48, 100, 12)
    $g.DrawLine($pen, 70, 75, 85, 75)
    $g.DrawLine($pen, 171, 75, 186, 75)

    # Steam
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 3, 169, 244)) 5
    $g.DrawArc($sPen, 105, 20, 16, 20, 90, 180)
    $g.DrawArc($sPen, 130, 20, 16, 20, 270, 180)

    $pen.Dispose(); $stove.Dispose(); $pot.Dispose(); $glass.Dispose(); $sPen.Dispose()
}

# bus_stop (አውቶቡስ ማቆሚያ) - Bus stop sign with bus pole and shelter bench
Create-PNG "bus_stop" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229))
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 253, 216, 53))
    $pole = Get-Brush ([System.Drawing.Color]::FromArgb(255, 120, 144, 156))

    # Pole
    $g.FillRectangle($pole, 70, 70, 16, 155)
    $g.DrawRectangle($pen, 70, 70, 16, 155)

    # Sign circle
    $g.FillEllipse($blue, 38, 30, 80, 80)
    $g.DrawEllipse($pen, 38, 30, 80, 80)

    # Mini bus icon inside sign
    $g.FillRectangle($yellow, 54, 52, 48, 32)
    $g.DrawRectangle($pen, 54, 52, 48, 32)

    # Shelter canopy and bench
    $roof = Get-Brush ([System.Drawing.Color]::FromArgb(255, 77, 182, 172))
    $g.FillRectangle($roof, 115, 85, 105, 16)
    $g.DrawRectangle($pen, 115, 85, 105, 16)
    $g.DrawLine($pen, 125, 101, 125, 220)
    $g.DrawLine($pen, 210, 101, 210, 220)

    # Bench
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 136, 127))
    $g.FillRectangle($wood, 130, 165, 75, 15)
    $g.DrawRectangle($pen, 130, 165, 75, 15)

    $pen.Dispose(); $blue.Dispose(); $yellow.Dispose(); $pole.Dispose(); $roof.Dispose(); $wood.Dispose()
}

# library (ቤተ መጻሕፍት) - Bookshelf stacked with vibrant books
Create-PNG "library" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))

    # Bookshelf outline
    $g.FillRectangle($wood, 40, 45, 176, 175)
    $g.DrawRectangle($pen, 40, 45, 176, 175)

    # Shelf shelves
    $g.DrawLine($pen, 40, 130, 216, 130)

    # Row 1 books
    $colors1 = @(
        [System.Drawing.Color]::FromArgb(255, 229, 57, 53),
        [System.Drawing.Color]::FromArgb(255, 30, 136, 229),
        [System.Drawing.Color]::FromArgb(255, 67, 160, 71),
        [System.Drawing.Color]::FromArgb(255, 251, 140, 0)
    )
    for ($i = 0; $i -lt 4; $i++) {
        $b = Get-Brush $colors1[$i]
        $g.FillRectangle($b, 55 + ($i * 38), 60, 32, 70)
        $g.DrawRectangle($pen, 55 + ($i * 38), 60, 32, 70)
        $b.Dispose()
    }

    # Row 2 books
    $colors2 = @(
        [System.Drawing.Color]::FromArgb(255, 142, 36, 170),
        [System.Drawing.Color]::FromArgb(255, 0, 172, 193),
        [System.Drawing.Color]::FromArgb(255, 253, 216, 53),
        [System.Drawing.Color]::FromArgb(255, 233, 30, 99)
    )
    for ($i = 0; $i -lt 4; $i++) {
        $b = Get-Brush $colors2[$i]
        $g.FillRectangle($b, 55 + ($i * 38), 145, 32, 70)
        $g.DrawRectangle($pen, 55 + ($i * 38), 145, 32, 70)
        $b.Dispose()
    }

    $pen.Dispose(); $wood.Dispose()
}

# ==================================================
# 2. ACTIONS (8 items)
# ==================================================

# jump (መዝለል) - Child jumping in air with curved ground bounce lines
Create-PNG "jump" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255, 230, 81, 0))

    # Head
    $g.FillEllipse($skin, 106, 28, 44, 44)
    $g.DrawEllipse($pen, 106, 28, 44, 44)

    # Body
    $g.FillRectangle($shirt, 100, 74, 56, 60)
    $g.DrawRectangle($pen, 100, 74, 56, 60)

    # Arms raised high celebrating
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $g.DrawLine($aPen, 100, 85, 60, 50)
    $g.DrawLine($aPen, 156, 85, 196, 50)

    # Legs tucked / jumping
    $g.DrawLine($aPen, 112, 134, 85, 175)
    $g.DrawLine($aPen, 85, 175, 105, 190)
    $g.DrawLine($aPen, 144, 134, 171, 175)
    $g.DrawLine($aPen, 171, 175, 151, 190)

    # Bounce wind lines under feet
    $wPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 152, 0)) 6
    $g.DrawArc($wPen, 70, 205, 116, 30, 20, 140)
    $g.DrawArc($wPen, 90, 220, 76, 20, 20, 140)

    $pen.Dispose(); $skin.Dispose(); $shirt.Dispose(); $aPen.Dispose(); $wPen.Dispose()
}

# sit (መቀመጥ) - Person sitting upright on chair
Create-PNG "sit" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 150, 243))
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Chair back & seat
    $cPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 121, 85, 72)) 12
    $g.DrawLine($cPen, 75, 90, 75, 210)
    $g.DrawLine($cPen, 75, 165, 145, 165)
    $g.DrawLine($cPen, 145, 165, 145, 210)

    # Head
    $g.FillEllipse($skin, 100, 35, 42, 42)
    $g.DrawEllipse($pen, 100, 35, 42, 42)

    # Torso
    $g.FillRectangle($blue, 96, 79, 42, 65)
    $g.DrawRectangle($pen, 96, 79, 42, 65)

    # Thighs sitting horizontal
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 10
    $g.DrawLine($legPen, 115, 144, 165, 144)
    # Shins vertical down
    $g.DrawLine($legPen, 165, 144, 165, 205)

    $pen.Dispose(); $skin.Dispose(); $blue.Dispose(); $wood.Dispose(); $cPen.Dispose(); $legPen.Dispose()
}

# stand (መቆም) - Figure standing tall and straight
Create-PNG "stand" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $green = Get-Brush ([System.Drawing.Color]::FromArgb(255, 67, 160, 71))

    # Head
    $g.FillEllipse($skin, 106, 25, 44, 44)
    $g.DrawEllipse($pen, 106, 25, 44, 44)

    # Torso
    $g.FillRectangle($green, 98, 72, 60, 72)
    $g.DrawRectangle($pen, 98, 72, 60, 72)

    # Arms straight at sides
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $g.DrawLine($aPen, 98, 78, 80, 140)
    $g.DrawLine($aPen, 158, 78, 176, 140)

    # Legs straight down
    $lPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 10
    $g.DrawLine($lPen, 112, 144, 112, 225)
    $g.DrawLine($lPen, 144, 144, 144, 225)

    # Ground line
    $g.DrawLine($pen, 70, 230, 186, 230)

    $pen.Dispose(); $skin.Dispose(); $green.Dispose(); $aPen.Dispose(); $lPen.Dispose()
}

# sing (መዘመር) - Singing face with open mouth and musical notes
Create-PNG "sing" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 213, 79))
    $mouth = Get-Brush ([System.Drawing.Color]::FromArgb(255, 216, 27, 96))

    # Head circle
    $g.FillEllipse($face, 40, 50, 130, 130)
    $g.DrawEllipse($pen, 40, 50, 130, 130)

    # Eyes closed happy singing curves
    $ePen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 6
    $g.DrawArc($ePen, 65, 85, 26, 20, 180, 180)
    $g.DrawArc($ePen, 105, 85, 26, 20, 180, 180)

    # Open singing mouth 'O'
    $g.FillEllipse($mouth, 85, 120, 36, 45)
    $g.DrawEllipse($pen, 85, 120, 36, 45)

    # Music notes floating
    $noteBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 156, 39, 176))
    $nPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 156, 39, 176)) 6
    # Note 1
    $g.FillEllipse($noteBrush, 175, 75, 20, 16)
    $g.DrawLine($nPen, 193, 80, 193, 35)
    $g.DrawLine($nPen, 193, 35, 215, 45)

    # Note 2
    $g.FillEllipse($noteBrush, 185, 145, 18, 14)
    $g.DrawLine($nPen, 201, 150, 201, 115)

    $pen.Dispose(); $face.Dispose(); $mouth.Dispose(); $ePen.Dispose(); $noteBrush.Dispose(); $nPen.Dispose()
}

# dance (መደነስ) - Lively dancing figure with bent limbs and rhythm lines
Create-PNG "dance" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99))

    # Head
    $g.FillEllipse($skin, 106, 25, 44, 44)
    $g.DrawEllipse($pen, 106, 25, 44, 44)

    # Body
    $g.FillRectangle($pink, 100, 72, 56, 65)
    $g.DrawRectangle($pen, 100, 72, 56, 65)

    # Arms dynamic dance angles
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $g.DrawLine($aPen, 100, 80, 65, 60)
    $g.DrawLine($aPen, 65, 60, 55, 100)
    $g.DrawLine($aPen, 156, 80, 195, 100)
    $g.DrawLine($aPen, 195, 100, 205, 60)

    # Legs kicking
    $g.DrawLine($aPen, 115, 137, 85, 180)
    $g.DrawLine($aPen, 85, 180, 65, 215)
    $g.DrawLine($aPen, 142, 137, 175, 175)
    $g.DrawLine($aPen, 175, 175, 190, 215)

    # Dance sparkles
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 193, 7))
    $g.FillEllipse($star, 40, 35, 14, 14)
    $g.FillEllipse($star, 215, 120, 14, 14)

    $pen.Dispose(); $skin.Dispose(); $pink.Dispose(); $aPen.Dispose(); $star.Dispose()
}

# cook (ማብሰል) - Chef hat and frying pan with spatula
Create-PNG "cook" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $pan = Get-Brush ([System.Drawing.Color]::FromArgb(255, 55, 71, 79))
    $food = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 112, 67))

    # Chef Hat
    $g.FillEllipse($white, 80, 25, 50, 50)
    $g.FillEllipse($white, 120, 25, 50, 50)
    $g.FillEllipse($white, 100, 15, 56, 56)
    $g.DrawArc($pen, 80, 25, 50, 50, 150, 180)
    $g.DrawArc($pen, 100, 15, 56, 56, 180, 180)
    $g.DrawArc($pen, 120, 25, 50, 50, 210, 180)
    $g.FillRectangle($white, 85, 60, 86, 25)
    $g.DrawRectangle($pen, 85, 60, 86, 25)

    # Pan
    $g.FillEllipse($pan, 45, 130, 110, 65)
    $g.DrawEllipse($pen, 45, 130, 110, 65)
    # Food inside pan
    $g.FillEllipse($food, 65, 142, 70, 40)

    # Pan handle
    $hPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 12
    $g.DrawLine($hPen, 155, 162, 215, 175)

    # Spatula
    $sPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 144, 164, 174)) 8
    $g.DrawLine($sPen, 140, 110, 100, 155)

    $pen.Dispose(); $white.Dispose(); $pan.Dispose(); $food.Dispose(); $hPen.Dispose(); $sPen.Dispose()
}

# clean (ማጽዳት) - Spray bottle and sparkles
Create-PNG "clean" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $cyan = Get-Brush ([System.Drawing.Color]::FromArgb(255, 0, 188, 212))
    $white = Get-Brush ([System.Drawing.Color]::White)
    $trigger = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 167, 38))

    # Bottle body
    $g.FillRectangle($cyan, 75, 105, 75, 115)
    $g.DrawRectangle($pen, 75, 105, 75, 115)

    # Bottle neck
    $g.FillRectangle($white, 97, 75, 30, 30)
    $g.DrawRectangle($pen, 97, 75, 30, 30)

    # Spray head
    $g.FillRectangle($trigger, 70, 55, 65, 22)
    $g.DrawRectangle($pen, 70, 55, 65, 22)
    # Nozzle tip
    $g.DrawLine($pen, 70, 66, 50, 66)

    # Spray droplet sparkles
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 215, 0))
    $g.FillEllipse($star, 170, 55, 24, 24)
    $g.FillEllipse($star, 205, 85, 18, 18)
    $g.FillEllipse($star, 180, 120, 20, 20)

    $pen.Dispose(); $cyan.Dispose(); $white.Dispose(); $trigger.Dispose(); $star.Dispose()
}

# wait_action (መጠበቅ) - Raised hand gesturing 'wait' with clock
Create-PNG "wait_action" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $clock = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 249, 196))

    # Clock in background
    $g.FillEllipse($clock, 110, 40, 100, 100)
    $g.DrawEllipse($pen, 110, 40, 100, 100)
    $cPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 6
    $g.DrawLine($cPen, 160, 90, 160, 60)
    $g.DrawLine($cPen, 160, 90, 185, 90)

    # Raised hand in front
    $g.FillEllipse($skin, 55, 110, 80, 95)
    $g.DrawEllipse($pen, 55, 110, 80, 95)
    # Fingers
    $fPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 10
    $g.DrawLine($fPen, 65, 120, 65, 75)
    $g.DrawLine($fPen, 85, 115, 85, 65)
    $g.DrawLine($fPen, 105, 115, 105, 70)
    $g.DrawLine($fPen, 125, 125, 125, 85)

    $pen.Dispose(); $skin.Dispose(); $clock.Dispose(); $cPen.Dispose(); $fPen.Dispose()
}

# ==================================================
# 3. BODY & HEALTH (7 items)
# ==================================================

# nose (አፍንጫ) - Clear nose illustration
Create-PNG "nose" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $shadow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 180, 105))

    # Nose bridge and bulb
    $nosePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $nosePath.AddLine(128, 40, 110, 155)
    $nosePath.AddArc(80, 140, 96, 65, 0, 180)
    $nosePath.CloseFigure()
    $g.FillPath($skin, $nosePath)
    $g.DrawPath($pen, $nosePath)

    # Nostrils
    $nBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 100, 50, 30))
    $g.FillEllipse($nBrush, 96, 175, 18, 12)
    $g.FillEllipse($nBrush, 142, 175, 18, 12)

    # Highlight curve
    $hPen = Get-Pen ([System.Drawing.Color]::White) 5
    $g.DrawArc($hPen, 112, 145, 32, 35, 180, 90)

    $pen.Dispose(); $skin.Dispose(); $shadow.Dispose(); $nosePath.Dispose(); $nBrush.Dispose(); $hPen.Dispose()
}

# hair (ፀጉር) - Full stylish head of hair
Create-PNG "hair" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $hairBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 48, 34, 26))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))

    # Face silhouette below hair
    $g.FillEllipse($skin, 68, 85, 120, 130)
    $g.DrawEllipse($pen, 68, 85, 120, 130)

    # Hair volume around and over head
    $hairPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $hairPath.AddArc(45, 35, 166, 140, 180, 180)
    $hairPath.AddLine(211, 105, 195, 165)
    $hairPath.AddLine(195, 165, 165, 110)
    $hairPath.AddLine(165, 110, 91, 110)
    $hairPath.AddLine(91, 110, 61, 165)
    $hairPath.AddLine(61, 165, 45, 105)
    $hairPath.CloseFigure()
    $g.FillPath($hairBrush, $hairPath)
    $g.DrawPath($pen, $hairPath)

    # Hair curl details
    $cPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 90, 65, 50)) 5
    $g.DrawArc($cPen, 85, 55, 40, 30, 0, 180)
    $g.DrawArc($cPen, 135, 55, 40, 30, 0, 180)

    $pen.Dispose(); $hairBrush.Dispose(); $skin.Dispose(); $hairPath.Dispose(); $cPen.Dispose()
}

# arm (ክንድ) - Strong flexing arm with bicep
Create-PNG "arm" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))

    # Flexed arm path
    $armPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $armPath.AddLine(45, 180, 110, 195)
    $armPath.AddLine(110, 195, 185, 120)
    $armPath.AddArc(170, 75, 45, 45, 270, 180)
    $armPath.AddLine(180, 95, 135, 125)
    $armPath.AddArc(90, 105, 55, 40, 180, 180)
    $armPath.AddLine(90, 125, 45, 140)
    $armPath.CloseFigure()
    $g.FillPath($skin, $armPath)
    $g.DrawPath($pen, $armPath)

    # Bicep contour line
    $bPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 216, 67, 21)) 6
    $g.DrawArc($bPen, 105, 118, 35, 25, 180, 160)

    $pen.Dispose(); $skin.Dispose(); $armPath.Dispose(); $bPen.Dispose()
}

# leg (እግር) - Full leg profile with foot
Create-PNG "leg" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))

    $legPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    # Thigh down to knee
    $legPath.AddLine(90, 30, 135, 30)
    $legPath.AddLine(135, 30, 145, 115)
    # Calf down to ankle
    $legPath.AddLine(145, 115, 155, 185)
    # Heel & Foot
    $legPath.AddLine(155, 185, 185, 215)
    $legPath.AddLine(185, 215, 105, 215)
    # Ankle up to front knee
    $legPath.AddLine(105, 215, 115, 175)
    $legPath.AddLine(115, 175, 110, 110)
    $legPath.AddLine(110, 110, 90, 30)
    $legPath.CloseFigure()
    $g.FillPath($skin, $legPath)
    $g.DrawPath($pen, $legPath)

    # Knee cap outline
    $kPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 216, 67, 21)) 5
    $g.DrawArc($kPen, 100, 105, 25, 25, 270, 120)

    $pen.Dispose(); $skin.Dispose(); $legPath.Dispose(); $kPen.Dispose()
}

# finger (ጣት) - Clear pointing index finger
Create-PNG "finger" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $nail = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 243, 224))

    # Fist with pointing finger
    $g.FillEllipse($skin, 40, 115, 95, 90)
    $g.DrawEllipse($pen, 40, 115, 95, 90)

    # Extended pointing finger pointing right
    $fPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $fPath.AddLine(100, 115, 195, 115)
    $fPath.AddArc(180, 115, 35, 35, 270, 180)
    $fPath.AddLine(195, 150, 100, 150)
    $fPath.CloseFigure()
    $g.FillPath($skin, $fPath)
    $g.DrawPath($pen, $fPath)

    # Fingernail
    $g.FillEllipse($nail, 185, 122, 18, 20)
    $g.DrawEllipse($pen, 185, 122, 18, 20)

    # Knuckle creases
    $kPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 216, 67, 21)) 5
    $g.DrawLine($kPen, 140, 122, 140, 142)
    $g.DrawLine($kPen, 168, 122, 168, 142)

    $pen.Dispose(); $skin.Dispose(); $nail.Dispose(); $fPath.Dispose(); $kPen.Dispose()
}

# knee (ጉልበት) - Bent knee joint with highlight indicator
Create-PNG "knee" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    # Bent leg path
    $kneePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $kneePath.AddLine(45, 95, 135, 95)
    $kneePath.AddArc(120, 95, 60, 60, 270, 90)
    $kneePath.AddLine(180, 125, 180, 215)
    $kneePath.AddLine(180, 215, 140, 215)
    $kneePath.AddLine(140, 150, 45, 140)
    $kneePath.CloseFigure()
    $g.FillPath($skin, $kneePath)
    $g.DrawPath($pen, $kneePath)

    # Knee cap circle focus
    $g.FillEllipse($red, 135, 105, 38, 38)
    $g.DrawEllipse($pen, 135, 105, 38, 38)

    # Focus spark arrows
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) 5
    $g.DrawLine($aPen, 195, 105, 215, 95)
    $g.DrawLine($aPen, 195, 140, 215, 150)

    $pen.Dispose(); $skin.Dispose(); $red.Dispose(); $kneePath.Dispose(); $aPen.Dispose()
}

# bandage (ፋሻ) - Adhesive band-aid with cross
Create-PNG "bandage" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $band = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))
    $pad = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 248, 225))
    $cross = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    # Band-aid rotated slightly
    $g.TranslateTransform(128, 128)
    $g.RotateTransform(-30)

    $g.FillRectangle($band, -85, -30, 170, 60)
    $g.DrawRectangle($pen, -85, -30, 170, 60)

    # Center pad
    $g.FillRectangle($pad, -30, -30, 60, 60)
    $g.DrawRectangle($pen, -30, -30, 60, 60)

    # Red cross on pad
    $g.FillRectangle($cross, -8, -20, 16, 40)
    $g.FillRectangle($cross, -20, -8, 40, 16)

    # Air dots on sides
    $dot = Get-Brush ([System.Drawing.Color]::FromArgb(255, 216, 160, 95))
    $g.FillEllipse($dot, -65, -15, 8, 8)
    $g.FillEllipse($dot, -65, 7, 8, 8)
    $g.FillEllipse($dot, 55, -15, 8, 8)
    $g.FillEllipse($dot, 55, 7, 8, 8)

    $g.ResetTransform()

    $pen.Dispose(); $band.Dispose(); $pad.Dispose(); $cross.Dispose(); $dot.Dispose()
}

# ==================================================
# 4. ANIMALS (7 items)
# ==================================================

# goat (ፍየል) - Cute goat with horns and beard
Create-PNG "goat" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $white = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 245, 245))
    $horn = Get-Brush ([System.Drawing.Color]::FromArgb(255, 215, 204, 200))
    $beard = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 238, 238))

    # Horns
    $hPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 141, 110, 99)) 14
    $g.DrawArc($hPen, 65, 20, 45, 60, 160, 130)
    $g.DrawArc($hPen, 145, 20, 45, 60, 250, 130)

    # Head
    $g.FillEllipse($white, 80, 65, 96, 120)
    $g.DrawEllipse($pen, 80, 65, 96, 120)

    # Ears floppy side
    $g.FillEllipse($white, 40, 95, 48, 26)
    $g.DrawEllipse($pen, 40, 95, 48, 26)
    $g.FillEllipse($white, 168, 95, 48, 26)
    $g.DrawEllipse($pen, 168, 95, 48, 26)

    # Beard
    $g.FillPolygon($beard, @(
            [System.Drawing.Point]::new(115, 180),
            [System.Drawing.Point]::new(141, 180),
            [System.Drawing.Point]::new(128, 220)
        ))
    $g.DrawPolygon($pen, @(
            [System.Drawing.Point]::new(115, 180),
            [System.Drawing.Point]::new(141, 180),
            [System.Drawing.Point]::new(128, 220)
        ))

    # Eyes & Nose
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 100, 105, 14, 14)
    $g.FillEllipse($eye, 142, 105, 14, 14)
    $g.FillEllipse($eye, 122, 145, 14, 10)

    $pen.Dispose(); $white.Dispose(); $horn.Dispose(); $beard.Dispose(); $hPen.Dispose(); $eye.Dispose()
}

# rabbit (ጥንቸል) - Cute bunny with long pink-lined ears
Create-PNG "rabbit" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255, 248, 187, 208))

    # Long ears
    $g.FillEllipse($white, 78, 20, 34, 100)
    $g.DrawEllipse($pen, 78, 20, 34, 100)
    $g.FillEllipse($pink, 86, 35, 18, 70)

    $g.FillEllipse($white, 144, 20, 34, 100)
    $g.DrawEllipse($pen, 144, 20, 34, 100)
    $g.FillEllipse($pink, 152, 35, 18, 70)

    # Face circle
    $g.FillEllipse($white, 73, 95, 110, 105)
    $g.DrawEllipse($pen, 73, 95, 110, 105)

    # Eyes
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 98, 130, 14, 18)
    $g.FillEllipse($eye, 144, 130, 14, 18)

    # Pink nose
    $g.FillEllipse($pink, 122, 152, 14, 10)

    # Whiskers
    $wPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 5
    $g.DrawLine($wPen, 65, 150, 110, 155)
    $g.DrawLine($wPen, 65, 165, 110, 160)
    $g.DrawLine($wPen, 190, 150, 145, 155)
    $g.DrawLine($wPen, 190, 165, 145, 160)

    $pen.Dispose(); $white.Dispose(); $pink.Dispose(); $eye.Dispose(); $wPen.Dispose()
}

# fish (ዓሣ) - Bright orange/blue tropical fish swimming
Create-PNG "fish" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 112, 67))
    $white = Get-Brush ([System.Drawing.Color]::White)
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 3, 169, 244))

    # Tail fin
    $g.FillPolygon($blue, @(
            [System.Drawing.Point]::new(40, 75),
            [System.Drawing.Point]::new(85, 128),
            [System.Drawing.Point]::new(40, 180)
        ))
    $g.DrawPolygon($pen, @(
            [System.Drawing.Point]::new(40, 75),
            [System.Drawing.Point]::new(85, 128),
            [System.Drawing.Point]::new(40, 180)
        ))

    # Fish body oval
    $g.FillEllipse($orange, 70, 78, 145, 100)
    $g.DrawEllipse($pen, 70, 78, 145, 100)

    # White vertical stripe
    $g.FillRectangle($white, 125, 80, 20, 96)
    $g.DrawLine($pen, 125, 80, 125, 176)
    $g.DrawLine($pen, 145, 80, 145, 176)

    # Eye
    $g.FillEllipse($white, 170, 105, 24, 24)
    $g.DrawEllipse($pen, 170, 105, 24, 24)
    $pupil = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($pupil, 180, 112, 10, 10)

    # Water bubbles
    $bPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 3, 169, 244)) 5
    $g.DrawEllipse($bPen, 218, 85, 15, 15)
    $g.DrawEllipse($bPen, 226, 60, 10, 10)

    $pen.Dispose(); $orange.Dispose(); $white.Dispose(); $blue.Dispose(); $pupil.Dispose(); $bPen.Dispose()
}

# duck (ዳክዬ) - Cute yellow duck with orange beak
Create-PNG "duck" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 112, 67))
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255, 129, 212, 250))

    # Water wave below
    $g.FillRectangle($water, 30, 195, 196, 25)
    $g.DrawLine($pen, 30, 195, 226, 195)

    # Duck body
    $g.FillEllipse($yellow, 45, 115, 135, 85)
    $g.DrawEllipse($pen, 45, 115, 135, 85)

    # Duck head
    $g.FillEllipse($yellow, 125, 55, 75, 75)
    $g.DrawEllipse($pen, 125, 55, 75, 75)

    # Orange beak
    $g.FillPolygon($orange, @(
            [System.Drawing.Point]::new(190, 85),
            [System.Drawing.Point]::new(230, 95),
            [System.Drawing.Point]::new(190, 105)
        ))
    $g.DrawPolygon($pen, @(
            [System.Drawing.Point]::new(190, 85),
            [System.Drawing.Point]::new(230, 95),
            [System.Drawing.Point]::new(190, 105)
        ))

    # Eye
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 160, 78, 12, 12)

    # Wing contour
    $wPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 245, 127, 23)) 6
    $g.DrawArc($wPen, 65, 130, 65, 45, 180, 180)

    $pen.Dispose(); $yellow.Dispose(); $orange.Dispose(); $water.Dispose(); $eye.Dispose(); $wPen.Dispose()
}

# elephant (ዝሆን) - Grey elephant with curved trunk and big ear
Create-PNG "elephant" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $grey = Get-Brush ([System.Drawing.Color]::FromArgb(255, 176, 190, 197))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255, 248, 187, 208))

    # Body
    $g.FillEllipse($grey, 50, 75, 125, 110)
    $g.DrawEllipse($pen, 50, 75, 125, 110)

    # Legs
    $g.FillRectangle($grey, 65, 155, 30, 60)
    $g.DrawRectangle($pen, 65, 155, 30, 60)
    $g.FillRectangle($grey, 130, 155, 30, 60)
    $g.DrawRectangle($pen, 130, 155, 30, 60)

    # Head & Trunk
    $tPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $tPath.AddArc(130, 70, 75, 75, 270, 180)
    $tPath.AddLine(167, 145, 185, 180)
    $tPath.AddArc(180, 175, 30, 30, 90, 180)
    $tPath.AddLine(210, 175, 185, 130)
    $tPath.CloseFigure()
    $g.FillPath($grey, $tPath)
    $g.DrawPath($pen, $tPath)

    # Big Ear
    $g.FillEllipse($grey, 105, 65, 60, 75)
    $g.DrawEllipse($pen, 105, 65, 60, 75)
    $g.FillEllipse($pink, 115, 75, 40, 55)

    # Eye
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 160, 85, 12, 12)

    # Tusk
    $tusk = Get-Brush ([System.Drawing.Color]::White)
    $g.FillPolygon($tusk, @(
            [System.Drawing.Point]::new(170, 135),
            [System.Drawing.Point]::new(195, 140),
            [System.Drawing.Point]::new(175, 148)
        ))
    $g.DrawPolygon($pen, @(
            [System.Drawing.Point]::new(170, 135),
            [System.Drawing.Point]::new(195, 140),
            [System.Drawing.Point]::new(175, 148)
        ))

    $pen.Dispose(); $grey.Dispose(); $pink.Dispose(); $tPath.Dispose(); $eye.Dispose(); $tusk.Dispose()
}

# monkey (ጦጣ) - Cute monkey face with round ears
Create-PNG "monkey" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $brown = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))
    $tan = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 204, 128))

    # Ears
    $g.FillEllipse($brown, 30, 85, 55, 55)
    $g.DrawEllipse($pen, 30, 85, 55, 55)
    $g.FillEllipse($tan, 42, 97, 30, 30)

    $g.FillEllipse($brown, 171, 85, 55, 55)
    $g.DrawEllipse($pen, 171, 85, 55, 55)
    $g.FillEllipse($tan, 183, 97, 30, 30)

    # Head
    $g.FillEllipse($brown, 58, 55, 140, 140)
    $g.DrawEllipse($pen, 58, 55, 140, 140)

    # Face mask tan (two lobes)
    $g.FillEllipse($tan, 80, 80, 50, 55)
    $g.FillEllipse($tan, 126, 80, 50, 55)
    $g.FillEllipse($tan, 76, 115, 104, 65)

    # Eyes
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $g.FillEllipse($eye, 95, 95, 14, 14)
    $g.FillEllipse($eye, 147, 95, 14, 14)

    # Nose & smile
    $g.FillEllipse($eye, 120, 135, 16, 10)
    $mPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 5
    $g.DrawArc($mPen, 108, 142, 40, 25, 0, 180)

    $pen.Dispose(); $brown.Dispose(); $tan.Dispose(); $eye.Dispose(); $mPen.Dispose()
}

# bee (ንብ) - Bumblebee with yellow/black stripes and translucent wings
Create-PNG "bee" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $black = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))
    $wings = Get-Brush ([System.Drawing.Color]::FromArgb(180, 225, 245, 254))

    # Translucent wings
    $g.FillEllipse($wings, 90, 35, 45, 65)
    $g.DrawEllipse($pen, 90, 35, 45, 65)
    $g.FillEllipse($wings, 125, 35, 45, 65)
    $g.DrawEllipse($pen, 125, 35, 45, 65)

    # Bee body oval
    $g.FillEllipse($yellow, 55, 90, 146, 95)
    $g.DrawEllipse($pen, 55, 90, 146, 95)

    # Black stripes
    $g.FillRectangle($black, 95, 92, 22, 91)
    $g.FillRectangle($black, 140, 92, 22, 91)

    # Stinger
    $g.FillPolygon($black, @(
            [System.Drawing.Point]::new(55, 135),
            [System.Drawing.Point]::new(35, 138),
            [System.Drawing.Point]::new(55, 141)
        ))

    # Eye
    $g.FillEllipse($black, 175, 120, 14, 14)

    # Antennae
    $aPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 5
    $g.DrawLine($aPen, 185, 100, 205, 75)
    $g.FillEllipse($black, 203, 70, 8, 8)

    $pen.Dispose(); $yellow.Dispose(); $black.Dispose(); $wings.Dispose(); $aPen.Dispose()
}

Write-Output "Successfully generated all 30 symbols!"
