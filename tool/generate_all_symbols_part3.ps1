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

# --- FOOD ITEMS ---

# doro_wat (Rich Ethiopian chicken stew with boiled egg)
Create-PNG "doro_wat" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72)) # Traditional clay pot
    $wat = Get-Brush ([System.Drawing.Color]::FromArgb(255, 183, 28, 28)) # Berbere red stew
    $chicken = Get-Brush ([System.Drawing.Color]::FromArgb(255, 230, 81, 0)) # Golden chicken drumstick
    $egg = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 249, 196)) # Boiled egg

    # Bowl
    $g.FillPie($bowl, 35, 100, 186, 120, 0, 180)
    $g.DrawArc($pen, 35, 100, 186, 120, 0, 180)
    $g.FillEllipse($wat, 35, 85, 186, 50)
    $g.DrawEllipse($pen, 35, 85, 186, 50)

    # Chicken drumstick
    $g.FillEllipse($chicken, 65, 85, 75, 40)
    $g.DrawEllipse($pen, 65, 85, 75, 40)
    # Bone
    $g.FillRectangle([System.Drawing.Brushes]::White, 125, 95, 35, 14)
    $g.DrawRectangle($pen, 125, 95, 35, 14)

    # Boiled egg in stew
    $g.FillEllipse($egg, 140, 95, 45, 32)
    $g.DrawEllipse($pen, 140, 95, 45, 32)
    $g.FillEllipse([System.Drawing.Brushes]::Gold, 155, 103, 16, 16) # Yolk

    $pen.Dispose(); $bowl.Dispose(); $wat.Dispose(); $chicken.Dispose(); $egg.Dispose()
}

# wat (Generic rich Ethiopian stew)
Create-PNG "wat" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))
    $wat = Get-Brush ([System.Drawing.Color]::FromArgb(255, 198, 40, 40))

    $g.FillPie($bowl, 40, 100, 176, 120, 0, 180)
    $g.DrawArc($pen, 40, 100, 176, 120, 0, 180)
    $g.FillEllipse($wat, 40, 85, 176, 50)
    $g.DrawEllipse($pen, 40, 85, 176, 50)

    # Stew chunks
    $g.FillEllipse([System.Drawing.Brushes]::SaddleBrown, 75, 95, 30, 20)
    $g.FillEllipse([System.Drawing.Brushes]::DarkOrange, 125, 95, 35, 22)
    $g.FillEllipse([System.Drawing.Brushes]::Gold, 100, 105, 25, 16)

    # Steam rising
    $steam = Get-Pen ([System.Drawing.Color]::FromArgb(180, 180, 180, 180)) 5
    $g.DrawArc($steam, 95, 45, 20, 35, 270, 180)
    $g.DrawArc($steam, 135, 45, 20, 35, 90, 180)

    $pen.Dispose(); $bowl.Dispose(); $wat.Dispose(); $steam.Dispose()
}

# shiro (Warm orange chickpea stew)
Create-PNG "shiro" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $pot = Get-Brush ([System.Drawing.Color]::FromArgb(255, 78, 52, 46)) # Black/dark clay pot
    $shiro = Get-Brush ([System.Drawing.Color]::FromArgb(255, 239, 108, 0)) # Warm orange Shiro

    $g.FillPie($pot, 40, 100, 176, 120, 0, 180)
    $g.DrawArc($pen, 40, 100, 176, 120, 0, 180)
    $g.FillEllipse($shiro, 40, 85, 176, 50)
    $g.DrawEllipse($pen, 40, 85, 176, 50)

    # Shiro bubbles
    $g.FillEllipse([System.Drawing.Brushes]::OrangeRed, 85, 98, 14, 14)
    $g.FillEllipse([System.Drawing.Brushes]::OrangeRed, 130, 95, 18, 16)
    $g.FillEllipse([System.Drawing.Brushes]::OrangeRed, 160, 105, 12, 12)
    # Green jalapeño garnish
    $g.FillEllipse([System.Drawing.Brushes]::Green, 110, 102, 18, 10)

    $pen.Dispose(); $pot.Dispose(); $shiro.Dispose()
}

