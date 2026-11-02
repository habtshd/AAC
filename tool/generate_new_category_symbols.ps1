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
# CATEGORY ICONS (used in sidebar buttons)
# ==================================================

# places (purple map pin)
Create-PNG "places" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $purple = Get-Brush ([System.Drawing.Color]::FromArgb(255,123,31,162))
    $white  = Get-Brush ([System.Drawing.Color]::White)
    # Pin body
    $pinPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pinPath.AddArc(70, 35, 116, 116, 0, 360)
    $pinPath.StartFigure()
    $pinPath.AddLine(128, 145, 88, 210)
    $pinPath.AddLine(88, 210, 128, 195)
    $pinPath.AddLine(128, 195, 168, 210)
    $pinPath.CloseFigure()
    $g.FillPath($purple, $pinPath)
    $g.DrawEllipse($pen, 70, 35, 116, 116)
    $g.DrawLine($pen, 88, 210, 128, 145)
    $g.DrawLine($pen, 168, 210, 128, 145)
    # Inner circle
    $g.FillEllipse($white, 102, 67, 52, 52)
    $g.DrawEllipse($pen, 102, 67, 52, 52)
    $pen.Dispose(); $purple.Dispose(); $white.Dispose(); $pinPath.Dispose()
}

# actions (orange running figure)
Create-PNG "actions" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255,230,81,0))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,179,0))
    # Head
    $g.FillEllipse($skin, 148, 28, 52, 52)
    $g.DrawEllipse($pen, 148, 28, 52, 52)
    # Body leaning forward
    $bodyPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,230,81,0)) 16
    $g.DrawLine($bodyPen, 165, 80, 120, 155)
    # Arms
    $armPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,230,81,0)) 12
    $g.DrawLine($armPen, 138, 95, 90, 70)   # front arm back
    $g.DrawLine($armPen, 148, 112, 190, 90) # back arm forward
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,230,81,0)) 14
    $g.DrawLine($legPen, 120, 155, 75, 205) # front leg
    $g.DrawLine($legPen, 120, 155, 165, 205) # back leg bent
    $g.DrawLine($legPen, 165, 205, 195, 180) # lower back leg
    $pen.Dispose(); $orange.Dispose(); $skin.Dispose(); $bodyPen.Dispose(); $armPen.Dispose(); $legPen.Dispose()
}

# body (purple figure with arms out)
Create-PNG "body" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,216,67,21))
    # Head
    $g.FillEllipse($skin, 92, 25, 72, 72)
    $g.DrawEllipse($pen, 92, 25, 72, 72)
    # Body
    $g.FillRectangle($shirt, 80, 97, 96, 85)
    $g.DrawRectangle($pen, 80, 97, 96, 85)
    # Arms outstretched
    $armPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,216,67,21)) 16
    $g.DrawLine($armPen, 80, 115, 30, 160)
    $g.DrawLine($armPen, 176, 115, 226, 160)
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,161,110,75)) 16
    $g.DrawLine($legPen, 105, 182, 82, 240)
    $g.DrawLine($legPen, 151, 182, 174, 240)
    $pen.Dispose(); $skin.Dispose(); $shirt.Dispose(); $armPen.Dispose(); $legPen.Dispose()
}

# animals (orange pawprint)
Create-PNG "animals" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 6
    $col = Get-Brush ([System.Drawing.Color]::FromArgb(255,245,127,23))
    # Main paw pad
    $g.FillEllipse($col, 68, 120, 120, 100)
    $g.DrawEllipse($pen, 68, 120, 120, 100)
    # Toe pads
    $g.FillEllipse($col, 55, 68, 50, 55)
    $g.DrawEllipse($pen, 55, 68, 50, 55)
    $g.FillEllipse($col, 103, 45, 50, 55)
    $g.DrawEllipse($pen, 103, 45, 50, 55)
    $g.FillEllipse($col, 151, 45, 50, 55)
    $g.DrawEllipse($pen, 151, 45, 50, 55)
    $g.FillEllipse($col, 195, 68, 50, 55)
    $g.DrawEllipse($pen, 195, 68, 50, 55)
    $pen.Dispose(); $col.Dispose()
}

# ==================================================
# PLACES
# ==================================================

# school
Create-PNG "school" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,238,88)) # Yellow walls
    $roof = Get-Brush ([System.Drawing.Color]::FromArgb(255,198,40,40)) # Red roof
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))
    $window = Get-Brush ([System.Drawing.Color]::FromArgb(255,179,229,252))
    $flagRed = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $flagYellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,193,7))
    $flagGreen = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))
    # Building body
    $g.FillRectangle($wall, 35, 105, 186, 115)
    $g.DrawRectangle($pen, 35, 105, 186, 115)
    # Roof triangle
    $roofPts = @(
        (New-Object System.Drawing.Point(22, 105)),
        (New-Object System.Drawing.Point(128, 40)),
        (New-Object System.Drawing.Point(234, 105))
    )
    $g.FillPolygon($roof, $roofPts)
    $g.DrawPolygon($pen, $roofPts)
    # Door
    $g.FillRectangle($door, 102, 152, 52, 68)
    $g.DrawRectangle($pen, 102, 152, 52, 68)
    $g.DrawArc($pen, 102, 142, 52, 24, 180, 180)
    # Windows
    $g.FillRectangle($window, 48, 120, 40, 35)
    $g.DrawRectangle($pen, 48, 120, 40, 35)
    $g.FillRectangle($window, 168, 120, 40, 35)
    $g.DrawRectangle($pen, 168, 120, 40, 35)
    # Ethiopian flag on flagpole
    $polePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,121,85,72)) 5
    $g.DrawLine($polePen, 195, 30, 195, 105)
    $g.FillRectangle($flagGreen, 195, 30, 35, 11)
    $g.FillRectangle($flagYellow, 195, 41, 35, 11)
    $g.FillRectangle($flagRed, 195, 52, 35, 11)
    $pen.Dispose(); $wall.Dispose(); $roof.Dispose(); $door.Dispose(); $window.Dispose(); $polePen.Dispose()
    $flagRed.Dispose(); $flagYellow.Dispose(); $flagGreen.Dispose()
}

# house
Create-PNG "house" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,245,210))
    $roof = Get-Brush ([System.Drawing.Color]::FromArgb(255,216,67,21))
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))
    $window = Get-Brush ([System.Drawing.Color]::FromArgb(255,179,229,252))
    # House body
    $g.FillRectangle($wall, 42, 118, 172, 112)
    $g.DrawRectangle($pen, 42, 118, 172, 112)
    # Roof
    $roofPts = @(
        (New-Object System.Drawing.Point(28, 118)),
        (New-Object System.Drawing.Point(128, 42)),
        (New-Object System.Drawing.Point(228, 118))
    )
    $g.FillPolygon($roof, $roofPts)
    $g.DrawPolygon($pen, $roofPts)
    # Door
    $g.FillRectangle($door, 103, 165, 50, 65)
    $g.DrawRectangle($pen, 103, 165, 50, 65)
    $g.FillEllipse([System.Drawing.Brushes]::Gold, 145, 192, 8, 8)
    # Windows
    $g.FillRectangle($window, 52, 132, 38, 35)
    $g.DrawRectangle($pen, 52, 132, 38, 35)
    $g.DrawLine($pen, 71, 132, 71, 167)
    $g.DrawLine($pen, 52, 150, 90, 150)
    $g.FillRectangle($window, 166, 132, 38, 35)
    $g.DrawRectangle($pen, 166, 132, 38, 35)
    $g.DrawLine($pen, 185, 132, 185, 167)
    $g.DrawLine($pen, 166, 150, 204, 150)
    $pen.Dispose(); $wall.Dispose(); $roof.Dispose(); $door.Dispose(); $window.Dispose()
}

