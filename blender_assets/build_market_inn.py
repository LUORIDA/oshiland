"""Three-bay street inn from market_inn_ref.png. Review by default, -- --game-export after approval."""
from pathlib import Path
from math import sin, cos, pi
from random import Random
from collections import defaultdict
import sys
import bpy
import bmesh
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import v2_architecture as arch
import build_mortal_market_from_triview as M
from build_market_stalls import mesh_object, material, vessel
arch.clear_export_scene()
export = "--game-export" in sys.argv
rng = Random(1212)
out = HERE / "market_review"
out.mkdir(exist_ok=True)
wood = M.flat_or_pbr("Mat_DarkCedar", "pavilion_wood", (.23,.12,.06), .5, export)
stone = M.flat_or_pbr("Mat_CarvedStone", "carved_stone", (.38,.36,.32), .5, export)
step_granite = M.flat_or_pbr("Mat_StepGranite", "carved_stone", (.34,.34,.36), .5, export)
tile = M.flat_or_pbr("Mat_RoofRidge", "roof_ceramic", (.14,.14,.15), .38, export)
plaster = M.flat_or_pbr("Mat_InnLime", "carved_stone", (.73,.61,.43), .24, export)
if not export:
    for mat, tint in [(tile,(.09,.095,.104)),(plaster,(.74,.60,.43)),(stone,(.40,.36,.29))]:
        nodes = mat.node_tree.nodes
        bs = nodes.get("Principled BSDF")
        src = bs.inputs["Base Color"].links[0].from_socket
        mix = nodes.new("ShaderNodeMixRGB")
        mix.inputs[0].default_value = .82
        mix.inputs[2].default_value = (*tint,1)
        mat.node_tree.links.new(src,mix.inputs[1])
        mat.node_tree.links.new(mix.outputs[0],bs.inputs["Base Color"])
trim = material("Mat_InnJoinery",(.155,.068,.028))
iron = material("Mat_Stall_Iron",(.055,.04,.028))
blue = material("Mat_Stall_Indigo",(.045,.089,.165))
ocher = material("Mat_Stall_Ochre",(.59,.25,.046))
pot = material("Mat_Stall_JarClay",(.24,.085,.04))
bowl = material("Mat_Stall_Celadon",(.57,.62,.49))
lamp = M.emit_mat("Mat_LanternPaper",(1,.49,.12),3.2)
paper = M.emit_mat("Mat_InnWindow",(1,.50,.16),.66)
# Batch by finish and edge radius before beveling, avoiding a Blender object per tile.
parts = defaultdict(lambda: ([],[]))
if export:
    roof_shadow = material("Mat_InnRoofShadow",(.1,.1,.1))
# The street facade and upper floor share a cutaway switch. Keep back walls,
# furniture and floor in the room pass. Both sets use the same Godot materials.
cut_materials = {}
def cut(mat):
    if mat not in cut_materials:
        clone = mat.copy()
        clone.name = "Cut_" + mat.name
        cut_materials[mat] = clone
    return cut_materials[mat]

def solid(mat, verts, faces, bevel=0):
    # Reuse the unbevelled structural solids in one shadow batch. The roof
    # underside has its own thinner shell following the raised eaves below.
    if export and mat in (wood, stone, plaster, paper):
        solid(roof_shadow, verts, faces)
    if export and mat in (wood, trim, plaster, paper):
        x0,y0,z0 = (min(p[k] for p in verts) for k in range(3))
        x1,y1,z1 = (max(p[k] for p in verts) for k in range(3))
        if (z0 >= 2.45 and (z1 > 3.1 or y1 < -2.25)) or (z1 > 1.0 and (y1 <= -2.0 or x0 >= 3.6 or z1 > 4.0)):
            mat = cut(mat)
    v,f = parts[mat,bevel]
    start = len(v)
    v.extend(verts)
    f.extend(tuple(start+i for i in face) for face in faces)
