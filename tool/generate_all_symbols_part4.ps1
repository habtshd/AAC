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

# --- OBJECTS ---

# sweater
Create-PNG "sweater" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddLine(85, 45, 171, 45)
    $path.AddLine(171, 45, 225, 110)
    $path.AddLine(225, 110, 195, 135)
    $path.AddLine(195, 135, 175, 110)
    $path.AddLine(175, 110, 175, 210)
    $path.AddLine(175, 210, 81, 210)
    $path.AddLine(81, 210, 81, 110)
    $path.AddLine(81, 110, 61, 135)
    $path.AddLine(61, 135, 31, 110)
    $path.CloseFigure()
    $g.FillPath($red, $path)
    $g.DrawPath($pen, $path)

    # Collar arc
    $g.DrawArc($pen, 103, 40, 50, 30, 0, 180)
    $pen.Dispose(); $red.Dispose(); $path.Dispose()
}

# shoes
Create-PNG "shoes" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $shoe = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229)) # Blue sneakers

    # Left shoe
    $g.FillPie($shoe, 40, 120, 100, 75, 180, 180)
    $g.DrawArc($pen, 40, 120, 100, 75, 180, 180)
    $g.FillRectangle([System.Drawing.Brushes]::White, 40, 155, 100, 20)
    $g.DrawRectangle($pen, 40, 155, 100, 20)

    # Right shoe
    $g.FillPie($shoe, 116, 120, 100, 75, 180, 180)
    $g.DrawArc($pen, 116, 120, 100, 75, 180, 180)
    $g.FillRectangle([System.Drawing.Brushes]::White, 116, 155, 100, 20)
    $g.DrawRectangle($pen, 116, 155, 100, 20)

    # Laces
    $whitePen = Get-Pen ([System.Drawing.Color]::White) 4
    $g.DrawLine($whitePen, 75, 135, 95, 135)
    $g.DrawLine($whitePen, 150, 135, 170, 135)

    $pen.Dispose(); $shoe.Dispose(); $whitePen.Dispose()
}

# socks
Create-PNG "socks" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sock = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) # Striped yellow socks

    $s1 = New-Object System.Drawing.Drawing2D.GraphicsPath
    $s1.AddLine(70, 45, 115, 45)
    $s1.AddLine(115, 45, 115, 150)
    $s1.AddLine(115, 150, 165, 175)
    $s1.AddArc(150, 170, 35, 35, 270, 180)
    $s1.AddLine(165, 205, 100, 205)
    $s1.AddArc(55, 150, 45, 55, 90, 90)
    $s1.AddLine(70, 165, 70, 45)
    $s1.CloseFigure()
    $g.FillPath($sock, $s1)
    $g.DrawPath($pen, $s1)

    # Stripes
    $stripe = Get-Pen ([System.Drawing.Color]::FromArgb(255, 229, 57, 53)) 6
    $g.DrawLine($stripe, 70, 75, 115, 75)
    $g.DrawLine($stripe, 70, 105, 115, 105)

    $pen.Dispose(); $sock.Dispose(); $s1.Dispose(); $stripe.Dispose()
}

# pants
Create-PNG "pants" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $jeans = Get-Brush ([System.Drawing.Color]::FromArgb(255, 25, 118, 210)) # Denim Blue

    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddLine(65, 45, 191, 45)
    $p.AddLine(191, 45, 180, 215)
    $p.AddLine(180, 215, 138, 215)
    $p.AddLine(138, 215, 128, 125) # Crotch
    $p.AddLine(128, 125, 118, 215)
    $p.AddLine(118, 215, 76, 215)
    $p.AddLine(76, 215, 65, 45)
    $p.CloseFigure()
    $g.FillPath($jeans, $p)
    $g.DrawPath($pen, $p)

    # Belt & Pockets
    $g.DrawLine($pen, 65, 70, 191, 70)
    $pen.Dispose(); $jeans.Dispose(); $p.Dispose()
}

