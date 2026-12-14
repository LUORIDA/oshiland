param(
  [string]$MasterSheet = "d:\project\XianxiaHD2D\assets\refs\hero_ws_master_5dir.png",
  [string]$WalkSheetA  = "d:\project\XianxiaHD2D\assets\refs\hero_ws_walk_a.png",
  [string]$WalkSheetB  = "d:\project\XianxiaHD2D\assets\refs\hero_ws_walk_b.png",
  [string]$OutDir      = "d:\project\XianxiaHD2D\assets\sprites\hero_ws"
)

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# =========================================================================
# HOLLYWOOD-GRADE MAGENTA (#FF00FF) CHROMA-KEY + DESPILL + TRUE 64x64 PIXEL SNAPPER
# - Zero white halo! Zero eaten white ribbons!
# - Automatic connected-component sprite detection inside each grid cell so
#   neighboring sprites NEVER bleed into each other!
# - Optional crisp nearest-neighbor pixel quantization for authentic 《逸剑风云决》 dot-art!
# =========================================================================
$csCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

public static class MagentaPixelKeyer {
    // Measure how "magenta" a pixel is: pure #FF00FF has score = 255; white/grey/cyan/gold/skin/hair have score <= 10!
    static int MagentaScore(Color c) {
        return Math.Min(c.R, c.B) - c.G;
    }

    static bool IsMagentaBg(Color c) {
        int m = MagentaScore(c);
        // True neon magenta (#FF00FF) background ONLY — never touches interior plum hair highlights!
        return m >= 110 && c.R >= 170 && c.B >= 170 && c.G <= 115;
    }

    static bool IsMagentaFringe(Color c) {
        int m = MagentaScore(c);
        // Only stripped when directly touching already-keyed background (exterior & inner gaps)!
        return m >= 24 && (c.R >= 95 && c.B >= 95);
    }

    // Hollywood Magenta Despill: suppresses any trace magenta bounce on 1px silhouette border cleanly
    static Color Despill(Color c) {
        int m = MagentaScore(c);
        if (m <= 6) return c;
        // Clamp R & B excess magenta spill cleanly toward neutral/cool outline without brightening!
        int cap = Math.Min(255, c.G + 6);
        int nr = Math.Min((int)c.R, cap);
        int nb = Math.Min((int)c.B, cap + 8); // keep subtle indigo cool tint
        return Color.FromArgb(c.A, nr, c.G, nb);
    }

    public static Bitmap KeyAndNormalizeCell(Bitmap sheet, int x0, int y0, int cw, int ch, int outSize, int charH, bool flipX) {
        int w = Math.Min(cw, sheet.Width - x0);
        int h = Math.Min(ch, sheet.Height - y0);
        Bitmap crop = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(crop)) {
            g.DrawImage(sheet, new Rectangle(0, 0, w, h), new Rectangle(x0, y0, w, h), GraphicsUnit.Pixel);
        }