def box(mat,x,y,z,w,d,h,b=.012):
    pts=[(x+i*w/2,y+j*d/2,z+k*h/2) for k in (-1,1) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    solid(mat,pts,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],b)
def loft(mat,rings):
    n=len(rings[0])
    last=n*(len(rings)-1)
    faces=[tuple(reversed(range(n))),tuple(range(last,last+n))]
    for j in range(len(rings)-1):
        for i in range(n):
            a=j*n+i
            b=j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
    solid(mat,[p for row in rings for p in row],faces)
# Blender -Y faces the street. A real open hall sits behind the door.
box(stone,0,0,-.18,7.92,4.85,.98)
box(wood,0,0,.325,7.83,4.81,.07)
# Two compact chiseled dark-slate granite threshold steps (Mat_StepGranite, exact tread + dark shadow riser UVs!)
def add_inn_granite_steps():
    v, f, uvs = [], [], []
    uv_tread = (0.01, 0.508, 0.99, 0.992)
    uv_riser = (0.01, 0.008, 0.99, 0.492)
    def q(p0, p1, p2, p3, u):
        s = len(v)
        v.extend([p0, p1, p2, p3])
        f.append((s, s + 1, s + 2, s + 3))
        uvs.extend([(u[0], u[1]), (u[2], u[1]), (u[2], u[3]), (u[0], u[3])])
    for i in range(2):
        y, z, d, h = -2.99 + i * .36, .09 + i * .09, .39, .18 + i * .18
        slabs = 2
        sw = 2.52 / slabs
        for k in range(slabs):
            cx = -1.26 + (k + 0.5) * sw
            hx, hy, hz = (sw - 0.014) * 0.5, d * 0.5, h * 0.5
            P = lambda ix, iy, iz: (cx + ix * hx, y + iy * hy, z + iz * hz)
            q(P(-1,-1,-1), P( 1,-1,-1), P( 1,-1, 1), P(-1,-1, 1), uv_riser)
            q(P( 1, 1,-1), P(-1, 1,-1), P(-1, 1, 1), P( 1, 1, 1), uv_riser)
            q(P( 1,-1,-1), P( 1, 1,-1), P( 1, 1, 1), P( 1,-1, 1), uv_riser)
            q(P(-1, 1,-1), P(-1,-1,-1), P(-1,-1, 1), P(-1, 1, 1), uv_riser)
            q(P(-1,-1, 1), P( 1,-1, 1), P( 1, 1, 1), P(-1, 1, 1), uv_tread)
            q(P(-1, 1,-1), P( 1, 1,-1), P( 1,-1,-1), P(-1,-1,-1), uv_tread)
    ob = mesh_object("InnGraniteSteps", v, f, step_granite)
    uv = ob.data.uv_layers.new(name="UVMap")
    for face in ob.data.polygons:
        for li in face.loop_indices:
            uv.data[li].uv = uvs[ob.data.loops[li].vertex_index]
add_inn_granite_steps()
for sign in (-1,1):
    box(plaster,sign*3.82,0,1.69,.18,4.8,2.78)
    box(plaster,sign*3.82,0,4.41,.18,4.8,2.66)
    for row in range(2):
        for j in range(7):
            box(stone,sign*3.89,-2.04+j*.68,.147+row*.295,.16,.675,.293)
    for z in (.65,2.68,3.23,5.68):
        box(wood,sign*3.9,0,z,.19,4.96,.14)
    gable=[(-3.26,5.64),(3.26,5.64)]
    for j in range(8,-9,-1):
        t=abs(j)*.405/3.84
        gable.append((j*.405,7.30-1.55*(1.43*t-.43*t*t)))
    loft(plaster,[[(x,y,z) for y,z in gable] for x in (sign*3.74,sign*3.92)])
    for s in (-1,1):
        for j in range(4):
            points=[]
            for k in (j,j+1):
                t=.81*k/3.84
                z=7.23-1.55*(1.43*t-.43*t*t)
                points.append([(sign*x,s*k*.81,z+h) for x,h in [(3.89,0),(4.025,0),(4.025,-.12),(3.89,-.12)]])
            loft(wood,points)
    box(wood,sign*3.90,0,6.23,.19,.16,1.2)
    for j in range(4):
        box(stone,sign*(1.61+j*.64),-2.41,.15,.63,.23,.29)
        box(stone,sign*(1.61+j*.64),-2.41,.45,.63,.23,.29)
    box(plaster,sign*2.58,-2.3,.91,2.47,.17,.68)
    box(plaster,sign*2.58,-2.3,2.55,2.47,.17,.71)
    for dx in (-.99,.99):
        box(plaster,sign*2.58+dx,-2.3,1.72,.46,.17,1.10)
    box(wood,sign*2.58,-2.47,1.21,1.91,.43,.105)