# hospital
Create-PNG "hospital" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $white = Get-Brush ([System.Drawing.Color]::White)
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $gray = Get-Brush ([System.Drawing.Color]::FromArgb(255,236,236,236))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,179,229,252))
    # Building
    $g.FillRectangle($gray, 38, 90, 180, 140)
    $g.DrawRectangle($pen, 38, 90, 180, 140)
    # Red cross sign on wall
    $g.FillRectangle($red, 104, 28, 48, 75)
    $g.DrawRectangle($pen, 104, 28, 48, 75)
    $g.FillRectangle($red, 80, 52, 96, 28)
    $g.DrawRectangle($pen, 80, 52, 96, 28)
    # Windows
    $g.FillRectangle($blue, 52, 105, 38, 38)
    $g.DrawRectangle($pen, 52, 105, 38, 38)
    $g.FillRectangle($blue, 166, 105, 38, 38)
    $g.DrawRectangle($pen, 166, 105, 38, 38)
    # Door
    $g.FillRectangle([System.Drawing.Brushes]::Tan, 100, 165, 56, 65)
    $g.DrawRectangle($pen, 100, 165, 56, 65)
    $pen.Dispose(); $white.Dispose(); $red.Dispose(); $gray.Dispose(); $blue.Dispose()
}

# church
Create-PNG "church" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255,245,245,220))
    $roofBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255,86,101,115))
    $window = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))
    # Tower
    $g.FillRectangle($wall, 100, 30, 56, 200)
    $g.DrawRectangle($pen, 100, 30, 56, 200)
    # Tower roof (triangle spire)
    $spirePoints = @(
        (New-Object System.Drawing.Point(90, 30)),
        (New-Object System.Drawing.Point(128, 5)),
        (New-Object System.Drawing.Point(166, 30))
    )
    $g.FillPolygon($roofBrush, $spirePoints)
    $g.DrawPolygon($pen, $spirePoints)
    # Cross atop spire
    $crossPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,214,0)) 6
    $g.DrawLine($crossPen, 128, 5, 128, 28)
    $g.DrawLine($crossPen, 116, 14, 140, 14)
    # Main nave wings
    $g.FillRectangle($wall, 40, 130, 65, 100)
    $g.DrawRectangle($pen, 40, 130, 65, 100)
    $g.FillRectangle($wall, 151, 130, 65, 100)
    $g.DrawRectangle($pen, 151, 130, 65, 100)
    # Arched windows
    $g.FillEllipse($window, 116, 50, 24, 24)
    $g.DrawEllipse($pen, 116, 50, 24, 24)
    # Door arch
    $g.FillRectangle($door, 110, 165, 36, 65)
    $g.DrawRectangle($pen, 110, 165, 36, 65)
    $g.FillPie($door, 110, 151, 36, 28, 180, 180)
    $pen.Dispose(); $wall.Dispose(); $roofBrush.Dispose(); $window.Dispose(); $door.Dispose(); $crossPen.Dispose()
}

# mosque
Create-PNG "mosque" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255,224,242,254))
    $dome = Get-Brush ([System.Drawing.Color]::FromArgb(255,0,137,123))
    $gold = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    # Main dome
    $g.FillPie($dome, 55, 55, 146, 120, 180, 180)
    $g.DrawArc($pen, 55, 55, 146, 120, 180, 180)
    # Body
    $g.FillRectangle($wall, 50, 115, 156, 115)
    $g.DrawRectangle($pen, 50, 115, 156, 115)
    # Door arch
    $g.FillPie($dome, 98, 125, 60, 70, 180, 180)
    $g.DrawArc($pen, 98, 125, 60, 70, 180, 180)
    $g.FillRectangle($wall, 98, 160, 60, 70)
    $g.DrawRectangle($pen, 98, 155, 60, 75)
    # Minarets
    $g.FillRectangle($wall, 28, 78, 24, 152)
    $g.DrawRectangle($pen, 28, 78, 24, 152)
    $g.FillRectangle($wall, 204, 78, 24, 152)
    $g.DrawRectangle($pen, 204, 78, 24, 152)
    $g.FillPie($dome, 22, 62, 36, 30, 180, 180)
    $g.FillPie($dome, 198, 62, 36, 30, 180, 180)
    # Crescent on dome
    $crescPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,214,0)) 7
    $g.DrawArc($crescPen, 104, 63, 48, 42, 180, 200)
    $g.FillEllipse($gold, 143, 66, 12, 12)
    $pen.Dispose(); $wall.Dispose(); $dome.Dispose(); $gold.Dispose(); $crescPen.Dispose()
}

# market
Create-PNG "market" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $awning = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $wall = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,245,210))
    $produce = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))
    $fruit = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,138,101))
    # Shop structure
    $g.FillRectangle($wall, 30, 105, 196, 125)
    $g.DrawRectangle($pen, 30, 105, 196, 125)
    # Awning / canopy
    $awningPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $awningPath.AddLine(22, 105, 234, 105)
    $awningPath.AddLine(234, 105, 220, 68)
    $awningPath.AddLine(220, 68, 36, 68)
    $awningPath.CloseFigure()
    $g.FillPath($awning, $awningPath)
    $g.DrawPath($pen, $awningPath)
    # Scalloped awning edge
    for ($i = 0; $i -lt 7; $i++) {
        $g.FillEllipse($awning, (30 + $i * 28), 98, 26, 18)
    }
    # Produce display
    $g.FillEllipse($produce, 50, 148, 28, 28)
    $g.FillEllipse($fruit, 85, 145, 32, 32)
    $g.FillEllipse($produce, 125, 148, 28, 28)
    $g.FillEllipse([System.Drawing.Brushes]::Yellow, 162, 148, 28, 28)
    $g.DrawEllipse($pen, 50, 148, 28, 28)
    $g.DrawEllipse($pen, 85, 145, 32, 32)
    $g.DrawEllipse($pen, 125, 148, 28, 28)
    $g.DrawEllipse($pen, 162, 148, 28, 28)
    # Sign board
    $g.FillRectangle($wall, 55, 25, 146, 40)
    $g.DrawRectangle($pen, 55, 25, 146, 40)
    $pen.Dispose(); $awning.Dispose(); $wall.Dispose(); $produce.Dispose(); $fruit.Dispose(); $awningPath.Dispose()
}

# playground
Create-PNG "playground" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $slideYellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $slideOrange = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,138,101))
    $swing = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $ground = Get-Brush ([System.Drawing.Color]::FromArgb(255,139,195,74))
    # Ground strip
    $g.FillRectangle($ground, 20, 210, 216, 28)
    # Slide structure
    $g.FillRectangle([System.Drawing.Brushes]::SandyBrown, 35, 80, 18, 130)
    $g.FillRectangle([System.Drawing.Brushes]::SandyBrown, 100, 80, 18, 55)
    $g.FillRectangle([System.Drawing.Brushes]::SandyBrown, 35, 80, 83, 18)
    $slidePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $slidePath.AddLine(100, 98, 118, 98)
    $slidePath.AddLine(118, 98, 60, 210)
    $slidePath.AddLine(60, 210, 42, 210)
    $slidePath.CloseFigure()
    $g.FillPath($slideOrange, $slidePath)
    $g.DrawPath($pen, $slidePath)
    # Swing frame
    $framePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,121,85,72)) 8
    $g.DrawLine($framePen, 148, 35, 148, 190)
    $g.DrawLine($framePen, 220, 35, 220, 190)
    $g.DrawLine($framePen, 138, 35, 230, 35)
    # Swing ropes & seat
    $ropePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 4
    $g.DrawLine($ropePen, 165, 35, 152, 155)
    $g.DrawLine($ropePen, 203, 35, 216, 155)
    $g.FillRectangle($swing, 148, 155, 72, 18)
    $g.DrawRectangle($pen, 148, 155, 72, 18)
    $pen.Dispose(); $slideYellow.Dispose(); $slideOrange.Dispose(); $swing.Dispose(); $ground.Dispose()
    $framePen.Dispose(); $ropePen.Dispose(); $slidePath.Dispose()
}

