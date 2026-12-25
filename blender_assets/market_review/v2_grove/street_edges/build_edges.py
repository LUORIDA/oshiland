"""青岚镇铺地延伸件。Blender 后台执行，源件以米为单位，+X 沿墙，-Y 朝街。"""
from pathlib import Path
from random import Random
from math import sin, cos, tau
import bpy
import bmesh

src = Path(__file__).resolve().parent
out = src.parents[3] / 'assets/models/kit/qinglan_pavers'
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
r = Random(904)
u = r.uniform
mats = []
for name, color in [('Stone1', (.31,.29,.25)), ('Stone3', (.18,.18,.16)),
                    ('Stone0', (.38,.32,.24)), ('Moss', (.15,.20,.05)),
                    ('Mortar', (.055,.043,.032))]:
    mat = bpy.data.materials.new('Mat_' + name)
    mat.diffuse_color = (*color, 1)
    mats.append(mat)

def start():
    global verts, faces, slots
    verts, faces, slots = [], [], []

def loft(points, base, top, mat, bevel=.009, inset=.91):
    n = len(points)
    x = sum(p[0] for p in points) / n
    y = sum(p[1] for p in points) / n
    k = len(verts)
    for z, scale in [(base,.98), (top-bevel,1), (top,inset)]:
        verts.extend((x+(a-x)*scale,y+(b-y)*scale,z) for a,b in points)
    faces.append(list(reversed(range(k,k+n))))
    for t in (k,k+n):
        for i in range(n):
            a,b = t+i,t+(i+1)%n
            faces.append([a,b,b+n,a+n])
    faces.append(list(range(k+2*n,k+3*n)))
    slots.extend([mat]*(2*n+2))

def stone(x,y,w,d,h,mat,base=-.06):
    a,b = w/2,d/2
    c = min(a,b)*u(.14,.38)
    loft([(x+dx,y+dy) for dx,dy in [(-a+c,-b),(a-c,-b),(a,-b+c),
        (a,b-c),(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c)]],base,h,mat)

def chips(x,y,count,scale):
    for i in range(count):
        a,b = x+u(-.29,.29)*scale,y+u(-.08,.08)*scale
        w = u(.018,.079)*scale
        ring = [(a+w*cos(j*tau/6),b+w*u(.45,.79)*sin(j*tau/6)) for j in range(6)]
        loft(ring,-.026,.012+w*.66,r.choice([0,1,2]),.012,.62)

def finish(name, row):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    used = sorted(set(slots))
    for index in used:
        mesh.materials.append(mats[index])
    for f,slot in zip(mesh.polygons,slots):
        f.material_index = used.index(slot)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    uv = mesh.uv_layers.new()
    for face in mesh.polygons:
        axis = max(range(3),key=lambda i: abs(face.normal[i]))
        for loop in face.loop_indices:
            v = mesh.vertices[mesh.loops[loop].vertex_index].co
            uv.data[loop].uv = (v[1 if axis==0 else 0]*.35, v[1 if axis==2 else 2]*.35)
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    obj.asset_mark()
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),use_selection=True,
        export_format='GLB',export_image_format='NONE',export_animations=False)
    obj.location.y = row*.8

# 两块断面之间留出真实裂隙，外轮廓与原整砖相同。
start()
loft([(-.3,-.14),(-.24,-.21),(.09,-.21),(.012,-.05),(-.056,.04),
      (-.11,.21),(-.26,.21),(-.3,.17)],0,.116,0,.016,.94)
loft([(.109,-.207),(.235,-.21),(.30,-.117),(.30,.17),(.22,.21),
      (-.088,.21),(-.036,.047),(.044,-.049)],0,.107,1,.014,.94)
finish('19_SplitPaver',0)

# 1.2 米滴水沟，两边错缝，暗槽略高于地面，避免与地形重合。
start()
stone(0,0,1.19,.20,.046,4)
for y,widths in [(-.132,[.41,.46,.33]),(.132,[.58,.62])]:
    x = -.60
    for w in widths:
        stone(x+w/2,y,w-.009,.104,u(.082,.101),r.choice([0,1]))
        x += w
for i in range(9):
    stone(u(-.52,-.30),u(.076,.102),u(.024,.06),.035,.095,3,.035)
finish('20_EaveChannel',1)

start()
for x in (-.43,-.06,.36):
    stone(x,u(-.018,.018),u(.23,.32),u(.12,.19),u(.055,.094),1)
chips(-.2,.06,12,1)
chips(.33,.042,6,.65)
for i in range(16):
    stone(u(-.49,-.33),u(-.05,.07),u(.022,.066),.039,u(.044,.079),3,-.01)
finish('21_FootingRubble',2)

start()
chips(.02,0,8,.81)
finish('22_LooseChips',3)
bpy.ops.wm.save_as_mainfile(filepath=str(src/'qinglan_street_edges.blend'))