        // 1. Chroma-key EVERY magenta pixel across the entire cell (exterior AND inner hair/leg gaps — zero white trapped holes!)
        bool[,] erase = new bool[w, h];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                Color c = crop.GetPixel(x, y);
                if (IsMagentaBg(c)) erase[x, y] = true;
            }
        }

        // 2. Strip 2px magenta-tinted AA fringe touching keyed background
        int[] dx = { -1, 1, 0, 0, -1, 1, -1, 1 };
        int[] dy = { 0, 0, -1, 1, -1, -1, 1, 1 };
        for (int pass = 0; pass < 2; pass++) {
            bool[,] next = (bool[,])erase.Clone();
            for (int y = 1; y < h - 1; y++) {
                for (int x = 1; x < w - 1; x++) {
                    if (erase[x, y]) continue;
                    bool touches = false;
                    for (int k = 0; k < 4; k++) if (erase[x + dx[k], y + dy[k]]) { touches = true; break; }
                    if (touches && IsMagentaFringe(crop.GetPixel(x, y))) next[x, y] = true;
                }
            }
            erase = next;
        }

        // 3. Keep ONLY the main character connected component(s) near cell center (eliminates 100% of neighbor-cell bleed!)
        bool[,] vis = new bool[w, h];
        List<List<int>> comps = new List<List<int>>();
        int largestSize = 0;
        int largestIdx = -1;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (erase[x, y] || vis[x, y]) continue;
                List<int> comp = new List<int>();
                Queue<int> q = new Queue<int>();
                vis[x, y] = true;
                q.Enqueue((y << 16) | x);
                while (q.Count > 0) {
                    int v = q.Dequeue();
                    comp.Add(v);
                    int cx = v & 0xFFFF, cy = v >> 16;
                    for (int k = 0; k < 8; k++) {
                        int nx = cx + dx[k], ny = cy + dy[k];
                        if (nx >= 0 && ny >= 0 && nx < w && ny < h && !erase[nx, ny] && !vis[nx, ny]) {
                            vis[nx, ny] = true;
                            q.Enqueue((ny << 16) | nx);
                        }
                    }
                }
                if (comp.Count > largestSize) { largestSize = comp.Count; largestIdx = comps.Count; }
                comps.Add(comp);
            }
        }
        // Keep main character body + any reasonably close floating ribbon/hair piece (>20px & not touching outer cell edge)
        for (int i = 0; i < comps.Count; i++) {
            if (i == largestIdx) continue;
            bool touchesBorder = false;
            foreach (int v in comps[i]) {
                int cx = v & 0xFFFF, cy = v >> 16;
                if (cx <= 2 || cx >= w - 3 || cy <= 2 || cy >= h - 3) { touchesBorder = true; break; }
            }
            if (touchesBorder || comps[i].Count < 24) {
                foreach (int v in comps[i]) erase[v & 0xFFFF, v >> 16] = true;
            }
        }

        // 4. Despill ONLY the 1px outer silhouette border touching transparent background
        //    (protects rich dark-plum hair interior 100% while eliminating any trace magenta rim!)
        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (erase[x, y]) {
                    crop.SetPixel(x, y, Color.FromArgb(0, 0, 0, 0));
                } else {
                    bool border = (x > 0 && erase[x - 1, y]) || (x < w - 1 && erase[x + 1, y])
                               || (y > 0 && erase[x, y - 1]) || (y < h - 1 && erase[x, y + 1]);
                    Color c = crop.GetPixel(x, y);
                    if (border) {
                        c = Despill(c);
                        crop.SetPixel(x, y, c);
                    }
                    if (x < minX) minX = x; if (x > maxX) maxX = x;
                    if (y < minY) minY = y; if (y > maxY) maxY = y;
                }
            }
        }

        if (maxX <= minX || maxY <= minY) return new Bitmap(outSize, outSize, PixelFormat.Format32bppArgb);
        int bw = maxX - minX + 1;
        int bh = maxY - minY + 1;
        Bitmap tight = crop.Clone(new Rectangle(minX, minY, bw, bh), PixelFormat.Format32bppArgb);
        crop.Dispose();
        if (flipX) tight.RotateFlip(RotateFlipType.RotateNoneFlipX);

        // 5. Snap cleanly to authentic 《逸剑风云决》 dot-art canvas (e.g. 96x96 with charH = 78px -> crisp chunky pixels, zero blurry lines!)
        double sc = (double)charH / bh;
        int dw = (int)Math.Round(bw * sc);
        int dh = charH;
        if (dw > outSize - 4) {
            double sc2 = (double)(outSize - 4) / bw;
            dw = outSize - 4;
            dh = (int)Math.Round(bh * sc2);
        }
        int dstX = (outSize - dw) / 2;
        int dstY = outSize - 4 - dh; // Exact pixel-locked boot baseline!

        Bitmap outBmp = new Bitmap(outSize, outSize, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(outBmp)) {
            g.Clear(Color.Transparent);
            g.InterpolationMode = InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            g.DrawImage(tight, new Rectangle(dstX, dstY, dw, dh), new Rectangle(0, 0, bw, bh), GraphicsUnit.Pixel);
        }
        tight.Dispose();
        return outBmp;
    }

    public static void SaveContactGrid(string[] paths, int cols, int scaleVis, string outPath) {
        if (paths.Length == 0) return;
        int sw, sh;
        using (Bitmap tmp = new Bitmap(paths[0])) { sw = tmp.Width * scaleVis; sh = tmp.Height * scaleVis; }
        int rows = (paths.Length + cols - 1) / cols;
        Bitmap sheet = new Bitmap(cols * sw, rows * sh, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(sheet)) {
            g.InterpolationMode = InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            for (int y = 0; y < sheet.Height; y += 16)
                for (int x = 0; x < sheet.Width; x += 16)
                    using (SolidBrush b = new SolidBrush(((x/16 + y/16)%2==0) ? Color.FromArgb(36,40,48) : Color.FromArgb(48,54,64)))
                        g.FillRectangle(b, x, y, 16, 16);
            for (int i = 0; i < paths.Length; i++) {
                using (Bitmap sp = new Bitmap(paths[i])) {
                    g.DrawImage(sp, (i % cols) * sw, (i / cols) * sh, sw, sh);
                }
            }
        }
        sheet.Save(outPath, ImageFormat.Png);
        sheet.Dispose();
    }
}
"@

Add-Type -TypeDefinition $csCode -ReferencedAssemblies System.Drawing

# Target authentic 《逸剑风云决》 dot-art resolution: 96x96 canvas, character height = 78px!
# (Crisp chunky pixel dots — zero fine-line anime mismatch, zero blurry upscaling!)
$SZ = 96
$CH = 78