# restroom
Create-PNG "restroom" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,236,64,122))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    # Divider line
    $g.DrawLine($pen, 128, 30, 128, 230)
    # Male figure (left)
    $g.FillEllipse($skin, 62, 30, 45, 45)
    $g.DrawEllipse($pen, 62, 30, 45, 45)
    $g.FillRectangle($blue, 52, 75, 65, 80)
    $g.DrawRectangle($pen, 52, 75, 65, 80)
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,30,136,229)) 14
    $g.DrawLine($legPen, 70, 155, 65, 220)
    $g.DrawLine($legPen, 100, 155, 105, 220)
    # Female figure (right)
    $g.FillEllipse($skin, 149, 30, 45, 45)
    $g.DrawEllipse($pen, 149, 30, 45, 45)
    # Dress shape
    $dressPts = @(
        (New-Object System.Drawing.Point(149, 75)),
        (New-Object System.Drawing.Point(194, 75)),
        (New-Object System.Drawing.Point(215, 200)),
        (New-Object System.Drawing.Point(128, 200))
    )
    $g.FillPolygon($pink, $dressPts)
    $g.DrawPolygon($pen, $dressPts)
    $pen.Dispose(); $blue.Dispose(); $pink.Dispose(); $skin.Dispose(); $legPen.Dispose()
}

# ==================================================
# ACTIONS
# ==================================================

# play
Create-PNG "play" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $ball = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,87,34))
    $line = Get-Pen ([System.Drawing.Color]::White) 4
    # Big colourful ball
    $g.FillEllipse($ball, 55, 55, 146, 146)
    $g.DrawEllipse($pen, 55, 55, 146, 146)
    # Ball seams
    $g.DrawArc($pen, 55, 90, 146, 80, 0, 180)
    $g.DrawArc($pen, 75, 55, 106, 146, 90, 180)
    # Highlight
    $shine = Get-Brush ([System.Drawing.Color]::FromArgb(160,255,255,255))
    $g.FillEllipse($shine, 82, 72, 35, 28)
    $pen.Dispose(); $ball.Dispose(); $line.Dispose(); $shine.Dispose()
}

# run
Create-PNG "run" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    # Head
    $g.FillEllipse($skin, 140, 25, 60, 60)
    $g.DrawEllipse($pen, 140, 25, 60, 60)
    # Body
    $bodyPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,229,57,53)) 20
    $g.DrawLine($bodyPen, 162, 85, 115, 158)
    # Arms
    $armPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,161,110,75)) 14
    $g.DrawLine($armPen, 148, 100, 100, 68)  # one arm back
    $g.DrawLine($armPen, 148, 115, 188, 90)  # one arm forward
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,161,110,75)) 16
    $g.DrawLine($legPen, 115, 158, 72, 215)
    $g.DrawLine($legPen, 115, 158, 160, 210)
    $g.DrawLine($legPen, 160, 210, 185, 185)
    # Motion lines
    $motPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 5
    $g.DrawLine($motPen, 20, 80, 75, 80)
    $g.DrawLine($motPen, 30, 100, 80, 100)
    $g.DrawLine($motPen, 40, 120, 85, 120)
    $pen.Dispose(); $skin.Dispose(); $shirt.Dispose(); $bodyPen.Dispose(); $armPen.Dispose(); $legPen.Dispose(); $motPen.Dispose()
}

# walk
Create-PNG "walk" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    # Head
    $g.FillEllipse($skin, 98, 28, 60, 60)
    $g.DrawEllipse($pen, 98, 28, 60, 60)
    # Body walking stick figure style
    $bodyPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,30,136,229)) 18
    $g.DrawLine($bodyPen, 128, 88, 128, 162)
    # Arms swinging
    $armPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,161,110,75)) 14
    $g.DrawLine($armPen, 128, 100, 82, 138)
    $g.DrawLine($armPen, 128, 100, 175, 128)
    # Legs striding
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,30,136,229)) 16
    $g.DrawLine($legPen, 128, 162, 95, 225)
    $g.DrawLine($legPen, 128, 162, 165, 220)
    $pen.Dispose(); $skin.Dispose(); $bodyPen.Dispose(); $armPen.Dispose(); $legPen.Dispose()
}

# wash
Create-PNG "wash" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $water = Get-Brush ([System.Drawing.Color]::FromArgb(255,41,182,246))
    $basin = Get-Brush ([System.Drawing.Color]::FromArgb(255,236,236,236))
    # Sink/basin
    $basinPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $basinPath.AddLine(30, 155, 226, 155)
    $basinPath.AddLine(226, 155, 206, 225)
    $basinPath.AddLine(206, 225, 50, 225)
    $basinPath.CloseFigure()
    $g.FillPath($basin, $basinPath)
    $g.DrawPath($pen, $basinPath)
    # Water in basin
    $waterRect = New-Object System.Drawing.RectangleF(50, 175, 156, 45)
    $g.FillRectangle($water, 50, 175, 156, 45)
    # Hands being washed
    $g.FillEllipse($skin, 78, 138, 50, 28)
    $g.DrawEllipse($pen, 78, 138, 50, 28)
    $g.FillEllipse($skin, 128, 138, 50, 28)
    $g.DrawEllipse($pen, 128, 138, 50, 28)
    # Water drops from tap
    $tap = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 8
    $g.DrawLine($tap, 128, 80, 128, 148)
    $g.DrawLine($tap, 118, 90, 138, 90)
    $drop1 = Get-Brush ([System.Drawing.Color]::FromArgb(255,3,169,244))
    $g.FillEllipse($drop1, 122, 100, 12, 16)
    $pen.Dispose(); $skin.Dispose(); $water.Dispose(); $basin.Dispose(); $tap.Dispose(); $drop1.Dispose(); $basinPath.Dispose()
}

# read
Create-PNG "read" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $bookCover = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $pages = Get-Brush ([System.Drawing.Color]::White)
    # Open book
    $g.FillRectangle($pages, 28, 100, 90, 130)
    $g.DrawRectangle($pen, 28, 100, 90, 130)
    $g.FillRectangle($pages, 138, 100, 90, 130)
    $g.DrawRectangle($pen, 138, 100, 90, 130)
    $g.DrawLine($pen, 128, 100, 128, 230)
    # Bottom covers
    $g.FillRectangle($bookCover, 22, 225, 102, 12)
    $g.FillRectangle($bookCover, 132, 225, 102, 12)
    # Page lines
    $linePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 4
    $g.DrawLine($linePen, 40, 120, 105, 120)
    $g.DrawLine($linePen, 40, 138, 105, 138)
    $g.DrawLine($linePen, 40, 156, 105, 156)
    $g.DrawLine($linePen, 150, 120, 215, 120)
    $g.DrawLine($linePen, 150, 138, 215, 138)
    $g.DrawLine($linePen, 150, 156, 215, 156)
    # Head peeking above book
    $g.FillEllipse($skin, 88, 32, 80, 80)
    $g.DrawEllipse($pen, 88, 32, 80, 80)
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $g.FillEllipse($eye, 108, 58, 10, 10)
    $g.FillEllipse($eye, 138, 58, 10, 10)
    $pen.Dispose(); $skin.Dispose(); $bookCover.Dispose(); $pages.Dispose(); $linePen.Dispose(); $eye.Dispose()
}

