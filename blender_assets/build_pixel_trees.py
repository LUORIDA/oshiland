import bpy, math, os, random
from mathutils import Vector, Matrix

# =========================================================================
# Authentic 《逸剑风云决》 (Wandering Sword) True 3D HD-2D Tree Builder
# - NO cartoon black outlines, NO squat RPG-Maker bonsai stickers!
# - Real slender naturalistic 3D branching dark-barked trunks & tapering limbs
# - Organically scattered 3D coarse-pixel foliage cluster cards (ws_sprig_*.png)
#   with baked smooth canopy-dome normals & warm-sun/cool-shadow crown AO!
# - Lightweight (~120-180 KB per GLB) + dedicated SHADOWS_ONLY CanopyShadowProxy!
# =========================================================================

OUT_DIR = r"d:\project\XianxiaHD2D\assets\models"
os.makedirs(OUT_DIR, exist_ok=True)
UP = Vector((0.0, 0.0, 1.0))


def make_mat(name, color, use_vcol=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.92
    if use_vcol:
        vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        m.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def smooth_path(points, subdiv=3):
    out = []
    for i, (p0, r0) in enumerate(points[:-1]):
        prev = points[max(0, i - 1)][0]
        p1, r1 = points[i + 1]
        nxt = points[min(len(points) - 1, i + 2)][0]
        for s in range(subdiv):
            t = s / float(subdiv)
            pos = 0.5 * (
                2.0 * p0 + (p1 - prev) * t
                + (2.0 * prev - 5.0 * p0 + 4.0 * p1 - nxt) * t * t
                + (-prev + 3.0 * p0 - 3.0 * p1 + nxt) * t * t * t
            )
            out.append((pos, r0 + (r1 - r0) * t))
    out.append(points[-1])
    return out


class TreeGeo:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.uvs = []
        self.cols = []
        self.nrms = []

    def add_tube(self, pts, sides=8):
        start = len(self.verts)
        dist = 0.0
        for i, (pt, rad) in enumerate(pts):
            prev = pts[max(0, i - 1)][0]
            nxt = pts[min(len(pts) - 1, i + 1)][0]
            tang = (nxt - prev).normalized()
            ax = UP if abs(tang.z) < 0.85 else Vector((0.0, 1.0, 0.0))
            side = ax.cross(tang).normalized()
            orth = tang.cross(side).normalized()
            if i > 0:
                dist += (pt - pts[i - 1][0]).length
            for j in range(sides):
                ang = math.tau * j / sides
                self.verts.append(pt + rad * (math.cos(ang) * side + math.sin(ang) * orth))
                self.uvs.append((j / float(sides), dist * 0.75))
        for i in range(len(pts) - 1):
            r0 = start + i * sides
            r1 = start + (i + 1) * sides
            for j in range(sides):
                nj = (j + 1) % sides
                self.faces.append((r0 + j, r0 + nj, r1 + nj, r1 + j))
        self.faces.append(tuple(start + j for j in reversed(range(sides))))
        self.faces.append(tuple(start + (len(pts) - 1) * sides + j for j in range(sides)))

    def add_foliage_card(self, center, right_v, up_v, w, h, color, dome_n, flip_u=False, bend=0.08):
        """Gently cupped 2-quad (6-vert) pixel sprig card with baked dome normal & crown AO."""
        s = len(self.verts)
        r = right_v.normalized()
        u = up_v.normalized()
        n = r.cross(u).normalized()
        hw, hh = w * 0.5, h * 0.5
        u0, u1 = (1.0, 0.0) if flip_u else (0.0, 1.0)
        um = 0.5
        # 3 columns x 2 rows gently V-cupped so cards never vanish edge-on!
        pts = [
            (center - r * hw - u * hh + n * (bend * w), (u0, 0.0)),
            (center          - u * hh,                  (um, 0.0)),
            (center + r * hw - u * hh + n * (bend * w), (u1, 0.0)),
            (center - r * hw + u * hh + n * (bend * w), (u0, 1.0)),
            (center          + u * hh,                  (um, 1.0)),
            (center + r * hw + u * hh + n * (bend * w), (u1, 1.0)),
        ]
        for p, uv in pts:
            self.verts.append(p)
            self.uvs.append(uv)
            self.cols.append((color[0], color[1], color[2], 1.0))
            self.nrms.append(dome_n)
        self.faces.append((s + 0, s + 1, s + 4, s + 3))
        self.faces.append((s + 1, s + 2, s + 5, s + 4))

    def to_object(self, col, name, mat, smooth=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        me.update()
        for p in me.polygons:
            p.use_smooth = smooth
        if self.uvs:
            uv_l = me.uv_layers.new()
            for p in me.polygons:
                for li in p.loop_indices:
                    uv_l.data[li].uv = self.uvs[me.loops[li].vertex_index]
        if self.cols:
            cl = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
            for el, c in zip(cl.data, self.cols):
                el.color = c
            me.normals_split_custom_set_from_vertices(self.nrms)
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        col.objects.link(ob)
        return ob


def add_shadow_proxy(col, lobes, trunk_h, trunk_r, mat_shad):
    import bmesh
    me = bpy.data.meshes.new("CanopyShadowProxy")
    ob = bpy.data.objects.new("CanopyShadowProxy", me)
    col.objects.link(ob)
    bm = bmesh.new()
    for (ox, oy, oz), (rx, ry, rz) in lobes:
        r_ic = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        for v in r_ic["verts"]:
            v.co.x = v.co.x * rx + ox
            v.co.y = v.co.y * ry + oy
            v.co.z = v.co.z * rz + oz
    r_tr = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=trunk_r * 1.1, radius2=trunk_r * 0.65, depth=trunk_h)
    for v in r_tr["verts"]:
        v.co.z += trunk_h * 0.5 - 0.3
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob.data.materials.append(mat_shad)


def export_tree_glb(col, glb_name):
    out_path = os.path.join(OUT_DIR, f"{glb_name}.glb")
    bpy.ops.object.select_all(action='DESELECT')
    for o in col.objects:
        if o.type == 'MESH':
            o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
    )
    print(f"BUILT_WS3D_TREE {glb_name}.glb -> {os.path.getsize(out_path)/1024.0:.1f} KB")


