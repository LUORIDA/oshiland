param(
  [string]$WalkSheet   = "d:\project\XianxiaHD2D\assets\refs\hero_q_walk_sheet.png",
  [string]$ActionSheet = "d:\project\XianxiaHD2D\assets\refs\hero_q_action_sheet.png",
  [string]$OutDir      = "d:\project\XianxiaHD2D\assets\sprites\hero_q"
)

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$csCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

public static class QSpriteSlicer {
    static bool IsWhiteBg(Color c) {
        return c.R >= 218 && c.G >= 218 && c.B >= 218 && (Math.Max(c.R, Math.Max(c.G, c.B)) - Math.Min(c.R, Math.Min(c.G, c.B))) <= 32;
    }

    static bool IsOuterHalo(Color c) {
        // Never eat glowing cyan sword-qi aura (high blue/green vs red)
        if ((c.B - c.R) > 26 || (c.G - c.R) > 24) return false;
        // Neutral/bright grey-white AA fringe sitting OUTSIDE the dark pixel outline!
        int luma = (c.R * 3 + c.G * 6 + c.B) / 10;
        int sat = Math.Max(c.R, Math.Max(c.G, c.B)) - Math.Min(c.R, Math.Min(c.G, c.B));
        return luma >= 128 && sat <= 46;
    }

    public static Bitmap ExtractCell(Bitmap sheet, int x0, int y0, int cw, int ch, int targetW, int targetH, int charH, bool flipX) {
        int w = Math.Min(cw, sheet.Width - x0);
        int h = Math.Min(ch, sheet.Height - y0);
        Bitmap crop = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(crop)) {
            g.DrawImage(sheet, new Rectangle(0, 0, w, h), new Rectangle(x0, y0, w, h), GraphicsUnit.Pixel);
        }

        // 1. Border BFS flood-fill (erases exterior white background, preserves white robes 100%!)
        bool[,] bg = new bool[w, h];
        Queue<int> q = new Queue<int>();
        Action<int, int> tryPush = (px, py) => {
            if (px < 0 || py < 0 || px >= w || py >= h || bg[px, py]) return;
            if (IsWhiteBg(crop.GetPixel(px, py))) {
                bg[px, py] = true;
                q.Enqueue((py << 16) | px);
            }
        };
        for (int x = 0; x < w; x++) { tryPush(x, 0); tryPush(x, h - 1); }
        for (int y = 0; y < h; y++) { tryPush(0, y); tryPush(w - 1, y); }

        int[] dx = { -1, 1, 0, 0 };
        int[] dy = { 0, 0, -1, 1 };
        while (q.Count > 0) {
            int v = q.Dequeue();
            int cx = v & 0xFFFF, cy = v >> 16;
            for (int k = 0; k < 4; k++) tryPush(cx + dx[k], cy + dy[k]);
        }