# write
Create-PNG "write" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $paper = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,253,231))
    $pencilYellow = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $pencilTip = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    # Paper with lines
    $g.FillRectangle($paper, 30, 40, 156, 195)
    $g.DrawRectangle($pen, 30, 40, 156, 195)
    $linePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 3
    for ($y = 65; $y -le 200; $y += 25) {
        $g.DrawLine($linePen, 45, $y, 170, $y)
    }
    # Pencil diagonal across corner
    $pencilPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pencilPath.AddLine(160, 35, 185, 60)
    $pencilPath.AddLine(185, 60, 228, 205)
    $pencilPath.AddLine(228, 205, 205, 210)
    $pencilPath.AddLine(205, 210, 155, 55)
    $pencilPath.CloseFigure()
    $g.FillPath($pencilYellow, $pencilPath)
    $g.DrawPath($pen, $pencilPath)
    # Pencil tip
    $tipPts = @(
        (New-Object System.Drawing.Point(205, 210)),
        (New-Object System.Drawing.Point(228, 205)),
        (New-Object System.Drawing.Point(218, 235))
    )
    $g.FillPolygon($pencilTip, $tipPts)
    $g.DrawPolygon($pen, $tipPts)
    $pen.Dispose(); $paper.Dispose(); $pencilYellow.Dispose(); $pencilTip.Dispose(); $skin.Dispose(); $linePen.Dispose(); $pencilPath.Dispose()
}

# listen
Create-PNG "listen" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $teal = Get-Brush ([System.Drawing.Color]::FromArgb(255,0,150,136))
    # Head
    $g.FillEllipse($skin, 80, 35, 96, 96)
    $g.DrawEllipse($pen, 80, 35, 96, 96)
    # Large ear highlight
    $ear = Get-Brush ([System.Drawing.Color]::FromArgb(255,210,140,100))
    $g.FillEllipse($ear, 160, 60, 38, 55)
    $g.DrawEllipse($pen, 160, 60, 38, 55)
    # Sound waves radiating from ear
    $wave1 = Get-Pen ([System.Drawing.Color]::FromArgb(255,0,150,136)) 6
    $wave2 = Get-Pen ([System.Drawing.Color]::FromArgb(255,0,150,136)) 5
    $wave3 = Get-Pen ([System.Drawing.Color]::FromArgb(255,0,150,136)) 4
    $g.DrawArc($wave1, 180, 55, 35, 65, 300, 120)
    $g.DrawArc($wave2, 195, 48, 45, 80, 305, 110)
    $g.DrawArc($wave3, 210, 40, 55, 96, 308, 104)
    # Shoulders/body
    $g.FillRectangle($teal, 62, 131, 132, 80)
    $g.DrawRectangle($pen, 62, 131, 132, 80)
    $pen.Dispose(); $skin.Dispose(); $teal.Dispose(); $ear.Dispose(); $wave1.Dispose(); $wave2.Dispose(); $wave3.Dispose()
}

# draw
Create-PNG "draw" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $paper = Get-Brush ([System.Drawing.Color]::White)
    $star1 = Get-Brush ([System.Drawing.Color]::FromArgb(255,233,30,99))
    $star2 = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,150,243))
    $star3 = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))
    $crayon = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,87,34))
    # Canvas/paper
    $g.FillRectangle($paper, 22, 22, 180, 155)
    $g.DrawRectangle($pen, 22, 22, 180, 155)
    # Child's drawing on canvas
    $g.FillEllipse($star1, 50, 50, 40, 40)
    $g.FillEllipse($star2, 100, 45, 50, 50)
    $g.FillEllipse($star3, 58, 100, 38, 38)
    # Sun in top right
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,214,0))
    $g.FillEllipse($sun, 145, 40, 40, 40)
    # Crayon in hand
    $crayonPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $crayonPath.AddLine(170, 165, 195, 145)
    $crayonPath.AddLine(195, 145, 235, 215)
    $crayonPath.AddLine(235, 215, 215, 228)
    $crayonPath.CloseFigure()
    $g.FillPath($crayon, $crayonPath)
    $g.DrawPath($pen, $crayonPath)
    # Crayon tip
    $tipPts = @(
        (New-Object System.Drawing.Point(215, 228)),
        (New-Object System.Drawing.Point(235, 215)),
        (New-Object System.Drawing.Point(225, 248))
    )
    $g.FillPolygon([System.Drawing.Brushes]::SandyBrown, $tipPts)
    $pen.Dispose(); $paper.Dispose(); $star1.Dispose(); $star2.Dispose(); $star3.Dispose(); $crayon.Dispose(); $sun.Dispose(); $crayonPath.Dispose()
}

# ==================================================
# BODY & HEALTH
# ==================================================

# head
Create-PNG "head" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $hair = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $eyeWhite = Get-Brush ([System.Drawing.Color]::White)
    $eyeDark = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    # Head face
    $g.FillEllipse($skin, 48, 45, 160, 170)
    $g.DrawEllipse($pen, 48, 45, 160, 170)
    # Hair
    $g.FillPie($hair, 48, 40, 160, 110, 180, 180)
    # Eyes
    $g.FillEllipse($eyeWhite, 80, 110, 36, 36)
    $g.FillEllipse($eyeWhite, 140, 110, 36, 36)
    $g.DrawEllipse($pen, 80, 110, 36, 36)
    $g.DrawEllipse($pen, 140, 110, 36, 36)
    $g.FillEllipse($eyeDark, 92, 122, 14, 14)
    $g.FillEllipse($eyeDark, 152, 122, 14, 14)
    # Nose
    $g.DrawArc($pen, 116, 148, 24, 18, 0, 180)
    # Smile
    $g.DrawArc($pen, 96, 158, 64, 38, 20, 140)
    # Arrow pointing to head
    $arrowPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,123,31,162)) 7
    $g.DrawLine($arrowPen, 218, 80, 196, 100)
    $g.DrawLine($arrowPen, 218, 80, 196, 62)
    $g.DrawLine($arrowPen, 196, 62, 218, 80)
    $pen.Dispose(); $skin.Dispose(); $hair.Dispose(); $eyeWhite.Dispose(); $eyeDark.Dispose(); $arrowPen.Dispose()
}

# eye
Create-PNG "eye" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 8
    $white = Get-Brush ([System.Drawing.Color]::White)
    $iris = Get-Brush ([System.Drawing.Color]::FromArgb(255,30,136,229))
    $pupil = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    # Eye socket area
    $g.FillEllipse($skin, 28, 70, 200, 116)
    # Eyeball
    $eyePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $eyePath.AddArc(28, 80, 200, 100, 180, 180)
    $eyePath.AddArc(28, 80, 200, 100, 0, 180)
    $eyePath.CloseFigure()
    $g.FillPath($white, $eyePath)
    # Iris
    $g.FillEllipse($iris, 88, 90, 80, 80)
    $g.DrawEllipse($pen, 88, 90, 80, 80)
    # Pupil
    $g.FillEllipse($pupil, 112, 114, 32, 32)
    # Shine dot
    $shine = Get-Brush ([System.Drawing.Color]::White)
    $g.FillEllipse($shine, 120, 118, 10, 10)
    # Eyelid outlines
    $g.DrawPath($pen, $eyePath)
    # Lashes (top)
    for ($i = 0; $i -lt 7; $i++) {
        $x = 48 + $i * 26
        $g.DrawLine($pen, $x, 80, ($x - 4 + $i * 2), 55)
    }
    $pen.Dispose(); $white.Dispose(); $iris.Dispose(); $pupil.Dispose(); $skin.Dispose(); $shine.Dispose(); $eyePath.Dispose()
}