# tibs (Sizzling meat in pan)
Create-PNG "tibs" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $pan = Get-Brush ([System.Drawing.Color]::FromArgb(255, 66, 66, 66)) # Cast iron pan
    $meat = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $pep = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) # Green pepper

    # Pan
    $g.FillEllipse($pan, 35, 90, 186, 110)
    $g.DrawEllipse($pen, 35, 90, 186, 110)
    # Handle
    $g.FillRectangle($pan, 210, 135, 35, 18)
    $g.DrawRectangle($pen, 210, 135, 35, 18)

    # Sizzling meat cubes
    for ($i = 0; $i -lt 6; $i++) {
        $x = 65 + ($i % 3 * 38)
        $y = 115 + ([Math]::Floor($i / 3) * 32)
        $g.FillRectangle($meat, $x, $y, 30, 24)
        $g.DrawRectangle($pen, $x, $y, 30, 24)
    }
    # Pepper rings
    $g.FillEllipse($pep, 90, 135, 18, 12)
    $g.FillEllipse($pep, 150, 130, 20, 14)

    $pen.Dispose(); $pan.Dispose(); $meat.Dispose(); $pep.Dispose()
}

# dabo (Traditional round golden bread)
Create-PNG "dabo" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 62, 39, 35)) 7
    $crust = Get-Brush ([System.Drawing.Color]::FromArgb(255, 230, 124, 34)) # Golden-brown crust
    $crumb = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 236, 179)) # Soft bread crumb

    # Round artisan loaf
    $g.FillPie($crust, 35, 70, 186, 140, 180, 180)
    $g.DrawArc($pen, 35, 70, 186, 140, 180, 180)
    $g.FillRectangle($crust, 35, 140, 186, 45)
    $g.DrawLine($pen, 35, 140, 35, 185)
    $g.DrawLine($pen, 221, 140, 221, 185)
    $g.DrawLine($pen, 35, 185, 221, 185)

    # Baker's slash cuts on top
    $g.DrawArc($pen, 65, 85, 35, 45, 180, 140)
    $g.DrawArc($pen, 110, 75, 35, 55, 180, 140)
    $g.DrawArc($pen, 155, 85, 35, 45, 180, 140)

    $pen.Dispose(); $crust.Dispose(); $crumb.Dispose()
}

# gomen (Fresh Ethiopian steamed collard greens)
Create-PNG "gomen" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 238, 238))
    $green1 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 46, 125, 50))
    $green2 = Get-Brush ([System.Drawing.Color]::FromArgb(255, 102, 187, 106))

    $g.FillPie($bowl, 40, 105, 176, 110, 0, 180)
    $g.DrawArc($pen, 40, 105, 176, 110, 0, 180)

    # Leafy greens
    $g.FillEllipse($green1, 55, 90, 70, 50)
    $g.FillEllipse($green2, 110, 85, 80, 55)
    $g.FillEllipse($green1, 85, 105, 80, 45)
    $g.DrawEllipse($pen, 45, 90, 166, 45)

    $pen.Dispose(); $bowl.Dispose(); $green1.Dispose(); $green2.Dispose()
}

# pasta
Create-PNG "pasta" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 245, 245))
    $sauce = Get-Brush ([System.Drawing.Color]::FromArgb(255, 211, 47, 47))
    $pasta = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) 6

    $g.FillPie($bowl, 40, 100, 176, 120, 0, 180)
    $g.DrawArc($pen, 40, 100, 176, 120, 0, 180)

    # Tangled pasta noodles
    $g.DrawBezier($pasta, 55, 120, 95, 75, 140, 150, 195, 110)
    $g.DrawBezier($pasta, 65, 135, 110, 95, 130, 140, 185, 125)
    $g.DrawBezier($pasta, 80, 110, 120, 145, 160, 90, 190, 135)

    # Red tomato sauce dollop
    $g.FillEllipse($sauce, 100, 90, 56, 36)

    $pen.Dispose(); $bowl.Dispose(); $sauce.Dispose(); $pasta.Dispose()
}