def crown_ao_color(pos, crown_center, sun_dir, rng):
    """Restrained Wandering-Sword lighting gradient: deep shaded inner base -> warm sunlit top-left crown."""
    to_c = (pos - crown_center)
    nrm = to_c.normalized() if to_c.length > 0.05 else UP
    sun_t = max(0.0, min(1.0, nrm.dot(sun_dir) * 0.5 + 0.5))
    h_t = max(0.0, min(1.0, (pos.z - (crown_center.z - 1.8)) / 3.8))
    shade = 0.64 + 0.34 * sun_t + 0.14 * h_t + rng.uniform(-0.05, 0.05)
    # Slightly warmer in sunlight, slightly cooler in deep canopy shade
    r = min(1.18, shade * (0.98 + 0.07 * sun_t))
    g = min(1.15, shade * 1.00)
    b = min(1.12, shade * (1.06 - 0.09 * sun_t))
    return (r, g, b), (nrm * 0.55 + UP * 0.45).normalized()


# =========================================================================
# 1. AUTUMN CRIMSON MAPLE (maple_tree.glb) — exact ws_steam_05.jpg airy branching maple!
# =========================================================================
def build_maple():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("WS_Maple")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(5051)

    mat_bark = make_mat("Mat_MapleBark", (0.20, 0.13, 0.10))
    mat_leaf = make_mat("Mat_True3D_MapleLeaves", (0.88, 0.42, 0.16), use_vcol=True)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    wood = TreeGeo()
    fol = TreeGeo()

    # Slender graceful Chinese maple trunk (plunging -1.45m roots for steep cliff slopes!)
    trunk = smooth_path([
        (Vector(( 0.00,  0.00, -1.45)), 0.36),
        (Vector(( 0.00,  0.00,  0.05)), 0.25),
        (Vector((-0.06,  0.02,  0.95)), 0.18),
        (Vector(( 0.05, -0.02,  1.95)), 0.14),
        (Vector(( 0.14,  0.04,  2.95)), 0.095),
        (Vector(( 0.04,  0.00,  3.95)), 0.055),
        (Vector((-0.05, -0.02,  4.80)), 0.024),
    ], 3)
    wood.add_tube(trunk, sides=10)

    # 5 subtle flared surface roots hugging terrain
    for k in range(5):
        a = k * (math.tau / 5.0) + 0.3
        ray = Vector((math.cos(a), math.sin(a), 0.0))
        wood.add_tube(smooth_path([
            (ray * 0.12 + UP * 0.28, 0.11),
            (ray * 0.46 + UP * 0.02, 0.06),
            (ray * 0.68 - UP * 0.65, 0.03),
        ], 2), sides=6)

    # 7 spreading airy dark branches + forked twigs (visible right through the autumn foliage!)
    branch_specs = [
        (Vector((-0.02,  0.00, 1.75)), Vector((-0.95, -0.35, 2.45)), Vector((-1.95, -0.55, 3.05)), 0.095),
        (Vector(( 0.05, -0.02, 1.95)), Vector(( 1.00, -0.25, 2.55)), Vector(( 2.05, -0.40, 3.20)), 0.095),
        (Vector(( 0.06,  0.02, 2.25)), Vector((-0.85,  0.85, 2.95)), Vector((-1.65,  1.45, 3.65)), 0.085),
        (Vector(( 0.10,  0.03, 2.40)), Vector(( 0.90,  0.80, 3.10)), Vector(( 1.75,  1.40, 3.75)), 0.085),
        (Vector(( 0.12,  0.02, 2.85)), Vector((-0.25, -0.95, 3.55)), Vector((-0.45, -1.65, 4.15)), 0.075),
        (Vector(( 0.08,  0.02, 3.30)), Vector((-0.85, -0.10, 4.10)), Vector((-1.45, -0.15, 4.75)), 0.065),
        (Vector(( 0.06,  0.01, 3.45)), Vector(( 0.85,  0.15, 4.25)), Vector(( 1.40,  0.22, 4.88)), 0.065),
    ]
    cluster_anchors = [Vector((-0.05, 0.0, 4.95)), Vector((0.0, 0.0, 4.25))]
    for b0, b1, b2, r0 in branch_specs:
        wood.add_tube(smooth_path([(b0, r0), (b1, r0 * 0.62), (b2, 0.020)], 3), sides=7)
        cluster_anchors.append(b2)
        cluster_anchors.append(b1.lerp(b2, 0.55) + UP * 0.28)
        # Forked secondary twig
        side = (b2 - b0).cross(UP).normalized()
        for sgn in (-1.0, 1.0):
            t_tip = b1.lerp(b2, 0.60) + side * (sgn * rng.uniform(0.55, 0.85)) + UP * rng.uniform(0.32, 0.65)
            wood.add_tube(smooth_path([(b1, r0 * 0.42), (t_tip, 0.016)], 2), sides=5)
            cluster_anchors.append(t_tip)

    # Scatter ~170 airy coarse-pixel maple leaf cluster cards around twigs (front-biased + 360° volumetric!)
    crown_c = Vector((0.0, 0.0, 3.75))
    sun_d = Vector((0.45, -0.35, 0.82)).normalized()
    for anc in cluster_anchors:
        for _ in range(7):
            off = Vector((rng.gauss(0, 0.48), rng.gauss(0, 0.45), rng.gauss(0.08, 0.34)))
            p = anc + off
            if p.z < 2.25:
                continue
            col_c, dome_n = crown_ao_color(p, crown_c, sun_d, rng)
            # Mix camera-friendly yaw angles (more front-facing + gentle ±60° cross for 360° flight fullness!)
            yaw = rng.choice([rng.uniform(-0.45, 0.45), rng.uniform(-1.35, 1.35)])
            pitch = rng.uniform(0.08, 0.38)
            r_v = Vector((math.cos(yaw), math.sin(yaw), 0.0))
            u_v = Vector((-math.sin(yaw) * math.sin(pitch), math.cos(yaw) * math.sin(pitch), math.cos(pitch)))
            sz = rng.uniform(0.92, 1.28)
            fol.add_foliage_card(p, r_v, u_v, sz, sz * rng.uniform(0.90, 1.08), col_c, dome_n, flip_u=rng.random() > 0.5, bend=0.10)

    wood.to_object(col, "WS_Maple_Trunk", mat_bark, smooth=True)
    fol.to_object(col, "WS_Maple_PixelFoliage", mat_leaf, smooth=True)
    add_shadow_proxy(col, [
        (( 0.0, 0.0, 3.9), (1.95, 1.75, 1.45)),
        ((-1.2, -0.2, 3.3), (1.25, 1.15, 0.95)),
        (( 1.2,  0.1, 3.4), (1.25, 1.15, 0.95)),
    ], 3.8, 0.22, mat_shad)
    export_tree_glb(col, "maple_tree")


