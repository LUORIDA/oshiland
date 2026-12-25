from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import v2_architecture as arch
import bpy, bmesh, math, os
from mathutils import Vector

# Metres along the bridge before the scene's 17 degree yaw.
arch.clear_export_scene()
scene = bpy.context.scene
col = bpy.data.collections.new("StoneArchBridge")
scene.collection.children.link(col)

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_stone   = make_mat("Mat_BridgeLimestone", (0.74, 0.73, 0.68))
mat_roof    = make_mat("Mat_SlateRoofClean",  (0.24, 0.25, 0.27))
mat_timber  = make_mat("Mat_WarmTimber",      (0.46, 0.32, 0.20))
mat_lantern = make_mat("Mat_LanternPaper",    (1.00, 0.80, 0.40))

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def arch_deck_y(gz):
    az = abs(gz)
    if az < 1.25:
        return 1.20
    if az < 3.20:
        return 1.20 - .60*(az-1.25)/1.95
    return max(0, .60*(5.45-az)/2.25)

def arch_vault_y(gz):
    az = abs(gz)
    R = 3.65
    if az >= R:
        return -2.25
    return -1.04 + 1.68 * math.sqrt(max(0.0, 1.0 - (az / R) ** 2))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv_layer=None, uv_scale=0.40, bevel_w=0.0):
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
    if uv_layer is not None:
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                f.smooth = False
                n = f.normal
                for lp in f.loops:
                    co = lp.vert.co
                    if abs(n.z) > 0.7:
                        lp[uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
                    elif abs(n.y) > 0.7:
                        lp[uv_layer].uv = (co.x * uv_scale, co.z * uv_scale)
                    else:
                        lp[uv_layer].uv = (co.y * uv_scale, co.z * uv_scale)
    return verts

def build_mesh(name, mat, fn):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    fn(bm, uv_layer)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat)
    return obj

