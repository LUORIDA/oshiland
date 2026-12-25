"""用已定色的西坡民居原稿装配青岚镇街区，原模型和地图留在原处。"""
from pathlib import Path
from math import pi
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
MODELS = HERE.parents[3] / 'assets/models'
OUT = MODELS / 'qinglan'
OUT.mkdir(exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(HERE.parent/'cottage_01/qinglan_cottage_light.blend'))
scene = bpy.context.scene
source = bpy.data.collections['西坡民居 · 组合件']
kit = {obj.data.name: obj.data for obj in source.objects if obj.type == 'MESH'}
colors = {}
for mesh in kit.values():
    for mat in mesh.materials:
        if mat not in colors.values():
            key = mat.name.removeprefix('Mat_')
            colors[key] = mat
            mat.name = "Mat_West_" + key
cut = {}
for key,mat in colors.items():
    cut[key] = mat.copy()
    cut[key].name = 'Cut_' + mat.name

def part(group, mesh, name, location=(0,0,0), angle=0):
    obj = bpy.data.objects.new(name,mesh)
    group.objects.link(obj)
    obj.location = location
    obj.rotation_euler.z = angle
    return obj

def group_for(name):
    group = bpy.data.collections.new(name)
    scene.collection.children.link(group)
    return group

def batch(group,objects,name):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name

def publish(group):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in group.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(group.name+'.glb')),use_selection=True,
                              export_format='GLB',export_image_format='NONE',export_extras=True)
    group.hide_viewport = True
    group.hide_render = True

# 两个开间对调，让附楼入口避开西侧上坡。门扇和交互定位跟门洞一起移动。
def dwellings(east):
    group=group_for("inn_annex" if east else "hill_cottage")
    fixed=[]
    anchors=[]
    for template in source.objects:
        key=template.name.split('.')[0]
        x,y,z=template.location
        # 西坡两侧为地形坡脚，收回铺砖边界，只留门前的连续平地。
        if key.startswith(('17_', '18_')):
            if not east and (abs(x)>1.93 or y> -1.82):
                continue
            if east and (abs(x)>2.79 or y>2.40):
                continue
        obj=template.copy()
        group.objects.link(obj)
        if key in ('EntryAnchor','09_Door'):
            template.name='Source_'+key
            obj.name=key
            anchors.append((template,obj,key))
        if east:
            if key in ('05_DoorBay','09_Door','EntryAnchor','02_EntrySteps'):
                obj.location.x += 2.66
            elif key=='06_WindowBay':
                obj.location.x -= 2.30
            elif key=='03_Pillar' and abs(x)<1 and y<0:
                obj.location.x=.18
            elif key=='15_Jar':
                obj.location.x=.33
            elif key=='16_Bucket':
                obj.location.x=-1.96
        if key=='09_Door' or key=='14_Lantern' or obj.type=='EMPTY':
            continue
        fixed.append(obj)
    # 首件台基是合并目标，使用副本保留母版的共享网格。
    fixed.sort(key=lambda o:o.name.split('.')[0]!='01_Foundation')
    fixed[0].data=fixed[0].data.copy()
    batch(group,fixed,'AnnexExterior' if east else 'HillExterior')
    publish(group)
    for template,obj,key in anchors:
        obj.name=group.name+'_'+key
        template.name=key

dwellings(False)
dwellings(True)
source.hide_viewport=True
source.hide_render=True

# 屋面参数依次是半跨、坡深、脊高、落差、檐角抬高、坡度修正。
profiles={
    'shop_general':(2.94,2.58,3.90,1.40,.32,.36),
    'shop_blacksmith':(3.14,2.58,4.06,1.48,.32,.36),
    'market_courtyard_wall':(1.86,.47,1.94,.31,0,.28),
    'market_woodshed':(1.30,1.52,2.44,.60,0,0),
    'market_inn':(4.79,3.84,7.39,1.55,.44,.43),
}

def roof_group(group,profile,origin=0,back=True,lower=False):
    half,depth,peak,drop,lift,bend=profile
    inn=group.name=='market_inn'
    # 用原屋的曲线定位坡面，保留瓦片起伏、滴水和木椽的厚度。
    for key in ['11_RoofSlope','12_TileEnds','13_Ridge']:
        ridge=key=='13_Ridge'
        end=key=='12_TileEnds'
        if lower and ridge:
            continue
        mesh=kit[key].copy()
        if inn:
            for k,m in enumerate(mesh.materials):
                mesh.materials[k]=cut[m.name.removeprefix('Mat_West_')]
        for vert in mesh.vertices:
            x,y,z=vert.co
            u=abs(x/3.14)
            if ridge:
                vert.co=(x*half/3.14,y,z)
                continue
            t=1 if end else min(1,max(0,-y/2.38))
            old=.30*t*t*u**6
            dz=z-old if end else z+1.48*t*(1.36-.36*t)-old
            # 狭窄墙帽和柴棚缩小瓦当；大屋顶保留原有瓦高。
            scale=min(1,half/3.14)
            surface=-drop*t*(1+bend-bend*t)+lift*t*t*u**(7 if inn else 6)
            vert.co=(x*half/3.14,y*scale-depth if end else y*depth/2.38,surface+dz*scale)
        if not ridge and not end:
            for uv in mesh.uv_layers.active.data:
                uv.uv.y=1-(1-uv.uv.y)*depth/2.38
        mesh.update()
        label=('Lower' if lower else 'Main')+key
        part(group,mesh,label,(0,origin,peak))
        if back and not ridge:
            part(group,mesh,label+'Rear',(0,origin,peak),pi)

