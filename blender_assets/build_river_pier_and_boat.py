from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import v2_architecture as arch
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

# =========================================================================
# QINGLAN SOUTH SUBURB v3 — WEST BANK FERRY PIER + BLACK-AWNING SAMPAN BOAT
# Matched 1:1 to south_suburb_concept.png, crop_nw_meadow_cape.png & triview_pier_boat.png!
# Exports TWO clean GLBs:
#   1) assets/models/river_pier.glb         (Placed at (-6.80, -7.98, 50.60), yaw = 0°)
#      - 18 beveled sun-bleached warm oak planks (Mat_WeatheredPlank)
#      - 6 sturdy round timber pilings with thick 3D coiled hemp ropes around ALL 6 tops!
#      - Tall rustic timber dock lantern post seated on STACKED GREY STONE PLINTH FOOTING,
#        with diagonal brace, rope lashings & glowing ribbed oval golden lantern!
#      - Low rustic rope-tied wooden pasture fence hugging the NW bank!
#   2) assets/models/black_awning_boat.glb  (Placed at (-11.35, -8.60, 51.40), yaw = +18°)
#      - Sleek curved warm-timber Jiangnan sampan hull with slatted floorboard ribs, benches,
#        wooden rowing oar resting along gunwale & woven arched charcoal bamboo awning!
# =========================================================================

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv=None, uv_scale=0.58, bevel_w=0.0):
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res['verts']
    for v in verts:
        v.co = g2b(cx + v.co.x * sx, cy + v.co.z * sy, cz - v.co.y * sz)
    vset = set(verts)
    if bevel_w > 0.0:
        edges = [e for e in bm.edges if e.verts[0] in vset and e.verts[1] in vset]
        br = bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=1, affect='EDGES', clamp_overlap=True)
        for v in br.get('verts', []):
            vset.add(v)
    if uv is not None:
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                f.smooth = False
                n = f.normal
                for lp in f.loops:
                    co = lp.vert.co
                    if abs(n.z) > 0.7:
                        lp[uv].uv = (co.x * uv_scale, co.y * uv_scale)
                    elif abs(n.y) > 0.7:
                        lp[uv].uv = (co.x * uv_scale, co.z * uv_scale)
                    else:
                        lp[uv].uv = (co.y * uv_scale, co.z * uv_scale)
    return verts

def add_cyl_g(bm, center_g, radius, length, axis='Y', segs=12, uv=None, uv_scale=0.62, rot_euler=None):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=length
    )
    verts = res['verts']
    if rot_euler is not None:
        rot = Matrix.Rotation(rot_euler[2], 3, 'Z') @ Matrix.Rotation(rot_euler[1], 3, 'Y') @ Matrix.Rotation(rot_euler[0], 3, 'X')
    elif axis == 'X':
        rot = Matrix.Rotation(math.pi * 0.5, 3, 'Y')
    elif axis == 'Z':
        rot = Matrix.Rotation(math.pi * 0.5, 3, 'X')
    else:
        rot = Matrix.Identity(3)
    bc = g2b(*center_g)
    for v in verts:
        v.co = (rot @ v.co) + bc
    if uv is not None:
        vset = set(verts)
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv].uv = ((co.x + co.y) * uv_scale, co.z * uv_scale)
    return verts

def add_torus_coil(bm, center_g, major_r, minor_r, turns=3, pitch=0.048, segs_u=14, segs_v=6, uv=None):
    # Real 3D wrapped hemp mooring rope coil around wooden pilings!
    cx, cy, cz = center_g
    for t_i in range(turns):
        y_c = cy + (t_i - (turns - 1) * 0.5) * pitch
        rings = []
        for i in range(segs_u):
            ang = i * (math.tau / segs_u)
            ca, sa = math.cos(ang), math.sin(ang)
            ring = []
            for j in range(segs_v):
                phi = j * (math.tau / segs_v)
                rr = major_r + minor_r * math.cos(phi)
                yy = y_c + minor_r * math.sin(phi)
                ring.append(bm.verts.new(g2b(cx + rr * ca, yy, cz + rr * sa)))
            rings.append(ring)
        for i in range(segs_u):
            ni = (i + 1) % segs_u
            for j in range(segs_v):
                nj = (j + 1) % segs_v
                f = bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
                f.smooth = True
                if uv is not None:
                    for lp in f.loops:
                        lp[uv].uv = (i / float(segs_u) * 2.0, j / float(segs_v))

