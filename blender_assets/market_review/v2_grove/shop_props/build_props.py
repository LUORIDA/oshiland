"""青岚镇店前陈列。独立后台 Blender 进程运行，原点在底面中心，-Y 朝街。"""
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
    ember='e33d12', hot='ffac28', moss='778347')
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
# 铁砧、木墩、箍带与锻锤
disk('knot',0,0,.237,.525,.474,11,.86)
for i in range(11):
    a = i*tau/11
    rod(rand.choice(['oak','knot','honey']),(.234*cos(a),.234*sin(a),.02),
        (.196*cos(a),.196*sin(a),.467),.069,5,.82)
for z,w in [(.08,.532),(.39,.48)]:
    disk('iron',0,0,z,w,.059,11)
    for i in range(11):
        a=tau*i/11
        disk('steel',w*.493*cos(a),w*.493*sin(a),z,.024,.02,6)
disk('honey',0,0,.472,.442,.027,11)
box('iron',0,0,.514,.436,.326,.066,.016)
add('iron',(0,0,.598),(.42,.34,.14),4,.6,(0,0,pi/4))
box('steel',.02,0,.689,.54,.215,.106,.014)
box('edge',.02,0,.748,.55,.222,.028,.006)
rod('steel',(-.24,0,.687),(-.485,0,.722),.147,8,.11)
box('coal',.211,0,.763,.042,.042,.004)
rod('oak',(-.06,-.27,.648),(.045,.043,.81),.038)
box('soot',.047,.035,.816,.206,.088,.104,.014,-.32)
box('steel',.145,.003,.816,.035,.09,.096,.005,-.32)
finish('Smith_Anvil',-1.79,-.39,-.13)

# 带铜钉的兵器架，两柄长剑与两支长枪错落摆放
for x in (-.55,.55):
    box('knot',x,0,.062,.18,.53,.124,.018)
    box('oak',x,.07,.657,.095,.108,1.18,.009)
    box('brass',x,.07,1.244,.109,.121,.05,.006)
    for y in (-.21,.21):
        rod('knot',(x,y,.098),(x,.07,.43),.059,4)
for z in (.195,.871):
    box('oak',0,.014,z,1.24,.112,.107,.009)
    box('honey',0,-.045,z+.029,1.21,.009,.013)
    for x in (-.55,.55):
        rod('brass',(x,-.05,z),(x,-.066,z),.032)
for i,x in enumerate((-.38,-.135,.135,.38)):
    y=-.096
    if i in (0,3):
        h=1.51 if i==0 else 1.38
        rod('knot',(x,y,.136),(x,y,h),.047)
        disk('brass',x,y,h-.03,.068,.083,8)
        add('edge',(x,y,h+.11),(.126,.075,.235),4,.015)
        for j in range(4):
            rod('red' if j%2 else 'wine',(x,y,h-.064),
                (x+.061+j*.019,y-.03,h-.177-.023*j),.036,5,.39)
    else:
        z=1.043 if i==1 else .972
        add('edge',(x,y,(z+.16)/2),(.096,.048,z-.16),4,1.27)
        box('steel',x,y-.025,(z+.2)/2,.016,.009,z-.20)
        box('brass',x,y,z,.205,.065,.047,.012)
        disk('wine',x,y,z+.139,.055,.245,8)
        for j in range(5):
            disk('red' if i==1 else 'iron',x,y,z+.05+j*.043,.061,.019,8)
        disk('brass',x,y,z+.27,.083,.046,8)
    for z in (.195,.871):
        box('knot',x,y-.031,z,.125,.057,.049,.006)
        box('brass',x,y-.064,z,.044,.012,.044)
finish('Smith_WeaponRack',-1.36,.39,-.035)

# 方形炭炉为独立替换件，可与已有炉火分开使用。
for level in range(4):
    for s in (-1,1):
        for i in (-1,1):
            k = rand.choice(['brick','slate','brick'])
            z=.083+level*.157
            box(k,s*.345,.15*i,z,.157,.297,.154,.012)
            if s==1 or level==0 or level==3:
                box('brick',i*.132,s*.271,z,.26,.138,.154,.012)