# rice
Create-PNG "rice" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bowl = Get-Brush ([System.Drawing.Color]::FromArgb(255, 2, 136, 209)) # Blue ceramic bowl
    $rice = Get-Brush ([System.Drawing.Color]::White)

    # Mound of white rice
    $g.FillPie($rice, 50, 65, 156, 95, 180, 180)
    $g.DrawArc($pen, 50, 65, 156, 95, 180, 180)

    # Bowl
    $g.FillPie($bowl, 45, 95, 166, 120, 0, 180)
    $g.DrawArc($pen, 45, 95, 166, 120, 0, 180)

    $pen.Dispose(); $bowl.Dispose(); $rice.Dispose()
}

# scrambled_eggs
Create-PNG "scrambled_eggs" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $plate = Get-Brush ([System.Drawing.Color]::FromArgb(255, 240, 240, 240))
    $egg = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Golden eggs

    $g.FillEllipse($plate, 35, 80, 186, 120)
    $g.DrawEllipse($pen, 35, 80, 186, 120)

    # Fluffy scrambled egg folds
    $g.FillEllipse($egg, 65, 105, 55, 35)
    $g.FillEllipse($egg, 105, 95, 65, 45)
    $g.FillEllipse($egg, 135, 110, 55, 35)

    # Herbs
    $g.FillEllipse([System.Drawing.Brushes]::Green, 115, 105, 6, 10)
    $g.FillEllipse([System.Drawing.Brushes]::Green, 135, 115, 8, 6)

    $pen.Dispose(); $plate.Dispose(); $egg.Dispose()
}

# meat
Create-PNG "meat" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $redMeat = Get-Brush ([System.Drawing.Color]::FromArgb(255, 198, 40, 40))
    $bone = Get-Brush ([System.Drawing.Color]::White)

    # Steak cut
    $m = New-Object System.Drawing.Drawing2D.GraphicsPath
    $m.AddArc(50, 75, 110, 95, 120, 200)
    $m.AddArc(120, 85, 85, 85, 300, 180)
    $m.CloseFigure()
    $g.FillPath($redMeat, $m)
    $g.DrawPath($pen, $m)

    # T-bone / round marrow bone in center
    $g.FillEllipse($bone, 95, 110, 32, 32)
    $g.DrawEllipse($pen, 95, 110, 32, 32)
    $g.FillEllipse([System.Drawing.Brushes]::LightPink, 105, 120, 12, 12)

    $pen.Dispose(); $redMeat.Dispose(); $bone.Dispose(); $m.Dispose()
}

# potato
Create-PNG "potato" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 189, 142, 98)) # Potato skin brown

    # Large potato
    $g.FillEllipse($skin, 40, 90, 125, 85)
    $g.DrawEllipse($pen, 40, 90, 125, 85)
    # Small potato overlapping
    $g.FillEllipse($skin, 115, 110, 95, 75)
    $g.DrawEllipse($pen, 115, 110, 95, 75)

    # Potato eyes / dimples
    $dot = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))
    $g.FillEllipse($dot, 75, 115, 8, 5)
    $g.FillEllipse($dot, 105, 135, 7, 5)
    $g.FillEllipse($dot, 155, 130, 8, 5)

    $pen.Dispose(); $skin.Dispose(); $dot.Dispose()
}

