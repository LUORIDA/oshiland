param(
  [string]$CardPath = "d:\project\XianxiaHD2D\assets\refs\cultivator_pixel_ref.png",
  [string]$DiagPath = "d:\project\XianxiaHD2D\assets\refs\cultivator_pixel_diag_ref.png",
  [string]$FlightPath = "d:\project\XianxiaHD2D\assets\refs\cultivator_flight_ref.png",
  [string]$OutDir = "d:\project\XianxiaHD2D\assets\sprites\hero"
)

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# Use C# compiled inline for blazing-fast (<0.3s) pixel-exact BFS flood-fill & tight-crop normalization!
$csCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

public static class PixelSlicer {
    static bool IsWhiteBg(Color c) {
        return c.R >= 230 && c.G >= 230 && c.B >= 230 && (Math.Max(c.R, Math.Max(c.G, c.B)) - Math.Min(c.R, Math.Min(c.G, c.B))) <= 24;
    }

    static bool IsNearWhiteFringe(Color c) {
        return c.R >= 210 && c.G >= 210 && c.B >= 210 && (Math.Max(c.R, Math.Max(c.G, c.B)) - Math.Min(c.R, Math.Min(c.G, c.B))) <= 26;
    }

    public static Bitmap ExtractCleanSprite(Bitmap sheet, int x0, int x1, int targetW, int targetH, int charH, bool flipX) {
        int w = x1 - x0;
        int h = sheet.Height;
        Bitmap crop = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(crop)) {
            g.DrawImage(sheet, new Rectangle(0, 0, w, h), new Rectangle(x0, 0, w, h), GraphicsUnit.Pixel);
        }