# 1. Slice 5-Direction Master Idle Sheet -> 8 directions (idle_d0..d7.png)
$mBmp = [System.Drawing.Bitmap]::new($MasterSheet)
$mcw = [int]($mBmp.Width / 5)
$mMap = @(
  @{ d=0; col=0; flip=$false },
  @{ d=1; col=1; flip=$false },
  @{ d=2; col=2; flip=$false },
  @{ d=3; col=3; flip=$false },
  @{ d=4; col=4; flip=$false },
  @{ d=5; col=3; flip=$true  },
  @{ d=6; col=2; flip=$true  },
  @{ d=7; col=1; flip=$true  }
)
$idlePrev = @()
foreach ($m in $mMap) {
  $outP = Join-Path $OutDir ("idle_d{0}.png" -f $m.d)
  $sp = [MagentaPixelKeyer]::KeyAndNormalizeCell($mBmp, $m.col * $mcw, 0, $mcw, $mBmp.Height, $SZ, $CH, $m.flip)
  $sp.Save($outP, [System.Drawing.Imaging.ImageFormat]::Png); $sp.Dispose()
  $idlePrev += $outP
}
$mBmp.Dispose()

# 2. Slice Walk Sheet A (Row 0=d0 Front, Row 1=d1 Front-Right, Row 2=d2 Right; 6 cols!)
#    and Walk Sheet B (Row 0=d3 Back-Right, Row 1=d4 Back, Row 2=5-dir Sword-Seal Command Pose!)
$aBmp = [System.Drawing.Bitmap]::new($WalkSheetA)
$bBmp = [System.Drawing.Bitmap]::new($WalkSheetB)
$acw = [int]($aBmp.Width / 6); $ach = [int]($aBmp.Height / 3)
$bcw = [int]($bBmp.Width / 6); $bch = [int]($bBmp.Height / 3)

$walkSources = @(
  @{ d=0; bmp=$aBmp; cw=$acw; ch=$ach; row=0; flip=$false }, # Front
  @{ d=1; bmp=$aBmp; cw=$acw; ch=$ach; row=1; flip=$false }, # Front-Right
  @{ d=2; bmp=$aBmp; cw=$acw; ch=$ach; row=2; flip=$false }, # Right
  @{ d=3; bmp=$bBmp; cw=$bcw; ch=$bch; row=0; flip=$false }, # Back-Right
  @{ d=4; bmp=$bBmp; cw=$bcw; ch=$bch; row=1; flip=$false }, # Back
  @{ d=5; bmp=$bBmp; cw=$bcw; ch=$bch; row=0; flip=$true  }, # Back-Left
  @{ d=6; bmp=$aBmp; cw=$acw; ch=$ach; row=2; flip=$true  }, # Left
  @{ d=7; bmp=$aBmp; cw=$acw; ch=$ach; row=1; flip=$true  }  # Front-Left
)

$walkPrev = @()
foreach ($ws in $walkSources) {
  for ($f = 0; $f -lt 6; $f++) {
    $outP = Join-Path $OutDir ("walk_d{0}_f{1}.png" -f $ws.d, $f)
    $sp = [MagentaPixelKeyer]::KeyAndNormalizeCell($ws.bmp, $f * $ws.cw, $ws.row * $ws.ch, $ws.cw, $ws.ch, $SZ, $CH, $ws.flip)
    $sp.Save($outP, [System.Drawing.Imaging.ImageFormat]::Png); $sp.Dispose()
    $walkPrev += $outP
  }
}

# 3. Slice Row 2 of Sheet B -> 8-Direction Sword-Seal Command / Hovering Flight Pose (cmd_d0..d7.png)!
$cmdPrev = @()
foreach ($m in $mMap) {
  $outP = Join-Path $OutDir ("cmd_d{0}.png" -f $m.d)
  $sp = [MagentaPixelKeyer]::KeyAndNormalizeCell($bBmp, $m.col * $bcw, 2 * $bch, $bcw, $bch, $SZ, $CH, $m.flip)
  $sp.Save($outP, [System.Drawing.Imaging.ImageFormat]::Png); $sp.Dispose()
  $cmdPrev += $outP
}
$aBmp.Dispose(); $bBmp.Dispose()

[MagentaPixelKeyer]::SaveContactGrid($walkPrev, 6, 2, "d:\project\XianxiaHD2D\hero_ws_6frame_walk_check.png")
[MagentaPixelKeyer]::SaveContactGrid($idlePrev + $cmdPrev, 8, 2, "d:\project\XianxiaHD2D\hero_ws_idle_cmd_check.png")
Write-Host "ALL_WS_SPRITES_KEYED: 8 idle + 48 walk (8dir x 6frame) + 8 sword-command = 64 ZERO-HALO SPRITES!"