box('coal',0,0,.29,.55,.46,.55)
box('ember',0,-.247,.315,.39,.017,.20)
for j in range(-2,3):
    box('iron',j*.082,-.275,.318,.028,.042,.247,.003)
box('iron',0,0,.65,.89,.732,.067,.013)
box('ember',0,0,.69,.72,.56,.036)
for i in range(7):
    for j in range(5):
        k = rand.choice(['hot','ember','hot']) if 1<=i<=5 and 1<=j<=3 else 'coal'
        box(k,(i-3)*.104,(j-2)*.11,u(.708,.754),.116,.103,.087,.018,u(-.3,.3))
rod('iron',(-.5,.02,.8),(.02,.026,.8),.043,4)
rod('hot',(.02,.026,.8),(.25,.03,.8),.048,4)
finish('Smith_CharcoalForge',-2.82,.19,.08)
# 篾条逐层收口，两侧提耳，不使用透明贴片。
def basket(w,h):
    disk('knot',0,0,h*.42,w*.72,h*.84,16,1.30)
    for j in range(9):
        d = w*(.74+.03*j)
        disk('bamboo' if j%2 else 'honey',0,0,(j+.5)*h/9,d,h/9*.95,16,1.036)
    for j in range(16):
        a = tau*j/16
        rod('cord' if j%3 else 'bamboo',(.365*w*cos(a),.365*w*sin(a),.012),
            (.512*w*cos(a),.512*w*sin(a),h),.019,5)
    for s in (-1,1):
        for j in range(6):
            def ear(a):
                return (s*w*.485,.079*cos(a),h+.085*sin(a))
            rod('bamboo',ear(pi*j/6),ear(pi*(j+1)/6),.021)
    disk('cord',0,0,h,w*1.067,.029,16)
    disk('knot',0,0,h+.015,w*.951,.014,16)

basket(.48,.318)
for j in range(36):
    a = j*2.4
    d = .031*(j**.5)
    add(rand.choice(['coal','coal','iron','slate']),(d*cos(a),d*sin(a),.429-d*.41),
        (u(.061,.115),.096,.094),5,.66,(u(-.7,.7),u(-.7,.7),a))
finish('Smith_CoalBasket',-2.69,-.595)
basket(.57,.363)
for j in range(27):
    a = j*2.4
    d = .044*(j**.5)
    z=.493-d*.36
    disk(rand.choice(['clay','red','honey']),d*cos(a),d*sin(a),z,.112,.091,8,.86)
    if j%3==0:
        rod('moss',(d*cos(a),d*sin(a),z+.04),(d*cos(a)+.048,d*sin(a),z+.057),.039,5,.1)
finish('Goods_BambooBasket',1.13,-.475)

# 木箱六面有板条，斜撑和包角。
for i in range(5):
    for z in (.024,.52):
        box('oak' if i%2 else 'honey',(i-2)*.169,0,z,.165,.57,.045,.004)
for s in (-1,1):
    for i in range(4):
        box('oak' if i%2 else 'honey',0,s*.259,.096+i*.119,.81,.044,.113,.004)
        box('oak',s*.398,0,.096+i*.119,.044,.49,.113,.004)
    for x in (-.375,.375):
        box('knot',x,s*.288,.274,.079,.044,.533,.005)
        for z in (.074,.473):
            box('iron',x,s*.313,z,.094,.017,.077,.004)
            rod('steel',(x,s*.321,z),(x,s*.337,z),.023)
    add('honey',(0,s*.298,.275),(.77,.034,.065),rot=(0,-.55,0),bevel=.004)
finish('Goods_Crate',1.32,.306)

# 木托架与三卷靛蓝、茜红、松石色布。端面显示布芯与镶边。
box('knot',0,0,.058,.93,.563,.105,.012)
for x in (-.424,.424):
    box('oak',x,0,.19,.073,.54,.24,.009)
