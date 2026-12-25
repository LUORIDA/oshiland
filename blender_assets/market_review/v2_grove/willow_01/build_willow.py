"""Build the approved riverside willow in Blender 5.2, in metres, with a ground-centre pivot."""
from pathlib import Path
from math import sin, cos, tau, pi, radians
from random import Random
import json
import struct
import bpy
import bmesh
from mathutils import Vector, Matrix

OUT = Path(__file__).resolve().parent
if not bpy.app.background:
    raise RuntimeError("Run with blender --background --python build_willow.py")
for obj in list(bpy.context.scene.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

rng = Random(6721)
rand = rng.uniform
UP = Vector((0, 1, 0))
# Author toward +Z. The bridgehead anchor is turned -22 degrees in world_v2.
FACING = Matrix.Rotation(radians(20), 3, 'Y')


class Surface:
    def __init__(self, node, slot):
        self.node, self.slot = node, slot
        self.points, self.faces, self.uv = [], [], []
        self.tones = []

    def vertex(self, p, u, v):
        x, y, z = FACING @ Vector(p)
        # Account for the footprint sink so surface roots stay visible in the ground cover.
        y = 1.043*y + .092
        self.points.append((x, -z, y))
        self.uv.append((u, 1-v))
        return len(self.points)-1

    def rings(self, rows):
        self.faces.append(rows[0][::-1])
        for a,b in zip(rows,rows[1:]):
            for j in range(len(a)):
                self.faces.append((a[j-1],a[j],b[j],b[j-1]))
        self.faces.append(rows[-1])

    def object(self):
        mesh = bpy.data.meshes.new(self.node)
        mesh.from_pydata(self.points, [], self.faces)
        assert not mesh.validate()
        layer = mesh.uv_layers.new(name='UVMap')
        for loop in mesh.loops:
            layer.data[loop.index].uv = self.uv[loop.vertex_index]
        if self.tones:
            values = mesh.uv_layers.new(name='Paint')
            for loop in mesh.loops:
                values.data[loop.index].uv = self.tones[loop.vertex_index]
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        assert all(e.is_manifold for e in bm.edges)
        assert min(f.calc_area() for f in bm.faces)>1e-9
        bm.to_mesh(mesh)
        bm.free()
        # Keep one vertex per twig joint and leaf ridge across adjacent faces.
        mesh.polygons.foreach_set("use_smooth", [True]*len(mesh.polygons))
        ob = bpy.data.objects.new(self.node,mesh)
        bpy.context.scene.collection.objects.link(ob)
        ob.data.materials.append(bpy.data.materials.new('Mat_'+self.slot))
        return ob


wood = Surface('WillowBentTrunkAndRoots','WillowBark')
leaf = Surface('WillowPendantLeafSprays','WillowSprays')
shade = Surface('Willow_CanopyShadowProxy','ShadowProxy')


def curve(nodes):
    p = [Vector(k) for k in nodes]
    pts = [p[0]]
    for i in range(len(p)-1):
        a,b,c,d = p[max(i-1,0)],p[i],p[i+1],p[min(i+2,len(p)-1)]
        for t in (.33,.67,1.0):
            pts.append(b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*b-3*c+d-a))))
    return pts


def branch(nodes, sides=8):
    # Transport a ring perpendicular to the curved limb. Twist the bark ridges at forks.
    path = curve(nodes)
    rows, length = [], 0.
    axis = Vector((0,0,1))
    phase = rand(0,tau)
    for i,k in enumerate(path):
        center,r = k.xyz,max(k.w,.013)
        if i:
            length += (center-path[i-1].xyz).length
        heading = (path[min(i+1,len(path)-1)].xyz-path[max(i-1,0)].xyz).normalized()
        if abs(axis.dot(heading))>.985:
            axis = Vector((1,0,0))
        side = heading.cross(axis).normalized()
        axis = side.cross(heading).normalized()
        ring = []
        for j in range(sides):
            a = tau*j/sides + .18*length
            ripple = 1 + .086*sin(a*5+phase-length*1.17)+.048*cos(3*a+length)
            pt = center + (cos(a)*axis+sin(a)*side)*r*ripple
            ring.append(wood.vertex(pt,j/sides,length*.47))
        rows.append(ring)
    wood.rings(rows)