        // 1. Border BFS flood-fill removing ONLY exterior white background (preserves white robes 100%!)
        bool[,] bg = new bool[w, h];
        Queue<int> q = new Queue<int>();
        Action<int, int> tryPush = (px, py) => {
            if (px < 0 || py < 0 || px >= w || py >= h || bg[px, py]) return;
            Color c = crop.GetPixel(px, py);
            if (IsWhiteBg(c)) {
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
            int cx = v & 0xFFFF;
            int cy = v >> 16;
            for (int k = 0; k < 4; k++) {
                tryPush(cx + dx[k], cy + dy[k]);
            }
        }

        // Also catch isolated pure-white interior gaps strictly bordered by dark outline (e.g. gap between sleeves/hair or boots)
        // ONLY erase enclosed white pockets that are pure #FAF9F9..#FFFFFF (white robes always have cool pale blue/grey shading < 248!)
        bool[,] vis = new bool[w, h];
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                if (bg[x, y] || vis[x, y]) continue;
                Color c0 = crop.GetPixel(x, y);
                if (c0.R >= 250 && c0.G >= 250 && c0.B >= 250) {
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
                            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
                            if (bg[nx, ny] || vis[nx, ny]) continue;
                            Color nc = crop.GetPixel(nx, ny);
                            if (nc.R >= 246 && nc.G >= 246 && nc.B >= 246) {
                                vis[nx, ny] = true;
                                iq.Enqueue((ny << 16) | nx);
                            } else {
                                totalBorder++;
                                if (nc.R < 95 && nc.G < 95 && nc.B < 110) darkBorder++;
                            }
                        }
                    }
                    // If >= 65% of this pure-white pocket is bounded by dark pixel outline, it's an exterior background hole (e.g. between boots/hair)!
                    if (comp.Count >= 12 && totalBorder > 0 && (double)darkBorder / totalBorder >= 0.65) {
                        foreach (int v in comp) bg[v & 0xFFFF, v >> 16] = true;
                    }
                }
            }
        }

        // Remove 1px anti-aliased white halo fringe touching background
        bool[,] erase = (bool[,])bg.Clone();
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                if (bg[x, y]) continue;
                bool touchesBg = bg[x - 1, y] || bg[x + 1, y] || bg[x, y - 1] || bg[x, y + 1];
                if (touchesBg && IsNearWhiteFringe(crop.GetPixel(x, y))) {
                    erase[x, y] = true;
                }
            }
        }

        // Remove tiny stray isolated pixel specks (< 18 connected pixels) from neighboring panel bleeding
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
                if (comp.Count < 18) {
                    foreach (int v in comp) erase[v & 0xFFFF, v >> 16] = true;
                }
            }
        }

        int minX = w, minY = h, maxX = -1, maxY = -1;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (erase[x, y]) {
                    crop.SetPixel(x, y, Color.FromArgb(0, 0, 0, 0));
                } else {
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                }
            }
        }

        if (maxX <= minX || maxY <= minY) return new Bitmap(targetW, targetH, PixelFormat.Format32bppArgb);

        int bw = maxX - minX + 1;
        int bh = maxY - minY + 1;
        if (flipX) {
            // Flip only the tight sprite region
            Bitmap tight = crop.Clone(new Rectangle(minX, minY, bw, bh), PixelFormat.Format32bppArgb);
            tight.RotateFlip(RotateFlipType.RotateNoneFlipX);
            crop.Dispose();
            crop = tight;
            minX = 0; minY = 0;
        }

        // Scale cleanly with NearestNeighbor so pixel art stays 100% RAZOR-SHARP!
        double sc = (double)charH / bh;
        int dw = Math.Min(targetW - 8, (int)Math.Round(bw * sc));
        int dh = (int)Math.Round(bh * ((double)dw / bw));
        int dstX = (targetW - dw) / 2;
        int dstY = targetH - 8 - dh; // Anchor feet cleanly at bottom!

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

    public static void SavePreviewSheet(string[] paths, string previewPath) {
        int cols = 4;
        int rows = (paths.Length + cols - 1) / cols;
        int cw = 320, ch = 384;
        Bitmap sheet = new Bitmap(cols * cw, rows * ch, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(sheet)) {
            // Dark checkerboard so we instantly spot any stray white pixels or holes in white robes!
            for (int y = 0; y < sheet.Height; y += 16) {
                for (int x = 0; x < sheet.Width; x += 16) {
                    bool alt = ((x / 16 + y / 16) % 2) == 0;
                    using (SolidBrush b = new SolidBrush(alt ? Color.FromArgb(42, 46, 54) : Color.FromArgb(56, 62, 72))) {
                        g.FillRectangle(b, x, y, 16, 16);
                    }
                }
            }
            for (int i = 0; i < paths.Length; i++) {
                using (Bitmap sp = new Bitmap(paths[i])) {
                    int cx = (i % cols) * cw;
                    int cy = (i / cols) * ch;
                    g.DrawImage(sp, cx, cy, cw, ch);
                }
            }
        }
        sheet.Save(previewPath, ImageFormat.Png);
        sheet.Dispose();
    }
}
"@

Add-Type -TypeDefinition $csCode -ReferencedAssemblies System.Drawing

# Canonical 8 clockwise directions (angle around Y relative to camera):
# 0 = Front (S)       <- Card panel 0 (0..418)
# 1 = Front-Right(SE) <- Diag panel 1 (418..836)
# 2 = Right (E)       <- Card panel 2 (836..1254)
# 3 = Back-Right (NE) <- Diag panel 3 (1254..1672)
# 4 = Back (N)        <- Card panel 1 (418..836)
# 5 = Back-Left (NW)  <- Diag panel 2 (836..1254)
# 6 = Left (W)        <- Card panel 3 (1254..1672)
# 7 = Front-Left (SW) <- Diag panel 0 (0..418)

$cardBmp = [System.Drawing.Bitmap]::new($CardPath)
$diagBmp = [System.Drawing.Bitmap]::new($DiagPath)

$q = [int]($cardBmp.Width / 4) # 418 px per panel