# ear
Create-PNG "ear" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $inner = Get-Brush ([System.Drawing.Color]::FromArgb(255,210,140,100))
    # Outer ear shape
    $earPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $earPath.AddArc(40, 40, 140, 176, 90, 240)
    $earPath.AddLine(108, 45, 108, 216)
    $earPath.CloseFigure()
    $g.FillPath($skin, $earPath)
    $g.DrawPath($pen, $earPath)
    # Inner ear spiral
    $g.DrawArc($pen, 60, 75, 80, 106, 100, 200)
    $g.DrawArc($pen, 75, 95, 55, 70, 90, 200)
    $g.DrawArc($pen, 88, 110, 32, 40, 80, 200)
    # Earlobe
    $g.FillEllipse($skin, 60, 190, 60, 40)
    $g.DrawEllipse($pen, 60, 190, 60, 40)
    # Sound wave icon outside
    $wavePen = Get-Pen ([System.Drawing.Color]::FromArgb(255,123,31,162)) 5
    $g.DrawArc($wavePen, 185, 75, 30, 55, 300, 120)
    $g.DrawArc($wavePen, 195, 60, 42, 80, 305, 110)
    $pen.Dispose(); $skin.Dispose(); $inner.Dispose(); $earPath.Dispose(); $wavePen.Dispose()
}

# mouth
Create-PNG "mouth" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,161,110,75))
    $lips = Get-Brush ([System.Drawing.Color]::FromArgb(255,233,30,99))
    $teeth = Get-Brush ([System.Drawing.Color]::White)
    $tongue = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,98,146))
    # Face lower portion
    $g.FillEllipse($skin, 28, 35, 200, 186)
    # Open mouth
    $mouthPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $mouthPath.AddArc(48, 110, 160, 110, 0, 180)
    $mouthPath.CloseFigure()
    $g.FillPath($lips, $mouthPath)
    $g.DrawPath($pen, $mouthPath)
    # Upper lip arc
    $g.DrawArc($pen, 48, 90, 160, 45, 180, 180)
    # Teeth inside
    $g.FillRectangle($teeth, 52, 120, 152, 40)
    $g.DrawRectangle($pen, 52, 120, 152, 40)
    # Tooth dividers
    $tPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 3
    for ($x = 80; $x -lt 200; $x += 28) { $g.DrawLine($tPen, $x, 120, $x, 160) }
    # Tongue
    $g.FillEllipse($tongue, 72, 155, 112, 55)
    $g.DrawEllipse($pen, 72, 155, 112, 55)
    $pen.Dispose(); $skin.Dispose(); $lips.Dispose(); $teeth.Dispose(); $tongue.Dispose(); $mouthPath.Dispose(); $tPen.Dispose()
}

# teeth
Create-PNG "teeth" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $white = Get-Brush ([System.Drawing.Color]::White)
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,98,146)) # Gums
    $brush = Get-Brush ([System.Drawing.Color]::FromArgb(255,92,107,192))
    # Gum base top
    $g.FillRectangle($pink, 30, 55, 196, 30)
    $g.DrawRectangle($pen, 30, 55, 196, 30)
    # Top teeth
    for ($i = 0; $i -lt 6; $i++) {
        $g.FillRectangle($white, (35 + $i * 32), 82, 28, 55)
        $g.DrawRectangle($pen, (35 + $i * 32), 82, 28, 55)
    }
    # Gum base bottom
    $g.FillRectangle($pink, 30, 175, 196, 25)
    $g.DrawRectangle($pen, 30, 175, 196, 25)
    # Bottom teeth
    for ($i = 0; $i -lt 6; $i++) {
        $g.FillRectangle($white, (35 + $i * 32), 125, 28, 50)
        $g.DrawRectangle($pen, (35 + $i * 32), 125, 28, 50)
    }
    # Toothbrush overlapping
    $g.FillRectangle($brush, 175, 175, 60, 55)
    $g.DrawRectangle($pen, 175, 175, 60, 55)
    $bristlePen = Get-Pen ([System.Drawing.Color]::White) 3
    for ($i = 0; $i -lt 4; $i++) {
        $g.DrawLine($bristlePen, (183 + $i * 14), 175, (183 + $i * 14), 200)
    }
    $pen.Dispose(); $white.Dispose(); $pink.Dispose(); $brush.Dispose(); $bristlePen.Dispose()
}

# hand
Create-PNG "hand" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,210,156,108))
    # Palm
    $g.FillRectangle($skin, 60, 130, 136, 95)
    $g.DrawRectangle($pen, 60, 130, 136, 95)
    # 4 fingers
    $g.FillRectangle($skin, 60, 52, 28, 82)
    $g.DrawRectangle($pen, 60, 52, 28, 82)
    $g.DrawArc($pen, 60, 46, 28, 18, 180, 180)
    $g.FillRectangle($skin, 94, 40, 28, 94)
    $g.DrawRectangle($pen, 94, 40, 28, 94)
    $g.DrawArc($pen, 94, 34, 28, 18, 180, 180)
    $g.FillRectangle($skin, 128, 45, 28, 89)
    $g.DrawRectangle($pen, 128, 45, 28, 89)
    $g.DrawArc($pen, 128, 39, 28, 18, 180, 180)
    $g.FillRectangle($skin, 162, 55, 28, 79)
    $g.DrawRectangle($pen, 162, 55, 28, 79)
    $g.DrawArc($pen, 162, 49, 28, 18, 180, 180)
    # Thumb
    $g.FillRectangle($skin, 28, 130, 36, 22)
    $g.DrawRectangle($pen, 28, 130, 36, 22)
    $g.FillRectangle($skin, 28, 100, 22, 35)
    $g.DrawRectangle($pen, 28, 100, 22, 35)
    $g.DrawArc($pen, 28, 94, 22, 18, 180, 180)
    $pen.Dispose(); $skin.Dispose()
}

# foot
Create-PNG "foot" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,210,156,108))
    # Foot sole
    $footPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $footPath.AddArc(30, 150, 170, 90, 120, 240)
    $footPath.AddLine(35, 185, 175, 140)
    $footPath.AddArc(120, 55, 110, 95, 0, 90)
    $footPath.CloseFigure()
    $g.FillPath($skin, $footPath)
    $g.DrawPath($pen, $footPath)
    # 5 toes
    $g.FillEllipse($skin, 30, 42, 32, 32)
    $g.DrawEllipse($pen, 30, 42, 32, 32)
    $g.FillEllipse($skin, 68, 28, 32, 32)
    $g.DrawEllipse($pen, 68, 28, 32, 32)
    $g.FillEllipse($skin, 108, 22, 30, 30)
    $g.DrawEllipse($pen, 108, 22, 30, 30)
    $g.FillEllipse($skin, 148, 28, 28, 28)
    $g.DrawEllipse($pen, 148, 28, 28, 28)
    $g.FillEllipse($skin, 184, 42, 26, 26)
    $g.DrawEllipse($pen, 184, 42, 26, 26)
    $pen.Dispose(); $skin.Dispose(); $footPath.Dispose()
}

# stomach
Create-PNG "stomach" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255,210,156,108))
    $shirt = Get-Brush ([System.Drawing.Color]::FromArgb(255,66,165,245))
    $ache = Get-Brush ([System.Drawing.Color]::FromArgb(200,229,57,53))
    # Body silhouette (front torso)
    $g.FillEllipse($skin, 55, 38, 146, 195)
    $g.DrawEllipse($pen, 55, 38, 146, 195)
    # Shirt collar/top
    $g.FillRectangle($shirt, 55, 38, 146, 90)
    # Highlighted stomach area (ache zone)
    $g.FillEllipse($ache, 78, 130, 100, 85)
    $g.DrawEllipse($pen, 78, 130, 100, 85)
    # Pain lightning bolt
    $boltPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,229,57,53)) 6
    $boltPts = @(
        (New-Object System.Drawing.Point(120, 140)),
        (New-Object System.Drawing.Point(105, 165)),
        (New-Object System.Drawing.Point(118, 165)),
        (New-Object System.Drawing.Point(103, 195))
    )
    $g.DrawLines($boltPen, $boltPts)
    $pen.Dispose(); $skin.Dispose(); $shirt.Dispose(); $ache.Dispose(); $boltPen.Dispose()
}