# =========================================================================
# 2. TALL STATELY MOUNTAIN PINE (huangshan_pine.glb) — exact ws_steam_07.jpg towering pixel pine!
#    Tall slender dark trunk + 8 tiered feathery horizontal spruce-pine boughs -> authentic Xianxia pine forest!
# =========================================================================
def build_pine():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("WS_Pine")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(7072)

    mat_bark = make_mat("Mat_PineBark", (0.16, 0.13, 0.11))
    mat_leaf = make_mat("Mat_True3D_PineNeedles", (0.20, 0.38, 0.22), use_vcol=True)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    wood = TreeGeo()
    fol = TreeGeo()

    # Tall stately slender mountain pine trunk (H = 7.8m, plunging -1.55m roots for steep ridges!)
    trunk = smooth_path([
        (Vector(( 0.00,  0.00, -1.55)), 0.34),
        (Vector(( 0.00,  0.00,  0.05)), 0.24),
        (Vector(( 0.04, -0.02,  1.60)), 0.19),
        (Vector((-0.03,  0.02,  3.30)), 0.145),
        (Vector(( 0.02,  0.01,  5.00)), 0.105),
        (Vector((-0.02,  0.00,  6.50)), 0.062),
        (Vector(( 0.00,  0.00,  7.75)), 0.020),
    ], 3)
    wood.add_tube(trunk, sides=10)

    # Subtle flared pine root buttresses
    for k in range(5):
        a = k * (math.tau / 5.0) + 0.15
        ray = Vector((math.cos(a), math.sin(a), 0.0))
        wood.add_tube(smooth_path([
            (ray * 0.10 + UP * 0.26, 0.10),
            (ray * 0.42 + UP * 0.00, 0.055),
            (ray * 0.62 - UP * 0.72, 0.028),
        ], 2), sides=6)

    crown_c = Vector((0.0, 0.0, 5.20))
    sun_d = Vector((0.45, -0.35, 0.82)).normalized()

    # 8 natural irregular horizontal pine bough tiers from Z = 2.45m up to spire tip Z = 7.65m!
    tiers = [
        (2.45, 2.25, 5),
        (3.25, 2.35, 6),
        (4.05, 2.15, 6),
        (4.80, 1.90, 5),
        (5.50, 1.58, 5),
        (6.15, 1.25, 5),
        (6.75, 0.92, 4),
        (7.30, 0.56, 3),
    ]
    for ti, (tz, max_r, n_boughs) in enumerate(tiers):
        phase = ti * 0.78 + rng.uniform(-0.2, 0.2)
        for bi in range(n_boughs):
            ang = phase + bi * (math.tau / n_boughs) + rng.uniform(-0.22, 0.22)
            ray = Vector((math.cos(ang), math.sin(ang), 0.0))
            side = Vector((-math.sin(ang), math.cos(ang), 0.0))
            blen = max_r * rng.uniform(0.84, 1.12)
            z_off = tz + rng.uniform(-0.18, 0.18)
            p0 = Vector((0.0, 0.0, z_off))
            p1 = ray * (blen * 0.52) + UP * (z_off - 0.10)
            p2 = ray * blen + UP * (z_off + 0.06)
            wood.add_tube(smooth_path([(p0, 0.052), (p1, 0.032), (p2, 0.014)], 2), sides=5)

            # Layer 4 feathery horizontal pine needle spray cards along each bough (matching ws_steam_07!)
            for frac in (0.38, 0.68, 0.96):
                cp = p0.lerp(p2, frac) + UP * rng.uniform(-0.08, 0.14) + side * rng.uniform(-0.14, 0.14)
                col_c, dome_n = crown_ao_color(cp, crown_c, sun_d, rng)
                w_sp = rng.uniform(1.18, 1.56) * (0.72 + 0.28 * (max_r / 2.35))
                h_sp = w_sp * 0.62
                # Primary camera-readable upright-angled bough spray
                yaw_f = rng.uniform(-0.32, 0.32) if abs(ray.x) > 0.35 else (ang + math.pi * 0.5)
                r_v = Vector((math.cos(yaw_f), math.sin(yaw_f), 0.0))
                u_v = Vector((-math.sin(yaw_f) * 0.24, math.cos(yaw_f) * 0.24, 0.97))
                fol.add_foliage_card(cp, r_v, u_v, w_sp, h_sp, col_c, dome_n, flip_u=(ray.x < 0), bend=0.07)
                # Secondary gently tilted bough fan (adds plush volume in 360° flight orbit!)
                if frac > 0.55:
                    r_v2 = (ray * 0.45 + side * 0.89).normalized()
                    u_v2 = (UP * 0.78 - ray * 0.62).normalized()
                    fol.add_foliage_card(cp + UP * 0.10, r_v2, u_v2, w_sp * 0.88, h_sp * 0.92, col_c, dome_n, flip_u=rng.random() > 0.5, bend=0.08)

    # Feathery pointed top pine crown tuft
    for k in range(4):
        cp = Vector((rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18), 7.65 + k * 0.12))
        col_c, dome_n = crown_ao_color(cp, crown_c, sun_d, rng)
        a = k * 0.78
        fol.add_foliage_card(cp, Vector((math.cos(a), math.sin(a), 0)), UP, 1.05, 0.68, col_c, dome_n, flip_u=k % 2 == 0)

    wood.to_object(col, "WS_Pine_Trunk", mat_bark, smooth=True)
    fol.to_object(col, "WS_Pine_PixelNeedles", mat_leaf, smooth=True)
    add_shadow_proxy(col, [
        ((0.0, 0.0, 3.6), (1.95, 1.85, 1.40)),
        ((0.0, 0.0, 5.4), (1.45, 1.40, 1.35)),
        ((0.0, 0.0, 6.9), (0.85, 0.85, 1.05)),
    ], 6.4, 0.20, mat_shad)
    export_tree_glb(col, "huangshan_pine")


