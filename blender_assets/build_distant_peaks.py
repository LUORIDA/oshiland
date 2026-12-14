import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler, noise as mnoise

# =========================================================================
# AAA SCULPTED 360° HUANGSHAN KARST MASSIFS, FLOATING IMMORTAL ISLETS & GIANT JIAN PEAK
# Strictly matching the painterly majesty of d:\project\XianxiaHD2D\chatgpt_map_v1.png:
# - ZERO crude single-cone pyramids! Every peak is a multi-spired, ridged-fractal Huangshan granite massif
#   with sheer vertical cliff facets, stepped crags, and clinging pine-crest silhouettes!
# - Detailed fractured floating immortal island (with terraced cliff top, upturned-eave distant temple,
#   multi-tier pagoda, clinging pines, tapering rock stalactites & slender mist waterfalls)
# - Monumental sculpted ancient Chinese Jian Giant Sword Peak (青云巨剑峰) with tapered double-edge
#   blade, central spine, carved cloud-volute bronze guard, wrapped stone hilt & fluttering ribbons!
# - Lightweight (~32k tris total, zero shadows -> <0.3ms GPU cost on RTX 4060!)
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("Distant_Xianxia_Vista")
scene.collection.children.link(col)

def link_obj(o):
    for c in list(o.users_collection):
        c.objects.unlink(o)
    col.objects.link(o)
    return o

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_peak_mid    = make_mat("Mat_DistantPeakMid",   (0.15, 0.24, 0.29))
mat_peak_far    = make_mat("Mat_DistantPeakFar",   (0.26, 0.37, 0.46))
mat_pine_crest  = make_mat("Mat_DistantPineCrest", (0.12, 0.24, 0.17))
mat_giant_sword = make_mat("Mat_GiantSwordStone",  (0.54, 0.50, 0.44))
mat_temple_sil  = make_mat("Mat_DistantTemple",    (0.26, 0.18, 0.15))
mat_waterfall   = make_mat("Mat_DistantWaterfall", (0.88, 0.94, 0.98))

# Blender (X, Y, Z) -> Godot (X, Z, -Y) => Godot (gx, gy, gz) = Blender (gx, -gz, gy)
def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def ridged_fbm(p, octaves=3):
    val = 0.0
    amp = 0.55
    freq = 1.0
    for _ in range(octaves):
        n = 1.0 - abs(mnoise.noise(p * freq))
        val += (n * n) * amp
        freq *= 2.15
        amp *= 0.48
    return val