def build_mesh(col, name, mat, fn):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    fn(bm, uv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat)
    return obj

# =========================================================================
# PART 1: WEST BANK WOODEN FERRY PIER + STONE-FOOTED LANTERN POST + FENCE
# =========================================================================
arch.clear_export_scene()
col1 = bpy.data.collections.new("RiverPier")
bpy.context.scene.collection.children.link(col1)

p_plank   = make_mat("Mat_WeatheredPlank",  (0.72, 0.58, 0.42))
p_timber  = make_mat("Mat_WarmTimber",      (0.52, 0.37, 0.24))
p_stone   = make_mat("Mat_HillStone",       (0.48, 0.48, 0.44))
p_steps   = make_mat("Mat_PierMossyStep",   (0.42, 0.44, 0.38))
p_rope    = make_mat("Mat_BurlapSack",      (0.76, 0.66, 0.48))
p_lantern = make_mat("Mat_LanternPaper",    (1.00, 0.78, 0.36))

def make_pier_planks(bm, uv):
    # Broad walnut planks stop just outside the mooring posts.
    n_planks = 20
    for i in range(n_planks):
        z0 = -2.85 + i * 0.285
        z1 = z0 + 0.256
        jit_l = 0.045 * math.sin(i * 1.9 + 0.3)
        jit_r = 0.045 * math.cos(i * 2.3 - 0.2)
        y_jit = 0.008 * math.sin(i * 3.1)
        left = -3.34 if i>=10 else -1.82
        add_box_g(bm,left+jit_l,1.82+jit_r,-.115,.06+y_jit,z0,z1,uv,.52,.009)

def make_pier_timber(bm, uv):
    for x,z,r in [(1.20,-1.93,.29),(1.16,-1.30,.235),(-2.26,1.09,.26)]:
        add_cyl_g(bm,(x,.06+r,z),r,2*r,'Y',12,uv)
        for h in (.36,1.59):
            add_cyl_g(bm,(x,.06+h*r,z),r+.017,.055,'Y',12,uv)
    # 6 sturdy round weathered timber pilings (3 pairs along pier sides, matching crop_nw_meadow_cape.png!)
    piling_zs = [-.22, 1.04, 2.55]
    for idx, pz in enumerate(piling_zs):
        top_y = 0.44 if idx >= 1 else 0.38
        for px in (-1.68, 1.68):
            add_cyl_g(bm, (px, 0.5 * (-2.25 + top_y), pz), 0.14, top_y + 2.25, 'Y', 12, uv, 0.55)
        add_box_g(bm, -1.82, 1.82, -0.22, -0.03, pz - 0.11, pz + 0.11, uv, 0.55, 0.008)
        if idx >= 1:
            add_box_g(bm, -1.48, 1.48, -0.78, -0.64, pz - 0.08, pz + 0.08, uv, 0.55)
    for sx in (-1.15, 0.0, 1.15):
        add_box_g(bm, sx - 0.09, sx + 0.09, -0.18, -0.02, -2.85, 2.80, uv, 0.55)

    for side in (-1,1):
        x = side*1.68
        for z in (-2.68,-1.46):
            add_cyl_g(bm,(x,-.64,z),.095,2.82,'Y',9,uv)
        for h in (.31,.67):
            add_box_g(bm,x-.043,x+.043,h,h+.087,-2.74,-.21,uv,.48)
    # West landing.
    for z in (1.49,2.55):
        add_cyl_g(bm,(-3.16,-.85,z),.14,2.64,'Y',12,uv)
        add_box_g(bm,-3.26,-1.75,-.26,-.095,z-.11,z+.11,uv)
    add_box_g(bm,-3.18,-3.02,-.29,-.11,1.40,2.78,uv)
    add_box_g(bm,-1.45,-1.27,.48,2.86,1.26,1.44,uv)
    add_box_g(bm,-1.63,-.43,2.56,2.70,1.29,1.41,uv)
    add_cyl_g(bm,(-1.11,2.36,1.35),.048,.66,'Y',8,uv,rot_euler=(0,math.radians(46),0))
    for y,r,h in [(2.38,.14,.045),(1.88,.11,.04),(2.50,.02,.22)]:
        add_cyl_g(bm,(-.65,y,1.35),r,h,'Y',10,uv)