branch([(0,-1.08,0,.47),(0,-.08,0,.49),(-.04,.31,.03,.402),
        (-.315,.78,.17,.364),(-.20,1.21,.123,.321),(.16,1.61,-.07,.289),
        (.45,2.04,-.142,.262),(.41,2.40,-.09,.223),(.14,2.93,-.10,.163),
        (.21,3.45,-.14,.139),(.34,4.21,-.09,.095),(.16,5.05,-.24,.056),
        (.17,5.65,-.23,.018)],16)
for i in range(10):
    a = tau*i/10+rand(-.17,.17)
    d = rand(.92,1.47)
    def root(r,y,w,twist):
        return (-.08+r*cos(a+twist),y,r*sin(a+twist),w)
    bend = .22*cos(4.3*i)
    knuckle = .28 + .074*sin(1.7*i)
    branch([(-.284+.08*cos(a),.83,.17+.08*sin(a),.13),root(.27,.49,.191,.15),
            root(.50*d,knuckle,.157,bend),root(.81*d,.134,.109,-bend*.45),
            root(1.02*d,.032,.063,-.11),root(1.13*d,-.35,.018,-.20)],8)

# Primary limbs create open windows over the stream. Shoot heads are tied to the last joint.
left = [(.41,2.23,-.04,.176),(.10,2.63,.02,.169),(-.50,2.96,.10,.147),
        (-1.12,3.05,.16,.107),(-1.80,2.94,.26,.081),(-2.23,3.17,.27,.044)]
branch(left,10)
right = [(.44,2.12,-.14,.144),(.97,2.53,.09,.115),(1.36,2.70,.17,.09),
         (1.57,3.00,.25,.047)]
branch(right,9)
branch([(0.18,2.97,-.09,.142),(.73,3.37,-.1,.115),(1.21,3.67,-.15,.09),
        (1.83,3.80,-.18,.058),(2.14,4.03,-.21,.031)])

def spray(pts, radius, drop, count, light=0.0):
    branch([(x,y,z,r) for (x,y,z),r in zip(pts,(.093,.071,.042,.018))],6)
    head = Vector(pts[-1])
    # Solid arched sprays carry the painted hanging twigs around each branch.
    for j in range(count+3):
        crest = j >= count
        a = j*2.399963+rand(-.32,.32)
        u,v = Vector((cos(a),0,sin(a))),Vector((-sin(a),0,cos(a)))
        span = radius*(rand(.85,1.24) if crest else rand(.43,1.18))
        end = drop*(rand(.42,.60) if crest else rand(.74,1.31))
        if head.x>1.5 and head.z>0 and u.z>0:
            span *= .74
            end *= .92
        if abs(head.x)<1.25:
            end *= .70 if head.z>0 else .84
        drift = rand(-.33,.33)
        highlight = light + .11*cos(a+2.45) + rand(-.135,.135)
        rise, bend = rand(.16,.33), rand(.42,.65)
        width, tilt = rand(.147,.245), rand(-.46,.46)
        swatch = rand(.025,.71)
        # Thin crowded inner sprays after drawing all random values so the
        # surviving branches, tips and colour swatches stay in place.
        if not crest and span < .50*radius:
            continue
        def shoot(t):
            reach = sin(min(1.,t/bend)*pi*.5)
            return (head + u*span*(reach-.095*t) + v*(t*drift+.048*sin(t*8)*reach)
                    + UP*(rise*reach*(1.-t)-end*t**1.36))
        rows, shadow = [], []
        for t, size in ((0,.16),(.09,.76),(.21,.92),(.34,1.),(.49,.91),(.68,.66),(.87,.48),(1.,.17)):
            p = shoot(t)
            forward = (shoot(min(t+.01,1.))-shoot(max(0.,t-.01))).normalized()
            out = forward.cross(v).normalized()
            side = out.cross(forward).normalized()
            angle = tilt * t
            r = size*width*(.91-.11*t)
            row = []
            for k in range(6):
                theta = tau*k/6
                across = r*cos(theta)
                delta = across*(side*cos(angle)+out*sin(angle))
                delta += .42*r*sin(theta)*(out*cos(angle)-side*sin(angle))
                row.append(leaf.vertex(p+delta,(1.+cos(theta))*.5,t))
                leaf.tones.append((.5+highlight,1.-swatch))
            rows.append(row)
            if j%2 == 0 and t<1.:
                shadow.append([shade.vertex(p+r*.51*(cos(b)*side+sin(b)*out),0,0)
                               for b in (0,tau/3,2*tau/3)])
        leaf.rings(rows)
        if shadow:
            shade.rings(shadow)