# dress
Create-PNG "dress" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) # Pink Dress

    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddLine(100, 45, 156, 45)
    $p.AddLine(156, 45, 185, 105)
    $p.AddLine(185, 105, 155, 105)
    $p.AddLine(155, 105, 210, 215)
    $p.AddLine(210, 215, 46, 215)
    $p.AddLine(46, 215, 101, 105)
    $p.AddLine(101, 105, 71, 105)
    $p.CloseFigure()
    $g.FillPath($pink, $p)
    $g.DrawPath($pen, $p)

    $pen.Dispose(); $pink.Dispose(); $p.Dispose()
}

# scarf
Create-PNG "scarf" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $wool = Get-Brush ([System.Drawing.Color]::FromArgb(255, 0, 150, 136)) # Teal Scarf

    # Loop around neck
    $g.FillEllipse($wool, 55, 55, 146, 85)
    $g.DrawEllipse($pen, 55, 55, 146, 85)
    # Hanging tails
    $g.FillRectangle($wool, 95, 110, 36, 105)
    $g.DrawRectangle($pen, 95, 110, 36, 105)
    $g.FillRectangle($wool, 131, 110, 36, 85)
    $g.DrawRectangle($pen, 131, 110, 36, 85)

    $pen.Dispose(); $wool.Dispose()
}

# pen
Create-PNG "pen" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 30, 136, 229))

    # Tilted pen
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddLine(185, 35, 215, 65)
    $p.AddLine(215, 65, 85, 195)
    $p.AddLine(85, 195, 55, 215) # Tip
    $p.AddLine(55, 215, 65, 175)
    $p.CloseFigure()
    $g.FillPath($blue, $p)
    $g.DrawPath($pen, $p)
    # Pen clip
    $g.DrawLine($pen, 185, 45, 160, 70)

    $pen.Dispose(); $blue.Dispose(); $p.Dispose()
}

# pencil
Create-PNG "pencil" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $yellow = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Yellow pencil
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255, 244, 143, 177)) # Pink eraser

    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddLine(175, 45, 205, 75)
    $p.AddLine(205, 75, 95, 185)
    $p.AddLine(95, 185, 55, 215) # Lead tip
    $p.AddLine(55, 215, 65, 155)
    $p.CloseFigure()
    $g.FillPath($yellow, $p)
    $g.DrawPath($pen, $p)

    # Eraser top
    $g.FillEllipse($pink, 175, 35, 40, 40)
    $g.DrawEllipse($pen, 175, 35, 40, 40)

    $pen.Dispose(); $yellow.Dispose(); $pink.Dispose(); $p.Dispose()
}

# eraser
Create-PNG "eraser" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $white = Get-Brush ([System.Drawing.Color]::White)
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 21, 101, 192)) # Blue sleeve

    $g.FillRectangle($white, 60, 80, 136, 95)
    $g.DrawRectangle($pen, 60, 80, 136, 95)
    $g.FillRectangle($blue, 105, 80, 91, 95)
    $g.DrawRectangle($pen, 105, 80, 91, 95)

    $pen.Dispose(); $white.Dispose(); $blue.Dispose()
}

# sharpener
Create-PNG "sharpener" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 3, 169, 244))

    $g.FillRectangle($blue, 65, 75, 126, 106)
    $g.DrawRectangle($pen, 65, 75, 126, 106)
    # Blade in center
    $g.FillRectangle([System.Drawing.Brushes]::Silver, 95, 85, 66, 86)
    $g.DrawRectangle($pen, 95, 85, 66, 86)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 123, 123, 10, 10) # Screw

    $pen.Dispose(); $blue.Dispose()
}

# balloon
Create-PNG "balloon" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    # Balloon oval
    $g.FillEllipse($red, 65, 35, 126, 155)
    $g.DrawEllipse($pen, 65, 35, 126, 155)
    # Knot
    $g.FillPolygon($red, @(
        (New-Object System.Drawing.PointF(120, 190)),
        (New-Object System.Drawing.PointF(136, 190)),
        (New-Object System.Drawing.PointF(128, 202))
    ))
    # String
    $g.DrawBezier($pen, 128, 202, 110, 220, 146, 235, 128, 250)
    # Glint highlight
    $g.FillEllipse([System.Drawing.Brushes]::White, 95, 60, 20, 35)

    $pen.Dispose(); $red.Dispose()
}