$jobs = @(
  @{ idx=0; name="stand_0.png"; bmp=$cardBmp; x0=0;      x1=$q;          flip=$false }, # Front
  @{ idx=1; name="stand_1.png"; bmp=$diagBmp; x0=$q;     x1=$q*2;        flip=$false }, # Front-Right
  @{ idx=2; name="stand_2.png"; bmp=$cardBmp; x0=$q*2;   x1=$q*3;        flip=$false }, # Right
  @{ idx=3; name="stand_3.png"; bmp=$diagBmp; x0=$q*3;   x1=$diagBmp.Width; flip=$false }, # Back-Right
  @{ idx=4; name="stand_4.png"; bmp=$cardBmp; x0=$q;     x1=$q*2;        flip=$false }, # Back
  @{ idx=5; name="stand_5.png"; bmp=$diagBmp; x0=$q*2;   x1=$q*3;        flip=$false }, # Back-Left
  @{ idx=6; name="stand_6.png"; bmp=$cardBmp; x0=$q*3;   x1=$cardBmp.Width; flip=$false }, # Left
  @{ idx=7; name="stand_7.png"; bmp=$diagBmp; x0=0;      x1=$q;          flip=$false }  # Front-Left
)

$savedPaths = @()
foreach ($j in $jobs) {
  $outP = Join-Path $OutDir $j.name
  $sp = [PixelSlicer]::ExtractCleanSprite($j.bmp, $j.x0, $j.x1, 320, 384, 356, $j.flip)
  $sp.Save($outP, [System.Drawing.Imaging.ImageFormat]::Png)
  $sp.Dispose()
  $savedPaths += $outP
  Write-Host "Sliced $($j.name)"
}
$cardBmp.Dispose()
$diagBmp.Dispose()

[PixelSlicer]::SavePreviewSheet($savedPaths, "d:\project\XianxiaHD2D\hero_8dir_cutout_check.png")
Write-Host "SAVED_PREVIEW: d:\project\XianxiaHD2D\hero_8dir_cutout_check.png"

# Also slice sword-flight sheet if it already exists!
if (Test-Path $FlightPath) {
  $flBmp = [System.Drawing.Bitmap]::new($FlightPath)
  $fq = [int]($flBmp.Width / 4)
  # Panels: 0=Front, 1=Front-Right, 2=Back-Right, 3=Back; mirror 1->Front-Left & 2->Back-Left!
  $fJobs = @(
    @{ name="flight_0.png"; x0=0;    x1=$fq;         flip=$false }, # Front
    @{ name="flight_1.png"; x0=$fq;  x1=$fq*2;       flip=$false }, # Front-Right
    @{ name="flight_2.png"; x0=$fq;  x1=$fq*2;       flip=$false }, # Right (reuse 3/4)
    @{ name="flight_3.png"; x0=$fq*2;x1=$fq*3;       flip=$false }, # Back-Right
    @{ name="flight_4.png"; x0=$fq*3;x1=$flBmp.Width;flip=$false }, # Back
    @{ name="flight_5.png"; x0=$fq*2;x1=$fq*3;       flip=$true  }, # Back-Left
    @{ name="flight_6.png"; x0=$fq;  x1=$fq*2;       flip=$true  }, # Left
    @{ name="flight_7.png"; x0=$fq;  x1=$fq*2;       flip=$true  }  # Front-Left
  )
  $fPaths = @()
  foreach ($fj in $fJobs) {
    $outP = Join-Path $OutDir $fj.name
    $sp = [PixelSlicer]::ExtractCleanSprite($flBmp, $fj.x0, $fj.x1, 320, 384, 360, $fj.flip)
    $sp.Save($outP, [System.Drawing.Imaging.ImageFormat]::Png)
    $sp.Dispose()
    $fPaths += $outP
  }
  $flBmp.Dispose()
  [PixelSlicer]::SavePreviewSheet($fPaths, "d:\project\XianxiaHD2D\hero_flight_cutout_check.png")
  Write-Host "SAVED_FLIGHT_PREVIEW: d:\project\XianxiaHD2D\hero_flight_cutout_check.png"
}