box(plaster,0,2.33,1.69,7.7,.18,2.78)
box(plaster,0,2.33,4.39,7.7,.18,2.62)
box(plaster,0,-2.31,4.46,7.72,.17,2.54)
box(wood,0,-.46,3.17,8.1,5.94,.19)
for x in (-3.83,-1.28,1.28,3.83):
    for y in (-2.4,2.36):
        box(wood,x,y,3.06,.235,.24,5.48)
        box(stone,x,y,.31,.32,.34,.62)
    box(wood,x,-3.25,4.58,.18,.19,2.8)
    for z,y in ((5.65,-3.25),(5.73,2.4),(2.72,-2.49)):
        box(trim,x,y,z,.36,.55,.19)
        box(wood,x,y-.07,z+.16,.54,.73,.13)
for y,z in [(-2.45,2.6),(-3.35,3.23),(-3.26,5.60),(2.38,5.72),(2.38,3.16),(-2.4,5.59)]:
    box(wood,0,y,z,8.14,.19,.19)
def window(x,y,z,side):
    width = 2.04 if z>4 else 1.32
    box(paper,x,y,z,width,.045,1.23,0)
    for k in (-1,0,1):
        box(trim,x+k*width*.25,y+side*.048,z,.042,.054,1.24,0)
    for s in (-1,1):
        box(wood,x+s*(width*.5+.046),y+side*.045,z,.105,.18,1.41)
        box(wood,x,y+side*.052,z+s*.65,width+.32,.20,.115)
for x in (-2.56,0,2.56):
    window(x,-2.43,4.50,-1)
    window(x,2.45,4.50,1)
    window(x,2.45,1.72,1)
    for j in (-1,0,1):
        a=x+j*.739
        for sign in (-1,1):
            box(trim,a+sign*.195,-3.30,3.71,.052,.065,.44,0)
            box(trim,a,-3.30,3.71+sign*.195,.37,.065,.052,0)
        box(wood,a,-3.26,3.71,.116,.096,.122)
window(2.56,-2.39,1.78,-1)
for z in (3.36,3.7,4.065):
    box(wood,0,-3.245,z,7.84,.11,.087)
    for x in (-3.84,3.84):
        box(wood,x,-2.825,z,.11,.98,.087)
for x in (-3.84,3.84):
    for y in (-3.08,-2.79,-2.50):
        box(trim,x,y,3.71,.08,.064,.73,0)
if export:
    box(roof_shadow,0,0,7.46,8.84,.28,.31,0)
