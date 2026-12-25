"""青岚镇客栈陈列。独立后台 Blender 进程运行，原点在底面中心，-Y 朝街。"""
from pathlib import Path
from math import sin, cos, pi, tau
from random import Random
import bpy, bmesh
from mathutils import Vector, Quaternion

root = Path(__file__).resolve().parent
kit = root / 'kit'
kit.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
rand = Random(426)
u = rand.uniform
palette = dict(oak='91532c', honey='bf8246', knot='63351f', soot='37232a',
    iron='36404e', steel='697585', edge='becada', brass='d49741', coal='1f202c',
    slate='504e57', brick='806359', ash='a49279', clay='9a472d',
    cord='d5ab68', bamboo='ac702f', flax='e3c38c', grain='ffdb80',
    red='b63529', wine='70282c', jade='318277', blue='324769', cream='ffebc0',
    ember='e33d12', hot='ffac28', moss='778347', glaze='35302d', celadon='507673', vermilion='ad2925', seal='661e18')
materials = {}
for key, value in palette.items():
    m = bpy.data.materials.new('Mat_Trade_' + key)
    rgb = tuple((int(value[i:i+2],16)/255)**2.2 for i in (0,2,4))
    m.diffuse_color = (*rgb,1)
    m.roughness = .86
    m.use_nodes = True
    bs = m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = (*rgb,1)
    bs.inputs['Roughness'].default_value = .83
    if key in ('ember','hot'):
        bs.inputs['Emission Color'].default_value = (*rgb,1)
        bs.inputs['Emission Strength'].default_value = 2 if key=='ember' else 4
    materials[key] = m

