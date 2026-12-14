param(
  [string]$WalkA    = "d:\project\XianxiaHD2D\assets\refs\hero_ws_walk_a_v2.jpg",
  [string]$WalkAAlt = "d:\project\XianxiaHD2D\assets\refs\hero_ws_walk_a_v2_alt.jpg",
  [string]$WalkB    = "d:\project\XianxiaHD2D\assets\refs\hero_ws_walk_b_v2.jpg",
  [string]$AtkA     = "d:\project\XianxiaHD2D\assets\refs\hero_ws_atk_a.jpg",
  [string]$AtkB     = "d:\project\XianxiaHD2D\assets\refs\hero_ws_atk_b.jpg",
  [string]$JumpSh   = "d:\project\XianxiaHD2D\assets\refs\hero_ws_jump.jpg",
  [string]$OutDir   = "d:\project\XianxiaHD2D\assets\sprites\hero_ws"
)

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$csCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

public static class UniformMagentaSlicer {
    static int MagentaScore(Color c) { return Math.Min(c.R, c.B) - c.G; }

    static bool IsMagentaBg(Color c) {
        int m = MagentaScore(c);
        return m >= 92 && c.R >= 150 && c.B >= 150 && c.G <= 125;
    }

    static bool IsMagentaFringe(Color c) {
        int m = MagentaScore(c);
        return m >= 20 && c.R >= 88 && c.B >= 88;
    }

    static Color Despill(Color c) {
        int m = MagentaScore(c);
        if (m <= 5) return c;
        int cap = Math.Min(255, c.G + 5);
        int nr = Math.Min((int)c.R, cap);
        int nb = Math.Min((int)c.B, cap + 6);
        return Color.FromArgb(c.A, nr, c.G, nb);
    }

    public struct ExtractedCell {
        public Bitmap Tight;
        public int W;
        public int H;
    }

    public static ExtractedCell ExtractCell(Bitmap sheet, int x0, int y0, int cw, int ch, bool flipX) {
        int w = Math.Min(cw, sheet.Width - x0);
        int h = Math.Min(ch, sheet.Height - y0);
        Bitmap crop = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(crop)) {
            g.DrawImage(sheet, new Rectangle(0, 0, w, h), new Rectangle(x0, y0, w, h), GraphicsUnit.Pixel);
        }

        bool[,] erase = new bool[w, h];
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                if (IsMagentaBg(crop.GetPixel(x, y))) erase[x, y] = true;