for i,key in enumerate(['blue','red','jade']):
    x=(i-1)*.26
    z=.238
    rod(key,(x,-.322,z),(x,.322,z),.259,16)
    for s in [-1,1]:
        for t in (.208,.24):
            rod('cord',(x,t*s,z),(x,(t+.014)*s,z),.265,16)
        rod('cream',(x,.322*s,z),(x,.329*s,z),.18,16)
        rod(key,(x,.329*s,z),(x,.333*s,z),.148,16)
        rod('knot',(x,.333*s,z),(x,.346*s,z),.067,10)
    for j in range(4):
        box('grain',x,-.125+j*.083,z+.13,.043,.043,.008,0,pi/4)
finish('Goods_ClothRolls',1.32,.306)
bpy.context.object.location.z = .544

def sack():
    for z,h,d,t in [(0,.091,.39,1.29),(.091,.281,.503,.951),(.372,.122,.478,.86)]:
        disk('flax',0,0,z+h/2,d,h,11,t)
    for j in range(11):
        a=tau*j/11
        rod('cord',(.245*cos(a),.245*sin(a),.12),(.197*cos(a),.197*sin(a),.469),.021,5,.32)
    for z in (.15,.187):
        disk('clay',0,0,z,.508,.019,11)

sack()
disk('cord',0,0,.56,.414,.14,11,.344)
disk('knot',0,0,.637,.17,.048)
disk('flax',0,0,.696,.137,.076,11,1.78)
rod('bamboo',(-.02,-.079,.642),(.116,-.205,.465),.024)
finish('Goods_TiedSack',2.30,.31,-.23)
sack()
disk('cord',0,0,.493,.45,.045,11)
disk('grain',0,0,.524,.37,.026)
for j in range(77):
    a=j*2.4
    d=.019*j**.5
    box(rand.choice(['cream','grain','cord']),d*cos(a),d*sin(a),.59-d*.32,.044,.029,.026,0,a)
rod('knot',(.081,0,.551),(.215,.074,.774),.036)
finish('Goods_RiceSack',1.918,-.319)

# 仅陈列使用原铺地模型，不并入单品。
for i in range(4):
    bpy.ops.import_scene.gltf(filepath=str(root.parent / 'cottage_01' / 'kit' / f'17_Paver_{i+1}.glb'))
    tile = next(o for o in bpy.context.selected_objects if o.type=='MESH')
    mesh=tile.data
    for j,mat in enumerate(mesh.materials):
        mesh.materials[j] = materials['moss' if 'Moss' in mat.name else ['ash','slate','brick','ash'][i]]
    bpy.data.objects.remove(tile,do_unlink=True)
    for side in (-1,1):
        for row in range(5):
            for col in range(5):
                if (col+2*row+(1 if side>0 else 0))%4!=i:
                    continue
                o=bpy.data.objects.new('ReviewStone',mesh)
                bpy.context.collection.objects.link(o)
                o.location=(side*1.81+(col-2)*.61+(row%2)*.14,(row-2)*.434,-.119)
                o.rotation_euler.z=pi*rand.randrange(2)
floor = box('ash',0,0,-.176,200,200,.1)
floor.data.materials[0] = materials['ash'].copy()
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
scene.world=bpy.data.worlds.new('Warm studio')
scene.world.color=(.39,.41,.485)
scene.view_settings.view_transform='Khronos PBR Neutral'
def aim(o,focus):
    o.rotation_euler=(Vector(focus)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,energy,size in [((-3,-4,7),680,4),((4,1,6),390,3)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=energy
    lamp.data.shape='DISK'
    lamp.data.size=size
    aim(lamp,(0,0,0))
bpy.ops.object.camera_add(location=(2,-12,6.1))
scene.camera=bpy.context.object
aim(scene.camera,(0,0,.52))
scene.camera.data.type='ORTHO'
scene.camera.data.ortho_scale=7.74
scene.render.engine='CYCLES'
scene.cycles.device='CPU'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1440
scene.render.resolution_y=686
scene.render.resolution_percentage=100
scene.render.filepath=str(root/'shop_props.png')
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.shading.color_type='MATERIAL'
        area.spaces.active.overlay.show_overlays=False
bpy.ops.wm.save_as_mainfile(filepath=str(root/'qinglan_shop_props.blend'))
bpy.ops.render.render(write_still=True)