# =========================================================================
# 3. GRACEFUL LAKESIDE WEEPING WILLOW (willow.glb) — exact ws_steam_02.jpg weeping willow!
#    Slender dark arching trunk + delicate cascading dotted-pixel willow curtains!
# =========================================================================
def build_willow():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("WS_Willow")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(2023)

    mat_bark = make_mat("Mat_WillowBark", (0.22, 0.18, 0.14))
    mat_leaf = make_mat("Mat_True3D_WillowLeaves", (0.34, 0.50, 0.24), use_vcol=True)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    wood = TreeGeo()
    fol = TreeGeo()

    # Graceful tall slender village willow trunk (matching ws_steam_02.jpg!)
    trunk = smooth_path([
        (Vector(( 0.00,  0.00, -1.35)), 0.36),
        (Vector(( 0.00,  0.00,  0.05)), 0.27),
        (Vector((-0.08,  0.02,  1.25)), 0.22),
        (Vector((-0.04, -0.02,  2.45)), 0.18),
        (Vector(( 0.04,  0.00,  3.55)), 0.12),
        (Vector(( 0.00,  0.02,  4.45)), 0.06),
    ], 3)
    wood.add_tube(trunk, sides=10)

    # 7 gracefully arching umbrella branches
    crown_c = Vector((0.0, 0.0, 4.10))
    sun_d = Vector((0.45, -0.35, 0.82)).normalized()
    drape_hooks = []
    for k in range(7):
        ang = k * (math.tau / 7.0) + 0.25
        ray = Vector((math.cos(ang), math.sin(ang), 0.0))
        b0 = Vector((0.0, 0.0, 2.75 + (k % 2) * 0.45))
        b1 = ray * 1.15 + UP * (4.10 + (k % 2) * 0.30)
        b2 = ray * 2.15 + UP * (4.55 + rng.uniform(-0.20, 0.25))
        b3 = ray * 2.55 + UP * (3.95 + rng.uniform(-0.20, 0.20))
        wood.add_tube(smooth_path([(b0, 0.11), (b1, 0.075), (b2, 0.042), (b3, 0.020)], 3), sides=7)
        drape_hooks.append((b1.lerp(b2, 0.65), ang, 1.0))
        drape_hooks.append((b2, ang, 1.15))
        drape_hooks.append((b3, ang, 1.05))

    # Top dome hooks for lush rounded willow umbrella top
    for k in range(12):
        ang = k * (math.tau / 12.0)
        rad = rng.uniform(0.45, 1.75)
        drape_hooks.append((Vector((math.cos(ang) * rad, math.sin(ang) * rad, rng.uniform(4.75, 5.45))), ang, 0.92))

    # Hang ~125 delicate cascading vertical pixel willow curtain fronds around the arching crown!
    for hook, ang, sc_m in drape_hooks:
        for _ in range(4):
            off = Vector((rng.gauss(0, 0.34), rng.gauss(0, 0.34), rng.uniform(-0.25, 0.22)))
            top_p = hook + off
            w_f = rng.uniform(0.86, 1.18) * sc_m
            h_f = rng.uniform(1.55, 2.25) * sc_m
            # Curtain hangs vertically DOWN from top_p!
            center_p = top_p - UP * (h_f * 0.44)
            if center_p.z - h_f * 0.5 < 0.72:
                h_f = max(1.10, (top_p.z - 0.72))
                center_p = top_p - UP * (h_f * 0.48)
            col_c, dome_n = crown_ao_color(top_p, crown_c, sun_d, rng)
            # Mix camera-facing & tangential curtain orientations -> airy volume from BOTH 0° ground AND 360° flight!
            yaw = rng.choice([rng.uniform(-0.40, 0.40), ang + math.pi * 0.5 + rng.uniform(-0.3, 0.3)])
            r_v = Vector((math.cos(yaw), math.sin(yaw), 0.0))
            fol.add_foliage_card(center_p, r_v, UP, w_f, h_f, col_c, dome_n, flip_u=rng.random() > 0.5, bend=0.06)

    wood.to_object(col, "WS_Willow_Trunk", mat_bark, smooth=True)
    fol.to_object(col, "WS_Willow_PixelCurtains", mat_leaf, smooth=True)
    add_shadow_proxy(col, [
        ((0.0, 0.0, 4.1), (2.25, 2.15, 1.65)),
        ((0.0, 0.0, 2.8), (1.95, 1.85, 1.15)),
    ], 3.8, 0.22, mat_shad)
    export_tree_glb(col, "willow")


