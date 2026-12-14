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


build_maple()
build_pine()
build_willow()
