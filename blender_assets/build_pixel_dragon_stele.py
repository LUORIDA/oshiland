"""
Build lightweight 16-bit Wandering-Sword HD-2D Carved Dragon Stone Stele (dragon_stele.glb).
Replaces the legacy 95.5 MB photorealistic scan stele with a crisp ~35 KB zero-embedded-texture GLB:
  - Deep buried rough-hewn rocky bedrock plinth (Mat_CliffRock, buried -0.55m)
  - Carved cloud-fret pedestal waist & flared upright lotus-petal collar (Mat_DragonStele)
  - Tapered arched monolithic stele slab with explicit outward-CCW UVs mapped cleanly to
    assets/textures/pixel/dragon_stele_pixel.png (Front Coiled Dragon, Back Taiji/Clouds, Side Strata)
  - Draped 16-bit pixel moss cushions crowning the arch & lotus shoulders (Mat_ParapetShrub)
Run: & "D:\Blender\blender.exe" --background --python blender_assets/build_pixel_dragon_stele.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector

OUT_GLB = r"d:\project\XianxiaHD2D\assets\models\dragon_stele.glb"

bpy.ops.wm.read_factory_settings(use_empty=True)
col = bpy.data.collections.new("DragonStelePixel")
bpy.context.scene.collection.children.link(col)


def make_mat(name, color=(0.5, 0.5, 0.5, 1.0), rough=0.88):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = rough
    return m


mat_stele = make_mat("Mat_DragonStele", (0.52, 0.56, 0.58, 1.0), 0.90)
mat_cliff = make_mat("Mat_CliffRock", (0.38, 0.42, 0.43, 1.0), 0.92)
mat_shrub = make_mat("Mat_ParapetShrub", (0.32, 0.52, 0.24, 1.0), 0.88)


def new_mesh_obj(name, bm, mat, smooth=False):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def add_quad_uv(bm, uv_layer, pts, uvs):
    """Explicit outward-CCW quad with exact UV coordinates (NEVER run recalc_face_normals!)."""
    verts = [bm.verts.new(Vector(p)) for p in pts]
    face = bm.faces.new(verts)
    for loop, uv in zip(face.loops, uvs):
        loop[uv_layer].uv = uv
    return face


# =========================================================================
# 1. ROUGH-HEWN ROCKY BEDROCK FOUNDATION (z: -0.55 .. +0.38m, Mat_CliffRock)
# =========================================================================
bm_rock = bmesh.new()
uv_rock = bm_rock.loops.layers.uv.new("UVMap")

def add_rock_tier(bm, rx, ry, z0, z1, segs=12, jag=0.075, seed=0.0):
    ring0, ring1 = [], []
    for i in range(segs):
        a = (i / segs) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        # Rectangular-rounded rocky footprint (wider in X, shallower in Y)
        w0 = 1.0 + jag * math.sin(a * 3.0 + seed) + jag * 0.6 * math.cos(a * 5.0 - seed)
        w1 = 0.88 + jag * math.cos(a * 4.0 + seed * 1.7)
        ring0.append(bm.verts.new(Vector((ca * rx * w0, sa * ry * w0, z0))))
        ring1.append(bm.verts.new(Vector((ca * rx * w1, sa * ry * w1, z1))))
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((ring0[i], ring0[j], ring1[j], ring1[i]))
    bm.faces.new(ring1)
    bm.faces.new(list(reversed(ring0)))

add_rock_tier(bm_rock, 0.80, 0.48, -0.55, 0.24, segs=14, jag=0.09, seed=1.2)
add_rock_tier(bm_rock, 0.72, 0.43,  0.18, 0.39, segs=14, jag=0.06, seed=3.7)
bmesh.ops.recalc_face_normals(bm_rock, faces=bm_rock.faces)
new_mesh_obj("DragonStele_RockBase", bm_rock, mat_cliff, smooth=False)


# =========================================================================
# 2. CARVED PEDESTAL (FRET WAIST + LOTUS COLLAR) & ARCHED DRAGON SLAB (Mat_DragonStele)
#    Explicit outward-CCW quads -> recalc_face_normals NEVER called!
# =========================================================================
bm_st = bmesh.new()
uv_st = bm_st.loops.layers.uv.new("UVMap")


def add_rounded_band(bm, uv_layer, rx0, ry0, rx1, ry1, z0, z1, u0, u1, v0, v1, segs=16):
    """Builds a sculpted chamfered-rectangle/oval pedestal band with crisp wrapped UVs."""
    pts0, pts1 = [], []
    for i in range(segs + 1):
        t = i / segs
        a = t * math.tau - math.pi * 0.5
        # Superellipse (n=3.2) matches the carved rounded-rect lotus plinth in stele_multiview_ref.png!
        ca, sa = math.cos(a), math.sin(a)
        sx = math.copysign(abs(ca) ** 0.62, ca)
        sy = math.copysign(abs(sa) ** 0.62, sa)
        pts0.append((sx * rx0, sy * ry0, z0))
        pts1.append((sx * rx1, sy * ry1, z1))
    # Wrap Panel D cleanly 3 exact times around the 18-segment band (6 segments = 1 clean repeat, ZERO wrap seams!)
    seg_per_rep = max(1, segs // 3)
    for i in range(segs):
        k0 = i % seg_per_rep
        fu0 = u0 + (u1 - u0) * (k0 / seg_per_rep)
        fu1 = u0 + (u1 - u0) * ((k0 + 1) / seg_per_rep)
        add_quad_uv(bm, uv_layer, [pts0[i], pts0[i + 1], pts1[i + 1], pts1[i]],
                    [(fu0, v0), (fu1, v0), (fu1, v1), (fu0, v1)])
    # Top cap ring (stone ledge)
    center_top = (0.0, 0.0, z1)
    for i in range(segs):
        verts = [bm.verts.new(Vector(pts1[i])), bm.verts.new(Vector(pts1[i + 1])), bm.verts.new(Vector(center_top))]
        f = bm.faces.new(verts)
        for lp in f.loops:
            lp[uv_layer].uv = (0.62, 0.30)


# Cloud-fret pedestal waist (z: 0.36 .. 0.63m -> Panel D bottom half: u 0.76..0.99, v 0.01..0.21)
add_rounded_band(bm_st, uv_st, 0.68, 0.38, 0.64, 0.35, 0.36, 0.63, 0.76, 0.99, 0.01, 0.21, segs=18)
# Stepped rim bevel between waist & lotus collar
add_rounded_band(bm_st, uv_st, 0.64, 0.35, 0.60, 0.32, 0.63, 0.69, 0.52, 0.73, 0.20, 0.28, segs=18)
# Flared upright lotus-petal collar (z: 0.68 .. 0.96m -> Panel D top half: u 0.76..0.99, v 0.22..0.43)
add_rounded_band(bm_st, uv_st, 0.60, 0.32, 0.66, 0.36, 0.68, 0.96, 0.76, 0.99, 0.22, 0.43, segs=18)
# Top stone collar ledge shrinking cleanly into stele tablet footprint
add_rounded_band(bm_st, uv_st, 0.66, 0.36, 0.57, 0.24, 0.96, 1.02, 0.52, 0.73, 0.32, 0.42, segs=18)


# --- MONOLITHIC ARCHED STELE BODY (z: 0.98 .. 2.74m) ---
# Exact arch profile matching stele_multiview_ref.png (vertical flanks up to z=2.36m, smooth domed arch to z=2.74m!)
Z_BOT = 0.98
Z_SHOULDER = 2.34
Z_TOP = 2.74
HALF_W_BOT = 0.56
HALF_W_TOP = 0.52
HALF_D_BOT = 0.22
HALF_D_TOP = 0.17

# Sample 12 horizontal columns across the stele arch width so top crown curves cleanly!
NCOLS = 12
xs_norm = [-1.0 + 2.0 * (i / NCOLS) for i in range(NCOLS + 1)]

def arch_z(xn):
    # Smooth elliptical dome crown across |xn| <= 1
    return Z_SHOULDER + (Z_TOP - Z_SHOULDER) * math.sqrt(max(0.0, 1.0 - xn * xn))

# Build Front Face (-Y outward in Blender -> +Z facing courtyard in Godot!)
# Subdivide vertically in 6 rows so taper & subtle sculpted front relief curvature read naturally
NROWS = 6
for c_i in range(NCOLS):
    xn0, xn1 = xs_norm[c_i], xs_norm[c_i + 1]
    zt0, zt1 = arch_z(xn0), arch_z(xn1)
    for r_i in range(NROWS):
        t0, t1 = r_i / NROWS, (r_i + 1) / NROWS
        z00 = Z_BOT + (zt0 - Z_BOT) * t0
        z10 = Z_BOT + (zt1 - Z_BOT) * t0
        z01 = Z_BOT + (zt0 - Z_BOT) * t1
        z11 = Z_BOT + (zt1 - Z_BOT) * t1

        def pt_front(xn, z):
            hz = (z - Z_BOT) / (Z_TOP - Z_BOT)
            hw = HALF_W_BOT + (HALF_W_TOP - HALF_W_BOT) * hz
            hd = HALF_D_BOT + (HALF_D_TOP - HALF_D_BOT) * hz
            # Subtle convex front relief swell in center (+2.5cm) so dragon tablet catches crisp sunlight!
            bulge = 0.025 * (1.0 - xn * xn) * math.sin(hz * math.pi)
            return (xn * hw, -(hd + bulge), z)

        def uv_front(xn, z):
            # Panel A: u in [0.015, 0.485], v in [0.01, 0.985] (v=1 is top of arch!)
            u = 0.015 + ((xn + 1.0) * 0.5) * 0.470
            v = 0.010 + ((z - Z_BOT) / (Z_TOP - Z_BOT)) * 0.975
            return (u, v)

        p00, p10 = pt_front(xn0, z00), pt_front(xn1, z10)
        p11, p01 = pt_front(xn1, z11), pt_front(xn0, z01)
        # CCW viewed from -Y: p00 -> p10 -> p11 -> p01 (normal = -Y OUTWARD!)
        add_quad_uv(bm_st, uv_st, [p00, p10, p11, p01],
                    [uv_front(xn0, z00), uv_front(xn1, z10), uv_front(xn1, z11), uv_front(xn0, z01)])

        # Back Face (+Y outward in Blender -> -Z in Godot! Mapped to Panel B: Taiji & Clouds!)
        def pt_back(xn, z):
            hz = (z - Z_BOT) / (Z_TOP - Z_BOT)
            hw = HALF_W_BOT + (HALF_W_TOP - HALF_W_BOT) * hz
            hd = HALF_D_BOT + (HALF_D_TOP - HALF_D_BOT) * hz
            bulge = 0.018 * (1.0 - xn * xn) * math.sin(hz * math.pi)
            return (xn * hw, +(hd + bulge), z)

        def uv_back(xn, z):
            # Panel B: u in [0.515, 0.985], v in [0.445, 0.985]
            u = 0.985 - ((xn + 1.0) * 0.5) * 0.470
            v = 0.445 + ((z - Z_BOT) / (Z_TOP - Z_BOT)) * 0.540
            return (u, v)

        b00, b10 = pt_back(xn0, z00), pt_back(xn1, z10)
        b11, b01 = pt_back(xn1, z11), pt_back(xn0, z01)
        # CCW viewed from +Y: b10 -> b00 -> b01 -> b11 (normal = +Y OUTWARD!)
        add_quad_uv(bm_st, uv_st, [b10, b00, b01, b11],
                    [uv_back(xn1, z10), uv_back(xn0, z00), uv_back(xn0, z01), uv_back(xn1, z11)])

# Build Perimeter Rim (Left Side, Arched Crown Top, Right Side -> Panel C Stratified Rock: u 0.51..0.74, v 0.01..0.43!)
# Collect ordered perimeter points from Bottom-Left -> Up Left Side -> Across Arch Crown -> Down Right Side -> Bottom-Right
rim_profile = []
for r_i in range(NROWS):
    z = Z_BOT + (Z_SHOULDER - Z_BOT) * (r_i / NROWS)
    rim_profile.append((-1.0, z))
for c_i in range(NCOLS + 1):
    xn = xs_norm[c_i]
    rim_profile.append((xn, arch_z(xn)))
for r_i in range(NROWS - 1, -1, -1):
    z = Z_BOT + (Z_SHOULDER - Z_BOT) * (r_i / NROWS)
    rim_profile.append((1.0, z))

for k in range(len(rim_profile) - 1):
    xn0, z0 = rim_profile[k]
    xn1, z1 = rim_profile[k + 1]
    hz0 = (z0 - Z_BOT) / (Z_TOP - Z_BOT)
    hz1 = (z1 - Z_BOT) / (Z_TOP - Z_BOT)
    hw0 = HALF_W_BOT + (HALF_W_TOP - HALF_W_BOT) * hz0
    hw1 = HALF_W_BOT + (HALF_W_TOP - HALF_W_BOT) * hz1
    hd0 = HALF_D_BOT + (HALF_D_TOP - HALF_D_BOT) * hz0
    hd1 = HALF_D_BOT + (HALF_D_TOP - HALF_D_BOT) * hz1
    pf0 = (xn0 * hw0, -hd0, z0)
    pb0 = (xn0 * hw0, +hd0, z0)
    pf1 = (xn1 * hw1, -hd1, z1)
    pb1 = (xn1 * hw1, +hd1, z1)
    # Outward normal along perimeter: (pf1 - pf0) x (pb0 - pf0) points outward!
    # Check Left Side (pf0->pf1 is +Z, pf0->pb0 is +Y): (+Z) x (+Y) = -X (OUTWARD LEFT!)
    # Check Arch Top (pf0->pf1 is +X, pf0->pb0 is +Y): (+X) x (+Y) = +Z (OUTWARD UP!)
    # Check Right Side (pf0->pf1 is -Z, pf0->pb0 is +Y): (-Z) x (+Y) = +X (OUTWARD RIGHT!)
    v0 = 0.015 + hz0 * 0.405
    v1 = 0.015 + hz1 * 0.405
    add_quad_uv(bm_st, uv_st, [pf0, pf1, pb1, pb0],
                [(0.515, v0), (0.515, v1), (0.735, v1), (0.735, v0)])

new_mesh_obj("DragonStele_CarvedSlab", bm_st, mat_stele, smooth=False)


# =========================================================================
# 3. DRAPED 16-BIT PIXEL MOSS & FLOWER CUSHIONS ON CROWN & LOTUS LEDGE (Mat_ParapetShrub)
# =========================================================================
bm_moss = bmesh.new()
uv_moss = bm_moss.loops.layers.uv.new("UVMap")

def add_moss_card(bm, uv_layer, cx, cy, cz, w, h, yaw_deg, pitch_deg):
    yr = math.radians(yaw_deg)
    pr = math.radians(pitch_deg)
    cyw, syw = math.cos(yr), math.sin(yr)
    cp, sp = math.cos(pr), math.sin(pr)
    def xform(lx, ly, lz):
        # Pitch around X then Yaw around Z
        y1 = ly * cp - lz * sp
        z1 = ly * sp + lz * cp
        x2 = lx * cyw - y1 * syw
        y2 = lx * syw + y1 * cyw
        return (cx + x2, cy + y2, cz + z1)
    hw = w * 0.5
    p00 = xform(-hw, 0.0, 0.0)
    p10 = xform(+hw, 0.0, 0.0)
    p11 = xform(+hw, 0.0, h)
    p01 = xform(-hw, 0.0, h)
    add_quad_uv(bm, uv_layer, [p00, p10, p11, p01],
                [(0.02, 0.02), (0.98, 0.02), (0.98, 0.98), (0.02, 0.98)])

# Crown lush emerald moss caps hugging the rounded top arch (matches stele_multiview_ref.png!)
add_moss_card(bm_moss, uv_moss,  0.00, -0.14, 2.58, 0.56, 0.34,   0.0,  28.0)
add_moss_card(bm_moss, uv_moss, -0.30, -0.11, 2.48, 0.42, 0.28, -22.0,  22.0)
add_moss_card(bm_moss, uv_moss,  0.30, -0.11, 2.48, 0.42, 0.28,  22.0,  22.0)
add_moss_card(bm_moss, uv_moss,  0.00,  0.14, 2.58, 0.54, 0.32, 180.0,  26.0)
# Subtle moss tufts tucked onto the rock foundation ledge
add_moss_card(bm_moss, uv_moss, -0.46, -0.34, 0.28, 0.36, 0.24, -18.0,  18.0)
add_moss_card(bm_moss, uv_moss,  0.48, -0.33, 0.26, 0.34, 0.22,  20.0,  18.0)

new_mesh_obj("DragonStele_PixelMoss", bm_moss, mat_shrub, smooth=False)

# Export clean zero-embedded-texture GLB
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format='GLB',
    export_materials='EXPORT',
    export_yup=True,
)
sz = os.path.getsize(OUT_GLB)
tris = sum(len(o.data.polygons) for o in col.objects)
print(f"EXPORTED {OUT_GLB} ({sz/1024:.1f} KB, {len(col.objects)} meshes, ~{tris} quads/faces)")