def make_pier_lantern_base(bm, uv):
    # Three-tier weathered stone footing anchoring the rustic dock lantern post.
    for r, y, h in [(0.24, 0.04, 0.19), (0.18, 0.19, 0.36), (0.19, 0.36, 0.53)]:
        add_box_g(bm, -1.36 - r, -1.36 + r, y, h, 1.35 - r, 1.35 + r, uv, 0.48, 0.018)

def make_pier_stone_steps(bm, uv):
    # Six compact, hand-laid mossy riverbank stone treads embedded cleanly into the actual
    # sculpted Terrain3D bank (dock deck y=+0.06 at z=-2.84 -> country dirt trail y=+1.44 at z=-5.84).
    # No stark flat concrete landing slab and no tall uniform side parapets!
    treads = [
        (-2.84, -3.38, 0.30, 1.14, (-1.14, -0.10, 1.14)),
        (-3.33, -3.87, 0.56, 1.12, (-1.12, -0.44, 0.38, 1.12)),
        (-3.82, -4.36, 0.81, 1.10, (-1.10,  0.14, 1.10)),
        (-4.31, -4.85, 1.05, 1.08, (-1.08, -0.34, 0.44, 1.08)),
        (-4.80, -5.34, 1.26, 1.06, (-1.06, -0.06, 1.06)),
        (-5.29, -5.84, 1.45, 1.03, (-1.03, -0.36, 0.32, 1.03)),
    ]
    for i, (zf, zb, top, hw, splits) in enumerate(treads):
        # Solid recessed dark mortar/earth bedding core underneath each tread (zero see-through joints).
        add_box_g(bm, -hw + 0.07, hw - 0.07, top - 0.58, top - 0.032, zb, zf - 0.02, uv, 0.44, 0.0)
        n_blocks = len(splits) - 1
        for bi in range(n_blocks):
            bx0 = splits[bi] + (0.009 if bi > 0 else 0.0)
            bx1 = splits[bi + 1] - (0.009 if bi < n_blocks - 1 else 0.0)
            seed = i * 3.7 + bi * 2.13
            y_jit = 0.008 * math.sin(seed)
            zf_jit = 0.022 * math.cos(seed * 1.4)
            zb_jit = 0.015 * math.sin(seed * 0.9)
            add_box_g(
                bm, bx0, bx1, top - 0.42, top + y_jit,
                zb + zb_jit, zf + zf_jit, uv, 0.44, 0.024
            )
        # Low, irregular mossy dry-stone flank blocks tucked naturally into the earthen cut-bank.
        for side in (-1.0, 1.0):
            s_seed = i * 4.3 + (1.7 if side > 0 else 0.4)
            stone_w = 0.24 + 0.08 * (0.5 + 0.5 * math.sin(s_seed))
            x_in = side * (hw - 0.06)
            x_out = side * (hw + stone_w)
            sx0, sx1 = (x_in, x_out) if side > 0 else (x_out, x_in)
            cap_y = top + 0.010 + 0.028 * math.cos(s_seed * 1.3)
            sz0 = zb - 0.03 + 0.04 * math.sin(s_seed)
            sz1 = zf + 0.02 + 0.03 * math.cos(s_seed)
            add_box_g(bm, sx0, sx1, top - 0.56, cap_y, sz0, sz1, uv, 0.46, 0.030)

    # Subtle flush-embedded threshold stones dissolving the top step smoothly into the dirt trail.
    threshold_stones = [
        (-0.88, -0.24, 1.445, -6.10, -5.78),
        (-0.20,  0.34, 1.452, -6.16, -5.79),
        ( 0.38,  0.90, 1.438, -6.06, -5.77),
    ]
    for sx0, sx1, sy, sz0, sz1 in threshold_stones:
        add_box_g(bm, sx0, sx1, sy - 0.32, sy, sz0, sz1, uv, 0.46, 0.026)