# bag
Create-PNG "bag" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bag = Get-Brush ([System.Drawing.Color]::FromArgb(255, 156, 39, 176)) # Purple backpack

    # Backpack body
    $g.FillPie($bag, 65, 65, 126, 120, 180, 180)
    $g.FillRectangle($bag, 65, 125, 126, 85)
    $g.DrawArc($pen, 65, 65, 126, 120, 180, 180)
    $g.DrawLine($pen, 65, 125, 65, 210)
    $g.DrawLine($pen, 191, 125, 191, 210)
    $g.DrawLine($pen, 65, 210, 191, 210)

    # Front pocket
    $g.FillRectangle([System.Drawing.Brushes]::MediumPurple, 85, 145, 86, 55)
    $g.DrawRectangle($pen, 85, 145, 86, 55)

    # Top handle
    $g.DrawArc($pen, 105, 45, 46, 40, 180, 180)

    $pen.Dispose(); $bag.Dispose()
}

# toy
Create-PNG "toy" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bear = Get-Brush ([System.Drawing.Color]::FromArgb(255, 161, 136, 127))

    # Ears
    $g.FillEllipse($bear, 55, 45, 45, 45)
    $g.DrawEllipse($pen, 55, 45, 45, 45)
    $g.FillEllipse($bear, 156, 45, 45, 45)
    $g.DrawEllipse($pen, 156, 45, 45, 45)

    # Head
    $g.FillEllipse($bear, 75, 60, 106, 95)
    $g.DrawEllipse($pen, 75, 60, 106, 95)
    # Eyes & Snout
    $g.FillEllipse([System.Drawing.Brushes]::Black, 102, 90, 10, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 144, 90, 10, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Wheat, 113, 105, 30, 24)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 123, 110, 10, 8)

    # Body
    $g.FillEllipse($bear, 70, 145, 116, 85)
    $g.DrawEllipse($pen, 70, 145, 116, 85)

    $pen.Dispose(); $bear.Dispose()
}

# glasses
Create-PNG "glasses" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 9
    $glass = Get-Brush ([System.Drawing.Color]::FromArgb(150, 227, 242, 253))

    # Left frame
    $g.FillEllipse($glass, 45, 95, 75, 75)
    $g.DrawEllipse($pen, 45, 95, 75, 75)
    # Right frame
    $g.FillEllipse($glass, 136, 95, 75, 75)
    $g.DrawEllipse($pen, 136, 95, 75, 75)
    # Bridge
    $g.DrawArc($pen, 115, 115, 26, 20, 180, 180)

    $pen.Dispose(); $glass.Dispose()
}

# chair
Create-PNG "chair" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))

    # Backrest
    $g.FillRectangle($wood, 75, 45, 18, 115)
    $g.DrawRectangle($pen, 75, 45, 18, 115)
    # Seat
    $g.FillRectangle($wood, 75, 135, 106, 18)
    $g.DrawRectangle($pen, 75, 135, 106, 18)
    # Legs
    $g.DrawLine($pen, 85, 153, 85, 215)
    $g.DrawLine($pen, 171, 153, 171, 215)

    $pen.Dispose(); $wood.Dispose()
}

# table
Create-PNG "table" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))

    # Tabletop
    $g.FillEllipse($wood, 40, 75, 176, 55)
    $g.DrawEllipse($pen, 40, 75, 176, 55)
    # 4 Legs
    $g.DrawLine($pen, 65, 115, 65, 205)
    $g.DrawLine($pen, 95, 125, 95, 195)
    $g.DrawLine($pen, 161, 125, 161, 195)
    $g.DrawLine($pen, 191, 115, 191, 205)

    $pen.Dispose(); $wood.Dispose()
}

# door
Create-PNG "door" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $wood = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))

    # Door rectangle
    $g.FillRectangle($wood, 70, 45, 116, 170)
    $g.DrawRectangle($pen, 70, 45, 116, 170)
    # Door panels
    $g.DrawRectangle($pen, 85, 60, 40, 65)
    $g.DrawRectangle($pen, 131, 60, 40, 65)
    $g.DrawRectangle($pen, 85, 135, 40, 65)
    $g.DrawRectangle($pen, 131, 135, 40, 65)
    # Knob
    $g.FillEllipse([System.Drawing.Brushes]::Gold, 80, 130, 14, 14)

    $pen.Dispose(); $wood.Dispose()
}