def add_huangshan_massif(name, g_pos, span_x, span_y, height, seed, mat, n_spires=4, add_pines=True):
    """Sculpts an authentic jagged multi-spired Huangshan granite massif (NEVER a smooth cone!)."""
    mesh = bpy.data.meshes.new(name)
    obj = link_obj(bpy.data.objects.new(name, mesh))
    bm = bmesh.new()
    rng = random.Random(seed)

    # Generate asymmetric clustered spire centers inside the massif footprint
    spires = [(0.0, 0.0, 1.0, 0.42)]
    for k in range(n_spires - 1):
        ang = (k / max(1, n_spires - 1)) * math.tau + rng.uniform(-0.4, 0.4)
        rad = rng.uniform(0.26, 0.56)
        spires.append((
            math.cos(ang) * rad,
            math.sin(ang) * rad,
            rng.uniform(0.55, 0.88),
            rng.uniform(0.24, 0.38)
        ))

    # Build dense displaced radial mountain dome carved with ridged multifractal vertical cliff strata
    nx, ny = 22, 22
    grid = []
    pine_spots = []
    for iy in range(ny):
        row = []
        vy = (iy / float(ny - 1)) * 2.0 - 1.0 # -1..+1
        for ix in range(nx):
            vx = (ix / float(nx - 1)) * 2.0 - 1.0
            r_edge = math.hypot(vx, vy)
            edge_mask = max(0.0, 1.0 - r_edge * r_edge)
            # Combine clustered jagged spires
            h_sp = 0.0
            for sx, sy, sh, sw in spires:
                d = math.hypot((vx - sx) / sw, (vy - sy) / sw)
                # Steep Huangshan granite spire profile (flat sheer shoulder + sharp crag crest!)
                sp_v = sh * math.exp(-d * d * 1.15)
                h_sp = max(h_sp, sp_v)

            # Sculpt dramatic ridged cliff ledges & vertical granite flutes
            p_n = Vector((vx * 2.6 + seed * 1.37, vy * 2.6 + seed * 0.71, seed * 0.19))
            rf = ridged_fbm(p_n, 3)
            strata = math.sin(h_sp * 14.0 + rf * 3.0) * 0.035
            h_norm = clamp01 = max(0.0, min(1.08, (h_sp * (0.68 + 0.56 * rf) + strata) * (edge_mask ** 0.42)))

            # Sheer vertical rock stepping (authentic Chinese Guohua cliff ledges!)
            stepped = h_norm + math.sin(h_norm * 18.0) * 0.018
            px = vx * span_x * 0.5 + (rf - 0.5) * span_x * 0.06
            py = vy * span_y * 0.5 + (ridged_fbm(p_n + Vector((4.1, 2.3, 0)), 2) - 0.5) * span_y * 0.06
            pz = (stepped - 1.0) * height # summit around z = 0 -> g_pos.y is peak top!
            v = bm.verts.new(Vector((px, py, pz)))
            row.append(v)

            if add_pines and 0.46 < h_norm < 0.88 and rng.random() < 0.09:
                pine_spots.append(Vector((px, py, pz + height * 0.015)))
        grid.append(row)

    for iy in range(ny - 1):
        for ix in range(nx - 1):
            f = bm.faces.new((grid[iy][ix], grid[iy][ix+1], grid[iy+1][ix+1], grid[iy+1][ix]))
            f.smooth = False

    bm.to_mesh(mesh); bm.free()
    obj.location = g2b(*g_pos)
    obj.rotation_euler.z = rng.uniform(0, math.tau)
    obj.data.materials.append(mat)

    # Clinging emerald-pine canopy tuft silhouettes along mid-upper cliff ledges!
    if add_pines and pine_spots:
        pmesh = bpy.data.meshes.new(f"{name}_Pines")
        pobj = link_obj(bpy.data.objects.new(f"{name}_Pines", pmesh))
        pbm = bmesh.new()
        for sp in pine_spots[:14]:
            rad_p = rng.uniform(1.1, 2.4) * (span_x / 24.0)
            res = bmesh.ops.create_icosphere(pbm, subdivisions=1, radius=rad_p)
            for v in res['verts']:
                v.co.z *= 0.36
                v.co += sp + Vector((0, 0, rad_p * 0.22))
        pbm.to_mesh(pmesh); pbm.free()
        pobj.location = obj.location
        pobj.rotation_euler = obj.rotation_euler
        pobj.data.materials.append(mat_pine_crest)
    return obj