def make_pier_ropes(bm, uv):
    # Thick 3D coiled hemp mooring ropes around ALL 6 pier pilings (exact signature detail in crop_nw_meadow_cape.png!)
    for px in (-1.68, 1.68):
        for idx, pz in enumerate((-.22, 1.04, 2.55)):
            y_c = 0.25 if idx >= 1 else 0.20
            add_torus_coil(bm, (px, y_c, pz), 0.148, 0.030, turns=4, pitch=0.044, segs_u=14, segs_v=6, uv=uv)
    for z in (1.49,2.55):
        add_torus_coil(bm,(-3.16,.26,z),.148,.030,turns=4,pitch=.044,segs_u=14,segs_v=6,uv=uv)
    add_torus_coil(bm,(-1.36,2.50,1.35),.10,.022,turns=3,pitch=.036,segs_u=10,segs_v=5,uv=uv)

def make_pier_lantern(bm, uv):
    res = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.19)
    for v in res['verts']:
        v.co.z *= 1.32
        v.co += g2b(-.65, 2.13, 1.35)

build_mesh(col1, "Pier_TimberPlanks",      p_plank,   make_pier_planks)
build_mesh(col1, "Pier_PilingsAndFence",   p_timber,  make_pier_timber)
build_mesh(col1, "Pier_LanternStoneBase",  p_stone,   make_pier_lantern_base)
build_mesh(col1, "Pier_NorthStoneSteps",   p_steps,   make_pier_stone_steps)
build_mesh(col1, "Pier_MooringRopes",      p_rope,    make_pier_ropes)
build_mesh(col1, "Pier_LanternGlow",       p_lantern, make_pier_lantern)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col1.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_pier = r"d:\project\XianxiaHD2D\assets\models\river_pier.glb"
bpy.ops.export_scene.gltf(filepath=out_pier, use_selection=True, export_format='GLB', export_apply=True, export_normals=True)
print(f"DONE_RIVER_PIER_V3 -> {out_pier}")

# =========================================================================
# PART 2: JIANGNAN BLACK-AWNING SAMPAN BOAT (乌篷船)
# =========================================================================
arch.clear_export_scene()
col2 = bpy.data.collections.new("BlackAwningBoat")
bpy.context.scene.collection.children.link(col2)

b_hull   = make_mat("Mat_WarmTimber",     (0.46, 0.32, 0.20))
b_deck   = make_mat("Mat_WeatheredPlank", (0.64, 0.48, 0.32))
b_awning = make_mat("Mat_BambooAwning",   (0.20, 0.18, 0.16))

def hull_half_w(x):
    t = abs(x) / 2.40
    return max(0.14, 0.76 * (1.0 - (t ** 2.10) * 0.84))

def hull_sheer_y(x):
    t = abs(x) / 2.40
    return 0.35 + 0.34 * (t ** 2.35)

def hull_keel_y(x):
    t = abs(x) / 2.40
    return -0.22 + 0.44 * (t ** 3.1)