# medicine
Create-PNG "medicine" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $bottle = Get-Brush ([System.Drawing.Color]::FromArgb(220,179,229,252))
    $cap = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $pillRed = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53))
    $pillWhite = Get-Brush ([System.Drawing.Color]::White)
    # Bottle body
    $bottlePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $bottlePath.AddArc(65, 80, 110, 140, 0, 360)
    $g.FillPath($bottle, $bottlePath)
    $g.FillRectangle($bottle, 65, 80, 110, 100)
    $g.DrawRectangle($pen, 65, 80, 110, 100)
    $g.DrawArc($pen, 65, 140, 110, 80, 0, 180)
    # Bottle neck
    $g.FillRectangle($bottle, 88, 42, 64, 42)
    $g.DrawRectangle($pen, 88, 42, 64, 42)
    # Cap
    $g.FillRectangle($cap, 80, 28, 80, 20)
    $g.DrawRectangle($pen, 80, 28, 80, 20)
    # Cross / Rx symbol on bottle
    $crossPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 9
    $g.DrawLine($crossPen, 120, 105, 120, 165)
    $g.DrawLine($crossPen, 90, 135, 150, 135)
    # Pills scattered outside
    $g.FillEllipse($pillRed, 188, 158, 40, 22)
    $g.DrawEllipse($pen, 188, 158, 40, 22)
    $g.DrawLine($pen, 208, 158, 208, 180)
    $g.FillEllipse($pillWhite, 18, 158, 40, 22)
    $g.DrawEllipse($pen, 18, 158, 40, 22)
    $g.DrawLine($pen, 38, 158, 38, 180)
    $pen.Dispose(); $bottle.Dispose(); $cap.Dispose(); $pillRed.Dispose(); $pillWhite.Dispose(); $crossPen.Dispose(); $bottlePath.Dispose()
}

# ==================================================
# ANIMALS
# ==================================================

# dog
Create-PNG "dog" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $fur = Get-Brush ([System.Drawing.Color]::FromArgb(255,188,143,90))
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,121,85,72))
    $nose = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    # Body
    $g.FillEllipse($fur, 38, 115, 150, 100)
    $g.DrawEllipse($pen, 38, 115, 150, 100)
    # Head
    $g.FillEllipse($fur, 110, 45, 100, 90)
    $g.DrawEllipse($pen, 110, 45, 100, 90)
    # Snout
    $g.FillEllipse($fur, 148, 90, 62, 42)
    $g.DrawEllipse($pen, 148, 90, 62, 42)
    # Nose
    $g.FillEllipse($nose, 165, 95, 26, 18)
    # Eyes
    $g.FillEllipse($nose, 130, 60, 14, 14)
    $g.FillEllipse([System.Drawing.Brushes]::White, 133, 62, 5, 5)
    # Floppy ears
    $earPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $earPath.AddArc(110, 38, 40, 55, 270, 180)
    $g.FillPath($dark, $earPath)
    $g.DrawPath($pen, $earPath)
    $earPath2 = New-Object System.Drawing.Drawing2D.GraphicsPath
    $earPath2.AddArc(168, 36, 42, 55, 270, 180)
    $g.FillPath($dark, $earPath2)
    $g.DrawPath($pen, $earPath2)
    # Tail
    $tailPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,188,143,90)) 12
    $g.DrawArc($tailPen, 10, 90, 65, 75, 20, 200)
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,188,143,90)) 16
    $g.DrawLine($legPen, 72, 195, 65, 240)
    $g.DrawLine($legPen, 112, 205, 108, 240)
    $g.DrawLine($legPen, 152, 205, 156, 240)
    $pen.Dispose(); $fur.Dispose(); $dark.Dispose(); $nose.Dispose(); $tailPen.Dispose(); $legPen.Dispose(); $earPath.Dispose(); $earPath2.Dispose()
}

# cat
Create-PNG "cat" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $fur = Get-Brush ([System.Drawing.Color]::FromArgb(255,189,189,189))
    $stripe = Get-Brush ([System.Drawing.Color]::FromArgb(255,117,117,117))
    $nose = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,98,146))
    $eyeGreen = Get-Brush ([System.Drawing.Color]::FromArgb(255,67,160,71))
    # Body
    $g.FillEllipse($fur, 42, 128, 138, 95)
    $g.DrawEllipse($pen, 42, 128, 138, 95)
    # Head
    $g.FillEllipse($fur, 68, 45, 120, 110)
    $g.DrawEllipse($pen, 68, 45, 120, 110)
    # Ears (triangles)
    $earL = @(
        (New-Object System.Drawing.Point(72, 55)),
        (New-Object System.Drawing.Point(58, 18)),
        (New-Object System.Drawing.Point(105, 50))
    )
    $earR = @(
        (New-Object System.Drawing.Point(186, 55)),
        (New-Object System.Drawing.Point(198, 18)),
        (New-Object System.Drawing.Point(152, 50))
    )
    $g.FillPolygon($fur, $earL)
    $g.DrawPolygon($pen, $earL)
    $g.FillPolygon($fur, $earR)
    $g.DrawPolygon($pen, $earR)
    # Pink inner ear
    $innerEarL = @(
        (New-Object System.Drawing.Point(78, 52)),
        (New-Object System.Drawing.Point(68, 28)),
        (New-Object System.Drawing.Point(100, 52))
    )
    $innerEarR = @(
        (New-Object System.Drawing.Point(178, 52)),
        (New-Object System.Drawing.Point(188, 28)),
        (New-Object System.Drawing.Point(156, 52))
    )
    $g.FillPolygon($nose, $innerEarL)
    $g.FillPolygon($nose, $innerEarR)
    # Eyes
    $g.FillEllipse($eyeGreen, 88, 90, 26, 20)
    $g.FillEllipse($eyeGreen, 146, 90, 26, 20)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 97, 94, 8, 13)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 155, 94, 8, 13)
    # Nose & mouth
    $g.FillPolygon($nose, @((New-Object System.Drawing.Point(122,128)),(New-Object System.Drawing.Point(134,128)),(New-Object System.Drawing.Point(128,136))))
    $g.DrawArc($pen, 110, 130, 20, 16, 0, 180)
    $g.DrawArc($pen, 130, 130, 20, 16, 0, 180)
    # Whiskers
    $whiskerPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 3
    $g.DrawLine($whiskerPen, 78, 122, 40, 112)
    $g.DrawLine($whiskerPen, 78, 130, 40, 130)
    $g.DrawLine($whiskerPen, 178, 122, 216, 112)
    $g.DrawLine($whiskerPen, 178, 130, 216, 130)
    # Curvy tail
    $tailPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 12
    $g.DrawArc($tailPen, 165, 165, 70, 85, 0, 220)
    $pen.Dispose(); $fur.Dispose(); $stripe.Dispose(); $nose.Dispose(); $eyeGreen.Dispose(); $whiskerPen.Dispose(); $tailPen.Dispose()
}