# pizza
Create-PNG "pizza" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $crust = Get-Brush ([System.Drawing.Color]::FromArgb(255, 230, 124, 34))
    $cheese = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $pep = Get-Brush ([System.Drawing.Color]::FromArgb(255, 198, 40, 40))

    # Pizza slice triangle
    $slice = New-Object System.Drawing.Drawing2D.GraphicsPath
    $slice.AddLine(128, 45, 195, 190)
    $slice.AddArc(61, 165, 134, 45, 0, 180)
    $slice.AddLine(61, 190, 128, 45)
    $slice.CloseFigure()
    $g.FillPath($cheese, $slice)
    $g.DrawPath($pen, $slice)

    # Crust top arc
    $g.FillEllipse($crust, 61, 180, 134, 25)
    $g.DrawEllipse($pen, 61, 180, 134, 25)

    # Pepperoni slices
    $g.FillEllipse($pep, 112, 95, 24, 24)
    $g.FillEllipse($pep, 90, 140, 26, 26)
    $g.FillEllipse($pep, 140, 145, 25, 25)

    $pen.Dispose(); $crust.Dispose(); $cheese.Dispose(); $pep.Dispose(); $slice.Dispose()
}

# burger
Create-PNG "burger" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $bun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 230, 138, 46))
    $patty = Get-Brush ([System.Drawing.Color]::FromArgb(255, 93, 64, 55))
    $cheese = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $lettuce = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80))
    $tomato = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))

    # Top bun
    $g.FillPie($bun, 45, 55, 166, 110, 180, 180)
    $g.DrawArc($pen, 45, 55, 166, 110, 180, 180)

    # Sesame seeds
    $g.FillEllipse([System.Drawing.Brushes]::White, 95, 75, 7, 10)
    $g.FillEllipse([System.Drawing.Brushes]::White, 135, 70, 7, 10)
    $g.FillEllipse([System.Drawing.Brushes]::White, 165, 85, 7, 10)

    # Tomato layer
    $g.FillRectangle($tomato, 50, 110, 156, 14)
    # Cheese triangle drip
    $g.FillRectangle($cheese, 45, 124, 166, 12)
    # Patty
    $g.FillRectangle($patty, 40, 136, 176, 26)
    $g.DrawRectangle($pen, 40, 136, 176, 26)
    # Lettuce wavy
    $g.FillRectangle($lettuce, 45, 162, 166, 12)

    # Bottom bun
    $g.FillRectangle($bun, 50, 174, 156, 26)
    $g.DrawRectangle($pen, 50, 174, 156, 26)

    $pen.Dispose(); $bun.Dispose(); $patty.Dispose(); $cheese.Dispose(); $lettuce.Dispose(); $tomato.Dispose()
}

# milk
Create-PNG "milk" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 21, 101, 192)) 7
    $white = Get-Brush ([System.Drawing.Color]::FromArgb(255, 245, 245, 245))
    $blue = Get-Brush ([System.Drawing.Color]::FromArgb(255, 66, 165, 245))

    # Milk carton
    $g.FillRectangle($white, 60, 95, 75, 120)
    $g.DrawRectangle($pen, 60, 95, 75, 120)
    # Carton roof
    $roof = New-Object System.Drawing.Drawing2D.GraphicsPath
    $roof.AddLine(60, 95, 97, 60)
    $roof.AddLine(97, 60, 135, 95)
    $roof.CloseFigure()
    $g.FillPath($blue, $roof)
    $g.DrawPath($pen, $roof)

    # Glass of milk beside it
    $glassPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 100, 181, 246)) 6
    $g.FillRectangle($white, 155, 130, 48, 80)
    $g.DrawRectangle($glassPen, 155, 120, 48, 90)

    $pen.Dispose(); $white.Dispose(); $blue.Dispose(); $glassPen.Dispose(); $roof.Dispose()
}

# juice
Create-PNG "juice" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 230, 81, 0)) 7
    $orange = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 152, 0)) # Orange juice
    $straw = Get-Pen ([System.Drawing.Color]::FromArgb(255, 233, 30, 99)) 7 # Pink straw

    # Straw
    $g.DrawLine($straw, 140, 30, 105, 175)

    # Glass
    $g.FillRectangle($orange, 75, 95, 95, 115)
    $g.DrawRectangle($pen, 70, 75, 105, 145)

    # Orange slice on rim
    $g.FillPie([System.Drawing.Brushes]::DarkOrange, 50, 55, 50, 50, 180, 180)
    $g.DrawArc($pen, 50, 55, 50, 50, 180, 180)

    $pen.Dispose(); $orange.Dispose(); $straw.Dispose()
}