def make_boat_hull(bm, uv):
    N = 18
    xs = [-2.40 + 4.80 * (i / N) for i in range(N + 1)]
    ot_l, ot_r, ob_l, ob_r = [], [], [], []
    it_l, it_r, ib_l, ib_r = [], [], [], []
    for x in xs:
        hw = hull_half_w(x); hw_b = hw * 0.68
        yt = hull_sheer_y(x); yb = hull_keel_y(x); th = 0.075
        ot_l.append(bm.verts.new(g2b(x, yt, -hw))); ot_r.append(bm.verts.new(g2b(x, yt,  hw)))
        ob_l.append(bm.verts.new(g2b(x, yb, -hw_b))); ob_r.append(bm.verts.new(g2b(x, yb,  hw_b)))
        hw_i = max(0.05, hw - th); hw_bi = max(0.04, hw_b - th * 0.8); yb_i = yb + 0.08
        it_l.append(bm.verts.new(g2b(x, yt, -hw_i))); it_r.append(bm.verts.new(g2b(x, yt,  hw_i)))
        ib_l.append(bm.verts.new(g2b(x, yb_i, -hw_bi))); ib_r.append(bm.verts.new(g2b(x, yb_i,  hw_bi)))

    for i in range(N):
        bm.faces.new((ob_l[i], ob_l[i+1], ot_l[i+1], ot_l[i]))
        bm.faces.new((ot_r[i], ot_r[i+1], ob_r[i+1], ob_r[i]))
        bm.faces.new((ob_r[i], ob_r[i+1], ob_l[i+1], ob_l[i]))
        bm.faces.new((it_l[i], it_l[i+1], ib_l[i+1], ib_l[i]))
        bm.faces.new((ib_r[i], ib_r[i+1], it_r[i+1], it_r[i]))
        bm.faces.new((ib_l[i], ib_l[i+1], ib_r[i+1], ib_r[i]))
        bm.faces.new((ot_l[i], ot_l[i+1], it_l[i+1], it_l[i]))
        bm.faces.new((it_r[i], it_r[i+1], ot_r[i+1], ot_r[i]))
    bm.faces.new((ob_l[0], ot_l[0], ot_r[0], ob_r[0]))
    bm.faces.new((ob_r[-1], ot_r[-1], ot_l[-1], ob_l[-1]))

    # Curved bamboo awning rib hoops framing the woven canopy
    for rx in (-0.96, -0.32, 0.32, 0.96):
        hw = hull_half_w(rx) + 0.04
        y_base = hull_sheer_y(rx) - 0.02
        n_arc = 14
        ring_a = []
        for k in range(n_arc + 1):
            ang = math.pi * (k / n_arc)
            zo = -hw * math.cos(ang); yo = y_base + 0.88 * math.sin(ang)
            zi = -(hw - 0.045) * math.cos(ang); yi = y_base + 0.835 * math.sin(ang)
            ring_a.append((
                bm.verts.new(g2b(rx - 0.032, yo, zo)), bm.verts.new(g2b(rx + 0.032, yo, zo)),
                bm.verts.new(g2b(rx + 0.032, yi, zi)), bm.verts.new(g2b(rx - 0.032, yi, zi)),
            ))
        for k in range(n_arc):
            ra, rb = ring_a[k], ring_a[k + 1]
            for s in range(4):
                ns = (s + 1) % 4
                bm.faces.new((ra[s], ra[ns], rb[ns], rb[s]))

    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lp[uv].uv = (co.x * 0.55, (co.y + co.z) * 0.55)