        // 3-pass border-only JPEG magenta fringe cleanup
        int[] dx = { -1, 1, 0, 0, -1, 1, -1, 1 };
        int[] dy = { 0, 0, -1, 1, -1, -1, 1, 1 };
        for (int pass = 0; pass < 3; pass++) {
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

        // Keep ONLY main character connected component (+ close non-border ribbon pieces)
        bool[,] vis = new bool[w, h];
        List<List<int>> comps = new List<List<int>>();
        int largestSize = 0, largestIdx = -1;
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
        for (int i = 0; i < comps.Count; i++) {
            if (i == largestIdx) continue;
            bool touchesBorder = false;
            foreach (int v in comps[i]) {
                int cx = v & 0xFFFF, cy = v >> 16;
                if (cx <= 2 || cx >= w - 3 || cy <= 2 || cy >= h - 3) { touchesBorder = true; break; }
            }
            if (touchesBorder || comps[i].Count < 28)
                foreach (int v in comps[i]) erase[v & 0xFFFF, v >> 16] = true;
        }

        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (erase[x, y]) {
                    crop.SetPixel(x, y, Color.FromArgb(0, 0, 0, 0));
                } else {
                    bool border = (x > 0 && erase[x - 1, y]) || (x < w - 1 && erase[x + 1, y])
                               || (y > 0 && erase[x, y - 1]) || (y < h - 1 && erase[x, y + 1]);
                    if (border) crop.SetPixel(x, y, Despill(crop.GetPixel(x, y)));
                    if (x < minX) minX = x; if (x > maxX) maxX = x;
                    if (y < minY) minY = y; if (y > maxY) maxY = y;
                }
            }
        }
        ExtractedCell res = new ExtractedCell();
        if (maxX <= minX || maxY <= minY) {
            res.Tight = new Bitmap(1, 1, PixelFormat.Format32bppArgb);
            res.W = 1; res.H = 1;
            crop.Dispose();
            return res;
        }
        int bw = maxX - minX + 1, bh = maxY - minY + 1;
        Bitmap tight = crop.Clone(new Rectangle(minX, minY, bw, bh), PixelFormat.Format32bppArgb);
        crop.Dispose();
        if (flipX) tight.RotateFlip(RotateFlipType.RotateNoneFlipX);
        res.Tight = tight;
        res.W = bw;
        res.H = bh;
        return res;
    }

    // Uniform scale across all frames in a row -> ZERO head-size popping, authentic crouch/lunge weight!
    public static Bitmap RenderUniform(ExtractedCell cell, double scale, int outSize, int baseYOffset) {
        int dw = Math.Max(1, (int)Math.Round(cell.W * scale));
        int dh = Math.Max(1, (int)Math.Round(cell.H * scale));
        if (dw > outSize - 2) {
            double clampSc = (double)(outSize - 2) / cell.W;
            dw = outSize - 2;
            dh = Math.Max(1, (int)Math.Round(cell.H * clampSc));
        }
        if (dh > outSize - 4) {
            double clampSc = (double)(outSize - 4) / cell.H;
            dh = outSize - 4;
            dw = Math.Max(1, (int)Math.Round(cell.W * clampSc));
        }
        int dstX = (outSize - dw) / 2;
        int dstY = outSize - baseYOffset - dh;
        Bitmap outBmp = new Bitmap(outSize, outSize, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(outBmp)) {
            g.Clear(Color.Transparent);
            g.InterpolationMode = InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            g.DrawImage(cell.Tight, new Rectangle(dstX, dstY, dw, dh), new Rectangle(0, 0, cell.W, cell.H), GraphicsUnit.Pixel);
        }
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
                using (Bitmap sp = new Bitmap(paths[i]))
                    g.DrawImage(sp, (i % cols) * sw, (i / cols) * sh, sw, sh);
            }
        }
        sheet.Save(outPath, ImageFormat.Png);
        sheet.Dispose();
    }
}
"@

$refs = if ($PSVersionTable.PSEdition -eq 'Core') {
    @('System.Drawing.Common', 'System.Drawing.Primitives')
} else {
    @('System.Drawing')
}
Add-Type -TypeDefinition $csCode -ReferencedAssemblies $refs

$SZ = 96
$TargetCharH = 78

function Extract-RowScaled($bmp, $rows, $cols, $rowIdx, $refCols, $flipX) {
    $cellW = [int]($bmp.Width / $cols)
    $cellH = [int]($bmp.Height / $rows)
    $cells = @()
    for ($c = 0; $c -lt $cols; $c++) {
        $cells += [UniformMagentaSlicer]::ExtractCell($bmp, $c * $cellW, $rowIdx * $cellH, $cellW, $cellH, $flipX)
    }
    $sumH = 0.0
    foreach ($rc in $refCols) { $sumH += [double]$cells[$rc].H }
    $refH = $sumH / [Math]::Max(1, $refCols.Count)
    $sc = [double]$TargetCharH / [Math]::Max(1.0, $refH)
    return @{ cells = $cells; sc = $sc }
}

function Dispose-Row($rowObj) {
    foreach ($cell in $rowObj.cells) { $cell.Tight.Dispose() }
}

function Slice-RowUniform($bmp, $rows, $cols, $rowIdx, $refCols, $flipX, $outPrefix, $baseYOffset) {
    $r = Extract-RowScaled $bmp $rows $cols $rowIdx $refCols $flipX
    $outPaths = @()
    for ($c = 0; $c -lt $cols; $c++) {
        $p = Join-Path $OutDir ("{0}_f{1}.png" -f $outPrefix, $c)
        $img = [UniformMagentaSlicer]::RenderUniform($r.cells[$c], $r.sc, $SZ, $baseYOffset)
        $img.Save($p, [System.Drawing.Imaging.ImageFormat]::Png)
        $img.Dispose()
        $outPaths += $p
    }
    Dispose-Row $r
    return $outPaths
}