# 1. Vaulted Stone Arch Body, Carved Voussoir Arch Ring, Broad 6-Step Deck & Bold Balustrades!
def make_bridge_stonework(bm, uv):
    # 1a. Compact bold arch spandrel body (Z in [-5.35..+5.35], wider X in [-2.18..+2.18])
    N = 30
    zs = [-5.35 + (10.70 * i / N) for i in range(N + 1)]
    hw = 2.18
    rings_w, rings_e = [], []
    for z in zs:
        yt = arch_deck_y(z) - 0.14
        yb = arch_vault_y(z)
        if yb > yt - 0.24:
            yb = yt - 0.24
        rings_w.append((bm.verts.new(g2b(-hw, yt, z)), bm.verts.new(g2b(-hw, yb, z))))
        rings_e.append((bm.verts.new(g2b( hw, yt, z)), bm.verts.new(g2b( hw, yb, z))))

    for i in range(N):
        wt0, wb0 = rings_w[i]; wt1, wb1 = rings_w[i + 1]
        et0, eb0 = rings_e[i]; et1, eb1 = rings_e[i + 1]
        bm.faces.new((wb0, wb1, wt1, wt0))
        bm.faces.new((eb1, eb0, et0, et1))
        bm.faces.new((wb1, wb0, eb0, eb1))
        bm.faces.new((wt0, wt1, et1, et0))
    bm.faces.new((rings_w[0][1], rings_w[0][0], rings_e[0][0], rings_e[0][1]))
    bm.faces.new((rings_e[-1][1], rings_e[-1][0], rings_w[-1][0], rings_w[-1][1]))

    for sz in (-1.0, 1.0):
        z0, z1 = min(sz * 3.60, sz * 5.60), max(sz * 3.60, sz * 5.60)
        add_box_g(bm, -2.26, 2.26, -2.25, -0.02, z0, z1, uv, 0.34, 0.0)

    def slab(x, width, outline):
        rings = [[bm.verts.new(g2b(xx, y, z)) for z,y in outline] for xx in (x-width/2,x+width/2)]
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[1])))
        for j in range(4):
            bm.faces.new((rings[0][j-1],rings[0][j],rings[1][j],rings[1][j-1]))

    # Cut the paving along the same four grades as the collision ramps.
    add_box_g(bm, -1.92, 1.92, .96, 1.20, -1.25, 1.25, uv, .34)
    for side in (-1,1):
        for a,b in [(1.25,3.20),(3.20,5.45),(5.45,5.70)]:
            slab(0,3.86,[(side*z,arch_deck_y(z)+dy) for z,dy in [(a,0),(b,0),(b,-.25),(a,-.25)]])

    # Protruding carved voussoirs and stone panels.
    for s in (-1,1):
        for i in range(25):
            a,b = math.pi*(i+.015)/25,math.pi*(i+.985)/25
            slab(s*2.20,.18,[(-(3.65+r)*math.cos(t),-1.04+(1.68+r)*math.sin(t))
                             for t,r in [(a,0),(a,.32),(b,.32),(b,0)]])
        sx = s*2.04
        joints = [-5.05,-3.20,-1.25,0,1.25,3.20,5.05]
        for a,b in zip(joints,joints[1:]):
            def panel(width, low, high, inset=0):
                slab(sx,width,[(z,arch_deck_y(z)+h) for z,h in
                              [(a+inset,low),(b-inset,low),(b-inset,high),(a+inset,high)]])
            panel(.44,-.22,.15)
            panel(.28,.14,.75)
            panel(.41,.74,.87)
            panel(.32,.22,.27,.20)
            panel(.32,.61,.66,.20)
            mid = (a+b)/2
            h = arch_deck_y(mid)+.44
            slab(sx,.34,[(mid-.20,h),(mid,h+.15),(mid+.20,h),(mid,h-.15)])

        for pz in joints[1:-1]:
            yp = arch_deck_y(pz)
            add_box_g(bm, sx - 0.23, sx + 0.23, yp - 0.08, yp + 0.96, pz - 0.22, pz + 0.22, uv, 0.40, 0.014)
            add_box_g(bm, sx - 0.26, sx + 0.26, yp + 0.94, yp + 1.04, pz - 0.25, pz + 0.25, uv, 0.40, 0.012)
            # Carved lotus bud finial
            res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.115)
            for v in res['verts']:
                v.co.z *= 1.32
                if v.co.z > 0.04:
                    v.co.x *= 0.82
                    v.co.y *= 0.82
                v.co += g2b(sx, yp + 1.15, pz)

        # 4 Bold Corner Bridgehead Stone Lantern Pedestals (Z = ±5.05) matching south_suburb_concept.png!
        for pz in (-5.05, 5.05):
            yp = arch_deck_y(pz)
            add_box_g(bm, sx - 0.39, sx + 0.39, -0.60, yp + 0.26, pz - 0.39, pz + 0.39, uv, 0.38, 0.014)
            add_box_g(bm, sx - 0.29, sx + 0.29, yp + 0.24, yp + 1.04, pz - 0.29, pz + 0.29, uv, 0.38, 0.012)
            add_box_g(bm, sx - 0.38, sx + 0.38, yp + 1.02, yp + 1.14, pz - 0.38, pz + 0.38, uv, 0.38, 0.014)

    for f in bm.faces:
        if all(lp[uv].uv.length < 1e-6 for lp in f.loops):
            n = f.normal
            for lp in f.loops:
                co = lp.vert.co
                lp[uv].uv = (co.x * 0.36, co.y * 0.36) if abs(n.z) > 0.7 else ((co.x + co.y) * 0.36, co.z * 0.36)

build_mesh("ArchBridge_Stonework", mat_stone, make_bridge_stonework)

# 2. 4 Bridgehead Lanterns: Glowing Cores, Warm Timber Lattice Mullions & BOLD CONCAVE PAGODA TILE ROOFS!
LANTERN_COORDS = [(-2.04, -5.05), (2.04, -5.05), (-2.04, 5.05), (2.04, 5.05)]

def make_lantern_glow(bm, uv):
    for sx, pz in LANTERN_COORDS:
        yp = arch_deck_y(pz)
        add_box_g(bm, sx - 0.22, sx + 0.22, yp + 1.13, yp + 1.56, pz - 0.22, pz + 0.22, uv, 1.0, 0.0)