# cow
Create-PNG "cow" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $white = Get-Brush ([System.Drawing.Color]::White)
    $spot = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    $pink = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,98,146))
    $horn = Get-Brush ([System.Drawing.Color]::FromArgb(255,245,197,112))
    # Body
    $g.FillEllipse($white, 28, 120, 168, 100)
    $g.DrawEllipse($pen, 28, 120, 168, 100)
    # Black spots on body
    $g.FillEllipse($spot, 55, 130, 42, 35)
    $g.FillEllipse($spot, 140, 155, 38, 30)
    # Head
    $g.FillEllipse($white, 128, 42, 100, 85)
    $g.DrawEllipse($pen, 128, 42, 100, 85)
    # Snout/muzzle
    $g.FillEllipse($pink, 155, 90, 72, 42)
    $g.DrawEllipse($pen, 155, 90, 72, 42)
    # Nostrils
    $g.FillEllipse($spot, 168, 102, 12, 10)
    $g.FillEllipse($spot, 196, 102, 12, 10)
    # Eyes
    $g.FillEllipse($spot, 142, 56, 14, 14)
    $g.FillEllipse([System.Drawing.Brushes]::White, 145, 58, 5, 5)
    # Horns
    $hornPts1 = @((New-Object System.Drawing.Point(148,48)),(New-Object System.Drawing.Point(135,20)),(New-Object System.Drawing.Point(160,30)))
    $hornPts2 = @((New-Object System.Drawing.Point(196,42)),(New-Object System.Drawing.Point(218,18)),(New-Object System.Drawing.Point(215,42)))
    $g.FillPolygon($horn, $hornPts1)
    $g.FillPolygon($horn, $hornPts2)
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::White) 14
    $g.DrawLine($legPen, 65, 210, 60, 250)
    $g.DrawLine($legPen, 105, 212, 102, 252)
    $g.DrawLine($legPen, 155, 212, 158, 252)
    $g.DrawLine($legPen, 188, 208, 192, 248)
    $g.DrawLine($pen, 65, 210, 60, 250)
    $g.DrawLine($pen, 105, 212, 102, 252)
    $g.DrawLine($pen, 155, 212, 158, 252)
    $g.DrawLine($pen, 188, 208, 192, 248)
    $pen.Dispose(); $white.Dispose(); $spot.Dispose(); $pink.Dispose(); $horn.Dispose(); $legPen.Dispose()
}

# sheep
Create-PNG "sheep" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $wool = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,240,230))
    $face = Get-Brush ([System.Drawing.Color]::FromArgb(255,189,189,189))
    # Fluffy body (multiple overlapping circles = wool texture)
    $g.FillEllipse($wool, 42, 100, 172, 105)
    $g.FillEllipse($wool, 30, 115, 80, 80)
    $g.FillEllipse($wool, 80, 90, 85, 85)
    $g.FillEllipse($wool, 148, 90, 82, 82)
    $g.FillEllipse($wool, 170, 112, 70, 70)
    $g.DrawEllipse($pen, 42, 100, 172, 105)
    # Head
    $g.FillEllipse($face, 90, 35, 76, 75)
    $g.DrawEllipse($pen, 90, 35, 76, 75)
    # Ears
    $g.FillEllipse($face, 70, 48, 28, 42)
    $g.DrawEllipse($pen, 70, 48, 28, 42)
    $g.FillEllipse($face, 158, 48, 28, 42)
    $g.DrawEllipse($pen, 158, 48, 28, 42)
    # Eyes and nose
    $g.FillEllipse([System.Drawing.Brushes]::Black, 108, 60, 11, 11)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 137, 60, 11, 11)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 122, 82, 12, 8)
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,189,189,189)) 14
    $g.DrawLine($legPen, 78, 195, 68, 245)
    $g.DrawLine($legPen, 115, 200, 110, 245)
    $g.DrawLine($legPen, 148, 200, 152, 245)
    $g.DrawLine($legPen, 182, 192, 190, 245)
    $g.DrawLine($pen, 78, 195, 68, 245)
    $g.DrawLine($pen, 115, 200, 110, 245)
    $g.DrawLine($pen, 148, 200, 152, 245)
    $g.DrawLine($pen, 182, 192, 190, 245)
    $pen.Dispose(); $wool.Dispose(); $face.Dispose(); $legPen.Dispose()
}

# chicken_animal
Create-PNG "chicken_animal" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $feather = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,245,210))
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255,229,57,53)) # Comb & wattle
    $beak = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,167,38))
    $eye = Get-Brush ([System.Drawing.Color]::FromArgb(255,33,33,33))
    # Body
    $g.FillEllipse($feather, 40, 120, 155, 105)
    $g.DrawEllipse($pen, 40, 120, 155, 105)
    # Head
    $g.FillEllipse($feather, 130, 55, 80, 80)
    $g.DrawEllipse($pen, 130, 55, 80, 80)
    # Red comb on top
    $g.FillEllipse($red, 140, 38, 22, 28)
    $g.FillEllipse($red, 158, 32, 22, 28)
    $g.FillEllipse($red, 174, 38, 22, 28)
    # Red wattle under beak
    $g.FillEllipse($red, 148, 110, 20, 28)
    # Beak
    $beakPts = @(
        (New-Object System.Drawing.Point(208, 88)),
        (New-Object System.Drawing.Point(238, 98)),
        (New-Object System.Drawing.Point(208, 108))
    )
    $g.FillPolygon($beak, $beakPts)
    $g.DrawPolygon($pen, $beakPts)
    # Eye
    $g.FillEllipse($eye, 190, 78, 14, 14)
    $g.FillEllipse([System.Drawing.Brushes]::White, 193, 80, 5, 5)
    # Wing detail
    $g.DrawArc($pen, 45, 125, 130, 90, 200, 130)
    # Tail feathers
    $tailPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,188,143,90)) 8
    $g.DrawLine($tailPen, 42, 150, 18, 118)
    $g.DrawLine($tailPen, 42, 160, 15, 145)
    $g.DrawLine($tailPen, 42, 170, 18, 185)
    # Legs/feet
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,167,38)) 10
    $g.DrawLine($legPen, 108, 218, 88, 252)
    $g.DrawLine($legPen, 88, 252, 62, 248)
    $g.DrawLine($legPen, 88, 252, 88, 256)
    $g.DrawLine($legPen, 148, 218, 158, 252)
    $g.DrawLine($legPen, 158, 252, 132, 248)
    $g.DrawLine($legPen, 158, 252, 158, 256)
    $pen.Dispose(); $feather.Dispose(); $red.Dispose(); $beak.Dispose(); $eye.Dispose(); $tailPen.Dispose(); $legPen.Dispose()
}

# bird
Create-PNG "bird" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $body = Get-Brush ([System.Drawing.Color]::FromArgb(255,66,165,245))  # Blue bird
    $wing = Get-Brush ([System.Drawing.Color]::FromArgb(255,21,101,192))
    $beak = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,167,38))
    $belly = Get-Brush ([System.Drawing.Color]::White)
    # Body
    $g.FillEllipse($body, 55, 90, 140, 115)
    $g.DrawEllipse($pen, 55, 90, 140, 115)
    # Belly
    $g.FillEllipse($belly, 80, 115, 90, 80)
    # Head
    $g.FillEllipse($body, 108, 38, 80, 75)
    $g.DrawEllipse($pen, 108, 38, 80, 75)
    # Eye
    $g.FillEllipse([System.Drawing.Brushes]::White, 162, 52, 18, 18)
    $g.DrawEllipse($pen, 162, 52, 18, 18)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 167, 57, 8, 8)
    # Beak
    $beakPts = @(
        (New-Object System.Drawing.Point(186, 82)),
        (New-Object System.Drawing.Point(220, 94)),
        (New-Object System.Drawing.Point(186, 104))
    )
    $g.FillPolygon($beak, $beakPts)
    $g.DrawPolygon($pen, $beakPts)
    # Wing
    $wingPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $wingPath.AddArc(22, 82, 100, 100, 90, 220)
    $wingPath.CloseFigure()
    $g.FillPath($wing, $wingPath)
    $g.DrawPath($pen, $wingPath)
    # Tail
    $tailPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $tailPath.AddLine(58, 175, 22, 210)
    $tailPath.AddLine(22, 210, 38, 230)
    $tailPath.AddLine(38, 230, 68, 198)
    $tailPath.CloseFigure()
    $g.FillPath($wing, $tailPath)
    $g.DrawPath($pen, $tailPath)
    # Feet / perch
    $perchPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,121,85,72)) 8
    $g.DrawLine($perchPen, 30, 230, 226, 230)
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,255,167,38)) 7
    $g.DrawLine($legPen, 118, 198, 105, 230)
    $g.DrawLine($legPen, 148, 198, 160, 230)
    $pen.Dispose(); $body.Dispose(); $wing.Dispose(); $beak.Dispose(); $belly.Dispose(); $wingPath.Dispose(); $tailPath.Dispose(); $perchPen.Dispose(); $legPen.Dispose()
}