# tea
Create-PNG "tea" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 62, 39, 35)) 7
    $tea = Get-Brush ([System.Drawing.Color]::FromArgb(255, 216, 67, 21)) # Amber warm tea

    # Clear tea cup
    $g.FillPie($tea, 60, 100, 120, 100, 0, 180)
    $g.DrawArc($pen, 60, 100, 120, 100, 0, 180)
    $g.DrawLine($pen, 60, 100, 180, 100)

    # Handle
    $g.DrawArc($pen, 160, 110, 40, 50, -90, 180)

    # Tea saucer
    $g.DrawLine($pen, 40, 205, 200, 205)

    # Steam
    $steam = Get-Pen ([System.Drawing.Color]::FromArgb(180, 180, 180, 180)) 5
    $g.DrawArc($steam, 95, 50, 20, 35, 270, 180)
    $g.DrawArc($steam, 135, 50, 20, 35, 90, 180)

    $pen.Dispose(); $tea.Dispose(); $steam.Dispose()
}

# --- TIME ---
Create-PNG "now" {
    param($g, $s)
    $arrow = Get-Pen ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) 20
    $arrowHead = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80))

    # Big green downward arrow = RIGHT NOW
    $g.DrawLine($arrow, 128, 40, 128, 165)
    $pts = @(
        (New-Object System.Drawing.PointF(85, 150)),
        (New-Object System.Drawing.PointF(171, 150)),
        (New-Object System.Drawing.PointF(128, 220))
    )
    $g.FillPolygon($arrowHead, $pts)

    $arrow.Dispose(); $arrowHead.Dispose()
}

Create-PNG "today" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $red = Get-Brush ([System.Drawing.Color]::FromArgb(255, 229, 57, 53))
    $page = Get-Brush ([System.Drawing.Color]::White)

    # Calendar pad
    $g.FillRectangle($page, 50, 65, 156, 145)
    $g.DrawRectangle($pen, 50, 65, 156, 145)
    # Red header
    $g.FillRectangle($red, 50, 65, 156, 45)
    $g.DrawRectangle($pen, 50, 65, 156, 45)

    # Binder rings
    $g.FillRectangle([System.Drawing.Brushes]::Silver, 80, 50, 14, 25)
    $g.FillRectangle([System.Drawing.Brushes]::Silver, 160, 50, 14, 25)

    # Star for 'Today'
    $star = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 179, 0))
    $font = New-Object System.Drawing.Font("Arial", 42, [System.Drawing.FontStyle]::Bold)
    $g.DrawString("★", $font, $star, 102, 120)

    $pen.Dispose(); $red.Dispose(); $page.Dispose(); $star.Dispose(); $font.Dispose()
}

Create-PNG "yesterday" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $arrow = Get-Pen ([System.Drawing.Color]::FromArgb(255, 245, 124, 0)) 9

    # Calendar pad with backwards arrow
    $g.FillRectangle([System.Drawing.Brushes]::White, 65, 75, 135, 130)
    $g.DrawRectangle($pen, 65, 75, 135, 130)
    $g.FillRectangle([System.Drawing.Brushes]::OrangeRed, 65, 75, 135, 35)

    # Leftwards backwards arrow
    $g.DrawLine($arrow, 160, 145, 95, 145)
    $g.DrawLine($arrow, 115, 128, 95, 145)
    $g.DrawLine($arrow, 115, 162, 95, 145)

    $pen.Dispose(); $arrow.Dispose()
}

Create-PNG "earlier" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 8
    $clock = Get-Brush ([System.Drawing.Color]::FromArgb(255, 238, 238, 238))
    $arrow = Get-Pen ([System.Drawing.Color]::FromArgb(255, 156, 39, 176)) 8

    # Clock
    $g.FillEllipse($clock, 50, 50, 156, 156)
    $g.DrawEllipse($pen, 50, 50, 156, 156)
    $g.DrawLine($pen, 128, 128, 128, 85)
    $g.DrawLine($pen, 128, 128, 90, 128)

    # Counter-clockwise rewind arrow
    $g.DrawArc($arrow, 35, 35, 186, 186, 120, 180)

    $pen.Dispose(); $clock.Dispose(); $arrow.Dispose()
}