def make_boat_deck_and_oar(bm, uv):
    # Bound bamboo canopy ribs terminate on the gunwales.
    for x in (-.98,-.51,0,.51,.98):
        hw = hull_half_w(x)+.023
        for i in range(14):
            rings = []
            for t in (i*math.pi/14,(i+1)*math.pi/14):
                rings.append([bm.verts.new(g2b(x+dx,hull_sheer_y(x)-.02+(.86+r)*math.sin(t),
                                               -(hw+r)*math.cos(t)))
                              for dx,r in [(-.03,-.02),(.03,-.02),(.03,.031),(-.03,.031)]])
            for j in range(4):
                bm.faces.new((rings[0][j-1],rings[0][j],rings[1][j],rings[1][j-1]))
            for ring in rings:
                bm.faces.new(ring)
    # Interior slatted floorboards & cross-thwart seats cleanly tapered strictly INSIDE the curved sampan hull!
    for ix in (-1.50, -1.12, 1.12, 1.50):
        hw = hull_half_w(ix) * 0.68
        add_box_g(bm, ix - 0.15, ix + 0.15, 0.18, 0.24, -hw, hw, uv, 0.65, 0.006)
    # Tapered bottom sole slats following hull curvature (ZERO corners poking outside tapered keel!)
    n_sole = 8
    for i in range(n_sole):
        xa = -1.55 + 3.10 * (i / float(n_sole))
        xb = -1.55 + 3.10 * ((i + 1) / float(n_sole))
        xm = 0.5 * (xa + xb)
        hw_s = max(0.14, hull_half_w(max(abs(xa), abs(xb))) * 0.56 - 0.04)
        yb_s = hull_keel_y(max(abs(xa), abs(xb))) + 0.11
        add_box_g(bm, xa + 0.01, xb - 0.01, yb_s, yb_s + 0.055, -hw_s, hw_s, uv, 0.65)
    # Rowing oar shaft & flat paddle blade resting diagonally at stern (-X)
    # Shaft lies across the port gunwale. The blade shares the same axis.
    a,b = g2b(-1.08,.29,-.06),g2b(-2.28,.66,-.74)
    axis = (b-a).normalized()
    rot = axis.to_track_quat('Z','Y').to_matrix()
    for start,end,rx,ry in [(a,b,.032,.032),(b-axis*.06,b+axis*.45,.114,.033)]:
        verts = bmesh.ops.create_cone(bm,cap_ends=True,segments=8,radius1=1,radius2=1,depth=(end-start).length)['verts']
        for v in verts:
            v.co = (start+end)/2 + rot @ Vector((rx*v.co.x,ry*v.co.y,v.co.z))

def make_boat_awning(bm, uv):
    # Arched woven black bamboo canopy (X in [-0.98..+0.98])
    n_x, n_arc = 8, 14
    outer_grid, inner_grid = [], []
    for ix in range(n_x + 1):
        x = -0.98 + 1.96 * (ix / n_x)
        hw = hull_half_w(x) + 0.015
        y_base = hull_sheer_y(x) - 0.02
        ro, ri = [], []
        for ia in range(n_arc + 1):
            ang = math.pi * (ia / n_arc)
            zo = -hw * math.cos(ang); yo = y_base + 0.86 * math.sin(ang)
            zi = -(hw - 0.04) * math.cos(ang); yi = y_base + 0.82 * math.sin(ang)
            ro.append(bm.verts.new(g2b(x, yo, zo)))
            ri.append(bm.verts.new(g2b(x, yi, zi)))
        outer_grid.append(ro); inner_grid.append(ri)
    for ix in range(n_x):
        for ia in range(n_arc):
            fo = bm.faces.new((outer_grid[ix][ia], outer_grid[ix+1][ia], outer_grid[ix+1][ia+1], outer_grid[ix][ia+1]))
            fi = bm.faces.new((inner_grid[ix][ia+1], inner_grid[ix+1][ia+1], inner_grid[ix+1][ia], inner_grid[ix][ia]))
            for f in (fo, fi):
                f.smooth = True
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv].uv = (co.x * 0.95, (co.y + co.z) * 0.95)
    for end_i in (0, n_x):
        for ia in range(n_arc):
            if end_i == 0:
                bm.faces.new((outer_grid[0][ia], inner_grid[0][ia], inner_grid[0][ia+1], outer_grid[0][ia+1]))
            else:
                bm.faces.new((outer_grid[n_x][ia+1], inner_grid[n_x][ia+1], inner_grid[n_x][ia], outer_grid[n_x][ia]))

build_mesh(col2, "Boat_WoodenHull",   b_hull,   make_boat_hull)
build_mesh(col2, "Boat_DeckAndOar",   b_deck,   make_boat_deck_and_oar)
build_mesh(col2, "Boat_BambooAwning", b_awning, make_boat_awning)

bpy.ops.object.select_all(action='DESELECT')
for o in col2.objects:
    if o.type == 'MESH':
        o.data.transform(Matrix.Translation((0,-.34,0)))
        o.select_set(True)
out_boat = r"d:\project\XianxiaHD2D\assets\models\black_awning_boat.glb"
bpy.ops.export_scene.gltf(filepath=out_boat, use_selection=True, export_format='GLB', export_apply=True, export_normals=True)
print(f"DONE_BLACK_AWNING_BOAT_V3 -> {out_boat}")