# Tile runs follow the roof cross-section, with the four outer corners gently raised.
for side,depth,origin,peak,drop,width,rows in [(-1,3.84,0,7.39,1.55,4.79,9),(1,3.84,0,7.39,1.55,4.79,9),(-1,1.44,-2.38,3.21,.59,4.65,3)]:
    def roof(x,t):
        return peak-drop*(1.43*t-.43*t*t)+.44*t*t*(abs(x)/width)**7
    for k in range(8):
        # Segmented underside and fascia, closed even where the eaves sweep up.
        def section(x):
            return [(x,origin+side*t*depth,roof(x,t)-h) for t,h in [(i/rows,.091) for i in range(rows+1)]+[(i/rows,.184) for i in reversed(range(rows+1))]]
        loft(cut(wood) if export else wood,[section(width*(k/4-1)),section(width*((k+1)/4-1))])
        # A recessed skin follows the eaves without repeating every tile in the CSM.
        if export:
            def shell(x):
                return [(x,origin+side*depth*t,roof(x,t)-h)
                        for t,h in [(i/rows,.012) for i in range(rows+1)] +
                                   [(i/rows,.098) for i in reversed(range(rows+1))]]
            loft(roof_shadow,[shell(width*(k/4-1)),shell(width*((k+1)/4-1))])
    count=round(width*5.45)
    pitch=2*width/count
    for i in range(count):
        x=-width+pitch*(i+.5)
        for j in range(rows):
            rings=[]
            for t,h in [(j/rows,0),((j+1)/rows+.005,.029)]:
                rings.append([(x+dx*pitch,origin+side*depth*t,roof(x,t)+dz+h) for dx,dz in
                              [(-.51,-.064),(.51,-.064),(.51,.016),(.36,.007),(.24,.076),(0,.105),(-.24,.076),(-.36,.007),(-.51,.016)]])
            loft(tile,rings)
        if i%2==0:
            box(trim,x,origin+side*(depth-.15),roof(x,1)-.155,.092,.37,.12)
    for x in (-width,width):
        loft(tile,[[(x+dx,origin+side*t*depth,roof(x,t)+h) for dx,h in [(-.077,-.115),(.077,-.115),(.077,.109),(-.077,.109)]] for t in (i/rows for i in range(rows+1))])
for i in range(17):
    box(tile,(i-8)*.55,0,7.53,.545,.32,.27,.021)
for x in (-4.64,4.64):
    box(tile,x,0,7.64,.34,.41,.37,.021)
# Lacquer lanterns, lifted ridge tips and double corbels. Keep all
# facade additions in the same exterior visibility group as the balcony.
for side in (-1,1):
    for x,y,z in [(side*3.92,-3.57,5.54),(side*1.28,-3.54,5.50),(side*3.66,-3.22,2.39)]:
        box(cut(wood),x,y+.23,z+.04,.105,.73,.12,0)
        box(cut(wood),x,y,z-.085,.033,.034,.24,0)
        vessel("Crimson silk",(x,y,z-.72),[(.01,0),(.16,.03),(.22,.16),(.22,.40),(.15,.54),(.01,.55)],lamp,12)
        for dz in (-.73,-.20):
            box(cut(trim),x,y,z+dz,.25,.25,.062,0)
        box(cut(trim),x,y,z-.825,.052,.05,.16,0)
    for j in range(5):
        box(trim,side*(1.49+.46*j),-3.30,3.72,.055,.086,.67,0)
    box(wood,side*1.28,-2.79,2.47,.25,.82,.16)
    box(wood,side*1.28,-2.63,2.33,.32,.60,.14)
    vessel("Wine store",(side*3.44,-3.13,0),[(.01,-.06),(.22,-.06),(.32,.37),(.25,.66),(.19,.70),(.01,.70)],pot,14)
    box(cut(trim),side*3.44,-3.13,.72,.37,.37,.07,0)
    box(cut(wood),side*2.74,-3.03,.25,.60,.55,.52)
    for dx in (-.23,.23):
        box(cut(trim),side*2.74+dx,-3.32,.25,.055,.06,.54,0)
# Tea counter, central table, benches, lamps and split cloth.
for x in (-1.26,1.26):
    start=set(bpy.context.scene.objects)
    M.add_ribbed_lantern(x,-2.91,1.82,2.36,lamp,iron,trim)
    for ob in set(bpy.context.scene.objects)-start:
        anchor=Vector((x,-2.91,1.82))
        ob.location=anchor+(ob.location-anchor)*1.56
        ob.scale*=1.56
for i in range(3):
    x=-2.58+(i-1)*.506
    box(blue,x,-2.555,2.02,.49,.041,.63+.04*(i%2))
    box(ocher,x,-2.581,1.77-.02*(i%2),.488,.012,.019,0)