# window
Create-PNG "window" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sky = Get-Brush ([System.Drawing.Color]::FromArgb(255, 129, 212, 250)) # Sky blue

    $g.FillRectangle($sky, 65, 55, 126, 146)
    $g.DrawRectangle($pen, 65, 55, 126, 146)
    # Cross panes
    $g.DrawLine($pen, 128, 55, 128, 201)
    $g.DrawLine($pen, 65, 128, 191, 128)

    $pen.Dispose(); $sky.Dispose()
}

# phone
Create-PNG "phone" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $phone = Get-Brush ([System.Drawing.Color]::FromArgb(255, 38, 50, 56))
    $screen = Get-Brush ([System.Drawing.Color]::FromArgb(255, 68, 138, 255))

    # Phone body
    $g.FillRectangle($phone, 75, 45, 106, 170)
    $g.DrawRectangle($pen, 75, 45, 106, 170)
    # Screen
    $g.FillRectangle($screen, 85, 65, 86, 130)
    # Speaker bar & Home bar
    $g.FillRectangle([System.Drawing.Brushes]::Silver, 113, 52, 30, 5)
    $g.FillRectangle([System.Drawing.Brushes]::Silver, 113, 202, 30, 4)

    $pen.Dispose(); $phone.Dispose(); $screen.Dispose()
}

# --- PEOPLE ---

function Draw-Person([string]$slug, [string]$type) {
    Create-PNG $slug {
        param($g, $s)
        $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
        $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
        $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 33, 33, 33))

        # Head
        $g.FillEllipse($skin, 80, 50, 96, 105)
        $g.DrawEllipse($pen, 80, 50, 96, 105)

        # Hair / Headwear
        if ($type -eq 'grandma') {
            # White netela scarf
            $netela = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 245, 245))
            $g.FillPie($netela, 65, 35, 126, 85, 180, 180)
            $g.DrawArc($pen, 65, 35, 126, 85, 180, 180)
            $netela.Dispose()
        } elseif ($type -eq 'grandpa') {
            # White hair & beard
            $whiteHair = Get-Brush ([System.Drawing.Color]::FromArgb(255, 224, 224, 224))
            $g.FillPie($whiteHair, 75, 40, 106, 65, 180, 180)
            $g.FillEllipse($whiteHair, 105, 125, 46, 35) # Beard
            $whiteHair.Dispose()
        } elseif ($type -eq 'doctor') {
            $g.FillPie($hair, 75, 40, 106, 65, 180, 180)
        } elseif ($type -eq 'police') {
            # Blue police cap
            $cap = Get-Brush ([System.Drawing.Color]::FromArgb(255, 21, 101, 192))
            $g.FillRectangle($cap, 65, 35, 126, 40)
            $g.DrawRectangle($pen, 65, 35, 126, 40)
            $g.FillEllipse([System.Drawing.Brushes]::Gold, 120, 45, 16, 16) # Badge
            $cap.Dispose()
        } else {
            $g.FillPie($hair, 75, 40, 106, 65, 180, 180)
        }

        # Friendly Eyes & Smile
        $g.FillEllipse([System.Drawing.Brushes]::Black, 105, 95, 10, 10)
        $g.FillEllipse([System.Drawing.Brushes]::Black, 141, 95, 10, 10)
        $g.DrawArc($pen, 108, 112, 40, 24, 10, 160)

        # Clothes
        $shirtCol = switch ($type) {
            'doctor' { [System.Drawing.Color]::White }
            'police' { [System.Drawing.Color]::FromArgb(255, 21, 101, 192) }
            'sister' { [System.Drawing.Color]::FromArgb(255, 233, 30, 99) }
            'brother' { [System.Drawing.Color]::FromArgb(255, 76, 175, 80) }
            default { [System.Drawing.Color]::FromArgb(255, 255, 152, 0) }
        }
        $shirt = Get-Brush $shirtCol
        $g.FillPie($shirt, 40, 148, 176, 150, 180, 180)
        $g.DrawArc($pen, 40, 148, 176, 150, 180, 180)

        # Stethoscope if doctor
        if ($type -eq 'doctor') {
            $steth = Get-Pen ([System.Drawing.Color]::FromArgb(255, 55, 71, 79)) 5
            $g.DrawArc($steth, 105, 145, 46, 50, 0, 180)
            $g.FillEllipse([System.Drawing.Brushes]::Silver, 123, 190, 10, 10)
            $steth.Dispose()
        }

        $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $shirt.Dispose()
    }
}