function Save-PickedWalk($dirIdx, $picks, $baseYOffset) {
    $outPaths = @()
    for ($f = 0; $f -lt $picks.Count; $f++) {
        $pk = $picks[$f]
        $p = Join-Path $OutDir ("walk_d{0}_f{1}.png" -f $dirIdx, $f)
        $img = [UniformMagentaSlicer]::RenderUniform($pk.row.cells[$pk.col], $pk.row.sc, $SZ, $baseYOffset)
        $img.Save($p, [System.Drawing.Imaging.ImageFormat]::Png)
        $img.Dispose()
        $outPaths += $p
    }
    return $outPaths
}

# 1. Walk v3: TRUE opposite-arm & opposite-leg alternating 6-frame cycles for ALL 8 directions at locked 78px!
$waBmp    = [System.Drawing.Bitmap]::new($WalkA)
$waAltBmp = [System.Drawing.Bitmap]::new($WalkAAlt)
$wbBmp    = [System.Drawing.Bitmap]::new($WalkB)
$walkPrev = @()

# d0 (Front)
$walkPrev += Slice-RowUniform $waBmp 3 6 0 @(1, 4) $false "walk_d0" 4

# d1 (Front-Right) & d7 (Front-Left): true alternating near-arm back (f0) vs near-arm forward (f3)!
foreach ($pair in @(@{ d=1; flip=$false }, @{ d=7; flip=$true })) {
    $rCur = Extract-RowScaled $waBmp    3 6 1 @(1, 4) $pair.flip
    $rAlt = Extract-RowScaled $waAltBmp 3 6 1 @(1, 4) $pair.flip
    $picks = @(
        @{ row=$rCur; col=0 }, # f0: wide stride, near arm BACK / far arm FWD
        @{ row=$rCur; col=1 }, # f1: upright passing
        @{ row=$rCur; col=5 }, # f2: mid-stride transition
        @{ row=$rAlt; col=2 }, # f3: wide stride, near arm FWD / far arm BACK
        @{ row=$rCur; col=4 }, # f4: upright passing
        @{ row=$rAlt; col=5 }  # f5: opposite mid-stride transition
    )
    $walkPrev += Save-PickedWalk $pair.d $picks 4
    Dispose-Row $rCur; Dispose-Row $rAlt
}

# d2 (Right) & d6 (Left): true alternating near-arm forward (f0) vs near-arm back (f3)!
foreach ($pair in @(@{ d=2; flip=$false }, @{ d=6; flip=$true })) {
    $rCur = Extract-RowScaled $waBmp    3 6 2 @(1, 4) $pair.flip
    $rAlt = Extract-RowScaled $waAltBmp 3 6 2 @(1, 4) $pair.flip
    $picks = @(
        @{ row=$rCur; col=0 }, # f0: wide stride, near arm FWD
        @{ row=$rCur; col=1 }, # f1: upright passing
        @{ row=$rCur; col=2 }, # f2: back foot lift
        @{ row=$rAlt; col=2 }, # f3: wide stride, near arm BACK (exposing waist/belt)
        @{ row=$rCur; col=4 }, # f4: upright passing
        @{ row=$rCur; col=5 }  # f5: front foot reach
    )
    $walkPrev += Save-PickedWalk $pair.d $picks 4
    Dispose-Row $rCur; Dispose-Row $rAlt
}

# d3 (Back-Right) & d5 (Back-Left): true alternating near-arm forward (f0) vs near-arm back (f3)!
foreach ($pair in @(@{ d=3; flip=$false }, @{ d=5; flip=$true })) {
    $rB = Extract-RowScaled $wbBmp 2 6 0 @(1, 4) $pair.flip
    $picks = @(
        @{ row=$rB; col=0 }, # f0: wide stride, near arm FWD
        @{ row=$rB; col=1 }, # f1: upright passing
        @{ row=$rB; col=2 }, # f2: back foot tuck/lift
        @{ row=$rB; col=5 }, # f3: stride, near arm BACK
        @{ row=$rB; col=4 }, # f4: upright passing
        @{ row=$rB; col=3 }  # f5: stride reach
    )
    $walkPrev += Save-PickedWalk $pair.d $picks 4
    Dispose-Row $rB
}