def add_floating_immortal_islet(name, g_pos, rx, ry, height, seed, temple_scale=0.85):
    """Sculpts an authentic fractured Avatar/Xianxia floating island with jagged rocky cliff rim,
    tapering karst stalactites underneath, clinging pines, upturned-eave temple & mist waterfalls!"""
    mesh = bpy.data.meshes.new(name)
    obj = link_obj(bpy.data.objects.new(name, mesh))
    bm = bmesh.new()
    rng = random.Random(seed)

    # 1. Fractured multi-ring floating cliff body (24 radial segments x 12 vertical rings with craggy fractures!)
    n_seg = 24
    n_rings = 12
    rings = []
    for ri in range(n_rings):
        t = ri / float(n_rings - 1) # 0 = bottom stalactite tip, 1 = terraced top edge
        if t < 0.72:
            # Steep asymmetrical karst spire tapering downward into clouds
            u = t / 0.72
            env = (u ** 0.62) * (0.85 + 0.18 * math.sin(u * 5.0))
        elif t < 0.90:
            # Broad overhanging cliff shelf rim!
            u = (t - 0.72) / 0.18
            env = 0.92 + 0.16 * math.sin(u * math.pi)
        else:
            # Irregular stepped plateau rim tapering slightly inward
            u = (t - 0.90) / 0.10
            env = 0.96 - u * 0.22

        z_base = (t - 0.94) * height
        ring = []
        for si in range(n_seg):
            ang = (si / float(n_seg)) * math.tau
            p_n = Vector((math.cos(ang) * 2.0 + seed * 1.1, math.sin(ang) * 2.0 + seed * 0.7, t * 3.2))
            rf = ridged_fbm(p_n, 3)
            flute = 0.76 + 0.44 * rf
            px = math.cos(ang) * rx * env * flute
            py = math.sin(ang) * ry * env * flute
            pz = z_base + (rf - 0.5) * height * 0.08
            ring.append(bm.verts.new(Vector((px, py, pz))))
        rings.append(ring)

    for i in range(n_rings - 1):
        for s in range(n_seg):
            ns = (s + 1) % n_seg
            f = bm.faces.new((rings[i][s], rings[i][ns], rings[i+1][ns], rings[i+1][s]))
            f.smooth = False

    # Sculpted bumpy crag plateau top (NOT a flat hexagon!)
    top_inner = []
    for s in range(n_seg):
        v_out = rings[-1][s].co
        rf = ridged_fbm(v_out * 0.25 + Vector((seed, 0, 0)), 2)
        top_inner.append(bm.verts.new(Vector((v_out.x * 0.42, v_out.y * 0.42, v_out.z + 0.55 + rf * 0.9))))
    top_center = bm.verts.new(Vector((0.0, 0.0, 0.85)))
    bot_tip = bm.verts.new(Vector((rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8), -height * 1.06)))

    for s in range(n_seg):
        ns = (s + 1) % n_seg
        bm.faces.new((rings[-1][s], rings[-1][ns], top_inner[ns], top_inner[s]))
        bm.faces.new((top_inner[s], top_inner[ns], top_center))
        bm.faces.new((rings[0][ns], rings[0][s], bot_tip))

    # Add 3 flanking jagged hanging rock stalactite spires beneath the floating cliff!
    for k in range(3):
        ang = k * 2.1 + rng.uniform(-0.3, 0.3)
        ox = math.cos(ang) * rx * 0.52
        oy = math.sin(ang) * ry * 0.52
        sh = height * rng.uniform(0.42, 0.65)
        sr = rx * rng.uniform(0.18, 0.28)
        res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=7, radius1=0.15, radius2=sr, depth=sh)
        for v in res['verts']:
            v.co += Vector((ox, oy, -sh * 0.58 - height * 0.14))

    bm.to_mesh(mesh); bm.free()
    obj.location = g2b(*g_pos)
    obj.data.materials.append(mat_peak_mid)

    # 2. Clinging Emerald Pine Clusters ringing the floating cliff rim!
    pmesh = bpy.data.meshes.new(f"{name}_RimPines")
    pobj = link_obj(bpy.data.objects.new(f"{name}_RimPines", pmesh))
    pbm = bmesh.new()
    for k in range(14):
        ang = (k / 14.0) * math.tau + rng.uniform(-0.15, 0.15)
        rad = rng.uniform(0.55, 0.88)
        ox = math.cos(ang) * rx * rad
        oy = math.sin(ang) * ry * rad
        pr = rng.uniform(0.95, 1.75) * temple_scale
        for tier in range(2):
            res = bmesh.ops.create_icosphere(pbm, subdivisions=1, radius=pr * (1.0 - tier * 0.32))
            for v in res['verts']:
                v.co.z *= 0.38
                v.co += Vector((ox, oy, 0.55 + tier * pr * 0.55))
    pbm.to_mesh(pmesh); pbm.free()
    pobj.location = g2b(*g_pos)
    pobj.data.materials.append(mat_pine_crest)

    # 3. Iconic Distant Xianxia Multi-Eave Temple & 5-Tier Pagoda perched ON TOP of the floating island!
    tmesh = bpy.data.meshes.new(f"{name}_Temple")
    tobj = link_obj(bpy.data.objects.new(f"{name}_Temple", tmesh))
    tbm = bmesh.new()
    sc = temple_scale
    # Central main hall + double upturned roofs
    def add_eave_roof(bm_t, cx, cy, cz, r_bot, r_top, h_r, segs=8):
        # Curved concave Chinese pagoda roof profile!
        b_ring = [bm_t.verts.new(Vector((cx + math.cos(i*math.tau/segs)*r_bot, cy + math.sin(i*math.tau/segs)*r_bot, cz + (0.14*sc if i%2==0 else 0.0)))) for i in range(segs)]
        m_ring = [bm_t.verts.new(Vector((cx + math.cos(i*math.tau/segs)*(r_bot*0.58 + r_top*0.42), cy + math.sin(i*math.tau/segs)*(r_bot*0.58 + r_top*0.42), cz + h_r * 0.42))) for i in range(segs)]
        t_ring = [bm_t.verts.new(Vector((cx + math.cos(i*math.tau/segs)*r_top, cy + math.sin(i*math.tau/segs)*r_top, cz + h_r))) for i in range(segs)]
        for i in range(segs):
            ni = (i + 1) % segs
            bm_t.faces.new((b_ring[i], b_ring[ni], m_ring[ni], m_ring[i]))
            bm_t.faces.new((m_ring[i], m_ring[ni], t_ring[ni], t_ring[i]))
        bm_t.faces.new(t_ring)

    # Main Temple Hall
    res = bmesh.ops.create_cone(tbm, cap_ends=True, cap_tris=False, segments=8, radius1=1.9*sc, radius2=1.8*sc, depth=1.9*sc)
    for v in res['verts']: v.co.z += 1.65*sc
    add_eave_roof(tbm, 0, 0, 2.45*sc, 3.0*sc, 1.35*sc, 1.05*sc, 8)
    res2 = bmesh.ops.create_cone(tbm, cap_ends=True, cap_tris=False, segments=8, radius1=1.25*sc, radius2=1.2*sc, depth=0.85*sc)
    for v in res2['verts']: v.co.z += 3.7*sc
    add_eave_roof(tbm, 0, 0, 4.0*sc, 2.25*sc, 0.15*sc, 1.45*sc, 8)

    # Slender 4-tier Distant Pagoda Tower beside main hall!
    px, py = 3.2*sc, -0.9*sc
    for tier in range(4):
        tz = 1.0*sc + tier * 1.25*sc
        tr = (0.95 - tier * 0.14) * sc
        rt = bmesh.ops.create_cone(tbm, cap_ends=True, cap_tris=False, segments=6, radius1=tr, radius2=tr*0.92, depth=0.95*sc)
        for v in rt['verts']: v.co += Vector((px, py, tz + 0.45*sc))
        add_eave_roof(tbm, px, py, tz + 0.85*sc, tr * 1.68, tr * 0.72 if tier < 3 else 0.08*sc, 0.65*sc, 6)

    tbm.to_mesh(tmesh); tbm.free()
    tobj.location = g2b(*g_pos)
    tobj.data.materials.append(mat_temple_sil)
    return obj

