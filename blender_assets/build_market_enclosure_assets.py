"""Phase 1 Market Rear-Enclosure Single Assets built for 「像素山水」 (HD-2D Pixel Style) + 「原版写实」 dual-style compatibility:
  1. market_courtyard_wall  — 灰泥石基青瓦矮院墙 (3.60m x 0.45m x 2.08m)
  2. market_woodshed        — 客栈檐下柴棚       (2.46m x 1.34m x 2.44m)
  3. market_cottage         — 后排青瓦矮民居     (5.20m x 3.60m x 4.08m)

Key pixel-art craft guarantees:
  - Barrel-and-pan roof slopes carry exact 1:1 per-tile UVs matching assets/textures/pixel/inn_pan_tiles.png
    (via Mat_PixelTileRoof -> inn_pan_tiles.gdshader use_mesh_uv=true), while ridge/verge blocks carry
    sentinel UV (-1, -1) for clean crisp slate edge shading with zero texture stretching.
  - Courtyard wall potted shrub carries true canopy AO vertex colors (`Col`) on Mat_True3D_Grass so
    pixel_canopy.gdshader renders authentic 3-tone pixel foliage clusters.
  - Default run exports review GLBs to blender_assets/market_review/ (and renders pixel-textured previews).
  - After user approval: pass `-- --game-export` to export zero-embedded-texture GLBs to assets/models/.
"""
from pathlib import Path
from math import sin, cos, pi, radians
from random import Random
from collections import defaultdict
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import v2_architecture as arch
import build_mortal_market_from_triview as M
from build_market_stalls import material, vessel

EXPORT = "--game-export" in sys.argv
SKIP_BLENDER_RENDER = "--no-render" in sys.argv
OUT_REVIEW = HERE / "market_review"
OUT_REVIEW.mkdir(exist_ok=True)
OUT_MODELS = M.MODELS_DIR
PIXEL_DIR = HERE.parent / "assets" / "textures" / "pixel"

ALLOWED_GODOT_MATS = {
    "Mat_DarkCedar", "Mat_InnJoinery", "Mat_InnLime", "Mat_CarvedStone", "Mat_StepGranite",
    "Mat_PixelTileRoof", "Mat_RoofRidge", "Mat_InnWindow", "Mat_Stall_JarClay",
    "Mat_PlanterLeaf", "Mat_Stall_DarkClay", "Mat_Stall_Iron", "Mat_CamphorBark", "Mat_True3D_Grass", "Mat_ParapetShrub",
}