def add(key, pos, size, segments=0, taper=1, rot=None, bevel=0):
    bm = bmesh.new()
    if segments:
        bmesh.ops.create_cone(bm,cap_ends=True,cap_tris=False,segments=segments,
                              radius1=.5,radius2=.5*taper,depth=1)
    else:
        bmesh.ops.create_cube(bm,size=1)
    for v in bm.verts:
        v.co = Vector([v.co[i]*size[i] for i in range(3)])
    if bevel:
        bmesh.ops.bevel(bm,geom=list(bm.edges),offset=bevel,segments=1,affect='EDGES')
    mesh = bpy.data.meshes.new(key)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(key,mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(materials[key])
    obj.location = pos
    if rot:
        if isinstance(rot, Quaternion):
            obj.rotation_mode = 'QUATERNION'
            obj.rotation_quaternion = rot
        else:
            obj.rotation_euler = rot
    parts.append(obj)
    return obj

def box(k,x,y,z,w,d,h,b=.0,angle=0):
    return add(k,(x,y,z),(w,d,h),rot=(0,0,angle),bevel=b)

def disk(k,x,y,z,w,h,n=12,t=1):
    return add(k,(x,y,z),(w,w,h),n,t)

def rod(k,a,b,w,n=8,t=1):
    v = Vector(b)-Vector(a)
    add(k,(Vector(a)+Vector(b))/2,(w,w,v.length),n,t,v.to_track_quat('Z','Y'))

def finish(name, x, y, yaw=0):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    ob.name = ob.data.name = name
    ob.asset_mark()
    bpy.ops.export_scene.gltf(filepath=str(kit/(name+'.glb')),export_format='GLB',
        use_selection=True, export_image_format='NONE',export_animations=False)
    ob.location = (x,y,0)
    ob.rotation_euler.z = yaw
    parts.clear()

parts = []

# 单品在导出后才移至客栈局部坐标。前窗下原有陶器留在原位。
def mark(rows, width, front, z, ink):
    step = width/len(rows[0])
    for j,row in enumerate(rows):
        for i,c in enumerate(row):
            if c == '#':
                box(ink,(i+.5)*step-width/2,front,z+(.5*len(rows)-.5-j)*step,step*1.01,.008,step*1.01)

guest = ['.....##....','......#....','.##########','.#..#.....#','...######..','..##...#...','.##.###....','...##.##...','###.....###','..#######..','..#.....#..','..#######..']
room = ['.....##....','......#....','.#########.','.#.......#.','.#########.','.#...#.....','.##########','.#..#......','.#..######.','.#..#....#.','#..#.....#.','#.#....###.']
for s in (-1,1):
    box('knot',s*.236,0,.48,.068,.096,.946,.006)
    box('oak',s*.236,0,.046,.101,.447,.092,.008)
    rod('brass',(s*.236,-.19,.083),(s*.236,-.018,.323),.034)
box('soot',0,0,.584,.429,.067,.789,.011)
for z in (.178,.993):
    box('honey',0,0,z,.612,.113,.056,.006)
    for s in (-1,1):
        rod('brass',(s*.235,-.06,z),(s*.235,-.074,z),.034)
mark(guest,.265,-.035,.773,'grain')
mark(room,.265,-.035,.409,'grain')
box('red',.155,-.038,.27,.04,.009,.055)
finish('Inn_Welcome',1.678,-3.513,-.18)

for x in (-.628,.628):
    for s in (-1,1):
        rod('knot',(x*1.085,s*.166,.031),(x,s*.103,.444),.105,4)
        box('iron',x*1.08,s*.165,.036,.083,.092,.072,.004)
    box('oak',x,0,.381,.11,.399,.099,.009)
box('knot',0,0,.238,1.424,.081,.08,.008)
for s in (-1,1):
    box('oak',0,s*.103,.463,1.719,.202,.092,.013)
    box('honey',0,s*.199,.473,1.669,.016,.021)
    for x in (-.624,.624):
        disk('knot',x,s*.097,.511,.042,.005,6)
finish('Inn_Bench',-2.797,-3.956,.03)

def jar(scale, glaze, top):
    # 弧腹、缩颈、折边封泥与缚绳。
    rings=[(0,.34),(.048,.385),(.153,.468),(.38,.515),(.491,.479),(.576,.29),(.632,.238)]
    for (z,d),(z1,d1) in zip(rings,rings[1:]):
        disk(glaze,0,0,(z+z1)*scale/2,d*scale,(z1-z)*scale,14,d1/d)
    for z,d in [(.053,.395),(.49,.492),(.617,.296)]:
        disk('knot',0,0,z*scale,d*scale,.021*scale,14)
    disk(top,0,0,.651*scale,.367*scale,.095*scale,14,.83)
    disk('cord',0,0,.624*scale,.372*scale,.021*scale,14)
    for i in range(10):
        a=i*tau/10
        rod(top,(.164*cos(a)*scale,.164*sin(a)*scale,.635*scale),
            (.197*cos(a)*scale,.197*sin(a)*scale,u(.521,.573)*scale),.086*scale,4,.21)
    for s in (-1,1):
        rod('cord',(0,-.18*scale,.62*scale),(s*.081*scale,-.23*scale,.471*scale),.019*scale)
    add('vermilion',(0,-.253*scale,.347*scale),(.16*scale,.013,.16*scale),rot=(0,pi/4,0))
    add('grain',(0,-.262*scale,.35*scale),(.05*scale,.012,.05*scale),rot=(0,pi/4,0))
jar(1,'glaze','red')
finish('Inn_WineJar',2.361,-3.84,.17)
jar(1.51,'celadon','wine')
finish('Inn_WineVat',4.601,-1.922,-.4)
for i in range(14):
    a=tau*i/14
    add('honey' if i%3==1 else 'oak',(.259*cos(a),.259*sin(a),.314),(.058,.112,.626),
        rot=(0,0,a),bevel=.005)
for z in (.089,.502,.601):
    disk('iron',0,0,z,.593,.033,14)
disk('knot',0,0,.623,.556,.014,14)
for i in range(-2,3):
    box('oak',.102*i,0,.643,.097,.49-.042*i*i,.03,.004)
rod('knot',(-.306,0,.69),(.306,0,.69),.048)
for x in (-.271,.271):
    box('iron',x,0,.641,.056,.049,.134)
finish('Inn_Barrel',4.731,-2.731,.43)

# 酒箱带独立隔板和四只小坛，可以整箱重复堆叠。
for x in (-.179,.179):
    for y in (-.163,.163):
        disk('glaze',x,y,.216,.283,.343,10)
        disk('clay',x,y,.42,.279,.075,10,.58)
        disk('red',x,y,.471,.188,.067,10)
        disk('cord',x,y,.461,.195,.013,10)
box('knot',0,0,.028,.784,.716,.056,.005)
for s in (-1,1):
    for j in range(3):
        box('oak',0,s*.348,.109+j*.107,.781,.037,.095,.005)
        box('honey',s*.37,0,.109+j*.107,.034,.674,.095,.004)
    for x in (-.367,.367):
        box('knot',x,s*.361,.209,.063,.063,.413,.004)
        for z in (.091,.35):
            rod('brass',(x,s*.386,z),(x,s*.403,z),.022)
for x,y,w,d in [(0,0,.736,.025),(0,0,.026,.691)]:
    box('knot',x,y,.22,w,d,.37)
for y in (-.162,.162):
    box('oak',0,y,.535,.796,.079,.048,.004)
    for x in (-.369,.369):
        box('knot',x,y,.446,.044,.074,.148)
finish('Inn_WineCase',4.59,-.895,.0)

def repeat(name,x,y,z=0,yaw=0):
    ob=bpy.data.objects[name].copy()
    scene.collection.objects.link(ob)
    ob.location=(x,y,z)
    ob.rotation_euler.z=yaw
repeat('Inn_WineCase',4.59,-.895,.559,-.026)
repeat('Inn_WineCase',5.433,-1.044,0,.081)
repeat('Inn_WineJar',2.961,-3.911,0,-.127)
repeat('Inn_WineJar',2.73,-4.357,0,.22)
repeat('Inn_WineJar',5.357,-1.817,0,-.726)

# 旗杆和横挑共用底座，悬布单独导出并在上沿固定。
for z,w,h,k in [(.085,.521,.17,'slate'),(.215,.408,.104,'brick'),(.298,.286,.084,'soot')]:
    box(k,0,0,z,w,w,h,.018)
disk('knot',0,0,1.791,.109,3.059,10,.72)
for z in (.381,2.942,3.155,3.289):
    disk('brass',0,0,z,.131,.054,10)
rod('oak',(.163,0,3.096),(-1.247,0,3.096),.083)
rod('knot',(0,.025,2.687),(-.409,.025,3.096),.054)
rod('brass',(-1.212,0,3.096),(-1.356,0,3.096),.128,8,.15)
disk('brass',0,0,3.385,.132,.159,8,.08)
for x in (-.279,-.65,-1.021):
    box('red',x,-.042,3.032,.088,.04,.192,.006)
finish('Inn_Flagstand',-5.037,-3.65,.15)

wine=['.#..#########','..#...#..#...','......#..#...','....#########','#...#.#..#..#','.##.#.#..#..#','....##...####','....#.......#','..#.#.......#','..#.#########','.#..#.......#','.#..#.......#','#...#########']
verts=[]; faces=[]; slots=[]
cloth_keys=['wine','red','grain','cream','seal']
for j in range(32):
    for i in range(20):
        verts.append((-1.125+.05*i,-.067,2.974-.05*j))
for j in range(31):
    for i in range(19):
        if j>=28 and (i%4==3 or (j==30 and i%4!=1)):
            continue
        k=j*20+i
        faces.append([k,k+20,k+21,k+1])
        ink=1
        if i in (0,18) or j in (0,27) or j>=28: ink=0
        if i in (1,17) or j in (1,26): ink=2
        if 3<=i<=15 and 7<=j<20 and wine[j-7][i-3]=='#': ink=3
        if j in (4,22) and i in (5,8,9,10,13): ink=2
        if j in (3,5,21,23) and i==9: ink=2
        slots.append(ink)
mesh=bpy.data.meshes.new('Inn_WineFlag')
mesh.from_pydata(verts,[],faces)
mesh.update()
for key in cloth_keys:
    mat=materials[key].copy()
    mat.name='Mat_Trade_'+key+'_Silk'
    mat.use_backface_culling=False
    mesh.materials.append(mat)
for f,k in zip(mesh.polygons,slots):
    f.material_index=k
ob=bpy.data.objects.new('Inn_WineFlag',mesh)
scene.collection.objects.link(ob)
bpy.ops.object.select_all(action='DESELECT')
ob.select_set(True)
bpy.context.view_layer.objects.active=ob
ob.asset_mark()
ob.shape_key_add(name='Basis')
scene.frame_start=1
scene.frame_end=97
scene.render.fps=24
# 四个相位混合成四秒的循环，离横杆越远摆幅越大。
for n in range(4):
    key=ob.shape_key_add(name='Breeze_%s'%n)
    phase=tau*n/4
    for v,(x,y,z) in zip(key.data,verts):
        t=(2.974-z)/1.55
        wave=phase-4.2*t+2.7*x
        v.co.x+=t*t*(-.135+.09*sin(phase-2*t))
        v.co.y+=t*(-.085+.146*sin(wave)+.038*cos(14*x-2*phase))
        v.co.z+=t*t*(.039+.034*cos(wave))
    for i in range(5):
        key.value=float(n==i%4)
        key.keyframe_insert(data_path='value',frame=1+24*i)
scene.frame_set(1)
bpy.ops.export_scene.gltf(filepath=str(kit/'Inn_WineFlag.glb'),export_format='GLB',
    use_selection=True,export_image_format='NONE',export_animations=True,export_morph=True,
    export_animation_mode='SCENE')
ob.location=bpy.data.objects['Inn_Flagstand'].location
ob.rotation_euler.z=.15
scene.frame_set(18)

# 评审用像素颗粒置于单品导出之后，GLB 只保留可替换的色板材质。
for key, mat in materials.items():
    if key in ('hot','ember'):
        continue
    graph = mat.node_tree
    nodes = graph.nodes
    def connect(a, port, b, socket):
        graph.links.new(a.outputs[port], b.inputs[socket])
    coord = nodes.new('ShaderNodeTexCoord')
    mul = nodes.new('ShaderNodeVectorMath')
    mul.operation='MULTIPLY'
    mul.inputs[1].default_value = (67,67,67)
    connect(coord,'Object',mul,0)
    snap = nodes.new('ShaderNodeVectorMath')
    snap.operation='FLOOR'
    connect(mul,0,snap,0)
    stretch = nodes.new('ShaderNodeVectorMath')
    stretch.operation='MULTIPLY'
    stretch.inputs[1].default_value = (.09,.3,.35) if key in ('knot','oak','honey') else (.27,.27,.27)
    connect(snap,0,stretch,0)
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value=1
    connect(stretch,0,noise,'Vector')
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.interpolation='CONSTANT'
    ramp.color_ramp.elements.remove(ramp.color_ramp.elements[1])
    color = mat.diffuse_color[:3]
    for threshold, factor in [(0,.56),(.4,.81),(.49,1),(.56,1.24),(.64,1.44)]:
        el = ramp.color_ramp.elements.new(threshold) if threshold else ramp.color_ramp.elements[0]
        el.color = (*(c*factor for c in color),1)
    connect(noise,'Fac',ramp,'Fac')
    connect(ramp,'Color',nodes.get('Principled BSDF'),'Base Color')

# 接入现有街区母稿的客栈集合，仅用于组合展示。
with bpy.data.libraries.load(str(root.parent/'street_01/qinglan_street.blend'),link=False) as (data, dest):
    dest.collections=['market_inn']
inn=dest.collections[0]
inn.hide_render=False
inn.hide_viewport=False
scene.collection.children.link(inn)
for obj in inn.objects:
    if 'InnRoofShadow' in obj.name or 'InnLane' in obj.name:
        obj.hide_render=True
        obj.hide_set(True)
    if 'LanternPaper' in obj.name:
        for m in obj.material_slots:
            m.material=materials['hot']
# 还原正门现有匾额。
sign=bpy.data.materials.new('Existing sign')
sign.use_nodes=True
graph=sign.node_tree
image=graph.nodes.new('ShaderNodeTexImage')
image.image=bpy.data.images.load(str(root.parents[3]/'assets/textures/pixel/sign_inn.png'))
image.interpolation='Closest'
graph.links.new(image.outputs[0],graph.nodes.get('Principled BSDF').inputs['Base Color'])
bpy.ops.mesh.primitive_plane_add(size=1,location=(0,-3.369,3.71),rotation=(pi/2,0,0))
plaque=bpy.context.object
plaque.scale=(1.42,.46,1)
plaque.data.materials.append(sign)
box('ash',0,0,-.206,14.2,10.5,.4,.016)
stones = Random(485)
for j in range(4):
    bpy.ops.import_scene.gltf(filepath=str(root.parent/'cottage_01'/'kit'/f'17_Paver_{j+1}.glb'))
    tile=next(o for o in bpy.context.selected_objects if o.type=='MESH')
    stone=tile.data
    for k,m in enumerate(stone.materials):
        stone.materials[k]=materials['moss' if 'Moss' in m.name else ['ash','brick','ash','ash'][j]]
    bpy.data.objects.remove(tile,do_unlink=True)
    for row in range(17):
        for col in range(22):
            if (col*7+row*13+col*row*3+row//2)%4!=j: continue
            x=(col-10.5)*.613+(row%2)*.306
            y=(row-11.5)*.44
            if abs(x)<3.7 and y>-2.25: continue
            o=bpy.data.objects.new('ReviewStone',stone)
            bpy.context.collection.objects.link(o)
            o.location=(x,y,-.119)
            o.rotation_euler.z=pi*stones.randrange(2)
scene.world=bpy.data.worlds.new('Daylight')
scene.world.color=(.46,.49,.58)
scene.view_settings.view_transform='Khronos PBR Neutral'
def aim(o,focus):
    o.rotation_euler=(Vector(focus)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,w,size in [((-6,-10,12),1800,5),((9,-4,7),830,4)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=w
    lamp.data.shape='DISK'
    lamp.data.size=size
    aim(lamp,(0,-2,1.52))
bpy.ops.object.camera_add(location=(6.4,-19,7.25))
scene.camera=bpy.context.object
aim(scene.camera,(-.45,-2.3,1.83))
scene.camera.data.type='ORTHO'
scene.camera.data.ortho_scale=14.12
scene.render.engine='CYCLES'
scene.cycles.device='CPU'
scene.cycles.samples=5
scene.cycles.use_denoising=True
scene.render.resolution_x=1580
scene.render.resolution_y=810
scene.render.resolution_percentage=100
scene.render.filepath=str(root/'inn_front.png')
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.shading.color_type='MATERIAL'
        area.spaces.active.overlay.show_overlays=False
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(root/'qinglan_inn_props.blend'))
bpy.ops.render.render(write_still=True)