        // Catch enclosed pure-white background holes bounded by dark outline (between boots / hair ribbons / sleeves)
        bool[,] vis = new bool[w, h];
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                if (bg[x, y] || vis[x, y]) continue;
                Color c0 = crop.GetPixel(x, y);
                if (c0.R >= 248 && c0.G >= 248 && c0.B >= 248) {
                    List<int> comp = new List<int>();
                    Queue<int> iq = new Queue<int>();
                    vis[x, y] = true;
                    iq.Enqueue((y << 16) | x);
                    int darkBorder = 0, totalBorder = 0;
                    while (iq.Count > 0) {
                        int v = iq.Dequeue();
                        comp.Add(v);
                        int cx = v & 0xFFFF, cy = v >> 16;
                        for (int k = 0; k < 4; k++) {
                            int nx = cx + dx[k], ny = cy + dy[k];
                            if (nx < 0 || ny < 0 || nx >= w || ny >= h || bg[nx, ny] || vis[nx, ny]) continue;
                            Color nc = crop.GetPixel(nx, ny);
                            if (nc.R >= 244 && nc.G >= 244 && nc.B >= 244) {
                                vis[nx, ny] = true;
                                iq.Enqueue((ny << 16) | nx);
                            } else {
                                totalBorder++;
                                if (nc.R < 105 && nc.G < 105 && nc.B < 120) darkBorder++;
                            }
                        }
                    }
                    if (comp.Count >= 6 && totalBorder > 0 && (double)darkBorder / totalBorder >= 0.62) {
                        foreach (int v in comp) bg[v & 0xFFFF, v >> 16] = true;
                    }
                }
            }
        }

        // Multi-pass outer halo erosion (strips full 2-3px neural AA white/light-grey fringe outside the dark pixel outline!)
        // Stops dead the instant it hits the dark outline pixels (luma < 128) OR cyan sword aura!
        bool[,] erase = (bool[,])bg.Clone();
        for (int pass = 0; pass < 3; pass++) {
            bool[,] nextErase = (bool[,])erase.Clone();
            for (int y = 1; y < h - 1; y++) {
                for (int x = 1; x < w - 1; x++) {
                    if (erase[x, y]) continue;
                    bool touchesBg = erase[x - 1, y] || erase[x + 1, y] || erase[x, y - 1] || erase[x, y + 1]
                                  || erase[x - 1, y - 1] || erase[x + 1, y - 1] || erase[x - 1, y + 1] || erase[x + 1, y + 1];
                    if (touchesBg && IsOuterHalo(crop.GetPixel(x, y))) {
                        nextErase[x, y] = true;
                    }
                }
            }
            erase = nextErase;
        }

        // Also catch interior light-grey/white pockets strictly enclosed inside hair strands / between arms & sword (luma >= 180)
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                if (erase[x, y]) continue;
                Color c = crop.GetPixel(x, y);
                bool touchesBg = erase[x - 1, y] || erase[x + 1, y] || erase[x, y - 1] || erase[x, y + 1];
                // Decontaminate any final 1px pale edge pixel touching transparent background:
                // if it is NOT cyan sword glow and brighter than dark charcoal outline, darken it cleanly onto the outline!
                if (touchesBg && (c.B - c.R) <= 24 && (c.G - c.R) <= 22) {
                    int luma = (c.R * 3 + c.G * 6 + c.B) / 10;
                    if (luma > 92) {
                        crop.SetPixel(x, y, Color.FromArgb(255, (int)(c.R * 0.42), (int)(c.G * 0.42), (int)(c.B * 0.46)));
                    }
                }
            }
        }

        // Remove tiny stray specks (< 16 px)
        bool[,] svis = new bool[w, h];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (erase[x, y] || svis[x, y]) continue;
                List<int> comp = new List<int>();
                Queue<int> sq = new Queue<int>();
                svis[x, y] = true;
                sq.Enqueue((y << 16) | x);
                while (sq.Count > 0) {
                    int v = sq.Dequeue();
                    comp.Add(v);
                    int cx = v & 0xFFFF, cy = v >> 16;
                    for (int k = 0; k < 4; k++) {
                        int nx = cx + dx[k], ny = cy + dy[k];
                        if (nx >= 0 && ny >= 0 && nx < w && ny < h && !erase[nx, ny] && !svis[nx, ny]) {
                            svis[nx, ny] = true;
                            sq.Enqueue((ny << 16) | nx);
                        }
                    }
                }
                if (comp.Count < 16) foreach (int v in comp) erase[v & 0xFFFF, v >> 16] = true;
            }
        }

        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (erase[x, y]) crop.SetPixel(x, y, Color.FromArgb(0, 0, 0, 0));
                else {
                    if (x < minX) minX = x; if (x > maxX) maxX = x;
                    if (y < minY) minY = y; if (y > maxY) maxY = y;
                }
            }
        }

        if (maxX <= minX || maxY <= minY) return new Bitmap(targetW, targetH, PixelFormat.Format32bppArgb);
        int bw = maxX - minX + 1;
        int bh = maxY - minY + 1;
        if (flipX) {
            Bitmap tight = crop.Clone(new Rectangle(minX, minY, bw, bh), PixelFormat.Format32bppArgb);
            tight.RotateFlip(RotateFlipType.RotateNoneFlipX);
            crop.Dispose();
            crop = tight;
            minX = 0; minY = 0;
        }

        // Uniform height normalization & crisp NearestNeighbor scaling, feet anchored cleanly at bottom!
        double sc = (double)charH / bh;
        int dw = (int)Math.Round(bw * sc);
        int dh = charH;
        if (dw > targetW - 8) {
            double sc2 = (double)(targetW - 8) / bw;
            dw = targetW - 8;
            dh = (int)Math.Round(bh * sc2);
        }
        int dstX = (targetW - dw) / 2;
        int dstY = targetH - 10 - dh;

        Bitmap outBmp = new Bitmap(targetW, targetH, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(outBmp)) {
            g.Clear(Color.Transparent);
            g.InterpolationMode = InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            g.DrawImage(crop, new Rectangle(dstX, dstY, dw, dh), new Rectangle(minX, minY, bw, bh), GraphicsUnit.Pixel);
        }
        crop.Dispose();
        return outBmp;
    }

    public static void SaveContactGrid(string[] paths, int cols, int cw, int ch, string outPath) {
        int rows = (paths.Length + cols - 1) / cols;
        Bitmap sheet = new Bitmap(cols * cw, rows * ch, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(sheet)) {
            for (int y = 0; y < sheet.Height; y += 16)
                for (int x = 0; x < sheet.Width; x += 16)
                    using (SolidBrush b = new SolidBrush(((x/16 + y/16)%2==0) ? Color.FromArgb(40,44,52) : Color.FromArgb(54,60,70)))
                        g.FillRectangle(b, x, y, 16, 16);
            for (int i = 0; i < paths.Length; i++) {
                using (Bitmap sp = new Bitmap(paths[i])) {
                    g.DrawImage(sp, (i % cols) * cw, (i / cols) * ch, cw, ch);
                }
            }
        }
        sheet.Save(outPath, ImageFormat.Png);
        sheet.Dispose();
    }
}
"@