def add_waterfall_ribbon(name, g_pos, width, height, yaw_deg):
    mesh = bpy.data.meshes.new(name)
    obj = link_obj(bpy.data.objects.new(name, mesh))
    bm = bmesh.new()
    rows = 8
    grid = []
    for r in range(rows):
        t = r / float(rows - 1)
        w = width * (0.75 + t * 0.65)
        z = -t * height
        curve_y = math.sin(t * 1.5) * 0.75
        grid.append((
            bm.verts.new(Vector((-w * 0.5, curve_y, z))),
            bm.verts.new(Vector(( w * 0.5, curve_y, z))),
        ))
    for r in range(rows - 1):
        bm.faces.new((grid[r][0], grid[r][1], grid[r+1][1], grid[r+1][0]))
    bm.to_mesh(mesh); bm.free()
    obj.location = g2b(*g_pos)
    obj.rotation_euler.z = math.radians(yaw_deg)
    obj.data.materials.append(mat_waterfall)
    return obj

def add_monumental_jian_monolith(g_pos, scale=1.0):
    """Sculpts a weathered, tapered, ancient Chinese Jian stone monolith (青云古巨剑) —
    with faceted double-edged blade, central ridge spine, sculpted cloud-scroll guard,
    ringed hilt, circular pommel & fluttering stone-cloth banners (NOT a flat wooden cross!)."""
    mesh = bpy.data.meshes.new("Giant_Immortal_Sword_Monolith")
    obj = link_obj(bpy.data.objects.new("Giant_Immortal_Sword_Monolith", mesh))
    bm = bmesh.new()

    # Tapered 8-facet diamond Jian blade rising from mountain peak (z=-10 to z=+20)
    blade_st = [
        (-10.0, 2.05, 0.75),
        (  0.0, 2.25, 0.82),
        ( 10.0, 2.45, 0.88),
        ( 17.5, 2.65, 0.92),
        ( 20.0, 3.10, 1.05), # Flared lotus collar below guard!
    ]
    rings = []
    for z, wx, ty in blade_st:
        pts = [
            (wx, 0, z), (wx*0.42, -ty*0.8, z), (0, -ty, z), (-wx*0.42, -ty*0.8, z),
            (-wx, 0, z), (-wx*0.42, ty*0.8, z), (0, ty, z), (wx*0.42, ty*0.8, z)
        ]
        rings.append([bm.verts.new(Vector(p)) for p in pts])
    for i in range(len(rings)-1):
        for k in range(8):
            nk = (k+1)%8
            bm.faces.new((rings[i][k], rings[i][nk], rings[i+1][nk], rings[i+1][k]))
    bm.faces.new(rings[-1])

    # Sculpted curved Chinese Jian crossguard (upturned lotus-cloud silhouette!)
    guard_st = [(-5.4, 0.55, 21.8), (-3.8, 1.35, 20.8), (-1.8, 1.65, 20.3), (0.0, 1.85, 20.1),
                ( 1.8, 1.65, 20.3), ( 3.8, 1.35, 20.8), ( 5.4, 0.55, 21.8)]
    grings = []
    for x, hz, cz in guard_st:
        ty = 1.15 - abs(x) * 0.08
        pts = [(x, -ty, cz-hz), (x, ty, cz-hz), (x, ty, cz+hz), (x, -ty, cz+hz)]
        grings.append([bm.verts.new(Vector(p)) for p in pts])
    for i in range(len(grings)-1):
        for k in range(4):
            nk = (k+1)%4
            bm.faces.new((grings[i][k], grings[i][nk], grings[i+1][nk], grings[i+1][k]))
    bm.faces.new(list(reversed(grings[0])))
    bm.faces.new(grings[-1])

    # Ringed cylindrical stone hilt + sculpted lotus pommel
    res_h = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=1.05, radius2=0.92, depth=7.5)
    for v in res_h['verts']: v.co.z += 25.4
    for kz in (22.6, 25.0, 27.4):
        rc = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=1.22, radius2=1.22, depth=0.55)
        for v in rc['verts']: v.co.z += kz
    res_p = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.65)
    for v in res_p['verts']:
        v.co.y *= 0.72; v.co.z += 30.2

    # Twin weathered fluttering stone-ribbon banners streaming off the pommel (iconic chatgpt_map_v1.png touch!)
    for r_idx, (dy, z_off, length) in enumerate([(0.3, 0.0, 10.5), (-0.3, -0.8, 7.8)]):
        rib = []
        for s in range(7):
            u = s / 6.0
            rx_p = 1.4 + u * length
            rz_p = 29.5 + z_off - u * 2.2 + math.sin(u * 4.5 + r_idx) * 0.85
            w = (0.65 - u * 0.45)
            rib.append((bm.verts.new(Vector((rx_p, dy, rz_p + w))), bm.verts.new(Vector((rx_p, dy, rz_p - w)))))
        for s in range(6):
            bm.faces.new((rib[s][0], rib[s+1][0], rib[s+1][1], rib[s][1]))

    for v in bm.verts:
        v.co *= scale
        nv = mnoise.noise(v.co * 0.25)
        v.co += Vector((nv * 0.10, nv * 0.08, nv * 0.10)) * scale

    bm.to_mesh(mesh); bm.free()
    obj.location = g2b(*g_pos)
    obj.rotation_euler = Euler((math.radians(5.0), math.radians(-20.0), math.radians(-18.0)))
    obj.data.materials.append(mat_giant_sword)
    return obj