def remap_uv(mesh,kind):
    # 按实际构件长轴对齐木纹，正反两面沿用同一米制比例。
    uv=mesh.uv_layers.active or mesh.uv_layers.new()
    for poly in mesh.polygons:
        n=poly.normal
        axis=max(range(3),key=lambda i:abs(n[i]))
        a,b=((1,2),(0,2),(0,1))[axis]
        if kind in ('DarkCedar','InnJoinery'):
            edges=[mesh.vertices[j].co for j in poly.vertices]
            if max(v[b] for v in edges)-min(v[b] for v in edges)>max(v[a] for v in edges)-min(v[a] for v in edges):
                a,b=b,a
        for i in poly.loop_indices:
            v=mesh.vertices[mesh.loops[i].vertex_index].co
            if kind=='InnLime':
                coord=(v[a]*.39, .97-((v.z-.34)%3.0)*.31)
            elif kind=='PixelTileRoof':
                coord=(v.x*.224,1-abs(v.y)*.28)
            elif kind in ('DarkCedar','InnJoinery'):
                coord=(v[a]*.32,v[b]*.34)
            else:
                coord=(v[a]*.43,v[b]*.38)
            uv.data[i].uv=coord

def paving(group,span,start):
    # 台阶前只铺两排，避免盖住坡道和炉台。
    blocks=[]
    for row in range(2):
        for index in range(span-row):
            x=(index-(span-row-1)*.5)*.61
            k=(index*3+row)%4+1
            ob=part(group,kit[f'17_Paver_{k}'],'Paver',(x,-start-row*.435,-.098+.004*(index%3)),pi*(index%2))
            blocks.append(ob)
    blocks[0].data=blocks[0].data.copy()
    batch(group,blocks,'EntrancePavers')

def retrofit(name):
    group=group_for(name)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_scene.gltf(filepath=str(MODELS/(name+'.glb')))
    objects=list(bpy.context.selected_objects)
    for obj in objects:
        mesh=obj.data
        if obj.type!='MESH':
            continue
        original=mesh.materials[0].name.split('.')[0]
        key=original.removeprefix('Cut_').removeprefix('Mat_')
        if key in ('PixelTileRoof','RoofRidge') and name in profiles:
            bpy.data.objects.remove(obj,do_unlink=True)
            continue
        for col in list(obj.users_collection):
            col.objects.unlink(obj)
        group.objects.link(obj)
        # 保留客栈的 Cut_ 分组与投影体。镇门三段式屋檐保留原轮廓。
        alias={'CarvedStone':'Stone1','StepGranite':'Stone2','PixelStoneWall':'Stone0',
               'RoofRidge':'PixelTileRoof','Stall_DarkClay':'Stall_JarClay',
               'CamphorBark':'DarkCedar'}
        kind=alias.get(key,key)
        palette=cut if original.startswith('Cut_') else colors
        if name=='market_inn' and key in ('LanternPaper','Stall_Iron'):
            continue
        if key=='TownAtlasEmit':
            # 同一发光图集中还有铁匠铺炉膛，只修改前檐下的两盏灯。
            mesh.materials.append(colors['LanternPaper'])
            for face in mesh.polygons:
                if face.center.y < -1.80:
                    face.material_index=1
        elif kind in palette:
            mesh.materials[0]=palette[kind]
            remap_uv(mesh,kind)
    if name in profiles:
        shed=name=='market_woodshed'
        roof_group(group,profiles[name],.74 if shed else 0,not shed)
        if name=='market_inn':
            roof_group(group,(4.65,1.44,3.21,.59,.44,.43),-2.38,False,True)
    if name.startswith('shop_'):
        paving(group,7,2.61 if name=='shop_blacksmith' else 2.42)
    if name=='market_woodshed':
        paving(group,4,1.02)
    publish(group)

for model in [*profiles,'market_archway']:
    retrofit(model)
for col in bpy.data.collections:
    if col.name in profiles or col.name in ('market_archway','inn_annex','hill_cottage'):
        col.hide_viewport=col.name!='market_inn'
        col.hide_render=col.hide_viewport
for obj in list(scene.objects):
    if obj.type in ('CAMERA','LIGHT') or obj.name=='PreviewGround':
        bpy.data.objects.remove(obj,do_unlink=True)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='PERSP'
        area.spaces.active.region_3d.view_distance=15
        area.spaces.active.region_3d.view_location=Vector((0,0,3))
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'qinglan_street.blend'),copy=True)