def _pixel_preview_mat(name: str, tex_file: str, tint=(1.0, 1.0, 1.0), rough=0.88, scale=1.0):
    """Nearest-neighbor pixel-art Blender material (stripped on --game-export; zero embedded textures in Godot)."""
    if EXPORT or SKIP_BLENDER_RENDER:
        return material(name, tint)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bs = nt.nodes.get("Principled BSDF")
    bs.inputs["Roughness"].default_value = rough
    tex_path = PIXEL_DIR / tex_file
    if tex_path.exists():
        img = bpy.data.images.load(str(tex_path), check_existing=True)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.interpolation = "Closest"
        if abs(scale - 1.0) > 1e-4:
            tc = nt.nodes.new("ShaderNodeTexCoord")
            mp = nt.nodes.new("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = (scale, scale, scale)
            nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
            nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs["B"].default_value = (*tint, 1.0)
        nt.links.new(tex.outputs["Color"], mix.inputs["A"])
        nt.links.new(mix.outputs["Result"], bs.inputs["Base Color"])
    else:
        bs.inputs["Base Color"].default_value = (*tint, 1.0)
    return mat


class AssetBuilder:
    """Clean batched geometry builder preserving explicit pixel UVs & canopy AO vertex colors."""

    def __init__(self, name: str, seed: int = 1213):
        arch.clear_export_scene()
        self.name = name
        self.rng = Random(seed)
        # Key: (mat, bevel, has_explicit_uv, has_vcol) -> (verts, faces, uvs_or_none, vcols_or_none)
        self.parts = defaultdict(lambda: ([], [], [], []))
        self._init_materials()

    def _init_materials(self):
        self.wood = _pixel_preview_mat("Mat_DarkCedar", "aged_fir.png", (0.78, 0.77, 0.79), 0.88, 1.0)
        self.trim = _pixel_preview_mat("Mat_InnJoinery", "aged_fir.png", (0.91, 0.84, 0.77), 0.86, 1.2)
        self.plaster = _pixel_preview_mat("Mat_InnLime", "lime_plaster.png", (0.86, 0.81, 0.75), 0.92, 0.8)
        self.stone = _pixel_preview_mat("Mat_CarvedStone", "stone_masonry_wall.png", (0.86, 0.86, 0.86), 0.92, 0.8)
        self.step_granite = _pixel_preview_mat("Mat_StepGranite", "step_granite_pixel.png", (1.0, 1.0, 1.0), 0.90, 1.0)
        self.shrub_sprig = material("Mat_ParapetShrub", (0.36, 0.56, 0.22))
        self.tile = _pixel_preview_mat("Mat_PixelTileRoof", "inn_pan_tiles.png", (1.0, 1.0, 1.0), 0.86, 1.0)
        self.bark = _pixel_preview_mat("Mat_CamphorBark", "bark.png", (0.88, 0.85, 0.77), 0.92, 0.9)
        self.iron = material("Mat_Stall_Iron", (0.08, 0.075, 0.072))
        self.jar_clay = _pixel_preview_mat("Mat_Stall_JarClay", "wash.png", (0.80, 0.45, 0.25), 0.65, 1.2)
        self.dark_clay = _pixel_preview_mat("Mat_Stall_DarkClay", "wash.png", (0.51, 0.26, 0.20), 0.60, 1.2)
        self.shrub = material("Mat_True3D_Grass", (0.38, 0.56, 0.24))
        # Wire Col vertex color attribute into BSDF so Blender 5.2 glTF exporter ALWAYS exports COLOR_0!
        self.shrub.use_nodes = True
        _vc = self.shrub.node_tree.nodes.new("ShaderNodeVertexColor")
        _vc.layer_name = "Col"
        _bs = self.shrub.node_tree.nodes.get("Principled BSDF")
        if _bs:
            self.shrub.node_tree.links.new(_vc.outputs["Color"], _bs.inputs["Base Color"])
        self.paper = M.emit_mat("Mat_InnWindow", (1.0, 0.54, 0.17), 0.72)

    def solid(self, mat, verts, faces, bevel=0.0, uvs=None, vcols=None, recalc=True):
        has_uv = uvs is not None
        has_vc = vcols is not None
        v, f, uv_list, vc_list = self.parts[(mat, bevel, has_uv, has_vc, recalc)]
        start = len(v)
        v.extend(verts)
        f.extend(tuple(start + idx for idx in face) for face in faces)
        if has_uv:
            uv_list.extend(uvs)
        if has_vc:
            vc_list.extend(vcols)

    def quad_uv(self, mat, p0, p1, p2, p3, u, flip_u=False):
        u0, vb, u1, vt = u
        if flip_u:
            u0, u1 = u1, u0
        self.solid(mat, [p0, p1, p2, p3], [(0, 1, 2, 3)], 0.0, uvs=[(u0, vb), (u1, vb), (u1, vt), (u0, vt)], recalc=False)

    def add_granite_step(self, x, y, z_bot, width, depth, height, slabs=2):
        uv_tread = (0.01, 0.508, 0.99, 0.992)
        uv_riser = (0.01, 0.008, 0.99, 0.492)
        sw = width / slabs
        for k in range(slabs):
            cx = x - width * 0.5 + (k + 0.5) * sw
            hx, hy, hz = (sw - 0.014) * 0.5, depth * 0.5, height * 0.5
            zc = z_bot + hz
            P = lambda ix, iy, iz: (cx + ix * hx, y + iy * hy, zc + iz * hz)
            self.quad_uv(self.step_granite, P(-1,-1,-1), P( 1,-1,-1), P( 1,-1, 1), P(-1,-1, 1), uv_riser)
            self.quad_uv(self.step_granite, P( 1, 1,-1), P(-1, 1,-1), P(-1, 1, 1), P( 1, 1, 1), uv_riser)
            self.quad_uv(self.step_granite, P( 1,-1,-1), P( 1, 1,-1), P( 1, 1, 1), P( 1,-1, 1), uv_riser)
            self.quad_uv(self.step_granite, P(-1, 1,-1), P(-1,-1,-1), P(-1,-1, 1), P(-1, 1, 1), uv_riser)
            self.quad_uv(self.step_granite, P(-1,-1, 1), P( 1,-1, 1), P( 1, 1, 1), P(-1, 1, 1), uv_tread)
            self.quad_uv(self.step_granite, P(-1, 1,-1), P( 1, 1,-1), P( 1,-1,-1), P(-1,-1,-1), uv_tread)

    def add_shrub_card(self, cx, cy, z_base, width, height, yaw_deg=0.0, tilt_deg=8.0, flip_u=False):
        hw = width * 0.5
        R = Matrix.Rotation(radians(yaw_deg), 3, "Z") @ Matrix.Rotation(radians(tilt_deg), 3, "X")
        O = Vector((cx, cy, z_base))
        p0 = tuple(O + R @ Vector((-hw, 0.0, 0.0)))
        p1 = tuple(O + R @ Vector(( hw, 0.0, 0.0)))
        p2 = tuple(O + R @ Vector(( hw, 0.0, height)))
        p3 = tuple(O + R @ Vector((-hw, 0.0, height)))
        self.quad_uv(self.shrub_sprig, p0, p1, p2, p3, (0.01, 0.11, 0.99, 0.99), flip_u=flip_u)

    def box(self, mat, x, y, z, w, d, h, b=0.012, uv_const=None):
        pts = [
            (x + i * w * 0.5, y + j * d * 0.5, z + k * h * 0.5)
            for k in (-1, 1)
            for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ]
        uvs = [uv_const] * 8 if uv_const is not None else None
        self.solid(
            mat, pts,
            [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)],
            b, uvs=uvs,
        )

    def loft(self, mat, rings, bevel=0.0, ring_uvs=None):
        n = len(rings[0])
        last = n * (len(rings) - 1)
        faces = [tuple(reversed(range(n))), tuple(range(last, last + n))]
        for j in range(len(rings) - 1):
            for i in range(n):
                a = j * n + i
                b = j * n + (i + 1) % n
                faces.append((a, b, b + n, a + n))
        verts = [p for row in rings for p in row]
        uvs = [u for row in ring_uvs for u in row] if ring_uvs is not None else None
        self.solid(mat, verts, faces, bevel, uvs=uvs)

    def cylinder_y(self, bark_mat, end_mat, x, y0, y1, z, rx, rz, segs=12, rot=0.0):
        r0, r1 = [], []
        for k in range(segs):
            ang = rot + (2.0 * pi * k) / segs
            wob = 1.0 + 0.045 * sin(ang * 3.0 + rot * 2.0)
            px = x + cos(ang) * rx * wob
            pz = z + sin(ang) * rz * wob
            r0.append((px, y0, pz))
            r1.append((px, y1, pz))
        barrel_faces = [(k, (k + 1) % segs, segs + (k + 1) % segs, segs + k) for k in range(segs)]
        self.solid(bark_mat, r0 + r1, barrel_faces, 0.0)
        cap_f = [(x, y0 - 0.004, z)] + [(x + (p[0] - x) * 0.96, y0 - 0.002, z + (p[2] - z) * 0.96) for p in r0]
        cap_b = [(x, y1 + 0.004, z)] + [(x + (p[0] - x) * 0.96, y1 + 0.002, z + (p[2] - z) * 0.96) for p in r1]
        ff = [(0, 1 + (k + 1) % segs, 1 + k) for k in range(segs)]
        fb = [(0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
        self.solid(end_mat, cap_f, ff, 0.0)
        self.solid(end_mat, cap_b, fb, 0.0)

    def cylinder_z(self, bark_mat, top_mat, x, y, z0, z1, r_bot, r_top, segs=14):
        r0, r1 = [], []
        for k in range(segs):
            ang = (2.0 * pi * k) / segs
            flute = 1.0 + 0.06 * sin(ang * 5.0)
            r0.append((x + cos(ang) * r_bot * flute, y + sin(ang) * r_bot * flute, z0))
            r1.append((x + cos(ang) * r_top * (0.98 + 0.02 * sin(ang * 3.0)), y + sin(ang) * r_top, z1))
        faces = [(k, (k + 1) % segs, segs + (k + 1) % segs, segs + k) for k in range(segs)]
        self.solid(bark_mat, r0 + r1, faces, 0.0)
        top_v = [(x, y, z1 + 0.004)] + [(x + (p[0] - x) * 0.97, y + (p[1] - y) * 0.97, z1 + 0.002) for p in r1]
        top_f = [(0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
        self.solid(top_mat, top_v, top_f, 0.0)
        bot_v = [(x, y, z0)] + r0
        bot_f = [(0, 1 + (k + 1) % segs, 1 + k) for k in range(segs)]
        self.solid(bark_mat, bot_v, bot_f, 0.0)

    def add_leaf(self, mat, origin: Vector, yaw: float, pitch: float, roll: float, length: float, width: float, ao_g: float):
        """3D ovate leaf with canopy AO vertex color for pixel_canopy.gdshader (color_weight=(0,7,0), lift=0.13)."""
        local_pts = [
            Vector((0.0, 0.0, 0.0)),
            Vector((-width * 0.5, length * 0.42, 0.012)),
            Vector((0.0, length * 0.48, -0.006)),
            Vector((width * 0.5, length * 0.42, 0.012)),
            Vector((0.0, length, -0.010)),
        ]
        rot = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Y")
        top_pts = [tuple(origin + rot @ p) for p in local_pts]
        bot_pts = [tuple(origin + rot @ (p - Vector((0, 0, 0.008)))) for p in local_pts]
        # Slight tip brighten for authentic clustered pixel shading
        base_vc = (ao_g * 0.55, ao_g, ao_g * 0.30, 1.0)
        tip_vc = (min(1.0, ao_g * 0.72), min(1.0, ao_g + 0.025), ao_g * 0.36, 1.0)
        vcols = [base_vc, base_vc, base_vc, base_vc, tip_vc] * 2
        faces = [
            (0, 2, 1), (0, 3, 2), (1, 2, 4), (2, 3, 4),
            (5, 6, 7), (5, 7, 8), (6, 9, 7), (7, 9, 8),
        ]
        for a,b in [(0,1),(1,4),(4,3),(3,0)]:
            faces.append((a,b,b+5,a+5))
        self.solid(mat, top_pts + bot_pts, faces, 0.0, vcols=vcols)

    def add_barrel_slope(self, x_half, y_origin, side, depth, rows, cols, z_fn, tile_scale=1.0):
        """Build 3D barrel-and-pan tiles with exact 1:1 inn_pan_tiles.png UVs + dark cedar soffit & verge."""
        for k in range(4):
            x0 = -x_half + (2.0 * x_half) * (k / 4.0)
            x1 = -x_half + (2.0 * x_half) * ((k + 1) / 4.0)
            def sec(xv):
                top = [(xv, y_origin + side * (i / rows) * depth, z_fn(xv, i / rows) - 0.055 * tile_scale) for i in range(rows + 1)]
                bot = [(xv, y_origin + side * (i / rows) * depth, z_fn(xv, i / rows) - 0.135 * tile_scale) for i in reversed(range(rows + 1))]
                return top + bot
            self.loft(self.wood, [sec(x0), sec(x1)])

        pitch = (2.0 * x_half) / cols
        profile = [
            (-0.51, -0.050), (0.51, -0.050), (0.51, 0.014), (0.35, 0.006),
            (0.23, 0.068), (0.0, 0.092), (-0.23, 0.068), (-0.35, 0.006), (-0.51, 0.014),
        ]
        for i in range(cols):
            xv = -x_half + pitch * (i + 0.5)
            for j in range(rows):
                rings = []
                ruvs = []
                for step_idx, (t, lift) in enumerate([(j / rows, 0.0), ((j + 1) / rows + 0.006, 0.024 * tile_scale)]):
                    ring = []
                    uv_row = []
                    down_val = (j + step_idx) - 0.11
                    # glTF flips V on export: v_godot = 1.0 - v_blender -> align 1:1 with inn_pan_tiles.gdshader!
                    v_bl = 1.0 - down_val * 0.25
                    for dx, dz in profile:
                        ring.append((xv + dx * pitch, y_origin + side * depth * t, z_fn(xv, t) + dz * tile_scale + lift))
                        across_val = (i + (dx + 0.5)) - 0.17
                        u_bl = across_val * 0.25
                        uv_row.append((u_bl, v_bl))
                    rings.append(ring)
                    ruvs.append(uv_row)
                self.loft(self.tile, rings, ring_uvs=ruvs)
            if i % 2 == 0:
                self.box(
                    self.trim,
                    xv,
                    y_origin + side * (depth - 0.13),
                    z_fn(xv, 1.0) - 0.125 * tile_scale,
                    0.078, 0.30, 0.095, 0.006,
                )

        # Crisp verge coping tiles tagged with sentinel UV (-1, -1) -> clean slate edge in inn_pan_tiles.gdshader
        for xv in (-x_half, x_half):
            rings = [
                [
                    (xv + dx, y_origin + side * (i / rows) * depth, z_fn(xv, i / rows) + h)
                    for dx, h in [(-0.072, -0.095), (0.072, -0.095), (0.072, 0.095), (-0.072, 0.095)]
                ]
                for i in range(rows + 1)
            ]
            ruvs = [[(-1.0, -1.0)] * 4 for _ in range(rows + 1)]
            self.loft(self.tile, rings, ring_uvs=ruvs)

    def add_stone_courses(self, x0, x1, y_face, y_dir, z_base, row_h, n_rows, n_blocks, depth=0.14):
        span = x1 - x0
        bw = span / n_blocks
        for r in range(n_rows):
            zc = z_base + (r + 0.5) * row_h
            offset = 0.42 * bw if (r % 2 == 1) else 0.0
            cur = x0
            while cur < x1 - 0.02:
                if cur == x0 and offset > 0.01:
                    nxt = min(x1, cur + offset)
                else:
                    nxt = min(x1, cur + bw * self.rng.uniform(0.92, 1.08))
                if x1 - nxt < bw * 0.42:
                    nxt = x1
                w = (nxt - cur) - 0.014
                if w > 0.05:
                    self.box(
                        self.stone,
                        0.5 * (cur + nxt),
                        y_face + y_dir * (depth * 0.5 - 0.03),
                        zc,
                        w, depth, row_h - 0.014, 0.014,
                    )
                cur = nxt

    def add_window(self, x, y, z, side, w=1.42, h=1.06, cols=9, rows=7):
        self.box(self.paper, x, y, z, w, 0.045, h, 0.0)
        for k in range(cols):
            gx = x - w * 0.5 + (k + 0.5) * (w / cols)
            self.box(self.trim, gx, y + side * 0.044, z, 0.028, 0.048, h + 0.02, 0.0)
        for k in range(rows):
            gz = z - h * 0.5 + (k + 0.5) * (h / rows)
            self.box(self.trim, x, y + side * 0.042, gz, w + 0.02, 0.046, 0.028, 0.0)
        for s in (-1, 1):
            self.box(self.wood, x + s * (w * 0.5 + 0.058), y + side * 0.048, z, 0.115, 0.16, h + 0.20, 0.010)
        self.box(self.wood, x, y + side * 0.056, z + h * 0.5 + 0.062, w + 0.30, 0.19, 0.115, 0.010)
        self.box(self.wood, x, y + side * 0.068, z - h * 0.5 - 0.062, w + 0.34, 0.22, 0.115, 0.010)

    def finalize_and_export(self, max_tris: int, target: Vector, cam_specs):
        for (mat, bev, has_uv, has_vc, recalc), (v, f, uv_list, vc_list) in self.parts.items():
            mesh = bpy.data.meshes.new(mat.name)
            mesh.from_pydata(v, [], f)
            mesh.update()
            ob = bpy.data.objects.new(mat.name, mesh)
            bpy.context.collection.objects.link(ob)
            ob.data.materials.append(mat)

            if recalc:
                bm = bmesh.new()
                bm.from_mesh(ob.data)
                bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
                bm.to_mesh(ob.data)
                bm.free()

            uv_layer = ob.data.uv_layers.new(name="UVMap")
            if has_uv:
                for face in ob.data.polygons:
                    for li in face.loop_indices:
                        vi = ob.data.loops[li].vertex_index
                        uv_layer.data[li].uv = uv_list[vi]
            else:
                for face in ob.data.polygons:
                    a = max(range(3), key=lambda idx: abs(face.normal[idx]))
                    for li in face.loop_indices:
                        co = ob.data.vertices[ob.data.loops[li].vertex_index].co
                        uv_layer.data[li].uv = tuple(co[k] * 0.39 for k in range(3) if k != a)

            if has_vc:
                ca = ob.data.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
                for face in ob.data.polygons:
                    for li in face.loop_indices:
                        vi = ob.data.loops[li].vertex_index
                        ca.data[li].color = vc_list[vi]

            if bev > 0.0:
                bevel = ob.modifiers.new("WornArris", "BEVEL")
                bevel.width = bev
                bevel.segments = 1
                ob.modifiers.new("Normals", "WEIGHTED_NORMAL")

        # Apply modifiers cleanly and consolidate by material (preserving explicit UVMap & Col!)
        by_mat = defaultdict(list)
        for ob in list(bpy.context.scene.objects):
            if ob.type != "MESH":
                continue
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            for mod in list(ob.modifiers):
                bpy.ops.object.modifier_apply(modifier=mod.name)
            mname = ob.data.materials[0].name if ob.data.materials else "Default"
            by_mat[mname].append(ob)

        objects = []
        for mname, group in by_mat.items():
            # Ensure every object in a join group shares UVMap name
            for g in group:
                if not g.data.uv_layers:
                    g.data.uv_layers.new(name="UVMap")
                else:
                    g.data.uv_layers[0].name = "UVMap"
            bpy.ops.object.select_all(action="DESELECT")
            for g in group:
                g.select_set(True)
            bpy.context.view_layer.objects.active = group[0]
            if len(group) > 1:
                bpy.ops.object.join()
            joined = bpy.context.view_layer.objects.active
            short = "ParapetShrub" if mname == "Mat_PlanterLeaf" else mname.replace("Mat_", "")
            joined.name = f"{self.name}_{short}"
            objects.append(joined)

        tris = sum(len(p.vertices) - 2 for ob in objects for p in ob.data.polygons)
        mats_used = sorted({m.name for ob in objects for m in ob.data.materials if m})
        unknown = [m for m in mats_used if m not in ALLOWED_GODOT_MATS]
        assert not unknown, f"{self.name} has unmapped Godot materials: {unknown}"
        assert tris <= max_tris, f"{self.name} tris={tris} > {max_tris}"
        print(f"[BUILD] {self.name}: meshes={len(objects)} tris={tris} mats={mats_used}")

        out_glb = (OUT_MODELS if EXPORT else OUT_REVIEW) / f"{self.name}.glb"
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(
            filepath=str(out_glb),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_normals=True,
            export_attributes=True,
            export_vertex_color="ACTIVE",
            export_image_format="NONE" if EXPORT else "AUTO",
        )

        if not EXPORT and not SKIP_BLENDER_RENDER:
            scene = bpy.context.scene
            scene.render.engine = "BLENDER_EEVEE"
            scene.render.resolution_x, scene.render.resolution_y = 1440, 1080
            scene.render.resolution_percentage = 100
            scene.view_settings.exposure = 0.45
            scene.world = bpy.data.worlds.new("Sky")
            scene.world.color = (0.76, 0.80, 0.86)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, -2.002))
            floor_ob = bpy.context.object
            floor_ob.scale = (400.0, 400.0, 4.0)
            floor_ob.data.materials.append(material("StudioFloor", (0.64, 0.63, 0.56)))
            for loc, watts, size, color in [
                ((-5.0, -7.5, 11.0), 2100, 5.5, (1.0, 0.89, 0.68)),
                ((7.0, -3.5, 6.5), 900, 4.5, (0.55, 0.74, 0.96)),
            ]:
                bpy.ops.object.light_add(type="AREA", location=loc)
                light = bpy.context.object
                light.data.energy, light.data.size, light.data.color = watts, size, color
                light.rotation_euler = (target - light.location).to_track_quat("-Z", "Y").to_euler()
            bpy.ops.object.camera_add()
            cam = scene.camera = bpy.context.object
            cam.data.type = "ORTHO"
            for label, loc, scale in cam_specs:
                cam.location = loc
                cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
                cam.data.ortho_scale = scale
                scene.render.filepath = str(OUT_REVIEW / f"{self.name}_{label}.png")
                bpy.ops.render.render(write_still=True)


def build_courtyard_wall():
    b = AssetBuilder("market_courtyard_wall", seed=20261)

    b.box(b.stone, 0.0, 0.0, -0.08, 3.56, 0.38, 1.04, 0.008)
    b.add_stone_courses(-1.54, 1.54, -0.19, -1, 0.0, 0.22, 2, 7, depth=0.10)
    b.add_stone_courses(-1.54, 1.54,  0.19,  1, 0.0, 0.22, 2, 7, depth=0.10)
    for sx in (-1.68, 1.68):
        for r in range(2):
            b.box(b.stone, sx, 0.0, 0.11 + r * 0.22, 0.34, 0.44, 0.208, 0.014)

    b.box(b.plaster, 0.0, 0.0, 0.94, 3.30, 0.29, 1.02, 0.006)

    for px, pw in [(-1.68, 0.21), (0.0, 0.17), (1.68, 0.21)]:
        b.box(b.wood, px, 0.0, 1.02, pw, 0.35, 1.14, 0.012)
        b.box(b.trim, px, 0.0, 1.48, pw + 0.11, 0.44, 0.13, 0.008)
        b.box(b.wood, px, 0.0, 1.57, pw + 0.18, 0.50, 0.10, 0.008)
    b.box(b.wood, 0.0, 0.0, 1.46, 3.54, 0.35, 0.125, 0.010)
    b.box(b.wood, 0.0, 0.0, 1.59, 3.68, 0.42, 0.11, 0.010)
    for sx in (-1.68, 1.68):
        b.loft(
            b.wood,
            [
                [(sx + dx, -0.34, 1.61), (sx + dx, 0.34, 1.61), (sx + dx, 0.0, 1.90)]
                for dx in (-0.09, 0.09)
            ],
        )

    def wall_roof(x, t):
        return 1.94 - 0.31 * (1.28 * t - 0.28 * t * t)

    for side in (-1, 1):
        b.add_barrel_slope(1.86, 0.0, side, 0.47, rows=3, cols=16, z_fn=wall_roof, tile_scale=0.82)

    # Ridge & end blocks tagged with UV (-1, -1) -> crisp pixel slate cap color
    for i in range(9):
        rx = -1.52 + i * (3.04 / 8.0)
        b.box(b.tile, rx, 0.0, 2.02, 0.37, 0.22, 0.18, 0.014, uv_const=(-1.0, -1.0))
    for sx in (-1.74, 1.74):
        b.box(b.tile, sx, 0.0, 2.08, 0.28, 0.27, 0.28, 0.016, uv_const=(-1.0, -1.0))
        b.box(b.tile, sx, 0.0, 2.21, 0.22, 0.22, 0.06, 0.012, uv_const=(-1.0, -1.0))

    # Terracotta potted shrub using Mat_True3D_Grass + real canopy AO vertex colors for pixel_canopy.gdshader
    px, py = -1.24, -0.35
    vessel(
        "WallPlanterPot", (px, py, 0.0),
        [(0.01, 0.0), (0.145, 0.0), (0.215, 0.11), (0.23, 0.22), (0.185, 0.305),
         (0.218, 0.345), (0.175, 0.355), (0.145, 0.30), (0.01, 0.30)],
        b.jar_clay, 16,
    )
    b.cylinder_z(b.dark_clay, b.dark_clay, px, py, 0.27, 0.32, 0.155, 0.16, segs=12)
    leaf = material("Mat_PlanterLeaf", (.18,.32,.08))
    for i in range(13):
        b.add_leaf(leaf,Vector((px,py,.31)),i*2.4,.52+.068*i,.13,.34,.11,.65)
    b.finalize_and_export(
        max_tris=18000,
        target=Vector((0.0, -0.04, 1.08)),
        cam_specs=[
            ("preview", (4.8, -7.2, 4.4), 5.0),
            ("front", (0.0, -8.0, 1.95), 4.6),
            ("side", (7.5, 0.0, 1.95), 3.4),
        ],
    )


def build_woodshed():
    b = AssetBuilder("market_woodshed", seed=20262)

    b.box(b.stone, 0.0, 0.0, -0.28, 2.38, 1.26, 0.62, 0.008)
    for sx in (-1.06, 1.06):
        for sy in (-0.52, 0.52):
            b.box(b.stone, sx, sy, 0.17, 0.32, 0.32, 0.34, 0.015)
    b.add_stone_courses(-0.90, 0.90, -0.52, -1, 0.0, 0.25, 1, 5, depth=0.22)
    b.add_stone_courses(-0.90, 0.90,  0.52,  1, 0.0, 0.25, 1, 5, depth=0.22)
    for sx in (-1.06, 1.06):
        for j in range(3):
            b.box(b.stone, sx, -0.25 + j * 0.25, 0.125, 0.24, 0.235, 0.24, 0.014)
    for i in range(5):
        py = -0.42 + i * 0.21
        b.box(b.wood, 0.0, py, 0.28, 2.16, 0.195, 0.065, 0.008)

    front_h, back_h = 1.72, 2.26
    for sx in (-1.06, 1.06):
        b.box(b.wood, sx, -0.52, 0.32 + (front_h - 0.32) * 0.5, 0.175, 0.175, front_h - 0.32, 0.011)
        b.box(b.wood, sx,  0.52, 0.32 + (back_h - 0.32) * 0.5,  0.175, 0.175, back_h - 0.32,  0.011)
        b.box(b.trim, sx, -0.52, front_h - 0.05, 0.25, 0.28, 0.11, 0.008)
        b.box(b.wood, sx, -0.52, front_h + 0.04, 0.30, 0.34, 0.09, 0.008)
        b.box(b.trim, sx - (0.14 if sx > 0 else -0.14), -0.52, front_h - 0.18, 0.16, 0.12, 0.15, 0.008)

    b.box(b.wood, 0.0, -0.52, front_h - 0.04, 2.38, 0.17, 0.14, 0.010)
    b.box(b.wood, 0.0,  0.52, back_h - 0.04,  2.38, 0.17, 0.14, 0.010)
    for sx in (-1.06, 1.06):
        b.loft(
            b.wood,
            [
                [(sx - 0.075, -0.66, front_h - 0.04), (sx + 0.075, -0.66, front_h - 0.04),
                 (sx + 0.075, -0.66, front_h + 0.10), (sx - 0.075, -0.66, front_h + 0.10)],
                [(sx - 0.075,  0.64, back_h + 0.00),  (sx + 0.075,  0.64, back_h + 0.00),
                 (sx + 0.075,  0.64, back_h + 0.14),  (sx - 0.075,  0.64, back_h + 0.14)],
            ],
        )
        b.box(b.wood, sx, 0.0, front_h - 0.06, 0.12, 0.96, 0.10, 0.008)

    for z_slat in (0.52, 0.82, 1.12, 1.42):
        b.box(b.wood, 0.0, 0.52, z_slat, 2.02, 0.055, 0.13, 0.007)
        for sx in (-1.06, 1.06):
            b.box(b.wood, sx, 0.0, z_slat, 0.055, 0.94, 0.13, 0.007)
    b.box(b.wood, 0.0, 0.52, 1.76, 2.02, 0.055, 0.13, 0.007)

    def shed_roof(x, t):
        return 2.44 - 0.60 * t

    b.add_barrel_slope(1.30, 0.74, side=-1, depth=1.52, rows=5, cols=12, z_fn=shed_roof, tile_scale=0.86)
    for i in range(7):
        rx = -1.14 + i * (2.28 / 6.0)
        b.box(b.tile, rx, 0.73, 2.49, 0.37, 0.22, 0.16, 0.014, uv_const=(-1.0, -1.0))

    rng = Random(4207)
    log_rows = [
        (6, 0.405, -0.85, 0.198, 0.097),
        (5, 0.576, -0.75, 0.198, 0.095),
        (4, 0.744, -0.65, 0.200, 0.092),
        (2, 0.908, -0.54, 0.202, 0.089),
        (1, 1.062, -0.44, 0.200, 0.087),
    ]
    for count, zc, x0, dx, r_base in log_rows:
        for k in range(count):
            lx = x0 + k * dx + rng.uniform(-0.012, 0.012)
            lz = zc + rng.uniform(-0.008, 0.008)
            rx = r_base * rng.uniform(0.93, 1.05)
            rz = r_base * rng.uniform(0.93, 1.04)
            y_front = -0.44 + rng.uniform(-0.04, 0.03)
            y_back = 0.42 + rng.uniform(-0.03, 0.04)
            b.cylinder_y(b.bark, b.trim, lx, y_front, y_back, lz, rx, rz, segs=12, rot=rng.uniform(0, pi))

    st_x, st_y = 0.58, -0.18
    b.cylinder_z(b.wood, b.trim, st_x, st_y, 0.31, 0.68, r_bot=0.22, r_top=0.205, segs=14)
    blade_pts = [
        (st_x - 0.105, st_y - 0.014, 0.655), (st_x + 0.085, st_y - 0.018, 0.660),
        (st_x + 0.085, st_y + 0.018, 0.660), (st_x - 0.105, st_y + 0.014, 0.655),
        (st_x - 0.085, st_y - 0.028, 0.815), (st_x + 0.095, st_y - 0.026, 0.800),
        (st_x + 0.095, st_y + 0.026, 0.800), (st_x - 0.085, st_y + 0.028, 0.815),
    ]
    b.solid(
        b.iron, blade_pts,
        [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)],
        0.005,
    )
    handle_rings = []
    for t in (0.0, 0.35, 0.70, 1.0):
        hx = st_x + 0.02 + 0.19 * t
        hy = st_y + 0.02 * sin(t * pi)
        hz = 0.77 + 0.45 * t
        rx_h, ry_h = 0.026 * (1.0 + 0.20 * t), 0.020
        handle_rings.append([
            (hx - rx_h, hy - ry_h, hz), (hx + rx_h, hy - ry_h, hz),
            (hx + rx_h, hy + ry_h, hz), (hx - rx_h, hy + ry_h, hz),
        ])
    b.loft(b.wood, handle_rings)

    b.finalize_and_export(
        max_tris=18000,
        target=Vector((0.0, 0.0, 1.28)),
        cam_specs=[
            ("preview", (4.3, -6.6, 4.0), 4.75),
            ("front", (0.0, -7.0, 2.05), 3.95),
            ("side", (6.5, 0.0, 2.05), 3.85),
        ],
    )


def build_cottage():
    b = AssetBuilder("market_cottage", seed=20263)

    b.box(b.stone, 0.0, 0.0, -0.05, 5.14, 3.54, 1.20, 0.008)
    for sx in (-2.50, 2.50):
        for sy in (-1.70, 1.70):
            for r in range(2):
                b.box(b.stone, sx, sy, 0.14 + r * 0.275, 0.40, 0.40, 0.262, 0.015)
    b.add_stone_courses(-2.30, 2.30, -1.72, -1, 0.0, 0.275, 2, 8, depth=0.14)
    b.add_stone_courses(-2.30, 2.30,  1.72,  1, 0.0, 0.275, 2, 8, depth=0.14)
    for sx, xdir in [(-2.52, -1), (2.52, 1)]:
        for r in range(2):
            zc = 0.14 + r * 0.275
            for j in range(6):
                b.box(b.stone, sx + xdir * 0.04, -1.32 + j * 0.53 + (0.14 if r == 1 and j < 5 else 0.0), zc, 0.14, 0.51, 0.260, 0.014)

    # Two compact chiseled dark-slate granite doorway steps (Mat_StepGranite — matching shops & inn!)
    b.add_granite_step(-1.16, -2.02, 0.0, 1.56, 0.48, 0.48, slabs=2)
    b.add_granite_step(-1.16, -2.36, 0.0, 1.62, 0.36, 0.25, slabs=2)
    for dx in (-0.82, 0.82):
        b.box(b.stone, -1.16 + dx, -1.96, 0.31, 0.16, 0.36, 0.62, 0.014)

    b.box(b.plaster, 0.0, 0.0, 1.52, 4.96, 3.36, 1.98, 0.006)
    def cottage_roof(x, t):
        return 4.00 - 1.48 * (1.36 * t - 0.36 * t * t) + 0.30 * t * t * (abs(x) / 3.14) ** 6

    for sx in (-2.46, 2.46):
        gable = [(-1.72, 2.46), (1.72, 2.46)]
        for j in range(6, -7, -1):
            yv = j * (1.72 / 6.0)
            t = abs(yv) / 2.38
            gable.append((yv, cottage_roof(sx, t) - 0.12))
        b.loft(b.plaster, [[(sx + dx, yv, zv) for yv, zv in gable] for dx in (-0.08, 0.08)])

    for sx in (-2.48, 2.48):
        for sy in (-1.70, 1.70):
            b.box(b.wood, sx, sy, 1.56, 0.23, 0.23, 2.04, 0.012)
            b.box(b.trim, sx, sy, 2.30, 0.32, 0.46, 0.15, 0.008)
            b.box(b.wood, sx, sy, 2.43, 0.40, 0.56, 0.12, 0.008)
    for px in (-0.18,):
        for sy in (-1.70, 1.70):
            b.box(b.wood, px, sy, 1.56, 0.20, 0.23, 2.04, 0.012)
            b.box(b.trim, px, sy, 2.30, 0.30, 0.44, 0.14, 0.008)
            b.box(b.wood, px, sy, 2.43, 0.38, 0.54, 0.11, 0.008)
    for sy in (-1.70, 1.70):
        b.box(b.wood, 0.0, sy, 0.60, 5.12, 0.20, 0.12, 0.010)
        b.box(b.wood, 0.0, sy, 2.49, 5.26, 0.24, 0.16, 0.010)
    b.box(b.wood, 1.18, -1.70, 1.06, 2.66, 0.19, 0.11, 0.009)
    b.box(b.wood, 0.0,  1.70, 1.06, 5.10, 0.19, 0.11, 0.009)
    for sx in (-2.48, 2.48):
        b.box(b.wood, sx, 0.0, 0.60, 0.20, 3.52, 0.12, 0.010)
        b.box(b.wood, sx, 0.0, 1.12, 0.20, 3.52, 0.12, 0.010)
        b.box(b.wood, sx, 0.0, 2.48, 0.24, 3.64, 0.16, 0.010)
        b.box(b.wood, sx, 0.0, 3.16, 0.20, 0.18, 1.38, 0.010)
        for side in (-1, 1):
            pts = []
            for k in range(5):
                t = (k / 4.0) * (1.88 / 2.38)
                yv = side * (k / 4.0) * 1.88
                zv = cottage_roof(sx, t) - 0.10
                pts.append([(sx + dx, yv, zv + dz) for dx, dz in [(-0.11, 0.0), (0.11, 0.0), (0.11, -0.13), (-0.11, -0.13)]])
            b.loft(b.wood, pts)

    for side in (-1, 1):
        b.add_barrel_slope(3.14, 0.0, side, 2.38, rows=6, cols=20, z_fn=cottage_roof, tile_scale=0.94)

    for i in range(11):
        rx = -2.42 + i * (4.84 / 10.0)
        b.box(b.tile, rx, 0.0, 4.08, 0.47, 0.30, 0.24, 0.016, uv_const=(-1.0, -1.0))
    for sx in (-2.80, 2.80):
        b.box(b.tile, sx, 0.0, 4.20, 0.38, 0.38, 0.38, 0.018, uv_const=(-1.0, -1.0))
        b.box(b.tile, sx, 0.0, 4.38, 0.30, 0.30, 0.08, 0.014, uv_const=(-1.0, -1.0))

    dx_door = -1.16
    for s in (-1, 1):
        b.box(b.wood, dx_door + s * 0.64, -1.74, 1.42, 0.14, 0.22, 1.72, 0.010)
    b.box(b.wood, dx_door, -1.75, 2.26, 1.56, 0.24, 0.14, 0.010)
    for k in range(6):
        px = dx_door - 0.475 + k * 0.19
        b.box(b.wood, px, -1.68, 1.38, 0.178, 0.085, 1.62, 0.006)
    for zb in (0.72, 2.08):
        b.box(b.trim, dx_door, -1.725, zb, 1.14, 0.055, 0.11, 0.005)
        for sx in (-0.42, -0.14, 0.14, 0.42):
            b.box(b.iron, dx_door + sx, -1.755, zb, 0.038, 0.025, 0.038, 0.004)

    rx_p, rz_p = dx_door + 0.36, 1.34
    b.box(b.iron, rx_p, -1.745, rz_p + 0.04, 0.095, 0.025, 0.095, 0.010)
    ring_segs = 12
    ring_r, tube_r = 0.082, 0.016
    ring_v, ring_f = [], []
    for i in range(ring_segs):
        a = (2.0 * pi * i) / ring_segs
        cx = rx_p + cos(a) * ring_r
        cz = (rz_p - 0.04) + sin(a) * ring_r
        for j in range(6):
            p = (2.0 * pi * j) / 6.0
            nx, nz = cos(a) * cos(p), sin(a) * cos(p)
            ny = sin(p)
            ring_v.append((cx + nx * tube_r, -1.768 + ny * tube_r, cz + nz * tube_r))
    for i in range(ring_segs):
        inext = (i + 1) % ring_segs
        for j in range(6):
            jnext = (j + 1) % 6
            a0, a1 = i * 6 + j, i * 6 + jnext
            b0, b1 = inext * 6 + j, inext * 6 + jnext
            ring_f.append((a0, b0, b1, a1))
    b.solid(b.iron, ring_v, ring_f, 0.0)

    for sx in (-2.46,2.46):
        b.box(b.wood,sx,-1.87,2.49,.19,.78,.14)
        b.box(b.trim,sx,-1.80,2.36,.35,.55,.13)
        b.cylinder_z(b.wood,b.trim,sx,-2.05,1.68,2.45,.025,.025,8)
        b.cylinder_z(b.paper,b.trim,sx,-2.05,1.77,2.15,.125,.14,12)
    b.cylinder_z(b.wood,b.trim,1.97,-2.04,-.09,.53,.24,.29,12)
    for h in (.09,.40):
        b.cylinder_z(b.trim,b.trim,1.97,-2.04,h,h+.048,.30,.30,12)
    b.add_window(1.18, -1.72, 1.66, side=-1, w=1.46, h=1.02, cols=9, rows=7)
    b.add_window(1.18,  1.72, 1.66, side=1,  w=1.22, h=0.90, cols=7, rows=6)

    vessel(
        "CottageWaterJar", (0.02, -1.98, 0.0),
        [(0.01, 0.0), (0.16, 0.0), (0.24, 0.16), (0.26, 0.34), (0.20, 0.48), (0.17, 0.54),
         (0.21, 0.59), (0.165, 0.60), (0.14, 0.52), (0.01, 0.52)],
        b.dark_clay, 16,
    )

    b.finalize_and_export(
        max_tris=32000,
        target=Vector((0.0, -0.10, 2.06)),
        cam_specs=[
            ("preview", (7.4, -11.4, 6.8), 8.2),
            ("front", (0.0, -12.0, 3.05), 7.2),
            ("side", (11.0, -0.10, 3.05), 6.8),
        ],
    )


if __name__ == "__main__":
    build_courtyard_wall()
    if "--architecture-only" not in sys.argv:
        build_woodshed()
    build_cottage()
    print("ALL_ENCLOSURE_PIXEL_ASSETS_BUILT_OK")