Add-Type -TypeDefinition $csCode -ReferencedAssemblies System.Drawing

# Slice 5x4 Walk Sheet -> Full 8 Directions x 4 Frames (32 transparent PNGs!)
# Canonical clockwise 8 dirs:
#   d0 = Front (Row 0), d1 = Front-Right (Row 1), d2 = Right (Row 2), d3 = Back-Right (Row 3), d4 = Back (Row 4)
#   d5 = Back-Left (Row 3 flipX), d6 = Left (Row 2 flipX), d7 = Front-Left (Row 1 flipX)
$walkBmp = [System.Drawing.Bitmap]::new($WalkSheet)
$cw = [int]($walkBmp.Width / 4)
$ch = [int]($walkBmp.Height / 5)

$dirMap = @(
  @{ d=0; row=0; flip=$false },
  @{ d=1; row=1; flip=$false },
  @{ d=2; row=2; flip=$false },
  @{ d=3; row=3; flip=$false },
  @{ d=4; row=4; flip=$false },
  @{ d=5; row=3; flip=$true  },
  @{ d=6; row=2; flip=$true  },
  @{ d=7; row=1; flip=$true  }
)

$previewList = @()
foreach ($dm in $dirMap) {
  for ($f = 0; $f -lt 4; $f++) {
    $outP = Join-Path $OutDir ("walk_d{0}_f{1}.png" -f $dm.d, $f)
    $sp = [QSpriteSlicer]::ExtractCell($walkBmp, $f * $cw, $dm.row * $ch, $cw, $ch, 256, 256, 224, $dm.flip)
    $sp.Save($outP, [System.Drawing.Imaging.ImageFormat]::Png)
    $sp.Dispose()
    $previewList += $outP
  }
}
$walkBmp.Dispose()
[QSpriteSlicer]::SaveContactGrid($previewList, 8, 256, 256, "d:\project\XianxiaHD2D\hero_q_walk_8dir_check.png")
Write-Host "SLICED_32_WALK_FRAMES -> d:\project\XianxiaHD2D\hero_q_walk_8dir_check.png"

# If 2x5 Action Sheet (Row 0 = Sword Flight, Row 1 = Sword Cast) exists, slice all 8 dirs for both!
if (Test-Path $ActionSheet) {
  $actBmp = [System.Drawing.Bitmap]::new($ActionSheet)
  $acw = [int]($actBmp.Width / 5)
  $ach = [int]($actBmp.Height / 2)
  $colMap = @(
    @{ d=0; col=0; flip=$false },
    @{ d=1; col=1; flip=$false },
    @{ d=2; col=2; flip=$false },
    @{ d=3; col=3; flip=$false },
    @{ d=4; col=4; flip=$false },
    @{ d=5; col=3; flip=$true  },
    @{ d=6; col=2; flip=$true  },
    @{ d=7; col=1; flip=$true  }
  )
  $actPrev = @()
  foreach ($cm in $colMap) {
    $outF = Join-Path $OutDir ("flight_d{0}.png" -f $cm.d)
    $spF = [QSpriteSlicer]::ExtractCell($actBmp, $cm.col * $acw, 0, $acw, $ach, 256, 256, 232, $cm.flip)
    $spF.Save($outF, [System.Drawing.Imaging.ImageFormat]::Png); $spF.Dispose()
    $actPrev += $outF
  }
  foreach ($cm in $colMap) {
    $outC = Join-Path $OutDir ("cast_d{0}.png" -f $cm.d)
    $spC = [QSpriteSlicer]::ExtractCell($actBmp, $cm.col * $acw, $ach, $acw, $ach, 256, 256, 224, $cm.flip)
    $spC.Save($outC, [System.Drawing.Imaging.ImageFormat]::Png); $spC.Dispose()
    $actPrev += $outC
  }
  $actBmp.Dispose()
  [QSpriteSlicer]::SaveContactGrid($actPrev, 8, 256, 256, "d:\project\XianxiaHD2D\hero_q_action_8dir_check.png")
  Write-Host "SLICED_16_ACTION_FRAMES -> d:\project\XianxiaHD2D\hero_q_action_8dir_check.png"
}