# horse
Create-PNG "horse" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $fur = Get-Brush ([System.Drawing.Color]::FromArgb(255,165,120,82))
    $mane = Get-Brush ([System.Drawing.Color]::FromArgb(255,62,39,35))
    # Body
    $g.FillEllipse($fur, 30, 105, 178, 90)
    $g.DrawEllipse($pen, 30, 105, 178, 90)
    # Neck
    $neckPts = @(
        (New-Object System.Drawing.Point(170, 108)),
        (New-Object System.Drawing.Point(195, 60)),
        (New-Object System.Drawing.Point(220, 80)),
        (New-Object System.Drawing.Point(205, 130))
    )
    $g.FillPolygon($fur, $neckPts)
    $g.DrawPolygon($pen, $neckPts)
    # Head
    $g.FillEllipse($fur, 198, 28, 56, 80)
    $g.DrawEllipse($pen, 198, 28, 56, 80)
    # Mane
    $g.FillRectangle($mane, 188, 28, 28, 80)
    $g.DrawRectangle($pen, 188, 28, 28, 80)
    # Ear
    $earPts = @(
        (New-Object System.Drawing.Point(212, 30)),
        (New-Object System.Drawing.Point(206, 8)),
        (New-Object System.Drawing.Point(226, 22))
    )
    $g.FillPolygon($fur, $earPts)
    $g.DrawPolygon($pen, $earPts)
    # Eye & nostril
    $g.FillEllipse([System.Drawing.Brushes]::Black, 226, 50, 12, 12)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 238, 88, 8, 6)
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,165,120,82)) 16
    $g.DrawLine($legPen, 60, 188, 48, 250)
    $g.DrawLine($legPen, 100, 192, 92, 250)
    $g.DrawLine($legPen, 150, 190, 155, 250)
    $g.DrawLine($legPen, 188, 182, 198, 250)
    $g.DrawLine($pen, 60, 188, 48, 250)
    $g.DrawLine($pen, 100, 192, 92, 250)
    $g.DrawLine($pen, 150, 190, 155, 250)
    $g.DrawLine($pen, 188, 182, 198, 250)
    # Tail
    $tailPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,62,39,35)) 10
    $g.DrawArc($tailPen, 5, 90, 55, 90, 270, 200)
    $pen.Dispose(); $fur.Dispose(); $mane.Dispose(); $legPen.Dispose(); $tailPen.Dispose()
}

# donkey
Create-PNG "donkey" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $fur = Get-Brush ([System.Drawing.Color]::FromArgb(255,158,158,158)) # Gray donkey
    $dark = Get-Brush ([System.Drawing.Color]::FromArgb(255,97,97,97))
    # Body
    $g.FillEllipse($fur, 30, 112, 165, 90)
    $g.DrawEllipse($pen, 30, 112, 165, 90)
    # Neck
    $neckPts = @(
        (New-Object System.Drawing.Point(165, 115)),
        (New-Object System.Drawing.Point(185, 62)),
        (New-Object System.Drawing.Point(215, 80)),
        (New-Object System.Drawing.Point(200, 128))
    )
    $g.FillPolygon($fur, $neckPts)
    $g.DrawPolygon($pen, $neckPts)
    # Head (long face)
    $g.FillEllipse($fur, 195, 32, 50, 80)
    $g.DrawEllipse($pen, 195, 32, 50, 80)
    # Long ears
    $earPath1 = New-Object System.Drawing.Drawing2D.GraphicsPath
    $earPath1.AddArc(197, 8, 16, 38, 180, 180)
    $earPath1.CloseFigure()
    $g.FillPath($fur, $earPath1)
    $g.DrawPath($pen, $earPath1)
    $earPath2 = New-Object System.Drawing.Drawing2D.GraphicsPath
    $earPath2.AddArc(220, 6, 16, 38, 180, 180)
    $earPath2.CloseFigure()
    $g.FillPath($fur, $earPath2)
    $g.DrawPath($pen, $earPath2)
    # Eye & nostril
    $g.FillEllipse([System.Drawing.Brushes]::Black, 218, 52, 11, 11)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 230, 90, 8, 6)
    # Mane stripe
    $g.FillRectangle($dark, 182, 35, 16, 75)
    # Legs
    $legPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,158,158,158)) 14
    $g.DrawLine($legPen, 60, 194, 50, 248)
    $g.DrawLine($legPen, 98, 196, 90, 248)
    $g.DrawLine($legPen, 148, 196, 152, 248)
    $g.DrawLine($legPen, 182, 188, 190, 248)
    $g.DrawLine($pen, 60, 194, 50, 248)
    $g.DrawLine($pen, 98, 196, 90, 248)
    $g.DrawLine($pen, 148, 196, 152, 248)
    $g.DrawLine($pen, 182, 188, 190, 248)
    # Tail
    $tailPen = Get-Pen ([System.Drawing.Color]::FromArgb(255,97,97,97)) 8
    $g.DrawLine($tailPen, 32, 145, 16, 195)
    $g.DrawLine($tailPen, 16, 195, 10, 225)
    $pen.Dispose(); $fur.Dispose(); $dark.Dispose(); $legPen.Dispose(); $tailPen.Dispose(); $earPath1.Dispose(); $earPath2.Dispose()
}

# lion
Create-PNG "lion" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255,33,33,33)) 7
    $fur = Get-Brush ([System.Drawing.Color]::FromArgb(255,255,180,54))
    $mane = Get-Brush ([System.Drawing.Color]::FromArgb(255,194,120,28))
    $nose = Get-Brush ([System.Drawing.Color]::FromArgb(255,240,98,146))
    # Mane (large circle behind head)
    $g.FillEllipse($mane, 38, 42, 175, 175)
    $g.DrawEllipse($pen, 38, 42, 175, 175)
    # Face
    $g.FillEllipse($fur, 62, 62, 130, 130)
    $g.DrawEllipse($pen, 62, 62, 130, 130)
    # Eyes
    $g.FillEllipse([System.Drawing.Brushes]::Goldenrod, 85, 90, 28, 22)
    $g.FillEllipse([System.Drawing.Brushes]::Goldenrod, 140, 90, 28, 22)
    $g.DrawEllipse($pen, 85, 90, 28, 22)
    $g.DrawEllipse($pen, 140, 90, 28, 22)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 95, 95, 9, 12)
    $g.FillEllipse([System.Drawing.Brushes]::Black, 150, 95, 9, 12)
    # Snout / muzzle
    $g.FillEllipse($fur, 88, 128, 78, 52)
    $g.DrawEllipse($pen, 88, 128, 78, 52)
    # Nose
    $g.FillPolygon($nose, @((New-Object System.Drawing.Point(118,132)),(New-Object System.Drawing.Point(136,132)),(New-Object System.Drawing.Point(127,145))))
    # Mouth
    $g.DrawArc($pen, 102, 150, 26, 16, 0, 180)
    $g.DrawArc($pen, 128, 150, 26, 16, 0, 180)
    # Whisker dots
    $g.FillEllipse([System.Drawing.Brushes]::White, 90, 140, 6, 6)
    $g.FillEllipse([System.Drawing.Brushes]::White, 90, 152, 6, 6)
    $g.FillEllipse([System.Drawing.Brushes]::White, 158, 140, 6, 6)
    $g.FillEllipse([System.Drawing.Brushes]::White, 158, 152, 6, 6)
    # Body peeking below
    $g.FillEllipse($fur, 55, 188, 145, 60)
    $g.DrawEllipse($pen, 55, 188, 145, 60)
    $pen.Dispose(); $fur.Dispose(); $mane.Dispose(); $nose.Dispose()
}

Write-Output ""
Write-Output "All 38 new symbols generated successfully!"

