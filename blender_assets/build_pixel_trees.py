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

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models")
os.makedirs(OUT_DIR, exist_ok=True)
UP = Vector((0.0, 0.0, 1.0))


def reset_scene_clean():
    """Clear current scene objects and orphan data WITHOUT resetting Blender addons/MCP."""
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)
    for ma in list(bpy.data.materials):
        if ma.users == 0:
            bpy.data.materials.remove(ma)
    for li in list(bpy.data.lights):
        if li.users == 0:
            bpy.data.lights.remove(li)


def make_mat(name, color, use_vcol=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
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
        self.uv2s = []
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

    def add_foliage_card(
        self, center, right_v, up_v, w, h, color, dome_n,
        flip_u=False, bend=0.08, uv_rect=(0.0, 0.0, 1.0, 1.0),
        card_phase=0.0, flex_bot=0.25, flex_top=0.95
    ):
        """Gently cupped 2-quad (6-vert) pixel sprig card with baked dome normal, crown AO, atlas cell & UV2 sway."""
        s = len(self.verts)
        r = right_v.normalized()
        u = up_v.normalized()
        n = r.cross(u).normalized()
        hw, hh = w * 0.5, h * 0.5
        ru0, rv0, ru1, rv1 = uv_rect
        u0, u1 = (ru1, ru0) if flip_u else (ru0, ru1)
        um = 0.5 * (u0 + u1)
        # Note: glTF exporter flips V -> (1 - V), so store (1 - flex) in Blender UV2.y -> arrives as flex in Godot!
        uv2_b = (card_phase, 1.0 - flex_bot)
        uv2_t = (card_phase, 1.0 - flex_top)
        # 3 columns x 2 rows gently V-cupped so cards never vanish edge-on!
        pts = [
            (center - r * hw - u * hh + n * (bend * w), (u0, rv0), uv2_b),
            (center          - u * hh,                  (um, rv0), uv2_b),
            (center + r * hw - u * hh + n * (bend * w), (u1, rv0), uv2_b),
            (center - r * hw + u * hh + n * (bend * w), (u0, rv1), uv2_t),
            (center          + u * hh,                  (um, rv1), uv2_t),
            (center + r * hw + u * hh + n * (bend * w), (u1, rv1), uv2_t),
        ]
        for p, uv, uv2 in pts:
            self.verts.append(p)
            self.uvs.append(uv)
            self.uv2s.append(uv2)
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
            uv_l = me.uv_layers.new(name="UVMap")
            for p in me.polygons:
                for li in p.loop_indices:
                    uv_l.data[li].uv = self.uvs[me.loops[li].vertex_index]
        if self.uv2s:
            uv2_l = me.uv_layers.new(name="UVMap_Sway")
            for p in me.polygons:
                for li in p.loop_indices:
                    uv2_l.data[li].uv = self.uv2s[me.loops[li].vertex_index]
        if self.cols:
            cl = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
            for el, c in zip(cl.data, self.cols):
                el.color = c
            me.normals_split_custom_set_from_vertices(self.nrms)
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        col.objects.link(ob)
        return ob


# 2x2 atlas UV rects in Blender UV space (V=0 bottom, V=1 top) with 1px inset against edge bleed:
# Cell 0: Top-Left (primary full cluster), Cell 1: Top-Right (airy side cluster),
# Cell 2: Bottom-Left (deep inner shadow cluster), Cell 3: Bottom-Right (sunlit outer-tip cluster)
ATLAS_2X2 = (
    (0.008, 0.508, 0.492, 0.992),
    (0.508, 0.508, 0.992, 0.992),
    (0.008, 0.008, 0.492, 0.492),
    (0.508, 0.008, 0.992, 0.492),
)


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
# 1. AUTUMN CRIMSON MAPLE (maple_tree.glb) — Layered 2x2 Pixel Cluster Atlas + Per-Cluster Sway!
# =========================================================================
def build_maple(export=True):
    reset_scene_clean()
    col = bpy.data.collections.new("WS_Maple")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(5058)

    mat_bark = make_mat("Mat_MapleBark", (0.20, 0.13, 0.10))
    mat_leaf = make_mat("Mat_True3D_MapleLeaves", (0.88, 0.42, 0.16), use_vcol=True)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    wood = TreeGeo()
    fol = TreeGeo()

    # Graceful slightly sinuous Chinese maple trunk (deep -1.45m plunging root skirt for steep slopes!)
    trunk = smooth_path([
        (Vector(( 0.00,  0.00, -1.45)), 0.36),
        (Vector(( 0.00,  0.00,  0.05)), 0.25),
        (Vector((-0.07,  0.02,  0.95)), 0.19),
        (Vector(( 0.04, -0.02,  1.90)), 0.145),
        (Vector(( 0.11,  0.03,  2.85)), 0.095),
        (Vector(( 0.03,  0.01,  3.80)), 0.055),
        (Vector((-0.05, -0.02,  4.65)), 0.024),
    ], 3)
    wood.add_tube(trunk, sides=10)

    # 5 organic buttress surface roots anchoring cleanly on slopes
    for k in range(5):
        a = k * (math.tau / 5.0) + 0.3
        ray = Vector((math.cos(a), math.sin(a), 0.0))
        wood.add_tube(smooth_path([
            (ray * 0.12 + UP * 0.30, 0.115),
            (ray * 0.48 + UP * 0.02, 0.062),
            (ray * 0.70 - UP * 0.68, 0.030),
        ], 2), sides=6)

    # 8 sculptural spreading branches + secondary twigs leaving breathing windows for trunk visibility
    branch_specs = [
        (Vector((-0.02,  0.00, 1.72)), Vector((-1.00, -0.30, 2.38)), Vector((-2.08, -0.45, 2.95)), 0.100),
        (Vector(( 0.04, -0.02, 1.88)), Vector(( 1.05, -0.22, 2.52)), Vector(( 2.15, -0.32, 3.12)), 0.100),
        (Vector(( 0.05,  0.02, 2.18)), Vector((-0.88,  0.88, 2.88)), Vector((-1.78,  1.50, 3.55)), 0.088),
        (Vector(( 0.08,  0.03, 2.32)), Vector(( 0.92,  0.84, 3.02)), Vector(( 1.84,  1.45, 3.68)), 0.088),
        (Vector(( 0.10,  0.01, 2.72)), Vector((-0.28, -1.02, 3.42)), Vector((-0.52, -1.78, 3.98)), 0.078),
        (Vector(( 0.08,  0.02, 3.15)), Vector((-0.92, -0.10, 3.95)), Vector((-1.58, -0.16, 4.62)), 0.068),
        (Vector(( 0.06,  0.01, 3.30)), Vector(( 0.92,  0.14, 4.10)), Vector(( 1.54,  0.22, 4.75)), 0.068),
        (Vector(( 0.01,  0.02, 3.70)), Vector(( 0.10,  0.65, 4.45)), Vector(( 0.16,  1.18, 5.02)), 0.055),
    ]

    # Separate tier anchors for true 3-layer pixel foliage composition:
    #   inner_anchors -> Cell 2 (deep burgundy shadow core)
    #   mid_anchors   -> Cells 0 & 1 (lush main clouds + airy side-branch clumps)
    #   outer_anchors -> Cells 3 & 1 (sunlit vermilion-amber outer tips)
    inner_anchors = [
        Vector(( 0.00,  0.05, 3.35)),
        Vector((-0.85,  0.10, 2.95)),
        Vector(( 0.90,  0.10, 3.05)),
        Vector(( 0.00,  0.85, 3.45)),
        Vector(( 0.00, -0.65, 3.30)),
        Vector((-0.55,  0.05, 4.05)),
        Vector(( 0.58,  0.08, 4.15)),
    ]
    mid_anchors = [Vector((-0.05, 0.0, 4.82)), Vector((0.0, 0.0, 4.25))]
    outer_anchors = [Vector((-0.12, -0.10, 5.22)), Vector((0.35, -0.05, 5.15))]

    for b0, b1, b2, r0 in branch_specs:
        wood.add_tube(smooth_path([(b0, r0), (b1, r0 * 0.62), (b2, 0.020)], 3), sides=7)
        mid_anchors.append(b1.lerp(b2, 0.58) + UP * 0.24)
        outer_anchors.append(b2 + UP * 0.18)
        side = (b2 - b0).cross(UP).normalized()
        for sgn in (-1.0, 1.0):
            t_tip = b1.lerp(b2, 0.62) + side * (sgn * rng.uniform(0.55, 0.85)) + UP * rng.uniform(0.28, 0.60)
            wood.add_tube(smooth_path([(b1, r0 * 0.42), (t_tip, 0.015)], 2), sides=5)
            mid_anchors.append(t_tip)
            outer_anchors.append(t_tip + (t_tip - b0).normalized() * 0.35 + UP * 0.22)

    crown_c = Vector((0.0, 0.0, 3.75))
    sun_d = Vector((0.46, -0.36, 0.81)).normalized()

    def place_cluster(p, cell_idx, w_sz, h_ratio, ao_bias, flex_scale, is_top_cap=False):
        if p.z < 2.15:
            return
        col_c, dome_n = crown_ao_color(p, crown_c, sun_d, rng)
        col_c = (
            min(1.18, col_c[0] * ao_bias),
            min(1.15, col_c[1] * ao_bias),
            min(1.12, col_c[2] * ao_bias),
        )
        if is_top_cap:
            # Tilted crown-cap cards give lush solid fullness from aerial flying-sword top-down views!
            yaw = rng.uniform(-math.pi, math.pi)
            pitch = rng.uniform(0.55, 0.95)
        else:
            # Mix camera-readable front cards & ±65° crossed volume cards for 360° orbit richness
            yaw = rng.choice([rng.uniform(-0.42, 0.42), rng.uniform(-1.32, 1.32)])
            pitch = rng.uniform(0.06, 0.36)
        r_v = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        u_v = Vector((-math.sin(yaw) * math.sin(pitch), math.cos(yaw) * math.sin(pitch), math.cos(pitch)))
        phase = rng.uniform(0.0, math.tau)
        # Distance from trunk scales per-cluster sway (inner core calm, outer sprays lively!)
        rad_dist = math.hypot(p.x, p.y)
        fl = min(1.25, (0.35 + 0.38 * rad_dist + 0.12 * max(0.0, p.z - 2.4)) * flex_scale)
        fol.add_foliage_card(
            p, r_v, u_v, w_sz, w_sz * h_ratio, col_c, dome_n,
            flip_u=(rng.random() > 0.5), bend=0.10,
            uv_rect=ATLAS_2X2[cell_idx],
            card_phase=phase, flex_bot=fl * 0.32, flex_top=fl
        )

    # Layer 1: Inner deep-burgundy core (Cell 2) — gives deep sculptural shadow volume!
    for anc in inner_anchors:
        for k in range(5):
            off = Vector((rng.gauss(0, 0.40), rng.gauss(0, 0.38), rng.gauss(-0.05, 0.28)))
            place_cluster(anc + off, 2, rng.uniform(1.24, 1.56), rng.uniform(0.84, 0.96), 0.90, 0.55, is_top_cap=(k == 0))

    # Layer 2: Mid lush primary & airy side clusters (Cells 0 & 1)
    for anc in mid_anchors:
        for k in range(3):
            off = Vector((rng.gauss(0, 0.38), rng.gauss(0, 0.36), rng.gauss(0.08, 0.28)))
            cell = 0 if (k % 2 == 0) else 1
            place_cluster(anc + off, cell, rng.uniform(1.12, 1.44), rng.uniform(0.88, 1.02), 1.02, 0.88, is_top_cap=(k == 2 and anc.z > 3.8))

    # Layer 3: Outer sunlit vermilion-amber tips (Cell 3 + occasional Cell 1)
    for anc in outer_anchors:
        for k in range(2):
            off = Vector((rng.gauss(0, 0.30), rng.gauss(0, 0.30), rng.gauss(0.14, 0.22)))
            cell = 3 if (k == 0 or rng.random() > 0.30) else 1
            place_cluster(anc + off, cell, rng.uniform(0.92, 1.24), rng.uniform(0.90, 1.04), 1.06, 1.15, is_top_cap=(anc.z > 4.4 and k == 1))

    wood.to_object(col, "WS_Maple_Trunk", mat_bark, smooth=True)
    fol.to_object(col, "WS_Maple_PixelFoliage", mat_leaf, smooth=True)
    add_shadow_proxy(col, [
        (( 0.0, 0.0, 3.9), (1.95, 1.75, 1.45)),
        ((-1.2, -0.2, 3.3), (1.25, 1.15, 0.95)),
        (( 1.2,  0.1, 3.4), (1.25, 1.15, 0.95)),
    ], 3.8, 0.22, mat_shad)
    if export:
        export_tree_glb(col, "maple_tree")
    return col


# =========================================================================
# 2. TALL STATELY MOUNTAIN PINE (huangshan_pine.glb) — Layered 2x2 Pixel Cloud-Pad Pine!
# =========================================================================
def build_pine(export=True):
    reset_scene_clean()
    col = bpy.data.collections.new("WS_Pine")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(7078)

    mat_bark = make_mat("Mat_PineBark", (0.16, 0.13, 0.11))
    mat_leaf = make_mat("Mat_True3D_PineNeedles", (0.20, 0.38, 0.22), use_vcol=True)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    wood = TreeGeo()
    fol = TreeGeo()

    # Tall stately gently sinuous mountain pine trunk (H = 7.8m, plunging -1.55m roots for steep ridges!)
    trunk = smooth_path([
        (Vector(( 0.00,  0.00, -1.55)), 0.34),
        (Vector(( 0.00,  0.00,  0.05)), 0.24),
        (Vector(( 0.06, -0.02,  1.60)), 0.19),
        (Vector((-0.05,  0.03,  3.30)), 0.145),
        (Vector(( 0.04,  0.01,  5.00)), 0.105),
        (Vector((-0.03,  0.00,  6.50)), 0.062),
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

    crown_c = Vector((0.0, 0.0, 5.15))
    sun_d = Vector((0.46, -0.36, 0.81)).normalized()

    def add_pine_pad(cp, r_v, u_v, w_sp, h_sp, cell_idx, ao_bias, flex_s, flip_u):
        col_c, dome_n = crown_ao_color(cp, crown_c, sun_d, rng)
        col_c = (
            min(1.16, col_c[0] * ao_bias),
            min(1.16, col_c[1] * ao_bias),
            min(1.14, col_c[2] * ao_bias),
        )
        rad_d = math.hypot(cp.x, cp.y)
        fl = min(1.05, (0.25 + 0.32 * rad_d + 0.07 * max(0.0, cp.z - 2.4)) * flex_s)
        fol.add_foliage_card(
            cp, r_v, u_v, w_sp, h_sp, col_c, dome_n,
            flip_u=flip_u, bend=0.09,
            uv_rect=ATLAS_2X2[cell_idx],
            card_phase=rng.uniform(0.0, math.tau),
            flex_bot=fl * 0.30, flex_top=fl
        )

    # 8 natural irregular horizontal pine cloud-pad tiers from Z = 2.45m up to spire tip Z = 7.75m!
    tiers = [
        (2.45, 2.28, 5),
        (3.25, 2.38, 6),
        (4.05, 2.18, 6),
        (4.80, 1.92, 5),
        (5.50, 1.60, 5),
        (6.15, 1.28, 5),
        (6.75, 0.94, 4),
        (7.30, 0.58, 3),
    ]
    for ti, (tz, max_r, n_boughs) in enumerate(tiers):
        phase = ti * 0.82 + rng.uniform(-0.18, 0.18)
        for bi in range(n_boughs):
            ang = phase + bi * (math.tau / n_boughs) + rng.uniform(-0.22, 0.22)
            ray = Vector((math.cos(ang), math.sin(ang), 0.0))
            side = Vector((-math.sin(ang), math.cos(ang), 0.0))
            blen = max_r * rng.uniform(0.84, 1.12)
            z_off = tz + rng.uniform(-0.16, 0.16)
            p0 = Vector((0.0, 0.0, z_off))
            p1 = ray * (blen * 0.52) + UP * (z_off - 0.10)
            p2 = ray * blen + UP * (z_off + 0.08)
            wood.add_tube(smooth_path([(p0, 0.052), (p1, 0.032), (p2, 0.014)], 2), sides=5)

            # Inner shadow pad (Cell 2), mid lush pad (Cells 0 & 1), outer sunlit tip (Cells 3 & 0)
            for fi, frac in enumerate((0.36, 0.68, 0.98)):
                cp = p0.lerp(p2, frac) + UP * rng.uniform(-0.06, 0.14) + side * rng.uniform(-0.14, 0.14)
                w_sp = rng.uniform(1.22, 1.58) * (0.72 + 0.28 * (max_r / 2.38))
                h_sp = w_sp * rng.uniform(0.70, 0.80)
                if fi == 0:
                    cell_i, ao_b, fl_s = 2, 0.90, 0.55
                elif fi == 1:
                    cell_i, ao_b, fl_s = (0 if (bi + ti) % 2 == 0 else 1), 1.00, 0.85
                else:
                    cell_i, ao_b, fl_s = (3 if rng.random() > 0.30 else 0), 1.06, 1.10

                yaw_f = rng.uniform(-0.34, 0.34) if abs(ray.x) > 0.35 else (ang + math.pi * 0.5)
                r_v = Vector((math.cos(yaw_f), math.sin(yaw_f), 0.0))
                u_v = Vector((-math.sin(yaw_f) * 0.26, math.cos(yaw_f) * 0.26, 0.965))
                add_pine_pad(cp, r_v, u_v, w_sp, h_sp, cell_i, ao_b, fl_s, flip_u=(ray.x < 0))

                # Secondary horizontal-tilted cloud pad for plush 360° aerial flying-sword volume!
                if frac > 0.50:
                    r_v2 = (ray * 0.35 + side * 0.94).normalized()
                    u_v2 = (UP * 0.64 - ray * 0.77).normalized()
                    c2 = 0 if fi == 1 else 3
                    add_pine_pad(cp + UP * 0.12, r_v2, u_v2, w_sp * 0.92, h_sp * 0.96, c2, ao_b * 1.02, fl_s, flip_u=(rng.random() > 0.5))

    # Picturesque cloud-pad crown apex (Cells 0 & 3)
    for k in range(5):
        a = k * (math.tau / 5.0) + 0.3
        cp = Vector((math.cos(a) * 0.16, math.sin(a) * 0.16, 7.62 + (k % 2) * 0.14))
        add_pine_pad(cp, Vector((math.cos(a), math.sin(a), 0)), (UP * 0.88 + Vector((-math.sin(a), math.cos(a), 0)) * 0.47).normalized(),
                     1.15, 0.84, 3 if k < 3 else 0, 1.08, 1.05, flip_u=(k % 2 == 0))

    wood.to_object(col, "WS_Pine_Trunk", mat_bark, smooth=True)
    fol.to_object(col, "WS_Pine_PixelNeedles", mat_leaf, smooth=True)
    add_shadow_proxy(col, [
        ((0.0, 0.0, 3.6), (1.95, 1.85, 1.40)),
        ((0.0, 0.0, 5.4), (1.45, 1.40, 1.35)),
        ((0.0, 0.0, 6.9), (0.85, 0.85, 1.05)),
    ], 6.4, 0.20, mat_shad)
    if export:
        export_tree_glb(col, "huangshan_pine")
    return col


# =========================================================================
# 3. GRACEFUL LAKESIDE WEEPING WILLOW (willow.glb) — Lush Crown Cap + Cascading Independent Fronds!
# =========================================================================
def build_willow(export=True):
    reset_scene_clean()
    col = bpy.data.collections.new("WS_Willow")
    bpy.context.scene.collection.children.link(col)
    rng = random.Random(2028)

    mat_bark = make_mat("Mat_WillowBark", (0.22, 0.18, 0.14))
    mat_leaf = make_mat("Mat_True3D_WillowLeaves", (0.34, 0.50, 0.24), use_vcol=True)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    wood = TreeGeo()
    fol = TreeGeo()

    # Graceful gently leaning riverside willow trunk (-1.35m root skirt)
    trunk = smooth_path([
        (Vector(( 0.00,  0.00, -1.35)), 0.36),
        (Vector(( 0.00,  0.00,  0.05)), 0.27),
        (Vector((-0.09,  0.02,  1.25)), 0.22),
        (Vector((-0.04, -0.02,  2.45)), 0.18),
        (Vector(( 0.05,  0.00,  3.55)), 0.12),
        (Vector(( 0.00,  0.02,  4.45)), 0.06),
    ], 3)
    wood.add_tube(trunk, sides=10)

    crown_c = Vector((0.0, 0.0, 4.15))
    sun_d = Vector((0.46, -0.36, 0.81)).normalized()

    # 7 gracefully arching umbrella branches
    inner_hooks = []
    outer_hooks = []
    cap_anchors = [Vector((0.0, 0.0, 5.25)), Vector((-0.65, -0.25, 5.05)), Vector((0.70, -0.20, 5.08))]
    for k in range(7):
        ang = k * (math.tau / 7.0) + 0.25
        ray = Vector((math.cos(ang), math.sin(ang), 0.0))
        b0 = Vector((0.0, 0.0, 2.75 + (k % 2) * 0.42))
        b1 = ray * 1.15 + UP * (4.15 + (k % 2) * 0.28)
        b2 = ray * 2.12 + UP * (4.58 + rng.uniform(-0.18, 0.22))
        b3 = ray * 2.52 + UP * (3.98 + rng.uniform(-0.18, 0.18))
        wood.add_tube(smooth_path([(b0, 0.11), (b1, 0.075), (b2, 0.042), (b3, 0.020)], 3), sides=7)
        cap_anchors.append(b1.lerp(b2, 0.55) + UP * 0.42)
        cap_anchors.append(b2 + UP * 0.28)
        inner_hooks.append((b1.lerp(b2, 0.45), ang, 0.96))
        outer_hooks.append((b2, ang, 1.12))
        outer_hooks.append((b3, ang, 1.04))

    # Layer 1: Lush rounded upper-crown willow umbrella cap (Cell 0) — lush from ground AND aerial top-down!
    for idx, anc in enumerate(cap_anchors):
        for k in range(3):
            p = anc + Vector((rng.gauss(0, 0.44), rng.gauss(0, 0.44), rng.gauss(0.05, 0.24)))
            col_c, dome_n = crown_ao_color(p, crown_c, sun_d, rng)
            yaw = rng.uniform(-math.pi, math.pi) if k == 2 else rng.choice([rng.uniform(-0.45, 0.45), rng.uniform(-1.35, 1.35)])
            pitch = rng.uniform(0.55, 0.95) if k == 2 else rng.uniform(0.10, 0.38)
            r_v = Vector((math.cos(yaw), math.sin(yaw), 0.0))
            u_v = Vector((-math.sin(yaw) * math.sin(pitch), math.cos(yaw) * math.sin(pitch), math.cos(pitch)))
            sz = rng.uniform(1.28, 1.62)
            fol.add_foliage_card(
                p, r_v, u_v, sz, sz * rng.uniform(0.88, 1.02), col_c, dome_n,
                flip_u=(rng.random() > 0.5), bend=0.10,
                uv_rect=ATLAS_2X2[0],
                card_phase=rng.uniform(0.0, math.tau),
                flex_bot=0.45, flex_top=0.22
            )

    # Helper for hanging willow curtains: top edge anchored tightly to branch (flex_top low), bottom tips flutter freely!
    def place_curtain(hook, ang, sc_m, cell_idx, ao_bias, sway_m):
        off = Vector((rng.gauss(0, 0.34), rng.gauss(0, 0.34), rng.uniform(-0.22, 0.22)))
        top_p = hook + off
        # Keep card aspect near 1 : 1.25 matching 64x80 pixel cells so willow pixels stay crisp & square!
        w_f = rng.uniform(1.24, 1.62) * sc_m
        h_f = w_f * rng.uniform(1.18, 1.34)
        center_p = top_p - UP * (h_f * 0.42)
        if center_p.z - h_f * 0.5 < 0.72:
            h_f = max(1.18, top_p.z - 0.72)
            center_p = top_p - UP * (h_f * 0.46)
        col_c, dome_n = crown_ao_color(top_p, crown_c, sun_d, rng)
        col_c = (min(1.16, col_c[0] * ao_bias), min(1.16, col_c[1] * ao_bias), min(1.12, col_c[2] * ao_bias))
        yaw = rng.choice([rng.uniform(-0.42, 0.42), ang + math.pi * 0.5 + rng.uniform(-0.32, 0.32)])
        r_v = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        fol.add_foliage_card(
            center_p, r_v, UP, w_f, h_f, col_c, dome_n,
            flip_u=(rng.random() > 0.5), bend=0.07,
            uv_rect=ATLAS_2X2[cell_idx],
            card_phase=rng.uniform(0.0, math.tau),
            flex_bot=1.18 * sway_m, flex_top=0.14 * sway_m
        )

    # Layer 2: Deep shaded inner willow curtains (Cell 2)
    for hook, ang, sc_m in inner_hooks:
        for _ in range(5):
            place_curtain(hook, ang, sc_m, 2, 0.90, 0.72)

    # Layer 3: Sunlit cascading outer curtains & delicate airy trailing wisps (Cells 1 & 3)
    for hook, ang, sc_m in outer_hooks:
        for k in range(4):
            cell_i = 1 if k < 2 else 3
            ao_b = 1.03 if cell_i == 1 else 1.08
            place_curtain(hook, ang, sc_m * (0.94 if cell_i == 3 else 1.04), cell_i, ao_b, 1.08 if cell_i == 3 else 0.95)

    wood.to_object(col, "WS_Willow_Trunk", mat_bark, smooth=True)
    fol.to_object(col, "WS_Willow_PixelCurtains", mat_leaf, smooth=True)
    add_shadow_proxy(col, [
        ((0.0, 0.0, 4.1), (2.25, 2.15, 1.65)),
        ((0.0, 0.0, 2.8), (1.95, 1.85, 1.15)),
    ], 3.8, 0.22, mat_shad)
    if export:
        export_tree_glb(col, "willow")
    return col


# =========================================================================
# 4. Century camphor. Individual folded leaves grow on forked twigs.
# Export just this tree with -- --camphor-only.
# =========================================================================
def build_camphor(export=True):
    import bmesh
    import sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from qinglan_camphor import grow_camphor, grow_roots, joint, REVIEW
    reset_scene_clean()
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
    mat_shad    = make_mat("Mat_ShadowProxy",          (0.20, 0.20, 0.20))

    wood = TreeGeo()
    roots = TreeGeo()

    def add_fluted_tube(geo, pts, sides=12, flute_amp=0.07, phase=0.0, closed_loop=False):
        start = len(geo.verts)
        dist = 0.0
        n_pts = len(pts)
        for i, (pt, rad) in enumerate(pts):
            prev = pts[(i - 1) % n_pts][0] if closed_loop else pts[max(0, i - 1)][0]
            nxt  = pts[(i + 1) % n_pts][0] if closed_loop else pts[min(n_pts - 1, i + 1)][0]
            tang = (nxt - prev).normalized()
            if i == 0 or closed_loop:
                ax = UP if (closed_loop or abs(tang.z) < 0.85) else Vector((0.0, 1.0, 0.0))
                side = ax.cross(tang).normalized()
            else:
                # Transport the flutes as the limb turns, including vertical bends.
                side = (side - tang * tang.dot(side)).normalized()
            orth = tang.cross(side).normalized()
            if i > 0:
                dist += (pt - pts[i - 1][0]).length
            for j in range(sides):
                ang = math.tau * j / sides
                flute = 1.0 + flute_amp * math.sin(ang * 5.0 + dist * 1.15 + phase)
                geo.verts.append(pt + rad * flute * (math.cos(ang) * side + math.sin(ang) * orth))
                geo.uvs.append((j / float(sides), dist * 0.72))
                if geo is wood or geo is roots:
                    geo.uv2s.append((rad, 1.0 - (flute - .85) / .30))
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
        (Vector((-0.03,  0.02,  2.15)), 0.46),
        (joint(683, 536,  .04), .42),
        (joint(638, 443,  .03), .31),
        (joint(625, 343,  .00), .225),
        (joint(642, 278, -.16), .172),
        (joint(661, 227, -.26), .138),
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

    lantern_hooks = [Vector((-1.59, -.14, 2.72)), Vector((1.63, -.11, 2.84))]
    shadows = grow_camphor(col, wood, mat_leaf, trunk_pts, lantern_hooks, add_fluted_tube, smooth_path)
    # 石台上的盘根在现有场景中单独实例化，两份模型使用相同的木纹坐标。
    root_col = bpy.data.collections.new("QinglanRoots")
    bpy.context.scene.collection.children.link(root_col)
    grow_roots(roots, add_fluted_tube, smooth_path)
    for obj in (wood.to_object(col, "WS_Camphor_TrunkAndBoughs", mat_bark),
                roots.to_object(root_col, "CamphorButtresses", mat_bark)):
        uv = obj.data.uv_layers.active.data
        for face in obj.data.polygons:
            if len(face.vertices) == 4 and any(uv[i].uv.x >= .75 for i in face.loop_indices):
                for i in face.loop_indices:
                    if uv[i].uv.x == 0.0:
                        uv[i].uv.x = 1.0
    # Preserve the random sequence used for the existing stone lip and wishing ribbons.
    for _ in range(13 * 4):
        rng.random()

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

    # Legacy 2D cardboard root grass cards (Camphor_RootMossTufts) permanently removed!
    # Clean mossy stone root mound + optional true-3D volumetric shrubs handle curb greenery.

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

    add_shadow_proxy(col, shadows, 4.2, .45, mat_shad)

    if export:
        REVIEW.mkdir(parents=True, exist_ok=True)
        bpy.data.objects["CanopyShadowProxy"].hide_set(True)
        save_version = bpy.context.preferences.filepaths.save_version
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(REVIEW / "qinglan_camphor.blend"), copy=True)
        bpy.context.preferences.filepaths.save_version = save_version
        bpy.data.objects["CanopyShadowProxy"].hide_set(False)
        export_tree_glb(root_col, "qinglan_buttress_roots")
        export_tree_glb(col, "camphor_tree")
    return col


import sys
if __name__ == "__main__":
    if "--camphor-only" in sys.argv:
        build_camphor()
    elif "--maple-only" in sys.argv:
        build_maple()
    elif "--pine-only" in sys.argv:
        build_pine()
    elif "--willow-only" in sys.argv:
        build_willow()
    else:
        build_maple()
        build_pine()
        build_willow()
        build_camphor()
