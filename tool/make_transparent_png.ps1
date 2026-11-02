param(
    [string]$SrcPath,
    [string]$DstPath,
    [int]$Size = 256
)

Add-Type -AssemblyName System.Drawing

if (-not (Test-Path $SrcPath)) {
    Write-Error "Source file does not exist: $SrcPath"
    exit 1
}

$bmp = [System.Drawing.Bitmap]::FromFile($SrcPath)
$resized = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($resized)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::Transparent)
$g.DrawImage($bmp, 0, 0, $Size, $Size)
$g.Dispose()
$bmp.Dispose()

# Make white/near-white background transparent
for ($x = 0; $x -lt $Size; $x++) {
    for ($y = 0; $y -lt $Size; $y++) {
        $c = $resized.GetPixel($x, $y)
        if ($c.R -gt 240 -and $c.G -gt 240 -and $c.B -gt 240) {
            $resized.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(0, 0, 0, 0))
        }
    }
}

$parentDir = Split-Path -Parent $DstPath
if (-not (Test-Path $parentDir)) {
    New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
}

$resized.Save($DstPath, [System.Drawing.Imaging.ImageFormat]::Png)
$resized.Dispose()
Write-Output "Successfully saved transparent PNG: $DstPath"