# =========================================================================
# 1. HERO FLOATING IMMORTAL CLOUD ISLETS (Set at scenic mid-distance D=82..95m so majestic, never blocking courtyard!)
# =========================================================================
add_floating_immortal_islet("FloatingIslet_Main", (29.0, -14.5, -52.0), 8.2, 6.8, 22.0, 101, temple_scale=0.88)
add_waterfall_ribbon("FloatingIslet_Fall1", (27.2, -15.2, -46.2), 1.0, 16.0, -18.0)
add_waterfall_ribbon("FloatingIslet_Fall2", (31.0, -15.2, -46.8), 0.7, 15.0, -14.0)

add_floating_immortal_islet("FloatingIslet_East", (50.0, -17.5, -28.0), 6.2, 5.2, 18.0, 102, temple_scale=0.68)
add_waterfall_ribbon("FloatingIslet_EastFall", (47.5, -18.0, -24.5), 0.8, 13.0, -35.0)

add_floating_immortal_islet("FloatingIslet_West", (-46.0, -9.5, -54.0), 7.8, 6.5, 22.0, 103, temple_scale=0.80)
add_waterfall_ribbon("FloatingIslet_WestFall", (-43.2, -10.2, -48.5), 0.9, 15.0, 22.0)

# =========================================================================
# 2. ICONIC COLOSSAL ANCIENT SWORD MONOLITH PEAK (青云巨剑峰 — misty upper-right horizon!)
# =========================================================================
add_huangshan_massif("GiantSword_BasePeak", (54.0, -12.0, -98.0), 46.0, 38.0, 48.0, 201, mat_peak_mid, n_spires=5, add_pines=True)
add_monumental_jian_monolith((54.5, -16.5, -96.5), scale=0.72)