# --- GREETINGS ---
Create-PNG "hello" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $wave = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 150, 243)) 6

    # Open waving hand
    $g.FillEllipse($skin, 85, 115, 86, 75)
    $g.DrawEllipse($pen, 85, 115, 86, 75)
    # Fingers
    $g.FillRectangle($skin, 88, 55, 16, 65)
    $g.DrawRectangle($pen, 88, 55, 16, 65)
    $g.FillRectangle($skin, 108, 45, 17, 75)
    $g.DrawRectangle($pen, 108, 45, 17, 75)
    $g.FillRectangle($skin, 129, 48, 17, 72)
    $g.DrawRectangle($pen, 129, 48, 17, 72)
    $g.FillRectangle($skin, 150, 60, 16, 60)
    $g.DrawRectangle($pen, 150, 60, 16, 60)
    # Thumb
    $g.FillEllipse($skin, 65, 120, 26, 18)
    $g.DrawEllipse($pen, 65, 120, 26, 18)

    # Motion waves
    $g.DrawArc($wave, 180, 50, 40, 60, -60, 120)
    $g.DrawArc($wave, 195, 40, 40, 80, -60, 120)

    $pen.Dispose(); $skin.Dispose(); $wave.Dispose()
}

Create-PNG "welcome" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $door = Get-Brush ([System.Drawing.Color]::FromArgb(255, 109, 76, 65))
    $light = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 245, 157)) # Warm inviting golden light

    # Door frame with bright light inside
    $g.FillRectangle($light, 70, 45, 116, 165)
    $g.DrawRectangle($pen, 70, 45, 116, 165)

    # Open door swung inward
    $doorPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $doorPath.AddLine(70, 45, 125, 65)
    $doorPath.AddLine(125, 65, 125, 220)
    $doorPath.AddLine(125, 220, 70, 210)
    $doorPath.CloseFigure()
    $g.FillPath($door, $doorPath)
    $g.DrawPath($pen, $doorPath)

    # Welcome mat
    $mat = Get-Brush ([System.Drawing.Color]::FromArgb(255, 198, 40, 40))
    $g.FillRectangle($mat, 85, 205, 86, 20)
    $g.DrawRectangle($pen, 85, 205, 86, 20)

    $pen.Dispose(); $door.Dispose(); $light.Dispose(); $mat.Dispose(); $doorPath.Dispose()
}

Create-PNG "fine" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0)) # Sunshine
    $ray = Get-Pen ([System.Drawing.Color]::FromArgb(255, 255, 179, 0)) 7

    # Radiant sun
    for ($i = 0; $i -lt 8; $i++) {
        $ang = $i * [Math]::PI / 4
        $x1 = 128 + 70 * [Math]::Cos($ang)
        $y1 = 128 + 70 * [Math]::Sin($ang)
        $x2 = 128 + 98 * [Math]::Cos($ang)
        $y2 = 128 + 98 * [Math]::Sin($ang)
        $g.DrawLine($ray, $x1, $y1, $x2, $y2)
    }

    $g.FillEllipse($sun, 65, 65, 126, 126)
    $g.DrawEllipse($pen, 65, 65, 126, 126)

    # Sunglasses
    $g.FillRectangle([System.Drawing.Brushes]::Black, 85, 105, 36, 22)
    $g.FillRectangle([System.Drawing.Brushes]::Black, 135, 105, 36, 22)
    $g.DrawLine($pen, 121, 114, 135, 114)
    # Grin
    $g.DrawArc($pen, 105, 138, 46, 26, 10, 160)

    $pen.Dispose(); $sun.Dispose(); $ray.Dispose()
}