# Foreground, high crown, and over-water boughs. Leave the central lower fork open.
spray([(-1.80,2.94,.26),(-2.15,3.13,.25),(-2.43,3.37,.36),(-2.40,3.62,.41)],.64,2.08,18,.02)
spray([(-1.12,3.05,.16),(-1.48,3.39,.18),(-1.72,4.01,.07),(-1.77,4.31,.14)],.81,1.71,18,.06)
spray([(-.50,2.96,.10),(-.90,3.43,.24),(-1.14,4.04,.51),(-1.07,4.56,.66)],.68,1.90,16,.02)
spray([(.18,3.26,-.12),(-.30,3.90,.0),(-.61,4.72,.14),(-.41,5.34,.32)],.81,1.90,19,.04)
spray([(.34,4.21,-.09),(.16,4.85,-.22),(.09,5.40,-.17),(.16,5.73,-.23)],.86,1.56,21,.09)
spray([(.28,3.83,-.11),(.72,4.39,-.18),(1.05,4.91,-.33),(1.22,5.11,-.42)],.76,1.86,17,.015)
spray([(1.21,3.67,-.15),(1.65,3.76,-.16),(2.11,3.96,-.16),(2.19,4.12,-.20)],.72,1.65,18,-.06)
spray([(.73,3.37,-.1),(.85,3.80,.31),(1.34,4.43,.58),(1.41,4.85,.65)],.65,1.58,16,.06)
spray([(1.36,2.70,.17),(1.57,3.00,.25),(1.66,3.23,.39),(1.68,3.43,.47)],.61,1.86,18,-.018)
# Side and rear volume for the flying camera.
spray([(.15,2.88,-.10),(-.16,3.33,-.70),(-.35,3.93,-1.41),(-.26,4.66,-1.88)],.73,1.97,17,-.09)
spray([(-1.12,3.05,.16),(-1.34,3.22,-.46),(-1.77,3.68,-1.18),(-1.74,4.13,-1.36)],.63,1.77,16,-.06)
spray([(.73,3.37,-.10),(1.03,3.51,-.7),(1.35,3.78,-1.38),(1.44,3.94,-1.47)],.78,1.82,18,-.095)
spray([(.21,3.45,-.14),(.04,3.92,.45),(-.03,4.83,1.02),(-.21,5.24,1.19)],.67,1.34,15,.02)
spray([(-.50,2.96,.10),(-.82,3.21,.63),(-1.48,3.92,1.02),(-1.82,4.29,1.28)],.54,1.54,15,-.02)

# The high rear crown bridges two major limbs when viewed from the air.
spray([(.21,3.45,-.14),(.01,4.08,-.64),(-.45,4.51,-.91),(-.60,4.91,-1.02)],.78,1.34,12,-.03)
spray([(.73,3.37,-.1),(.96,3.85,-.55),(.77,4.27,-.88),(.68,4.46,-1.02)],.75,1.50,13,-.08)

for surface in (wood,leaf,shade):
    surface.object()
output = OUT/'qinglan_willow.glb'
bpy.ops.export_scene.gltf(filepath=str(output),export_format='GLB',export_image_format='NONE',
                          export_yup=True,export_texcoords=True,export_apply=True)
data = output.read_bytes()
doc = json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
assert not doc.get('images') and not doc.get('textures')
assert len(doc['meshes'])==3
for mesh in doc['meshes']:
    part, = mesh['primitives']
    assert 'TEXCOORD_0' in part['attributes']
    if mesh['name']=='WillowPendantLeafSprays':
        assert 'TEXCOORD_1' in part['attributes']
    coords = doc['accessors'][part['attributes']['POSITION']]
    print(mesh['name'],doc['accessors'][part['indices']]['count']//3,'triangles',coords['min'],coords['max'])