box(wood,0,-.77,1.04,1.24,.72,.075)
for x in (-.51,.51):
    for y in (-1.04,-.50):
        box(wood,x,y,.69,.077,.077,.66)
for x in (-.92,.92):
    box(wood,x,-.75,.77,.39,.77,.082)
    for y in (-.99,-.51):
        box(wood,x,y,.56,.28,.064,.40)
for x,y,z in [(-3.09,-2.48,1.263),(-2.67,-2.48,1.263),(0,-.78,1.078)]:
    vessel("Tea jar",(x,y,z),[(.01,0),(.093,0),(.14,.12),(.13,.18),(.071,.22),(.10,.24),(.01,.24)],pot,14)
for x in (-2.31,-2.07):
    for i in range(3):
        vessel("Cup",(x,-2.51,1.264+i*.047),[(.005,0),(.050,0),(.092,.087),(.08,.09),(.01,.03)],bowl,12)
box(wood,3.96,-2.99,2.56,.078,.079,1.46)
box(wood,4.32,-2.99,3.075,1.11,.07,.07)
for x in (4.22,4.65):
    box(trim,x,-2.99,3.0,.03,.031,.15,0)
loft(ocher,[[(4.17,y,2.945),(4.73,y,2.945),(4.73,y,1.80),(4.45,y,2.035),(4.17,y,1.80)] for y in (-3.009,-2.974)])
# The split pennant carries a dark tea bowl and two rising wisps on both sides.
for y in (-3.018,-2.965):
    loft(blue,[[(4.26,d,2.48),(4.64,d,2.48),(4.55,d,2.32),(4.35,d,2.32)]
               for d in (y-.007,y+.007)])
    box(blue,4.45,y,2.29,.25,.014,.04,0)
    for x in (4.39,4.51):
        loft(blue,[[(x+dx+i,y+j,z) for i,j in [(-.019,-.007),(.019,-.007),(.019,.007),(-.019,.007)]]
                   for dx,z in [(0,2.53),(-.03,2.61),(.016,2.7),(0,2.77)]])
# Reverse side of the rear lattice and warm timber lining, visible through the open hall.
for x in (-2.56,0,2.56):
    window(x,2.207,1.72,-1)
for x in (-3.69,-1.28,1.28,3.69):
    box(wood,x,2.18,1.70,.15,.17,2.73)
for z in (.48,.96,2.58,3.02):
    box(wood,0,2.16,z,7.46,.14,.11)
    box(wood,-3.68,0,z,.14,4.6,.11)
for y in (-2.15,-.86,.70):
    box(wood,-3.68,y,1.70,.16,.16,2.70)
# Repeat the serving hatch's cedar sill and pottery between the hall posts.
for z in (1.03,1.62,2.21):
    box(wood,-3.45,-.08,z, .46,1.55,.08)
for y in (-.79,.63):
    box(wood,-3.44,y,1.31,.40,.075,1.90)
for y,z,r in [(-.52,1.07,.16),(-.13,1.07,.18),(.31,1.07,.14),(.33,1.66,.15)]:
    vessel("Tea jar",(-3.43,y,z),[(.01,0),(.72*r,0),(r,1.05*r),(.62*r,1.73*r),
                                  (.72*r,1.92*r),(.01,1.92*r)],pot,12)
    box(trim,-3.43,y,z+2*r,1.38*r,1.38*r,.16*r,.006)
for x,y,z,count in [(-3.43,-.51,1.66,4),(-3.43,-.18,1.66,2),
                    (-.34,-.86,1.078,1),(.33,-.66,1.078,1)]:
    for j in range(count):
        vessel("Cup",(x,y,z+j*.047),[(.006,0),(.05,0),(.093,.09),(.08,.094),(.006,.025)],bowl,12)