Create-PNG "good_morning" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 193, 7))
    $hill = Get-Brush ([System.Drawing.Color]::FromArgb(255, 76, 175, 80)) # Green hills

    # Rising sun over horizon
    $g.FillPie($sun, 65, 70, 126, 126, 180, 180)
    $g.DrawArc($pen, 65, 70, 126, 126, 180, 180)

    # Rolling green hills
    $g.FillPie($hill, 15, 125, 150, 140, 180, 180)
    $g.DrawArc($pen, 15, 125, 150, 140, 180, 180)
    $g.FillPie($hill, 100, 135, 150, 140, 180, 180)
    $g.DrawArc($pen, 100, 135, 150, 140, 180, 180)

    $pen.Dispose(); $sun.Dispose(); $hill.Dispose()
}

Create-PNG "good_day" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $cloud = Get-Brush ([System.Drawing.Color]::FromArgb(230, 255, 255, 255))
    $cloudPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 144, 202, 249)) 6

    # Sun in top-left
    $g.FillEllipse($sun, 45, 45, 95, 95)
    $g.DrawEllipse($pen, 45, 45, 95, 95)

    # Friendly cloud in foreground
    $g.FillEllipse($cloud, 90, 115, 70, 60)
    $g.FillEllipse($cloud, 135, 100, 80, 75)
    $g.FillEllipse($cloud, 185, 125, 55, 50)
    $g.FillRectangle($cloud, 105, 145, 110, 30)

    $pen.Dispose(); $sun.Dispose(); $cloud.Dispose(); $cloudPen.Dispose()
}

Create-PNG "are_you_fine" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $sun = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $qPen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 123, 31, 162)) 8
    $qBrush = Get-Brush ([System.Drawing.Color]::FromArgb(255, 123, 31, 162))

    $g.FillEllipse($sun, 50, 50, 110, 110)
    $g.DrawEllipse($pen, 50, 50, 110, 110)
    $g.DrawArc($pen, 85, 110, 40, 25, 10, 160)

    # Large purple question mark
    $g.DrawArc($qPen, 155, 45, 50, 40, 180, 190)
    $g.DrawLine($qPen, 180, 85, 180, 115)
    $g.FillEllipse($qBrush, 175, 130, 12, 12)

    $pen.Dispose(); $sun.Dispose(); $qPen.Dispose(); $qBrush.Dispose()
}

Create-PNG "please" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))

    # Two open cupped palms together reaching forward
    $g.FillEllipse($skin, 55, 120, 80, 65)
    $g.DrawEllipse($pen, 55, 120, 80, 65)
    $g.FillEllipse($skin, 121, 120, 80, 65)
    $g.DrawEllipse($pen, 121, 120, 80, 65)

    # Golden heart of politeness
    $heart = Get-Brush ([System.Drawing.Color]::FromArgb(255, 233, 30, 99))
    $g.FillEllipse($heart, 113, 65, 30, 30)

    $pen.Dispose(); $skin.Dispose(); $heart.Dispose()
}

Create-PNG "sorry" {
    param($g, $s)
    $pen = Get-Pen ([System.Drawing.Color]::FromArgb(255, 33, 33, 33)) 7
    $skin = Get-Brush ([System.Drawing.Color]::FromArgb(255, 121, 85, 72))

    # Head bowed slightly
    $g.FillEllipse($skin, 90, 45, 75, 80)
    $g.DrawEllipse($pen, 90, 45, 75, 80)
    # Apologetic curved eyes
    $g.DrawArc($pen, 105, 80, 20, 12, 190, 160)
    $g.DrawArc($pen, 132, 80, 20, 12, 190, 160)

    # Hand placed on heart in apology
    $hand = Get-Brush ([System.Drawing.Color]::FromArgb(255, 255, 214, 0))
    $g.FillEllipse($hand, 105, 145, 45, 38)
    $g.DrawEllipse($pen, 105, 145, 45, 38)

    $pen.Dispose(); $skin.Dispose(); $hand.Dispose()
}

Write-Output "Batch 3 complete!"

