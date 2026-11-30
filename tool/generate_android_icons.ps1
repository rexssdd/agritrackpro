# Regenerate Android launcher resources from the supplied PNG without changing it.
# Windows PowerShell: .\tool\generate_android_icons.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$projectRoot = Split-Path -Parent $PSScriptRoot
$source = [System.Drawing.Image]::FromFile((Join-Path $projectRoot 'assets/images/agritrack_icon.png'))
function Write-Icon([string]$target, [int]$size, [bool]$adaptive) {
    $bitmap = New-Object System.Drawing.Bitmap($size, $size)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.Clear($(if ($adaptive) { [System.Drawing.Color]::Transparent } else { [System.Drawing.Color]::White }))
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        # Adaptive launchers apply circular/squircle masks. Keep the entire mark
        # within the safe zone, with a transparent foreground over white.
        $drawSize = if ($adaptive) { [int]($size * 240 / 432) } else { $size }
        $offset = [int](($size - $drawSize) / 2)
        $graphics.DrawImage($source, $offset, $offset, $drawSize, $drawSize)
        $directory = Split-Path -Parent $target
        [IO.Directory]::CreateDirectory($directory) | Out-Null
        $bitmap.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}
try {
    foreach ($density in @(@('mdpi',48,108), @('hdpi',72,162), @('xhdpi',96,216), @('xxhdpi',144,324), @('xxxhdpi',192,432))) {
        $resourceRoot = Join-Path $projectRoot "android/app/src/main/res/mipmap-$($density[0])"
        Write-Icon (Join-Path $resourceRoot 'ic_launcher.png') $density[1] $false
        Write-Icon (Join-Path $resourceRoot 'ic_launcher_foreground.png') $density[2] $true
    }
    Write-Icon (Join-Path $projectRoot 'assets/images/agritrack_adaptive_foreground.png') 432 $true
    Write-Output 'Updated Android launcher icons from assets/images/agritrack_icon.png.'
} finally { $source.Dispose() }