for x in (-2.48,2.48):
    box(wood,x,1.53,.99,1.22,.68,.095)
    for dx in (-.48,.48):
        for dy in (-.24,.24):
            box(wood,x+dx,1.53+dy,.65,.078,.078,.59)
    box(wood,x,.91,.71,.96,.27,.084)
    for dx in (-.35,.35):
        box(wood,x+dx,.91,.525,.095,.21,.33)
    vessel("Tea jar",(x-.22,1.55,1.038),[(.005,0),(.1,0),(.14,.14),(.085,.21),(.09,.25),(.005,.25)],pot,12)
    for dx in (.06,.32):
        vessel("Cup",(x+dx,1.46,1.038),[(.008,0),(.05,0),(.082,.08),(.07,.083),(.006,.02)],bowl,12)
if export:
    # The service hatch pottery belongs to the front wall, not the table.
    for item in bpy.context.scene.objects:
        if item.active_material in (pot,bowl) and item.location.y < -2.0:
            item.data.materials[0] = cut(item.active_material)
        elif item.active_material == trim:  # thin lantern hoops created by the shared helper
            item.data.materials[0] = cut(trim)
    paving = material("Mat_InnLane",(.32,.34,.33))
    for row in range(11):
        seam = rng.uniform(-.28,.28)
        for a,b in [(-.91,seam),(seam,.91)]:
            box(paving,(a+b)*.5,-3.48-row*.56,-.042+rng.uniform(-.004,.004),
                b-a-.024,.535,.15,.021)

for (mat,b),(v,f) in parts.items():
    ob=mesh_object(mat.name,v,f,mat)
    bm=bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(ob.data)
    bm.free()
    uv=ob.data.uv_layers.new()
    for face in ob.data.polygons:
        a=max(range(3),key=lambda i:abs(face.normal[i]))
        for li in face.loop_indices:
            co=ob.data.vertices[ob.data.loops[li].vertex_index].co
            uv.data[li].uv=tuple(co[k]*.39 for k in range(3) if k!=a)
    if b:
        bevel=ob.modifiers.new("Worn arris","BEVEL")
        bevel.width=b
        bevel.segments=1
        ob.modifiers.new("Normals","WEIGHTED_NORMAL")
objects=M.MS.consolidate("market_inn")
tris=sum(len(p.vertices)-2 for ob in objects for p in ob.data.polygons)
assert tris <= 60000, tris
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=str((M.MODELS_DIR if export else out)/"market_inn.glb"),export_format="GLB",use_selection=True,export_apply=True)
if not export:
    scene=bpy.context.scene
    scene.render.engine="BLENDER_EEVEE"
    scene.render.resolution_x,scene.render.resolution_y=1440,1080
    scene.render.resolution_percentage=100
    scene.view_settings.exposure=.55
    scene.world=bpy.data.worlds.new("Sky")
    scene.world.color=(.78,.73,.63)
    bpy.ops.mesh.primitive_plane_add(size=600)
    bpy.context.object.data.materials.append(material("Studio",(.68,.58,.46)))
    target=Vector((0,-.25,3.72))
    for loc,watts,size,color in [((-5,-9,13),2300,7,(1,.84,.68)),((8,-4,8),1050,5,(.87,.93,1)),((1,5,12),1850,6,(1,.95,.79))]:
        bpy.ops.object.light_add(type="AREA",location=loc)
        light=bpy.context.object
        light.data.energy,light.data.size,light.data.color=watts,size,color
        light.rotation_euler=(target-light.location).to_track_quat("-Z","Y").to_euler()
    bpy.ops.object.light_add(type="POINT",location=(0,-1.7,2.1))
    bpy.context.object.data.energy=75
    bpy.context.object.data.color=(1,.54,.2)
    bpy.ops.object.camera_add()
    cam=scene.camera=bpy.context.object
    cam.data.type="ORTHO"
    for label,loc,scale in [("preview",(9,-17,10.5),14.8),("front",(0,-18,4.5),11.9),("side",(16,-.25,5),12.3)]:
        cam.location=loc
        cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=scale
        scene.render.filepath=str(out/("market_inn_"+label+".png"))
        bpy.ops.render.render(write_still=True)