def make_lantern_frames(bm, uv):
    for sx, pz in LANTERN_COORDS:
        yp = arch_deck_y(pz)
        for ox in (-0.23, 0.23):
            for oz in (-0.23, 0.23):
                add_box_g(bm, sx + ox - 0.034, sx + ox + 0.034, yp + 1.12, yp + 1.58, pz + oz - 0.034, pz + oz + 0.034, uv, 1.0, 0.0)
        add_box_g(bm, sx - 0.24, sx + 0.24, yp + 1.32, yp + 1.36, pz - 0.24, pz + 0.24, uv, 1.0, 0.0)
        add_box_g(bm, sx - 0.022, sx + 0.022, yp + 1.13, yp + 1.57, pz - 0.24, pz + 0.24, uv, 1.0, 0.0)
        add_box_g(bm, sx - 0.24, sx + 0.24, yp + 1.13, yp + 1.57, pz - 0.022, pz + 0.022, uv, 1.0, 0.0)

def add_concave_pagoda_cap(bm, uv, cx, base_y, cz, half_w=0.52, height=0.46):
    # True parametric concave 4-sided Chinese pagoda hip roof with upturned flying eaves corners!
    n_rings = 6
    rings_top = []
    rings_bot = []
    thick = 0.065
    for r in range(n_rings + 1):
        t = r / float(n_rings)  # 0 at eave -> 1 at apex
        # Concave sweep: steeper near apex, graceful flared horizontal sweep + corner upturn at eave!
        hw = half_w * (1.0 - t) + 0.03 * t
        y_center = base_y + height * (t ** 1.55)
        ring_t, ring_b = [], []
        # 8 points around square (4 corners + 4 mid-edges) so corners sweep UPWARD like real Chinese eaves!
        dirs = [(-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0)]
        for dx, dz in dirs:
            is_corner = (dx != 0 and dz != 0)
            upturn = (0.075 * ((1.0 - t) ** 2.2)) if is_corner else 0.0
            flare  = (1.10 if is_corner else 1.0)
            px = cx + dx * hw * flare
            pz = cz + dz * hw * flare
            py = y_center + upturn
            ring_t.append(bm.verts.new(g2b(px, py, pz)))
            ring_b.append(bm.verts.new(g2b(px, py - thick, pz)))
        rings_top.append(ring_t)
        rings_bot.append(ring_b)

    for r in range(n_rings):
        rt0, rt1 = rings_top[r], rings_top[r + 1]
        rb0, rb1 = rings_bot[r], rings_bot[r + 1]
        for k in range(8):
            nk = (k + 1) % 8
            ft = bm.faces.new((rt0[k], rt0[nk], rt1[nk], rt1[k]))
            ft.smooth = False
            for lp in ft.loops:
                co = lp.vert.co
                lp[uv].uv = ((co.x - cx) * 1.4 + 0.5, (co.y + cz) * 1.4 + 0.5)
            fb = bm.faces.new((rb0[nk], rb0[k], rb1[k], rb1[nk]))
            for lp in fb.loops:
                lp[uv].uv = (0.2, 0.2)
    # Close outer eave fascia rim & apex cap
    for k in range(8):
        nk = (k + 1) % 8
        fe = bm.faces.new((rings_bot[0][k], rings_bot[0][nk], rings_top[0][nk], rings_top[0][k]))
        for lp in fe.loops:
            lp[uv].uv = (0.2, 0.2)
    fa = bm.faces.new(rings_top[-1])
    for lp in fa.loops:
        lp[uv].uv = (0.5, 0.5)

    # Carved apex finial bud on pagoda cap
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.068)
    for v in res['verts']:
        v.co.z *= 1.35
        v.co += g2b(cx, base_y + height + 0.06, cz)

def make_lantern_roofs(bm, uv):
    for sx, pz in LANTERN_COORDS:
        yp = arch_deck_y(pz)
        add_concave_pagoda_cap(bm, uv, sx, yp + 1.56, pz, half_w=0.62, height=0.52)

build_mesh("ArchBridge_LanternGlow", mat_lantern, make_lantern_glow)
build_mesh("ArchBridge_LanternFrames", mat_timber, make_lantern_frames)
build_mesh("ArchBridge_LanternRoofs", mat_roof, make_lantern_roofs)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\stone_arch_bridge.glb"
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_STONE_ARCH_BRIDGE_V3 -> {out_glb}")