Draw-Person "brother" "brother"
Draw-Person "sister" "sister"
Draw-Person "grandma" "grandma"
Draw-Person "grandpa" "grandpa"
Draw-Person "uncle" "uncle"
Draw-Person "aunt" "aunt"
Draw-Person "doctor" "doctor"
Draw-Person "police" "police"
Draw-Person "neighbor" "neighbor"

# baby
Create-PNG "baby" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))
    $bonnet = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 236, 179))

    # Bonnet
    $g.FillEllipse($bonnet, 65, 45, 126, 130)
    $g.DrawEllipse($pen, 65, 45, 126, 130)

    # Face
    $g.FillEllipse($skin, 80, 65, 96, 96)
    $g.DrawEllipse($pen, 80, 65, 96, 96)

    # Eyes & Pacifier
    $g.FillEllipse([System.Drawing.Brushes]::Black, 102, 95, 10, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 144, 95, 10, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Coral, 116, 120, 24, 20)
    $g.DrawEllipse($pen, 116, 120, 24, 20)

    $pen.Dispose(); $skin.Dispose(); $bonnet.Dispose()
}

# family
Create-PNG "family" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Dad silhouette (left)
    $g.FillEllipse($skin, 55, 55, 60, 65)
    $g.DrawEllipse($pen, 55, 55, 60, 65)
    $g.FillPie([System.Drawing.Brushes]::DodgerBlue, 30, 115, 110, 120, 180, 180)
    $g.DrawArc($pen, 30, 115, 110, 120, 180, 180)

    # Mom silhouette (right)
    $g.FillEllipse($skin, 141, 55, 60, 65)
    $g.DrawEllipse($pen, 141, 55, 60, 65)
    $g.FillPie([System.Drawing.Brushes]::DeepPink, 116, 115, 110, 120, 180, 180)
    $g.DrawArc($pen, 116, 115, 110, 120, 180, 180)

    # Child silhouette (center front)
    $g.FillEllipse($skin, 103, 115, 50, 55)
    $g.DrawEllipse($pen, 103, 115, 50, 55)
    $g.FillPie([System.Drawing.Brushes]::Gold, 85, 165, 86, 90, 180, 180)
    $g.DrawArc($pen, 85, 165, 86, 90, 180, 180)

    $pen.Dispose(); $skin.Dispose()
}

# cousins
$drawCousins = {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Two kids side by side waving
    $g.FillEllipse($skin, 50, 65, 65, 70)
    $g.DrawEllipse($pen, 50, 65, 65, 70)
    $g.FillPie([System.Drawing.Brushes]::Orange, 30, 130, 105, 110, 180, 180)
    $g.DrawArc($pen, 30, 130, 105, 110, 180, 180)

    $g.FillEllipse($skin, 141, 65, 65, 70)
    $g.DrawEllipse($pen, 141, 65, 65, 70)
    $g.FillPie([System.Drawing.Brushes]::Teal, 121, 130, 105, 110, 180, 180)
    $g.DrawArc($pen, 121, 130, 105, 110, 180, 180)

    $pen.Dispose(); $skin.Dispose()
}
Create-PNG "cousin_uncle" $drawCousins
Create-PNG "cousin_aunt" $drawCousins