# d4 (Back)
$walkPrev += Slice-RowUniform $wbBmp 2 6 1 @(1, 4) $false "walk_d4" 4
$waBmp.Dispose(); $waAltBmp.Dispose(); $wbBmp.Dispose()

# 2. Attack (8 dirs x 4 frames, refCols=3 upright recovery -> lunge crouches naturally with exact idle head scale!)
$aaBmp = [System.Drawing.Bitmap]::new($AtkA)
$abBmp = [System.Drawing.Bitmap]::new($AtkB)
$atkPrev = @()
$atkMap = @(
    @{ d=0; bmp=$aaBmp; rows=3; row=0; flip=$false },
    @{ d=1; bmp=$aaBmp; rows=3; row=1; flip=$false },
    @{ d=2; bmp=$aaBmp; rows=3; row=2; flip=$false },
    @{ d=3; bmp=$abBmp; rows=2; row=0; flip=$false },
    @{ d=4; bmp=$abBmp; rows=2; row=1; flip=$false },
    @{ d=5; bmp=$abBmp; rows=2; row=0; flip=$true  },
    @{ d=6; bmp=$aaBmp; rows=3; row=2; flip=$true  },
    @{ d=7; bmp=$aaBmp; rows=3; row=1; flip=$true  }
)
foreach ($a in $atkMap) {
    $atkPrev += Slice-RowUniform $a.bmp $a.rows 4 $a.row @(3) $a.flip ("atk_d{0}" -f $a.d) 4
}
$aaBmp.Dispose(); $abBmp.Dispose()

# 3. Jump (2 rows x 5 cols -> 8 dirs x 2 frames: f0=Rising Leap, f1=Graceful Descent, locked to 78px standing scale!)
$jBmp = [System.Drawing.Bitmap]::new($JumpSh)
$jCellW = [int]($jBmp.Width / 5)
$jCellH = [int]($jBmp.Height / 2)
$jMap = @(
    @{ d=0; col=0; flip=$false },
    @{ d=1; col=1; flip=$false },
    @{ d=2; col=2; flip=$false },
    @{ d=3; col=3; flip=$false },
    @{ d=4; col=4; flip=$false },
    @{ d=5; col=3; flip=$true  },
    @{ d=6; col=2; flip=$true  },
    @{ d=7; col=1; flip=$true  }
)
$jumpPrev = @()
foreach ($j in $jMap) {
    $c0 = [UniformMagentaSlicer]::ExtractCell($jBmp, $j.col * $jCellW, 0,       $jCellW, $jCellH, $j.flip)
    $c1 = [UniformMagentaSlicer]::ExtractCell($jBmp, $j.col * $jCellW, $jCellH, $jCellW, $jCellH, $j.flip)
    # Calibrate on f1 (extended descent legs = full standing height) so rising leap tucks legs cleanly without head pop!
    $sc = [double]$TargetCharH / [Math]::Max(1.0, [double]$c1.H)
    for ($fi = 0; $fi -lt 2; $fi++) {
        $cell = if ($fi -eq 0) { $c0 } else { $c1 }
        $p = Join-Path $OutDir ("jump_d{0}_f{1}.png" -f $j.d, $fi)
        $img = [UniformMagentaSlicer]::RenderUniform($cell, $sc, $SZ, 4)
        $img.Save($p, [System.Drawing.Imaging.ImageFormat]::Png)
        $img.Dispose()
        $jumpPrev += $p
    }
    $c0.Tight.Dispose(); $c1.Tight.Dispose()
}
$jBmp.Dispose()

[UniformMagentaSlicer]::SaveContactGrid($walkPrev, 6, 2, "d:\project\XianxiaHD2D\hero_ws_walk_v2_check.png")
[UniformMagentaSlicer]::SaveContactGrid($atkPrev,  4, 2, "d:\project\XianxiaHD2D\hero_ws_atk_check.png")
[UniformMagentaSlicer]::SaveContactGrid($jumpPrev, 2, 2, "d:\project\XianxiaHD2D\hero_ws_jump_check.png")
Write-Host "ALL_V2_ACTIONS_SLICED: 48 walk + 32 attack + 16 jump = 96 uniform-scale zero-halo sprites!"