# =========================================================================
# 4. CENTURY VILLAGE CAMPHOR TREE (camphor_tree.glb) — authentic 《逸剑风云决》 town centerpiece!
#    Replaces the old 1.37 MB dense broccoli dome with:
#      - Sculptural fluted ancient dark camphor trunk + 10 sinuous buttress roots
#      - Dramatic sweeping gnarled Y-fork boughs clearly visible through breathable air windows
#      - Texel-matched 16-bit pixel foliage clusters (~225 cupped sprig cards) in terraced asymmetric clouds
#      - Weathered octagonal cut-stone village curb, 4 dark-walnut plank benches, braided wishing rope,
#        dark-vermilion folk ribbons & twin honey-cream lanterns locked to exact Godot OmniLight/garland anchors!
# =========================================================================
def build_camphor():
    import bmesh
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("WS_Camphor")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(20261214)

    mat_bark    = make_mat("Mat_CamphorBark",          (0.22, 0.17, 0.13))
    mat_leaf    = make_mat("Mat_True3D_CamphorLeaves", (0.24, 0.38, 0.20), use_vcol=True)
    mat_stone   = make_mat("Mat_CarvedStone",          (0.54, 0.52, 0.48))
    mat_soil    = make_mat("Mat_MossyRock",            (0.18, 0.20, 0.12))
    mat_cedar   = make_mat("Mat_DarkCedar",            (0.18, 0.12, 0.08))
    mat_rope    = make_mat("Mat_Stall_Hemp",           (0.46, 0.36, 0.22))
    mat_red     = make_mat("Mat_ClothRed",             (0.42, 0.10, 0.07))
    mat_lantern = make_mat("Mat_LanternPaper",         (0.98, 0.78, 0.42))
    mat_shrub   = make_mat("Mat_ParapetShrub",         (0.28, 0.44, 0.20))
    mat_shad    = make_mat("Mat_ShadowProxy",          (0.20, 0.20, 0.20))

    wood = TreeGeo()
    fol  = TreeGeo()

    def add_fluted_tube(geo, pts, sides=12, flute_amp=0.07, phase=0.0, closed_loop=False):
        start = len(geo.verts)
        dist = 0.0
        n_pts = len(pts)
        for i, (pt, rad) in enumerate(pts):
            prev = pts[(i - 1) % n_pts][0] if closed_loop else pts[max(0, i - 1)][0]
            nxt  = pts[(i + 1) % n_pts][0] if closed_loop else pts[min(n_pts - 1, i + 1)][0]
            tang = (nxt - prev).normalized()
            ax = UP if (closed_loop or abs(tang.z) < 0.85) else Vector((0.0, 1.0, 0.0))
            side = ax.cross(tang).normalized()
            orth = tang.cross(side).normalized()
            if i > 0:
                dist += (pt - pts[i - 1][0]).length
            for j in range(sides):
                ang = math.tau * j / sides
                flute = 1.0 + flute_amp * math.sin(ang * 5.0 + dist * 1.15 + phase)
                geo.verts.append(pt + rad * flute * (math.cos(ang) * side + math.sin(ang) * orth))
                geo.uvs.append((j / float(sides), dist * 0.72))
        ring_cnt = n_pts if closed_loop else (n_pts - 1)
        for i in range(ring_cnt):
            r0 = start + i * sides
            r1 = start + ((i + 1) % n_pts) * sides
            for j in range(sides):
                nj = (j + 1) % sides
                geo.faces.append((r0 + j, r0 + nj, r1 + nj, r1 + j))
        if not closed_loop:
            geo.faces.append(tuple(start + j for j in reversed(range(sides))))
            geo.faces.append(tuple(start + (n_pts - 1) * sides + j for j in range(sides)))

    # 1. Sculptural ancient fluted trunk (buried -1.0m, tapering cleanly into an iconic Y-fork!)
    trunk_pts = [
        (Vector(( 0.00,  0.00, -1.05)), 0.90),
        (Vector(( 0.00,  0.00,  0.22)), 0.84),
        (Vector((-0.02,  0.01,  0.78)), 0.58),
        (Vector((-0.05,  0.02,  1.45)), 0.47),
        (Vector((-0.03,  0.02,  2.15)), 0.44),
        (Vector(( 0.03,  0.01,  2.85)), 0.36),
        (Vector(( 0.10,  0.04,  3.65)), 0.25),
        (Vector(( 0.04,  0.05,  4.50)), 0.17),
        (Vector((-0.05,  0.02,  5.35)), 0.10),
        (Vector((-0.02,  0.00,  6.15)), 0.042),
    ]
    smooth_trunk = smooth_path(trunk_pts, 4)
    add_fluted_tube(wood, smooth_trunk, sides=16, flute_amp=0.085, phase=0.25)

    def trunk_waist_fn(zq):
        best = min(smooth_trunk, key=lambda pr: abs(pr[0].z - zq))
        return best[0], best[1]

    # 10 organic sinuous surface buttress roots reaching smoothly to the stone curb wall
    for i in range(10):
        ang = i * (math.tau / 10.0) + rng.uniform(-0.10, 0.10)
        ray = Vector((math.cos(ang), math.sin(ang), 0.0))
        side = ray.cross(UP)
        span = rng.uniform(1.18, 1.42)
        r_pts = [
            (Vector((-0.02, 0.01, rng.uniform(1.02, 1.28))) + ray * 0.22, 0.22),
            (ray * (span * 0.38) + side * rng.uniform(-0.07, 0.07) + UP * 0.60, 0.16),
            (ray * (span * 0.72) + side * rng.uniform(-0.10, 0.10) + UP * 0.44, 0.10),
            (ray * (span * 0.96) + side * rng.uniform(-0.10, 0.10) + UP * 0.28, 0.055),
            (ray * (span * 1.04) - UP * 0.42, 0.022),
        ]
        add_fluted_tube(wood, smooth_path(r_pts, 3), sides=7, flute_amp=0.05, phase=i * 0.7)

    # 2. Dramatic sweeping ancient gnarled primary limbs (clearly visible through breathable foliage!)
    #    Left & right primary boughs route precisely over lantern hooks (-1.59,-0.14,2.72) & (1.63,-0.11,2.84)
    #    AND overhead garland anchors (-1.85,-0.20,3.16) & (1.90,-0.25,3.22)!
    limb_specs = [
        # Sweeping LEFT lantern/garland bough (lower sweeping picturesque arm!)
        (4, Vector((-1.02, -0.10, 2.68)), Vector((-1.92, -0.18, 3.06)), Vector((-3.55, -0.28, 3.92)), 0.23, (-1.59, -0.14, 2.72)),
        # Sweeping RIGHT lantern/garland bough (slightly higher asymmetric balance!)
        (5, Vector(( 1.05, -0.08, 2.86)), Vector(( 1.96, -0.18, 3.16)), Vector(( 3.60, -0.24, 4.10)), 0.23, ( 1.63, -0.11, 2.84)),
        # Deep BACK-LEFT & BACK-RIGHT framing limbs
        (5, Vector((-1.15,  0.88, 3.25)), Vector((-2.25,  1.65, 3.85)), Vector((-3.25,  2.25, 4.55)), 0.20, None),
        (5, Vector(( 1.20,  0.82, 3.30)), Vector(( 2.30,  1.60, 3.92)), Vector(( 3.30,  2.15, 4.65)), 0.20, None),
        # High FRONT-DIAGONAL Y-fork framing boughs (stay >= 3.85m so lower trunk & Y-fork breathe!)
        (6, Vector((-0.85, -0.95, 3.95)), Vector((-1.65, -1.95, 4.55)), Vector((-2.35, -2.70, 5.15)), 0.17, None),
        (6, Vector(( 0.90, -0.92, 4.02)), Vector(( 1.72, -1.88, 4.62)), Vector(( 2.40, -2.60, 5.25)), 0.17, None),
        # Rear central crown arm (for 360° orbit fullness!)
        (6, Vector(( 0.10,  1.15, 4.05)), Vector(( 0.22,  2.25, 4.68)), Vector(( 0.35,  3.10, 5.28)), 0.17, None),
        # Upper sweeping mid-crown primary forks
        (7, Vector((-1.12, -0.15, 4.75)), Vector((-2.15, -0.28, 5.38)), Vector((-3.05, -0.35, 5.92)), 0.15, None),
        (7, Vector(( 1.15, -0.10, 4.82)), Vector(( 2.20, -0.20, 5.45)), Vector(( 3.08, -0.28, 6.02)), 0.15, None),
        (8, Vector((-0.78,  0.72, 5.45)), Vector((-1.55,  1.35, 6.08)), Vector((-2.15,  1.75, 6.55)), 0.12, None),
        (8, Vector(( 0.82,  0.68, 5.52)), Vector(( 1.62,  1.28, 6.14)), Vector(( 2.22,  1.68, 6.62)), 0.12, None),
        # High crown dome leaders (asymmetric picturesque apex)
        (9, Vector((-0.58, -0.22, 6.35)), Vector((-1.10, -0.32, 6.82)), Vector((-1.42, -0.38, 7.12)), 0.085, None),
        (9, Vector(( 0.62,  0.18, 6.42)), Vector(( 1.18,  0.28, 6.90)), Vector(( 1.52,  0.34, 7.22)), 0.085, None),
    ]

    # Collect structured cloud anchors (branch tips + forked twigs + asymmetric terraced upper domes!)
    # Tuple: (anchor_pos, cards_count, spread_xy, spread_z, size_scale)
    cloud_anchors = []
    lantern_hooks = []

    for idx, (t_i, c1, c2, tip, r0, fixed_hook) in enumerate(limb_specs):
        base_p = trunk_pts[t_i][0]
        path = smooth_path([(base_p, r0), (c1, r0 * 0.72), (c2, r0 * 0.44), (tip, 0.036)], 4)
        add_fluted_tube(wood, path, sides=10 if r0 > 0.18 else 7, flute_amp=0.05, phase=idx * 0.8)
        if fixed_hook is not None:
            lantern_hooks.append(Vector(fixed_hook))

        delta = tip - base_p
        side = delta.cross(UP)
        side = side.normalized() if side.length > 0.05 else Vector((1.0, 0.0, 0.0))

        # Primary outer bough foliage tuft
        cloud_anchors.append((tip + UP * 0.16, 7, 0.68, 0.42, 1.05))
        # Forked crooked secondary twigs spreading left & right into breathable canopy tiers
        for sb in (-1.0, 1.0):
            s_base = c1.lerp(c2, 0.56)
            s_tip = c2 + (tip - c2) * 0.52 + side * (sb * rng.uniform(0.75, 1.12)) + UP * rng.uniform(0.36, 0.68)
            s_mid = s_base.lerp(s_tip, 0.50) + UP * 0.18
            add_fluted_tube(wood, smooth_path([(s_base, r0 * 0.34), (s_mid, r0 * 0.19), (s_tip, 0.018)], 3),
                            sides=5, flute_amp=0.03, phase=idx + sb)
            cloud_anchors.append((s_tip + UP * 0.14, 5, 0.58, 0.38, 0.96))

    # Sculpted asymmetric upper & mid terraced cloud pillows (picturesque ancient camphor silhouette!)
    for pos, cnt, sxy, sz, sc in (
        (Vector((-0.25,  0.15, 7.28)), 10, 0.95, 0.48, 1.14),  # slightly off-center majestic crown peak
        (Vector((-1.55, -0.35, 6.65)),  8, 0.82, 0.45, 1.08),
        (Vector(( 1.65, -0.25, 6.72)),  8, 0.82, 0.45, 1.08),
        (Vector((-1.45,  0.95, 6.55)),  7, 0.78, 0.44, 1.04),
        (Vector(( 1.50,  0.90, 6.62)),  7, 0.78, 0.44, 1.04),
        (Vector(( 0.05, -1.45, 6.38)),  7, 0.78, 0.44, 1.02),
        (Vector(( 0.08,  1.52, 6.45)),  7, 0.78, 0.44, 1.02),
        (Vector((-2.65, -0.45, 5.15)),  7, 0.78, 0.42, 1.04),  # sweeping lower-left bough cloud
        (Vector(( 2.75, -0.35, 5.30)),  7, 0.78, 0.42, 1.04),  # sweeping lower-right bough cloud
    ):
        cloud_anchors.append((pos, cnt, sxy, sz, sc))

    # 3. Scatter ~225 crisp texel-matched 16-bit cupped pixel sprig cards (EXACT same style as maple/willow!)
    crown_c = Vector((0.0, 0.0, 5.45))
    sun_d   = Vector((0.46, -0.34, 0.82)).normalized()
    for anc, cnt, sxy, sz, sc_m in cloud_anchors:
        for _ in range(cnt):
            p = anc + Vector((rng.gauss(0.0, sxy), rng.gauss(0.0, sxy), rng.gauss(0.06, sz)))
            # Preserve clean open Y-fork air window above the wishing rope & twin lanterns!
            if p.z < 3.68:
                continue
            if abs(p.x) < 1.30 and p.y < 0.35 and p.z < 4.55:
                continue
            col_c, dome_n = crown_ao_color(p, crown_c, sun_d, rng)
            # Restrained deep ancient shade-tree grading (slightly darker deep interior, warm dusty sage top!)
            col_c = (col_c[0] * 0.94, col_c[1] * 0.96, col_c[2] * 0.92)
            # Mix front-biased & angled cross cards for crisp 0° ground + full 360° flight silhouette!
            yaw = rng.choice([rng.uniform(-0.42, 0.42), rng.uniform(-1.38, 1.38)])
            pitch = rng.uniform(0.06, 0.34)
            r_v = Vector((math.cos(yaw), math.sin(yaw), 0.0))
            u_v = Vector((-math.sin(yaw) * math.sin(pitch), math.cos(yaw) * math.sin(pitch), math.cos(pitch)))
            # World-matched pixel size: local 1.46..1.90m * 0.72 world scale = 1.05..1.37m (exact match to willow & maple!)
            w_c = rng.uniform(1.46, 1.90) * sc_m
            h_c = w_c * rng.uniform(0.88, 1.04)
            fol.add_foliage_card(p, r_v, u_v, w_c, h_c, col_c, dome_n, flip_u=rng.random() > 0.5, bend=0.10)

    wood.to_object(col, "WS_Camphor_TrunkAndBoughs", mat_bark, smooth=True)
    fol.to_object(col, "WS_Camphor_PixelFoliage", mat_leaf, smooth=True)

    # 4. Octagonal hand-cut weathered limestone curb (r_out = 1.72 -> exact match to collider r=1.62!) + mossy root soil mound
    bm_c = bmesh.new()
    n_sides = 8
    r_in, r_out = 1.44, 1.72
    z_bot, z_top = -0.48, 0.42
    for k in range(n_sides):
        a0 = k * (math.tau / n_sides) + math.pi / 8.0
        a1 = (k + 1) * (math.tau / n_sides) + math.pi / 8.0
        # Slight mortar recess between alternating cut limestone curb stones
        da = 0.012
        aa0, aa1 = a0 + da, a1 - da
        pts_b = [
            Vector((math.cos(aa0) * r_in,  math.sin(aa0) * r_in,  z_bot)),
            Vector((math.cos(aa0) * r_out, math.sin(aa0) * r_out, z_bot)),
            Vector((math.cos(aa1) * r_out, math.sin(aa1) * r_out, z_bot)),
            Vector((math.cos(aa1) * r_in,  math.sin(aa1) * r_in,  z_bot)),
        ]
        pts_t = [Vector((v.x, v.y, z_top + rng.uniform(-0.008, 0.008))) for v in pts_b]
        vb = [bm_c.verts.new(v) for v in pts_b]
        vt = [bm_c.verts.new(v) for v in pts_t]
        bm_c.faces.new(vt)
        bm_c.faces.new(list(reversed(vb)))
        for j in range(4):
            nj = (j + 1) % 4
            bm_c.faces.new((vb[j], vb[nj], vt[nj], vt[j]))
    bmesh.ops.recalc_face_normals(bm_c, faces=bm_c.faces)
    me_c = bpy.data.meshes.new("Camphor_StoneCurb")
    bm_c.to_mesh(me_c)
    bm_c.free()
    uv_c = me_c.uv_layers.new(name="UVMap")
    for poly in me_c.polygons:
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        for li in poly.loop_indices:
            co = me_c.vertices[me_c.loops[li].vertex_index].co
            uv_c.data[li].uv = (co.x * 0.55, co.y * 0.55) if nz >= max(nx, ny) else ((co.y * 0.55, co.z * 0.55) if nx >= ny else (co.x * 0.55, co.z * 0.55))
    ob_c = bpy.data.objects.new("Camphor_StoneCurb", me_c)
    col.objects.link(ob_c)
    bev = ob_c.modifiers.new("Bevel", "BEVEL")
    bev.width = 0.016
    bev.segments = 2
    ob_c.data.materials.append(mat_stone)

    # Domed mossy root soil bed inside curb
    bm_s = bmesh.new()
    rings = [(1.54, 0.28), (1.28, 0.36), (0.96, 0.46), (0.60, 0.56)]
    rv_all = [[bm_s.verts.new((math.cos(k * math.tau / 16) * rr, math.sin(k * math.tau / 16) * rr,
                               zz + 0.022 * math.sin(k * 3.0 + rr * 2.0))) for k in range(16)] for rr, zz in rings]
    top_v = bm_s.verts.new((0.0, 0.0, 0.62))
    bot_v = [bm_s.verts.new((math.cos(k * math.tau / 16) * 1.54, math.sin(k * math.tau / 16) * 1.54, -0.45)) for k in range(16)]
    for ri in range(len(rv_all) - 1):
        for k in range(16):
            nk = (k + 1) % 16
            bm_s.faces.new((rv_all[ri][k], rv_all[ri][nk], rv_all[ri + 1][nk], rv_all[ri + 1][k]))
    for k in range(16):
        nk = (k + 1) % 16
        bm_s.faces.new((rv_all[-1][k], rv_all[-1][nk], top_v))
        bm_s.faces.new((bot_v[k], bot_v[nk], rv_all[0][nk], rv_all[0][k]))
    bm_s.faces.new(list(reversed(bot_v)))
    bmesh.ops.recalc_face_normals(bm_s, faces=bm_s.faces)
    me_s = bpy.data.meshes.new("Camphor_RootMound")
    bm_s.to_mesh(me_s)
    bm_s.free()
    for p in me_s.polygons:
        p.use_smooth = True
    ob_s = bpy.data.objects.new("Camphor_RootMound", me_s)
    col.objects.link(ob_s)
    ob_s.data.materials.append(mat_soil)

    # 5. Four rustic dark-walnut wooden resting benches around curb + 10 subtle low root-moss pixel tufts
    bm_b = bmesh.new()
    for ang_deg in (-135.0, -45.0, 45.0, 135.0):
        ang = math.radians(ang_deg)
        rad_dir = Vector((math.cos(ang), math.sin(ang), 0.0))
        tan_dir = Vector((-math.sin(ang), math.cos(ang), 0.0))
        center = rad_dir * 2.06
        R = Matrix.Rotation(ang + math.pi * 0.5, 4, "Z")

        def add_bench_box(lx, ly, lz, w, d, h):
            mat_x = Matrix.Translation(center + tan_dir * lx + rad_dir * ly + UP * lz) @ R
            res = bmesh.ops.create_cube(bm_b, size=1.0)
            for v in res["verts"]:
                v.co = mat_x @ Vector((v.co.x * w, v.co.y * d, v.co.z * h))

        add_bench_box(0.0, -0.095, 0.45, 1.24, 0.175, 0.078)
        add_bench_box(0.0,  0.095, 0.45, 1.24, 0.175, 0.078)
        for sx in (-0.45, 0.45):
            add_bench_box(sx, 0.0, 0.21, 0.095, 0.34, 0.42)
            add_bench_box(sx, 0.0, 0.03, 0.11,  0.40, 0.06)
        add_bench_box(0.0, 0.0, 0.14, 0.90, 0.08, 0.075)
    bmesh.ops.recalc_face_normals(bm_b, faces=bm_b.faces)
    me_b = bpy.data.meshes.new("Camphor_CurbBenches")
    bm_b.to_mesh(me_b)
    bm_b.free()
    uv_b = me_b.uv_layers.new(name="UVMap")
    for poly in me_b.polygons:
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        for li in poly.loop_indices:
            co = me_b.vertices[me_b.loops[li].vertex_index].co
            uv_b.data[li].uv = (co.x * 0.45, co.y * 0.45) if nz >= max(nx, ny) else ((co.y * 0.45, co.z * 0.45) if nx >= ny else (co.x * 0.45, co.z * 0.45))
    ob_b = bpy.data.objects.new("Camphor_CurbBenches", me_b)
    col.objects.link(ob_b)
    ob_b.data.materials.append(mat_cedar)

    # Restrained low-profile root-bed grass/moss pixel tufts tucked naturally between roots (not a neon ring!)
    me_f = bpy.data.meshes.new("Camphor_RootMossTufts")
    f_verts, f_faces, f_uvs = [], [], []
    for k in range(10):
        ang = (k / 10.0) * math.tau + rng.uniform(-0.18, 0.18)
        rad = rng.uniform(1.06, 1.32)
        O_c = Vector((math.cos(ang) * rad, math.sin(ang) * rad, 0.32 + rng.uniform(-0.02, 0.02)))
        wid = rng.uniform(0.42, 0.54)
        hgt = rng.uniform(0.32, 0.42)
        R_c = Matrix.Rotation(ang + math.pi * 0.5 + rng.uniform(-0.35, 0.35), 3, "Z") @ Matrix.Rotation(math.radians(8.0), 3, "X")
        s = len(f_verts)
        f_verts.extend([
            tuple(O_c + R_c @ Vector((-wid * 0.5, 0.0, 0.0))),
            tuple(O_c + R_c @ Vector(( wid * 0.5, 0.0, 0.0))),
            tuple(O_c + R_c @ Vector(( wid * 0.5, 0.0, hgt))),
            tuple(O_c + R_c @ Vector((-wid * 0.5, 0.0, hgt))),
        ])
        f_faces.append((s, s + 1, s + 2, s + 3))
        u0, u1 = (0.99, 0.01) if (k % 2 == 1) else (0.01, 0.99)
        f_uvs.extend([(u0, 0.11), (u1, 0.11), (u1, 0.99), (u0, 0.99)])
    me_f.from_pydata(f_verts, [], f_faces)
    me_f.update()
    uv_f = me_f.uv_layers.new(name="UVMap")
    for poly in me_f.polygons:
        for li in poly.loop_indices:
            uv_f.data[li].uv = f_uvs[me_f.loops[li].vertex_index]
    ob_f = bpy.data.objects.new("Camphor_RootMossTufts", me_f)
    col.objects.link(ob_f)
    ob_f.data.materials.append(mat_shrub)

    # 6. Braided hemp wishing rope, understated crimson cloth ribbons & twin warm ribbed lanterns
    rope = TreeGeo()
    for strand_i, (z_base, droop_amp, r_off) in enumerate(((1.64, 0.12, 0.025), (1.54, 0.10, 0.042))):
        pts = []
        n_s = 28
        for k in range(n_s):
            ang = k * (math.tau / n_s)
            droop = droop_amp * (0.5 + 0.5 * math.sin(ang * 2.0 - 0.55))
            z = z_base - droop
            tc, tr = trunk_waist_fn(z)
            rad = tr + r_off + 0.012 * math.sin(ang * 3.0 + strand_i)
            pts.append((Vector((tc.x + math.cos(ang) * rad, tc.y + math.sin(ang) * rad, z)), 0.026))
        add_fluted_tube(rope, pts, sides=6, flute_amp=0.05, phase=strand_i, closed_loop=True)
    for hook in lantern_hooks:
        add_fluted_tube(rope, [(hook + UP * 0.28, 0.011), (hook - UP * 0.34, 0.011)], sides=5, flute_amp=0.0)
    rope.to_object(col, "Camphor_BlessingRope", mat_rope, smooth=True)

    # 6 pairs of understated antique dark-crimson wishing cloth ribbons
    bm_r = bmesh.new()
    for k in range(6):
        ang = k * (math.tau / 6.0) + 0.42
        out_v = Vector((math.cos(ang), math.sin(ang), 0.0))
        side_v = out_v.cross(UP).normalized()
        z0 = 1.58 - 0.11 * (0.5 + 0.5 * math.sin(ang * 2.0 - 0.55))
        tc, tr = trunk_waist_fn(z0)
        anc = Vector((tc.x, tc.y, z0)) + out_v * (tr + 0.046)
        for pair_s in (-1.0, 1.0):
            length = rng.uniform(0.30, 0.42)
            width  = rng.uniform(0.042, 0.056)
            prev_l = prev_r = None
            for s in range(5):
                t = s / 4.0
                c = anc + side_v * (pair_s * (0.015 + 0.034 * t)) + out_v * (0.015 + 0.075 * t * t) - UP * (length * t)
                hw = width * (0.60 if s == 0 else (1.0 - 0.14 * t)) * 0.5
                vl = bm_r.verts.new(c - side_v * hw)
                vr = bm_r.verts.new(c + side_v * hw)
                if prev_l is not None:
                    bm_r.faces.new((prev_l, prev_r, vr, vl))
                prev_l, prev_r = vl, vr
    bmesh.ops.recalc_face_normals(bm_r, faces=bm_r.faces)
    me_r = bpy.data.meshes.new("Camphor_WishingRibbons")
    bm_r.to_mesh(me_r)
    bm_r.free()
    ob_r = bpy.data.objects.new("Camphor_WishingRibbons", me_r)
    col.objects.link(ob_r)
    sol = ob_r.modifiers.new("Thick", "SOLIDIFY")
    sol.thickness = 0.008
    ob_r.data.materials.append(mat_red)

    # Twin ribbed warm cream lanterns hanging directly at OmniLight centers (hook.z - 0.54)!
    bm_glow = bmesh.new()
    bm_cap  = bmesh.new()
    for hook in lantern_hooks:
        c = Vector((hook.x, hook.y, hook.z - 0.54))
        prof = [
            (0.078, -0.20), (0.118, -0.16), (0.136, -0.09), (0.142, -0.02),
            (0.142,  0.03), (0.136,  0.10), (0.118,  0.16), (0.078,  0.20),
        ]
        sides = 12
        ring_v = []
        for ri, (rr, zz) in enumerate(prof):
            rib = 1.0 + (0.028 if ri % 2 == 1 else -0.016)
            ring_v.append([bm_glow.verts.new(c + Vector((math.cos(math.tau * j / sides) * rr * rib,
                                                         math.sin(math.tau * j / sides) * rr * rib, zz))) for j in range(sides)])
        for ri in range(len(ring_v) - 1):
            for j in range(sides):
                nj = (j + 1) % sides
                bm_glow.faces.new((ring_v[ri][j], ring_v[ri][nj], ring_v[ri + 1][nj], ring_v[ri + 1][j]))
        bm_glow.faces.new(list(reversed(ring_v[0])))
        bm_glow.faces.new(ring_v[-1])
        for dz, rc, hh in ((0.216, 0.088, 0.042), (-0.216, 0.084, 0.042)):
            res_c = bmesh.ops.create_cone(bm_cap, cap_ends=True, cap_tris=False, segments=10, radius1=rc, radius2=rc, depth=hh)
            for v in res_c["verts"]:
                v.co += c + Vector((0.0, 0.0, dz))
        res_k = bmesh.ops.create_icosphere(bm_cap, subdivisions=1, radius=0.026)
        for v in res_k["verts"]:
            v.co += c + Vector((0.0, 0.0, -0.256))

    for nm, bm_x, mat_x in (("Camphor_LanternGlow", bm_glow, mat_lantern), ("Camphor_LanternCaps", bm_cap, mat_cedar)):
        bmesh.ops.recalc_face_normals(bm_x, faces=bm_x.faces)
        me_x = bpy.data.meshes.new(nm)
        bm_x.to_mesh(me_x)
        bm_x.free()
        for p in me_x.polygons:
            p.use_smooth = True
        ob_x = bpy.data.objects.new(nm, me_x)
        col.objects.link(ob_x)
        ob_x.data.materials.append(mat_x)

    # 7. Lightweight sculpted asymmetric SHADOWS_ONLY proxy
    add_shadow_proxy(col, [
        ((-0.20,  0.10, 6.25), (2.25, 2.05, 1.45)),
        ((-2.35, -0.25, 4.95), (1.65, 1.45, 1.05)),
        (( 2.40, -0.15, 5.05), (1.65, 1.45, 1.05)),
        (( 0.05,  1.65, 5.20), (1.70, 1.45, 1.05)),
    ], 4.2, 0.45, mat_shad)

    export_tree_glb(col, "camphor_tree")


import sys
if "--camphor-only" in sys.argv:
    build_camphor()
else:
    build_maple()
    build_pine()
    build_willow()
    build_camphor()