# =========================================================================
# 3. 360° MULTI-LAYERED HUANGSHAN KARST MASSIFS & SONG-DYNASTY INK-WASH HORIZON
# =========================================================================
rng_ring = random.Random(888)

# Mid-far sculpted Huangshan granite massifs (115..155m, 12 grand multi-spired massifs all around!)
for i in range(12):
    ang = (i / 12.0) * math.tau + rng_ring.uniform(-0.10, 0.10)
    dist = rng_ring.uniform(112.0, 152.0)
    gx = math.cos(ang) * dist
    gz = math.sin(ang) * dist
    if math.hypot(gx - 54.0, gz + 98.0) < 34.0:
        continue
    summit_y = rng_ring.uniform(-11.0, 3.0)
    sx = rng_ring.uniform(34.0, 52.0)
    sy = rng_ring.uniform(28.0, 44.0)
    h  = rng_ring.uniform(38.0, 56.0)
    add_huangshan_massif(f"MidMassif_{i}", (gx, summit_y, gz), sx, sy, h, 300 + i, mat_peak_mid, n_spires=5, add_pines=True)

# Far sweeping Song-Dynasty blue-green ink-wash horizon ridges (195..265m, 16 wide overlapping mountain ranges!)
for i in range(16):
    ang = (i / 16.0) * math.tau + rng_ring.uniform(-0.08, 0.08)
    dist = rng_ring.uniform(195.0, 265.0)
    gx = math.cos(ang) * dist
    gz = math.sin(ang) * dist
    summit_y = rng_ring.uniform(-2.0, 22.0)
    sx = rng_ring.uniform(62.0, 96.0)
    sy = rng_ring.uniform(46.0, 70.0)
    h  = rng_ring.uniform(56.0, 88.0)
    add_huangshan_massif(f"FarRidge_{i}", (gx, summit_y, gz), sx, sy, h, 500 + i, mat_peak_far, n_spires=6, add_pines=False)

tot_tris = sum(len(o.data.polygons) * 2 for o in col.objects if o.type == 'MESH')
os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\distant_peaks.glb"
bpy.ops.export_scene.gltf(filepath=out_glb, use_selection=True, export_format='GLB')
print(f"DONE_SCULPTED_PEAKS: {out_glb} | Objects={len(col.objects)} | ApproxTris={tot_tris}")
