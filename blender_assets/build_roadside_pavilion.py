"""Octagonal timber wayside pavilion with an open west bay."""
from math import pi, cos, sin
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import v2_architecture as arch

p = arch.Batches()
box,beam,post = p.box,p.beam,p.post
stone,wood,roof = "BridgeLimestone","WarmTimber","SlateRoofClean"
phase = pi/8
def corners(radius,y):
    return arch.hoop(0,y,0,radius/cos(phase),8,phase)

p.loft(stone,[corners(r,y) for y,r in [(-.58,1.96),(.09,1.96),(.12,1.89),(.28,1.89),(.29,1.95),(.34,1.95)]])
for k in range(3):
    y = .34*(k+1)/3
    box(stone,-2.69+.335*k,y/2-.10,0,.35,y+.20,1.86)
for s in [-1,1]:
    beam(stone,(-2.87,.12,s*.97),(-1.89,.46,s*.97),.16,.22)
pts = corners(1.63,0)
for i,(x,_,z) in enumerate(pts):
    xx,_,zz = pts[(i+1)%8]
    post(stone,x,z,[(.33,.21),(.45,.21),(.51,.16),(.58,.17)],8)
    post(wood,x,z,[(.54,.14),(2.79,.12)],10)
    for y,w in [(2.55,.35),(2.67,.53),(2.81,.72)]:
        box(wood,x,y,z,w,.13,w)
    beam(wood,(x,2.68,z),(xx,2.68,zz),.18,.22)
    beam(wood,(x*.88,2.54,z*.88),(x*1.39,3.05,z*1.39),.14)
    p.lantern(x*1.23,z*1.23,2.91)
    if i==3:
        continue
    for y,w,h,k in [(.66,.33,.10,.94),(.81,.09,.07,1),(1.20,.15,.09,1.045)]:
        beam(wood,(x*k,y,z*k),(xx*k,y,zz*k),w,h)
    for j in range(1,7):
        a,b = x+(xx-x)*j/7,z+(zz-z)*j/7
        beam(wood,(a*.95,.36,b*.95),(a*1.045,1.20,b*1.045),.043)
    # Radial tiled slopes are built below for all eight bays.

for i in range(8):
    a,b = pts[i],pts[(i+1)%8]
    def point(t,u,dy=0):
        r = (.09+2.33*t)/1.63
        y = 4.64-1.83*(1.65*t-.65*t*t)+.39*t*t*(2*u-1)**4
        return ((a[0]+(b[0]-a[0])*u)*r,y+dy,(a[2]+(b[2]-a[2])*u)*r)
    for j in range(6):
        u,v = j/6,(j+1)/6
        p.loft(roof,[[point(t,u),point(t,v),point(t,v,-.136),point(t,u,-.136)] for t in (k/8 for k in range(9))])
        beam(wood,point(1,u,-.14),point(1,v,-.14),.079)
        beam(roof,point(.94,u),point(1.02,u),.098,.098,8)
    for j in range(8):
        beam(stone,point(j/8,0,.065),point((j+1)/8,0,.065),.142,.152,8)
post(stone,0,0,[(4.42,.16),(4.68,.22),(4.75,.16),(4.86,.20),(5.03,.105),(5.26,.02)],8)
box(wood,0,.90,.05,1.02,.095,.70)
for x in (-.40,.40):
    for z in (-.21,.31):
        box(wood,x,.61,z,.084,.55,.084)
post("Stall_JarClay",.15,0,[(.946,.085),(1.054,.14),(1.16,.084),(1.18,.105),(1.21,.035)])
beam("Stall_JarClay",(.24,1.04,0),(.37,1.16,0),.07,.07,8)
for x in (-.28,-.10):
    post("Stall_Celadon",x,.18,[(.946,.038),(1.03,.079),(1.04,.065),(.981,.04)],10)
post("Stall_Wicker",.92,.83,[(.34,.18),(.62,.23),(.68,.24)],10)
post("BurlapSack",.92,.83,[(.62,.20),(.79,.12),(.84,.043)],8)
p.export("roadside_pavilion",{stone:"Pav_Stonework",wood:"Pav_WarmTimber",roof:"Pav_CharcoalTiledRoof",
    "LanternPaper":"Pav_LanternGlow","ClothRed":"Pav_LanternTassel","Stall_JarClay":"Pav_ClayTeapot",
    "Stall_Celadon":"Pav_CeladonCup","Stall_Wicker":"Pav_WickerBasket","BurlapSack":"Pav_SideGrainSack"})

