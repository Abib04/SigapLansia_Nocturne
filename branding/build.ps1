# Regenerate platform resources from the two original 2000 x 2000 brand files.
# Run from PowerShell on Windows. The source files stay unchanged.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$app = Join-Path (Split-Path $PSScriptRoot -Parent) 'app'
$res = Join-Path $app 'android/app/src/main/res'
$assets = Join-Path $app 'assets/brand'
$web = Join-Path $app 'web'
$icon = [Drawing.Bitmap]::FromFile((Join-Path $PSScriptRoot 'SigapLansia_Icon_Square_White.png'))
$logo = [Drawing.Bitmap]::FromFile((Join-Path $PSScriptRoot 'SigapLansia_Logo_Square_White.png'))

function Write-SigapResource([string]$File, [int]$Width, [int]$Height, [scriptblock]$Layout, [switch]$Mask) {
    $bitmap = [Drawing.Bitmap]::new($Width, $Height)
    $canvas = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $canvas.Clear([Drawing.Color]::White)
        $canvas.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $canvas.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::Half
        & $Layout $canvas
        $canvas.Flush()
        if ($Mask) {
            # Android tints monochrome and notification resources using alpha only.
            for ($y = 0; $y -lt $Height; $y++) {
                for ($x = 0; $x -lt $Width; $x++) {
                    $alpha = [Math]::Min(255, (255 - [int]$bitmap.GetPixel($x,$y).R) * 2)
                    $bitmap.SetPixel($x,$y,[Drawing.Color]::FromArgb($alpha,255,255,255))
                }
            }
        }
        [IO.Directory]::CreateDirectory((Split-Path $File -Parent)) | Out-Null
        $bitmap.Save($File,[Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $canvas.Dispose()
        $bitmap.Dispose()
    }
}

try {
    foreach ($source in @($icon, $logo)) {
        if ($source.Width -ne 2000 -or $source.Height -ne 2000) { throw 'Check original logo dimensions.' }
    }
    $symbol = {
        param($g)
        $g.DrawImage($icon,[Drawing.Rectangle]::new(0,0,$Width,$Height),200,200,1600,1600,[Drawing.GraphicsUnit]::Pixel)
    }
    $stacked = {
        param($g)
        $g.DrawImage($logo,[Drawing.Rectangle]::new(0,0,$Width,$Height),210,210,1580,1580,[Drawing.GraphicsUnit]::Pixel)
    }
    $adaptive = {
        param($g)
        # Keep the symbol inside Android's circular safe zone on a 108 dp layer.
        $margin = [int][Math]::Round($Width * 0.10)
        $g.DrawImage($icon,$margin,$margin,$Width - 2*$margin,$Height - 2*$margin)
    }
    # The wide version pairs the supplied symbol with the logo's original lettering.
    Write-SigapResource "$assets/header.png" 840 184 {
        param($g)
        $g.DrawImage($icon,[Drawing.Rectangle]::new(0,0,184,184),284,284,1432,1432,[Drawing.GraphicsUnit]::Pixel)
        $g.DrawImage($logo,[Drawing.Rectangle]::new(212,40,628,104),284,1396,1432,238,[Drawing.GraphicsUnit]::Pixel)
    }
    Write-SigapResource "$assets/wordmark.png" 512 512 $stacked
    Write-SigapResource "$web/sigap-favicon.png" 64 64 $symbol
    Write-SigapResource "$web/sigap-touch.png" 180 180 $symbol
    foreach ($pair in @{mdpi=1;hdpi=1.5;xhdpi=2;xxhdpi=3;xxxhdpi=4}.GetEnumerator()) {
        $bucket = $pair.Key
        $dpi = $pair.Value
        Write-SigapResource "$res/mipmap-$bucket/ic_launcher.png" (48*$dpi) (48*$dpi) {
            param($g)
            $g.DrawImage($icon,0,0,$Width,$Height)
        }
        Write-SigapResource "$res/drawable-$bucket/sigap_foreground.png" (108*$dpi) (108*$dpi) $adaptive
        Write-SigapResource "$res/drawable-$bucket/sigap_mono.png" (108*$dpi) (108*$dpi) $adaptive -Mask
        Write-SigapResource "$res/drawable-$bucket/sigap_notification.png" (24*$dpi) (24*$dpi) $symbol -Mask
        Write-SigapResource "$res/drawable-$bucket/sigap_splash.png" (168*$dpi) (168*$dpi) $stacked
    }
} finally {
    $icon.Dispose()
    $logo.Dispose()
}
