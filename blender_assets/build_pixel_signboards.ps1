# Generates authentic 16-bit HD-2D weathered wooden calligraphy signboards for 《欧世兰德传奇》
# Outputs crisp low-res native pixel plaques (rendered with SingleBitPerPixelGridFit -> zero blurry AA):
#   - assets/textures/pixel/sign_town_gate.png    (104x32)  青 岚 镇
#   - assets/textures/pixel/sign_inn.png          ( 96x32)  醉 云 居
#   - assets/textures/pixel/sign_blacksmith.png   (108x30)  百 炼 铁 铺
#   - assets/textures/pixel/sign_general.png      ( 92x30)  锦 绣 坊

Add-Type -AssemblyName System.Drawing

$outDir = "d:\project\XianxiaHD2D\assets\textures\pixel"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

function Pick-FontName {
    $installed = (New-Object System.Drawing.Text.InstalledFontCollection).Families.Name
    foreach ($cand in @("KaiTi", "STKaiti", "FangSong", "SimSun", "Microsoft YaHei")) {
        if ($installed -contains $cand) { return $cand }
    }
    return "SimSun"
}

$fontName = Pick-FontName
Write-Host "Using Chinese calligraphy font: $fontName"

function New-PixelSign {
    param(
        [string]$FileName,
        [int]$W,
        [int]$H,
        [string]$Text,
        [float]$FontSize,
        [System.Drawing.Color]$WoodDark,
        [System.Drawing.Color]$WoodMid,
        [System.Drawing.Color]$WoodHi,
        [System.Drawing.Color]$FrameCol,
        [System.Drawing.Color]$TextCol,
        [System.Drawing.Color]$ShadowCol
    )
    $bmp = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $rng = New-Object System.Random($FileName.GetHashCode())

    # 1. Hand-grained dark weathered horizontal wood planks
    for ($y = 0; $y -lt $H; $y++) {
        $plankRow = [math]::Floor($y / 8)
        for ($x = 0; $x -lt $W; $x++) {
            $grain = [math]::Sin($x * 0.24 + $y * 1.15 + $plankRow * 2.3) + 0.5 * [math]::Cos($x * 0.11 - $y * 0.4)
            $c = if ($grain -gt 0.55) { $WoodHi } elseif ($grain -lt -0.55) { $WoodDark } else { $WoodMid }
            # Subtle plank seam
            if ($y -eq [int]($H / 2)) { $c = $WoodDark }
            $bmp.SetPixel($x, $y, $c)
        }
    }

    # 2. Carved antique outer wood border + inner bevel shadow + corner brass brackets
    $borderDark = [System.Drawing.Color]::FromArgb(255, 22, 14, 10)
    $brass      = [System.Drawing.Color]::FromArgb(255, 198, 152, 74)
    $brassDark  = [System.Drawing.Color]::FromArgb(255, 118, 84, 38)
    for ($x = 0; $x -lt $W; $x++) {
        $bmp.SetPixel($x, 0, $borderDark)
        $bmp.SetPixel($x, $H - 1, $borderDark)
        $bmp.SetPixel($x, 1, $FrameCol)
        $bmp.SetPixel($x, $H - 2, $FrameCol)
        if ($x -ge 3 -and $x -le $W - 4) {
            $bmp.SetPixel($x, 3, $borderDark)
            $bmp.SetPixel($x, $H - 4, $WoodHi)
        }
    }
    for ($y = 0; $y -lt $H; $y++) {
        $bmp.SetPixel(0, $y, $borderDark)
        $bmp.SetPixel($W - 1, $y, $borderDark)
        $bmp.SetPixel(1, $y, $FrameCol)
        $bmp.SetPixel($W - 2, $y, $FrameCol)
        if ($y -ge 3 -and $y -le $H - 4) {
            $bmp.SetPixel(3, $y, $borderDark)
            $bmp.SetPixel($W - 4, $y, $WoodHi)
        }
    }
    # Antique brass L-brackets & corner rivets
    foreach ($cx in @(2, ($W - 5))) {
        foreach ($cy in @(2, ($H - 5))) {
            for ($dy = 0; $dy -lt 3; $dy++) {
                for ($dx = 0; $dx -lt 3; $dx++) {
                    $col = if ($dx -eq 1 -and $dy -eq 1) { $brass } else { $brassDark }
                    $bmp.SetPixel($cx + $dx, $cy + $dy, $col)
                }
            }
        }
    }

    # 3. Crisp pixel-grid Chinese calligraphy (SingleBitPerPixelGridFit = zero blurry anti-aliasing!)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::SingleBitPerPixelGridFit
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None
    $font = New-Object System.Drawing.Font($fontName, $FontSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center

    $rectSh = New-Object System.Drawing.RectangleF(1.0, 2.0, [float]$W, [float]($H - 1))
    $rectFg = New-Object System.Drawing.RectangleF(0.0, 1.0, [float]$W, [float]($H - 1))
    $brSh = New-Object System.Drawing.SolidBrush($ShadowCol)
    $brFg = New-Object System.Drawing.SolidBrush($TextCol)
    $g.DrawString($Text, $font, $brSh, $rectSh, $sf)
    $g.DrawString($Text, $font, $brFg, $rectFg, $sf)

    $brSh.Dispose(); $brFg.Dispose(); $font.Dispose(); $sf.Dispose(); $g.Dispose()

    $outPath = Join-Path $outDir $FileName
    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Host "SIGN_BUILT $FileName (${W}x${H}) '$Text'"
}

# 1. Town Archway Plaque: 青 岚 镇 (Deep antique walnut-ink plaque + warm aged gold calligraphy)
New-PixelSign -FileName "sign_town_gate.png" -W 104 -H 32 -Text "青 岚 镇" -FontSize 19 `
    -WoodDark ([System.Drawing.Color]::FromArgb(255, 34, 24, 18)) `
    -WoodMid  ([System.Drawing.Color]::FromArgb(255, 48, 34, 24)) `
    -WoodHi   ([System.Drawing.Color]::FromArgb(255, 62, 44, 31)) `
    -FrameCol ([System.Drawing.Color]::FromArgb(255, 92, 68, 44)) `
    -TextCol  ([System.Drawing.Color]::FromArgb(255, 224, 184, 102)) `
    -ShadowCol ([System.Drawing.Color]::FromArgb(255, 18, 12, 8))

# 2. Inn Plaque: 醉 云 居 (Deep lacquered walnut + warm gold-leaf calligraphy)
New-PixelSign -FileName "sign_inn.png" -W 96 -H 32 -Text "醉 云 居" -FontSize 19 `
    -WoodDark ([System.Drawing.Color]::FromArgb(255, 42, 20, 16)) `
    -WoodMid  ([System.Drawing.Color]::FromArgb(255, 58, 28, 21)) `
    -WoodHi   ([System.Drawing.Color]::FromArgb(255, 74, 36, 26)) `
    -FrameCol ([System.Drawing.Color]::FromArgb(255, 110, 74, 42)) `
    -TextCol  ([System.Drawing.Color]::FromArgb(255, 236, 194, 106)) `
    -ShadowCol ([System.Drawing.Color]::FromArgb(255, 20, 10, 8))

# 3. Blacksmith Plaque: 百 炼 铁 铺 (Charcoal-soot oak + warm forge-amber lettering)
New-PixelSign -FileName "sign_blacksmith.png" -W 112 -H 30 -Text "百炼铁铺" -FontSize 18 `
    -WoodDark ([System.Drawing.Color]::FromArgb(255, 30, 25, 22)) `
    -WoodMid  ([System.Drawing.Color]::FromArgb(255, 44, 36, 30)) `
    -WoodHi   ([System.Drawing.Color]::FromArgb(255, 58, 47, 38)) `
    -FrameCol ([System.Drawing.Color]::FromArgb(255, 86, 72, 58)) `
    -TextCol  ([System.Drawing.Color]::FromArgb(255, 228, 174, 96)) `
    -ShadowCol ([System.Drawing.Color]::FromArgb(255, 16, 12, 10))

# 4. General/Silk Shop Plaque: 锦 绣 坊 (Weathered cedar-indigo + warm parchment-cream calligraphy)
New-PixelSign -FileName "sign_general.png" -W 92 -H 30 -Text "锦 绣 坊" -FontSize 18 `
    -WoodDark ([System.Drawing.Color]::FromArgb(255, 34, 32, 36)) `
    -WoodMid  ([System.Drawing.Color]::FromArgb(255, 46, 44, 48)) `
    -WoodHi   ([System.Drawing.Color]::FromArgb(255, 60, 56, 58)) `
    -FrameCol ([System.Drawing.Color]::FromArgb(255, 102, 80, 52)) `
    -TextCol  ([System.Drawing.Color]::FromArgb(255, 232, 206, 146)) `
    -ShadowCol ([System.Drawing.Color]::FromArgb(255, 18, 16, 18))