if '--with-stele' in sys.argv:
    import bpy, bmesh, math, os
    from mathutils import Vector, Matrix

    # =========================================================================
    # QINGLAN SOUTH SUBURB v4 — 1:1 ROADSIDE CONCAVE-ROOF REST PAVILION + STELE
    # Built millimeter-by-millimeter from ref_crop_pavilion.png!
    # - Compact crisp 2-course pale cool-grey stone plinth (±1.86m, H=0.34m) + 3 neat west steps
    # - 4 slender dark walnut columns (r=0.105m at ±1.46m) on neat round pale grey stone drums (石柱础)
    # - Tight sleek concave dark charcoal hip roof (HALF_EAVE=2.08m — ZERO bloated mushroom overhang!)
    #   with 4 PALE-GREY STONE concave hip ridges, upturned stone corner tips, visible dark rafter tails,
    #   and a compact traditional tapered grey stone finial (0.26m)!
    # - Open interior matching ref_crop_pavilion.png 1:1: 2 separate slim grey stone benches on legs (N & E),
    #   wooden railings ONLY on South & East (West steps & North river view open!), compact dark tea table
    #   + clay teapot + celadon teacup, hanging oval warm lantern + red tassel CLEARLY visible outside west eave!
    # =========================================================================

    def make_mat(name, base_col):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
        return m

    def g2b(gx, gy, gz):
        return Vector((gx, -gz, gy))

    def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv=None, uv_scale=0.52, bevel_w=0.0):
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

    def add_cyl_g(bm, center_g, radius, length, axis='Y', segs=12, uv=None, uv_scale=0.6):
        res = bmesh.ops.create_cone(
            bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=radius, radius2=radius, depth=length
        )
        verts = res['verts']
        if axis == 'X':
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
    # PART 1: ROADSIDE CONCAVE-ROOF REST PAVILION (1:1 to ref_crop_pavilion.png!)
    # =========================================================================
    arch.clear_export_scene()
    col2 = bpy.data.collections.new("WaymarkerStele")
    bpy.context.scene.collection.children.link(col2)

    s_base  = make_mat("Mat_BridgeLimestone", (0.76, 0.77, 0.75))
    s_stele = make_mat("Mat_SteleCarved",     (0.76, 0.77, 0.75))

    def make_stele_base(bm, uv):
        add_box_g(bm, -0.58, 0.58, -0.45, 0.20, -0.36, 0.36, uv, 0.55, 0.015)
        add_box_g(bm, -0.46, 0.46,  0.18, 0.36, -0.28, 0.28, uv, 0.55, 0.015)

    def make_stele_tablet(bm, uv):
        w0, w1 = 0.38, 0.30
        y_bot, y_mid, y_top = 0.34, 1.46, 1.66
        d = 0.145
        pts_front = [
            (-w0, y_bot), (w0, y_bot), (w0, y_mid), (w1, y_top), (-w1, y_top), (-w0, y_mid)
        ]
        vf = [bm.verts.new(g2b(x, y,  d)) for x, y in pts_front]
        vb = [bm.verts.new(g2b(x, y, -d)) for x, y in pts_front]
        ff = bm.faces.new(vf)
        fb = bm.faces.new(list(reversed(vb)))
        n = len(pts_front)
        for k in range(n):
            nk = (k + 1) % n
            fs = bm.faces.new((vf[k], vb[k], vb[nk], vf[nk]))
            for lp in fs.loops:
                lp[uv].uv = (0.05, 0.5)
        for face in (ff, fb):
            for lp in face.loops:
                co = lp.vert.co
                u_val = (co.x + w0) / (2.0 * w0)
                v_val = (co.z - y_bot) / (y_top - y_bot)
                lp[uv].uv = (max(0.0, min(1.0, u_val)), max(0.0, min(1.0, v_val)))

    build_mesh(col2, "Waymarker_Base",   s_base,  make_stele_base)
    build_mesh(col2, "Waymarker_Tablet", s_stele, make_stele_tablet)

    bpy.ops.object.select_all(action='DESELECT')
    for o in col2.objects:
        if o.type == 'MESH':
            o.select_set(True)
    out_stele = r"d:\project\XianxiaHD2D\assets\models\waymarker_stele.glb"
    bpy.ops.export_scene.gltf(filepath=out_stele, use_selection=True, export_format='GLB', export_apply=True, export_normals=True)
    print(f"DONE_WAYMARKER_STELE_V4 -> {out_stele}")