# --- CATEGORIES ---
Create-PNG "home" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $roof = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))
    $walls = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 238, 88))
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255, 141, 110, 99))

    # Roof triangle
    $r = New-Object System.Drawing.Drawing2D.GraphicsPath
    $r.AddLine(128, 35, 215, 110)
    $r.AddLine(215, 110, 41, 110)
    $r.CloseFigure()
    $g.FillPath($roof, $r)
    $g.DrawPath($pen, $r)

    # Walls
    $g.FillRectangle($walls, 60, 110, 136, 105)
    $g.DrawRectangle($pen, 60, 110, 136, 105)

    # Door & Window
    $g.FillRectangle($door, 108, 145, 40, 70)
    $g.DrawRectangle($pen, 108, 145, 40, 70)

    $pen.Dispose(); $roof.Dispose(); $walls.Dispose(); $door.Dispose(); $r.Dispose()
}

Create-PNG "feelings" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $heart = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99))

    # Big Heart
    $h = New-Object System.Drawing.Drawing2D.GraphicsPath
    $h.AddArc(50, 45, 80, 80, 135, 225)
    $h.AddArc(126, 45, 80, 80, 180, 225)
    $h.AddLine(204, 110, 128, 205)
    $h.AddLine(128, 205, 52, 110)
    $h.CloseFigure()
    $g.FillPath($heart, $h)
    $g.DrawPath($pen, $h)

    # Smile on heart
    $g.FillEllipse([System.Drawing.Brushes]::White, 90, 85, 16, 16)
    $g.FillEllipse([System.Drawing.Brushes]::White, 150, 85, 16, 16)
    $whitePen = Get-Pen ([System.Drawing.Color]::White) 6
    $g.DrawArc($whitePen, 105, 105, 46, 26, 10, 160)

    $pen.Dispose(); $heart.Dispose(); $whitePen.Dispose(); $h.Dispose()
}

Create-PNG "food" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $apple = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    # Apple
    $g.FillEllipse($apple, 65, 85, 126, 115)
    $g.DrawEllipse($pen, 65, 85, 126, 115)
    # Stem & Leaf
    $g.DrawLine($pen, 128, 85, 140, 50)
    $g.FillEllipse([System.Drawing.Brushes]::Green, 135, 48, 25, 14)

    $pen.Dispose(); $apple.Dispose()
}

Create-PNG "objects" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $box = Get-Brush ([System.Drawing.Color]::FromArgb(255, 156, 39, 176))
    $lid = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))

    # Toy gift box
    $g.FillRectangle($box, 60, 105, 136, 105)
    $g.DrawRectangle($pen, 60, 105, 136, 105)
    $g.FillRectangle($lid, 50, 85, 156, 25)
    $g.DrawRectangle($pen, 50, 85, 156, 25)

    # Ribbon bow
    $g.DrawArc($pen, 100, 55, 28, 30, 0, 360)
    $g.DrawArc($pen, 128, 55, 28, 30, 0, 360)

    $pen.Dispose(); $box.Dispose(); $lid.Dispose()
}

Create-PNG "people" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Three heads
    $g.FillEllipse($skin, 100, 45, 56, 60)
    $g.DrawEllipse($pen, 100, 45, 56, 60)
    $g.FillEllipse($skin, 55, 85, 50, 55)
    $g.DrawEllipse($pen, 55, 85, 50, 55)
    $g.FillEllipse($skin, 151, 85, 50, 55)
    $g.DrawEllipse($pen, 151, 85, 50, 55)

    # Shoulders
    $g.FillPie([System.Drawing.Brushes]::SteelBlue, 30, 135, 196, 130, 180, 180)
    $g.DrawArc($pen, 30, 135, 196, 130, 180, 180)

    $pen.Dispose(); $skin.Dispose()
}

Create-PNG "greetings" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $hand1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $hand2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))

    # Handshake
    $g.FillEllipse($hand1, 55, 95, 75, 55)
    $g.DrawEllipse($pen, 55, 95, 75, 55)
    $g.FillEllipse($hand2, 126, 95, 75, 55)
    $g.DrawEllipse($pen, 126, 95, 75, 55)

    # Heart above
    $g.FillEllipse([System.Drawing.Brushes]::Crimson, 113, 50, 30, 30)

    $pen.Dispose(); $hand1.Dispose(); $hand2.Dispose()
}

Write-Output "Batch 4 complete! All symbols generated!"

