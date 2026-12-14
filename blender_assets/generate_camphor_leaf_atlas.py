"""Generate crisp, zero-noise botanical 512x512 RGBA Albedo + Tangent Normal Map
for Chinese Century Camphor (香樟树) leaf-cluster sprigs (`assets/textures/foliage/`).

Botanical traits of real *Cinnamomum camphora* (香樟):
  - Elliptical-ovate glossy leathery leaves with slender curved drip-tips (滴水叶尖)
  - Iconic trinerved venation (三出脉: central midrib + twin arching basal lateral veins)
  - Subtle tonal range across a sprig: deep cool-emerald older leaves + fresher sunlit olive-jade tip shoots
  - Delicate dark woody petiole stems uniting 9 overlapping leaves into a natural organic branchlet
  - Clean solid alpha + baked cupped 3D leaf normal map (zero noisy 1px static under TAA!)

Run with Blender's embedded Python (has numpy!) or system Python:
  blender --background --python blender_assets/generate_camphor_leaf_atlas.py
"""

from math import cos, exp, pi, sin, sqrt
from pathlib import Path
import bpy
import numpy as np


OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures" / "foliage"
SIZE = 512


def smoothstep(edge0, edge1, x):
    denom = np.asarray(edge1 - edge0, dtype=np.float32)
    safe_d = np.where(np.abs(denom) < 1e-6, 1e-6, denom)
    t = np.clip((x - edge0) / safe_d, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def save_png(path: Path, rgba_float: np.ndarray, is_data: bool = False):
    """Save HxWx4 float32 [0..1] array cleanly as an 8-bit PNG via Blender's native Image API."""
    h, w, _ = rgba_float.shape
    img = bpy.data.images.new(path.stem, width=w, height=h, alpha=True, float_buffer=False)
    if is_data:
        img.colorspace_settings.name = "Non-Color"
    # Blender Image pixels are bottom-to-top; flip Y so UV (0,0)=bottom-left matches standard top-down coordinates
    flat = np.ascontiguousarray(rgba_float[::-1, :, :]).astype(np.float32).ravel()
    img.pixels.foreach_set(flat)
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def build_camphor_sprig_atlas():
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # Coordinate grid in [-1, 1] with y=0 at bottom petiole base, y=1 at top shoot tip
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    u = (xx + 0.5) / SIZE          # 0..1 left->right
    v = 1.0 - (yy + 0.5) / SIZE    # 0..1 bottom->top

    # Output buffers
    col = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    alpha = np.zeros((SIZE, SIZE), dtype=np.float32)
    nrm = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    nrm[:, :, 2] = 1.0
    # Depth buffer so overlapping upper leaves cast crisp soft contact AO onto lower leaves!
    zbuf = np.full((SIZE, SIZE), -10.0, dtype=np.float32)

    # 1. Graceful forked woody camphor branchlet twigs (main stem + 2 side forks)
    def paint_twig_seg(x0, y0, x1, y1, w0, w1):
        nonlocal col, alpha, nrm, zbuf
        dx, dy = x1 - x0, y1 - y0
        seg_l = max(1e-4, sqrt(dx * dx + dy * dy))
        tx, ty = dx / seg_l, dy / seg_l
        rx, ry = ty, -tx
        proj = ((u - x0) * tx + (v - y0) * ty) / seg_l
        t_cl = np.clip(proj, 0.0, 1.0)
        perp = (u - x0) * rx + (v - y0) * ry
        # Gentle organic branch bow
        bow = 0.014 * np.sin(t_cl * pi)
        hw = w0 + (w1 - w0) * t_cl
        dist = np.abs(perp - bow)
        mask = smoothstep(hw + 0.004, hw - 0.002, dist) * smoothstep(-0.02, 0.03, proj) * smoothstep(1.02, 0.97, proj)
        nx_t = np.clip((perp - bow) / np.maximum(1e-4, hw), -1.0, 1.0)
        nz_t = np.sqrt(np.maximum(0.08, 1.0 - nx_t * nx_t))
        t_col = np.stack([
            0.19 * (0.62 + 0.38 * nz_t),
            0.13 * (0.62 + 0.38 * nz_t),
            0.075 * (0.62 + 0.38 * nz_t),
        ], axis=-1)
        m = mask > 0.05
        alpha = np.where(m, np.maximum(alpha, mask), alpha)
        col = np.where(m[:, :, None], col * (1.0 - mask[:, :, None]) + t_col * mask[:, :, None], col)
        nrm[:, :, 0] = np.where(m, nx_t * rx * 0.7, nrm[:, :, 0])
        nrm[:, :, 1] = np.where(m, nx_t * ry * 0.7, nrm[:, :, 1])
        nrm[:, :, 2] = np.where(m, nz_t, nrm[:, :, 2])
        zbuf = np.where(m, 0.12, zbuf)

    paint_twig_seg(0.50, 0.06, 0.50, 0.72, 0.011, 0.004)
    paint_twig_seg(0.50, 0.26, 0.25, 0.52, 0.007, 0.0035)
    paint_twig_seg(0.50, 0.30, 0.76, 0.54, 0.007, 0.0035)
    paint_twig_seg(0.50, 0.48, 0.31, 0.72, 0.006, 0.0030)
    paint_twig_seg(0.50, 0.50, 0.69, 0.73, 0.006, 0.0030)

    # 2. 24 Organically Varied Overlapping Glossy Camphor Leaves (香樟枝叶簇 — SpeedTree / AAA painterly density!)
    # (base_x, base_y, length, half_width, angle_rad_from_up, depth_layer, tone_shift, bend)
    # Every leaf base originates snugly along a twig node (zero floating petioles!) with lush varied sizes & angles!
    leaf_specs = [
        # Deep shaded interior & lower skirt leaves (cool rich dark emerald-jade)
        (0.49, 0.19, 0.27, 0.064, -1.26, 0.20, -0.26, -0.14),
        (0.51, 0.21, 0.26, 0.062,  1.22, 0.22, -0.24,  0.14),
        (0.42, 0.34, 0.28, 0.066, -1.42, 0.26, -0.20, -0.13),
        (0.58, 0.35, 0.28, 0.066,  1.38, 0.28, -0.18,  0.13),
        (0.34, 0.43, 0.26, 0.061, -1.16, 0.32, -0.14, -0.11),
        (0.66, 0.45, 0.26, 0.061,  1.14, 0.34, -0.12,  0.11),
        # Dense organic mid-spray rosette filling twig junctions seamlessly!
        (0.49, 0.29, 0.24, 0.058, -0.68, 0.38, -0.12, -0.07),
        (0.51, 0.32, 0.24, 0.058,  0.64, 0.40, -0.10,  0.07),
        (0.28, 0.50, 0.26, 0.060, -0.84, 0.44, -0.04, -0.10),
        (0.72, 0.51, 0.26, 0.060,  0.86, 0.46, -0.02,  0.10),
        (0.36, 0.46, 0.27, 0.064, -0.46, 0.50,  0.02, -0.08),
        (0.64, 0.47, 0.27, 0.064,  0.48, 0.52,  0.04,  0.08),
        (0.49, 0.42, 0.25, 0.060, -0.22, 0.56,  0.02, -0.05),
        (0.52, 0.44, 0.24, 0.058,  0.26, 0.58,  0.05,  0.05),
        # Upper spreading crown cluster
        (0.34, 0.64, 0.25, 0.058, -1.00, 0.62,  0.08, -0.09),
        (0.66, 0.65, 0.25, 0.058,  0.96, 0.64,  0.10,  0.09),
        (0.37, 0.65, 0.26, 0.060, -0.52, 0.68,  0.14, -0.06),
        (0.63, 0.66, 0.26, 0.060,  0.50, 0.70,  0.15,  0.06),
        (0.46, 0.57, 0.24, 0.058, -0.68, 0.72,  0.12, -0.05),
        (0.54, 0.58, 0.24, 0.058,  0.66, 0.74,  0.14,  0.05),
        # Sunlit tender young emerald-olive tip shoots crowning the sprig!
        (0.45, 0.69, 0.23, 0.054, -0.28, 0.80,  0.20, -0.04),
        (0.55, 0.70, 0.23, 0.054,  0.25, 0.82,  0.22,  0.04),
        (0.49, 0.62, 0.22, 0.054,  0.06, 0.86,  0.18,  0.03),
        (0.50, 0.72, 0.24, 0.056, -0.03, 0.92,  0.28, -0.03),
    ]

    # Subtle organic macro cell variation (very low-frequency so ZERO pixel buzz!)
    macro_var = (
        0.5
        + 0.28 * np.sin(u * 13.0 + v * 9.0)
        + 0.22 * np.cos(u * 8.0 - v * 15.0)
    )

    for (bx, by, L, W, ang, layer_z, tone, bend) in leaf_specs:
        # Local leaf frame anchored directly at leaf base (bx, by)!
        dx = sin(ang)
        dy = cos(ang)
        rx = cos(ang)
        ry = -sin(ang)

        du = u - bx
        dv = v - by

        along = (du * dx + dv * dy) / L
        s_cl = np.clip(along, 0.0, 1.0)
        # Graceful botanical arc bending gently toward tip
        curve = bend * (s_cl * s_cl)
        across = ((du * rx + dv * ry) / W) - curve

        # Iconic *Cinnamomum camphora* elliptical-ovate leaf: cuneate base, fullest at s=0.38, slender drip-tip at s=1.0!
        sin_s = np.maximum(0.0, np.sin(s_cl * pi))
        half_profile = (
            (sin_s ** 0.86)
            * (1.0 - 0.34 * smoothstep(0.52, 1.0, s_cl))
            * (1.0 + 0.14 * np.exp(-((s_cl - 0.34) / 0.20) ** 2))
        )
        # Subtle organic wavy camphor margin
        half_profile *= (1.0 + 0.04 * np.sin(s_cl * pi * 5.0))

        abs_t = np.abs(across)
        edge_dist = (half_profile - abs_t) * W
        leaf_mask = smoothstep(-0.0025, 0.0035, edge_dist) * smoothstep(-0.005, 0.025, along) * smoothstep(1.005, 0.965, along)

        # Delicate leaf petiole connecting base cleanly to twig (only visible where leaf doesn't cover it)
        pet_dist = np.abs((du * rx + dv * ry))
        pet_mask = smoothstep(0.006, 0.002, pet_dist) * smoothstep(-0.12, -0.07, along) * smoothstep(0.05, 0.00, along)
        full_mask = np.maximum(leaf_mask, pet_mask * 0.92)

        # Crisp cupped 3D blade profile + classic camphor trinerved venation (三出脉!)
        rel_t = np.clip(across / np.maximum(0.035, half_profile), -1.2, 1.2)
        midrib_groove = np.exp(-((abs_t * W) / 0.0055) ** 2) * smoothstep(0.02, 0.08, s_cl) * smoothstep(0.96, 0.86, s_cl)
        lat_s = np.clip((s_cl - 0.14) / 0.72, 0.0, 1.0)
        lat_sin = np.maximum(0.0, np.sin(lat_s * pi))
        lat_target = 0.56 * (lat_sin ** 0.82) * half_profile
        lat_vein = np.exp(-(((abs_t - lat_target) * W) / 0.0042) ** 2) * smoothstep(0.12, 0.22, s_cl) * smoothstep(0.86, 0.72, s_cl)
        feather_phase = np.sin((s_cl * 7.2 - abs_t * 2.0) * pi) ** 2
        feather_vein = np.exp(-((1.0 - feather_phase) * 10.0)) * smoothstep(0.22, 0.36, s_cl) * smoothstep(0.90, 0.76, s_cl) * (1.0 - midrib_groove) * 0.38

        vein_total = np.clip(midrib_groove * 0.95 + lat_vein * 0.68 + feather_vein, 0.0, 1.0)

        # Rich deep emerald-jade camphor coloration with subtle waxy sheen gradient!
        base_r = 0.12 + 0.11 * tone + 0.07 * s_cl + 0.035 * (macro_var - 0.5)
        base_g = 0.31 + 0.13 * tone + 0.10 * s_cl + 0.045 * (macro_var - 0.5)
        base_b = 0.11 + 0.03 * tone + 0.015 * s_cl - 0.015 * np.maximum(0.0, tone)

        cup_shade = 0.82 + 0.28 * (1.0 - np.abs(rel_t) * 0.52) * (0.68 + 0.32 * s_cl)
        vein_r = base_r * 1.46 + 0.07
        vein_g = base_g * 1.34 + 0.08
        vein_b = base_b * 1.06 + 0.02

        lr = np.clip((base_r * cup_shade) * (1.0 - vein_total * 0.55) + vein_r * (vein_total * 0.55), 0.03, 0.84)
        lg = np.clip((base_g * cup_shade) * (1.0 - vein_total * 0.55) + vein_g * (vein_total * 0.55), 0.07, 0.92)
        lb = np.clip((base_b * cup_shade) * (1.0 - vein_total * 0.55) + vein_b * (vein_total * 0.55), 0.02, 0.58)

        is_pet = (pet_mask > leaf_mask)
        lr = np.where(is_pet, 0.18, lr)
        lg = np.where(is_pet, 0.15, lg)
        lb = np.where(is_pet, 0.075, lb)

        # Smooth 3D V-cupped tangent normal + gentle vein micro-relief (ZERO sharp crease seam!)
        slope_t = -np.tanh(across * 2.2) * 0.42 + (rel_t * 0.16)
        slope_s = 0.24 * (0.45 - s_cl)
        nx = np.clip(slope_t * rx + slope_s * dx, -0.78, 0.78)
        ny = np.clip(slope_t * ry + slope_s * dy, -0.78, 0.78)
        nz = np.sqrt(np.maximum(0.22, 1.0 - nx * nx - ny * ny))

        # Soft layered contact AO shadow onto lower leaves
        shadow_pad = smoothstep(-0.020, 0.002, edge_dist) * smoothstep(-0.01, 0.05, along) * smoothstep(1.02, 0.95, along)
        under = (zbuf > -5.0) & (shadow_pad > 0.05) & (leaf_mask < 0.85)
        ao_drop = 1.0 - 0.36 * shadow_pad * (1.0 - leaf_mask)
        col = np.where(under[:, :, None], col * ao_drop[:, :, None], col)

        w_blend = np.clip(full_mask, 0.0, 1.0)
        vis = w_blend > 0.02
        col = np.where(vis[:, :, None], col * (1.0 - w_blend[:, :, None]) + np.stack([lr, lg, lb], axis=-1) * w_blend[:, :, None], col)
        nrm[:, :, 0] = np.where(vis, nrm[:, :, 0] * (1.0 - w_blend) + nx * w_blend, nrm[:, :, 0])
        nrm[:, :, 1] = np.where(vis, nrm[:, :, 1] * (1.0 - w_blend) + ny * w_blend, nrm[:, :, 1])
        nrm[:, :, 2] = np.where(vis, nrm[:, :, 2] * (1.0 - w_blend) + nz * w_blend, nrm[:, :, 2])
        alpha = np.maximum(alpha, w_blend)
        zbuf = np.where(w_blend > 0.35, layer_z, zbuf)

    # Dilate RGB color into transparent exterior pixels (12px bleed!) so mipmaps NEVER get black fringes!
    solid = alpha > 0.35
    dil_col = col.copy()
    dil_mask = solid.copy()
    for _ in range(12):
        # 4-neighbor bleed into empty pixels
        up_m = np.roll(dil_mask, -1, axis=0); up_c = np.roll(dil_col, -1, axis=0)
        dn_m = np.roll(dil_mask,  1, axis=0); dn_c = np.roll(dil_col,  1, axis=0)
        lt_m = np.roll(dil_mask, -1, axis=1); lt_c = np.roll(dil_col, -1, axis=1)
        rt_m = np.roll(dil_mask,  1, axis=1); rt_c = np.roll(dil_col,  1, axis=1)
        cnt = up_m.astype(np.float32) + dn_m.astype(np.float32) + lt_m.astype(np.float32) + rt_m.astype(np.float32)
        acc = (up_c * up_m[:, :, None] + dn_c * dn_m[:, :, None] +
               lt_c * lt_m[:, :, None] + rt_c * rt_m[:, :, None])
        fill = (~dil_mask) & (cnt > 0.5)
        dil_col = np.where(fill[:, :, None], acc / np.maximum(1.0, cnt[:, :, None]), dil_col)
        dil_mask = dil_mask | fill
    # Fill remaining far empty pixels with rich deep forest green fallback
    dil_col = np.where(dil_mask[:, :, None], dil_col, np.array([0.14, 0.31, 0.11], dtype=np.float32))

    # Normalize & pack tangent normal map (OpenGL +Y up: R=0.5+0.5*nx, G=0.5+0.5*ny, B=0.5+0.5*nz)
    nlen = np.sqrt(np.maximum(1e-6, np.sum(nrm * nrm, axis=-1, keepdims=True)))
    nrm = nrm / nlen
    nrm_rgba = np.concatenate([nrm * 0.5 + 0.5, np.ones((SIZE, SIZE, 1), dtype=np.float32)], axis=-1)
    alb_rgba = np.concatenate([np.clip(dil_col, 0.0, 1.0), np.clip(alpha, 0.0, 1.0)[:, :, None]], axis=-1)

    alb_path = OUT_DIR / "camphor_sprig_albedo.png"
    nrm_path = OUT_DIR / "camphor_sprig_normal.png"
    save_png(alb_path, alb_rgba, is_data=False)
    save_png(nrm_path, nrm_rgba, is_data=True)
    print(f"GENERATED_CAMPHOR_SPRIG_ATLAS: {alb_path} ({alb_path.stat().st_size/1024:.1f} KB) | {nrm_path} ({nrm_path.stat().st_size/1024:.1f} KB)", flush=True)


if __name__ == "__main__":
    build_camphor_sprig_atlas()
