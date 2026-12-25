"""青岚镇西坡民居。独立 Blender 进程制作，输出限定在当前评审目录。"""
import bpy
from pathlib import Path
from math import pi, sin, cos, tau, atan2
from mathutils import Vector, Matrix
from random import Random

HERE = Path(__file__).resolve().parent
TEX = HERE.parents[3] / "assets/textures/pixel"
OUT = HERE / "kit"
OUT.mkdir(exist_ok=True)
rng = Random(201)
rand = rng.uniform
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
house = bpy.data.collections.new("西坡民居 · 组合件")
scene.collection.children.link(house)
mats = {}


def rgb(h):
    return tuple((int(h[i:i+2],16)/255)**2.2 for i in (0,2,4)) + (1,)


def material(key, colors, texture=None, levels=(), glow=0):
    # 大色块以离散色阶绘制。材质使用本地共享纹理，存入 blend 后可独立打开。
    m = bpy.data.materials.new("Mat_"+key)
    mats[key] = m
    m.use_nodes = True
    tree = m.node_tree
    bs = tree.nodes.get("Principled BSDF")
    palette = colors.split()
    m.diffuse_color = rgb(palette[len(palette)//2])
    bs.inputs["Base Color"].default_value = m.diffuse_color
    bs.inputs["Roughness"].default_value = .95
    bs.inputs["Specular IOR Level"].default_value = .06
    if texture:
        im = tree.nodes.new("ShaderNodeTexImage")
        im.image = bpy.data.images.load(str(TEX / ("v2_"+texture+".png")), check_existing=True)
        im.interpolation = "Closest"
        im.location = (-740, 210)
        ramp = tree.nodes.new("ShaderNodeValToRGB")
        ramp.location = (-420, 210)
        r = ramp.color_ramp
        r.interpolation = "CONSTANT"
        r.elements.remove(r.elements[1])
        for i, (lev, shade) in enumerate(zip(levels, palette)):
            el = r.elements.new(lev) if i else r.elements[0]
            el.color = rgb(shade)
        tree.links.new(im.outputs["Color"], ramp.inputs[0])
        tree.links.new(ramp.outputs[0], bs.inputs["Base Color"])
    if glow:
        bs.inputs["Emission Color"].default_value = m.diffuse_color
        bs.inputs["Emission Strength"].default_value = glow
    return key


wood = material("DarkCedar","271917 3b2118 58301e 754127 985936 c28551","aged_walnut_wood",[0,.012,.025,.05,.083,.15])
trim = material("InnJoinery","3a2017 562c19 764021 95532b b3733d dc9650","aged_walnut_wood",[0,.014,.028,.048,.095,.16])
lime = material("InnLime","66523b 90724d b4936e d4b68d e5cfab f3e2c5","aged_lime_plaster",[0,.14,.28,.43,.52,.62])
roof = material("PixelTileRoof","262630 363744 474958 565b68 6a707a 888c96 b2af9e","roof_dark_tiles",[0,.006,.014,.028,.046,.075,.15])
ridge = material("RoofRidge","28252a 46444a 616067 818183 989798","aged_lime_plaster",[0,.22,.41,.54,.64])
stone = [material("Stone"+str(i),p,"aged_lime_plaster",[0,.24,.42,.54,.62]) for i,p in enumerate([
    "4a4844 66615c 827a6d a59c8d bdb3a0","474544 61605c 797874 95938b b2ac9e",
    "50473e 696052 8b7f6b b5a489 ccb89b","414044 595960 74747a 898a8a aaaa9e"])]
iron = material("Stall_Iron","372d27")
shade = material("Mortar","393531")
cap = material("FiredClay","4b4545")
gold = material("Brass","bf8145")
moss = material("Moss","798140")
paper = material("InnWindow","f5c782",glow=.75)
lit = material("LanternPaper","ff9b37",glow=1.44)
bamboo = material("LanternRib","be6225",glow=.6)
clay = material("Stall_JarClay","5c271a 7e3821 9f4626 b3542e c47245","aged_lime_plaster",[0,.31,.46,.56,.67])
walnut = material("Barrel","593620 774525 8c552b a96c39 c18f57","aged_walnut_wood",[0,.018,.038,.084,.16])
floor_mat = material("Backdrop","faecdb")


class Part:
    # 每个源件仅保留一个网格，材质分面。重复实例共用网格，可在编辑模式统一改形。
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.uv, self.keys = [], [], [], []

    def face(self, mat, ids, uv=None):
        self.keys.append(mat)
        self.f.append(ids)
        if uv is not None:
            self.uv.extend(uv)
            return
        a,b,c = [Vector(self.v[j]) for j in ids[:3]]
        n = (b-a).cross(c-a)
        i = max(range(3), key=lambda k: abs(n[k]))
        u,v = [(1,2),(0,2),(0,1)][i]
        if mat in (wood, trim,walnut):
            # 木纹沿构件长边，避开贴图上的相邻板缝。
            delta = lambda k: max(self.v[j][k] for j in ids)-min(self.v[j][k] for j in ids)
            if delta(u)<delta(v):
                u,v=v,u
            start = min(self.v[j][v] for j in ids)
            row = rng.randrange(12)
            self.uv.extend((self.v[j][u]*.32, (row+.11+(self.v[j][v]-start)*.78/max(.19,delta(v)))/12) for j in ids)
        elif mat==lime:
            self.uv.extend((self.v[j][u]*.39, .99-(self.v[j][v]-.54)*.465) for j in ids)
        else:
            du,dv = rand(0,.65),rand(.15,.31)
            self.uv.extend((du+(self.v[j][u]-a[u])*.45,dv+(self.v[j][v]-a[v])*.31+.21) for j in ids)

    def loft(self,mat,rings):
        start=len(self.v)
        n=len(rings[0])
        for ring in rings:
            self.v.extend(ring)
        self.face(mat,list(reversed(range(start,start+n))))
        for k in range(len(rings)-1):
            a=start+k*n
            for j in range(n):
                x,y=a+j,a+(j+1)%n
                self.face(mat,[x,y,y+n,x+n])
        self.face(mat,list(range(len(self.v)-n,len(self.v))))

    def box(self,mat,x,y,z,w,d,h,b=0):
        w,d,h=w/2,d/2,h/2
        b=min(b,w*.65,d*.65,h*.65)
        def ring(dz,r):
            a,c=w-r,d-r
            return [(x+i,y+j,z+dz) for i,j in [(-a,-c),(a,-c),(a,c),(-a,c)]]
        self.loft(mat,[ring(-h,b),ring(b-h,0),ring(h-b,0),ring(h,b)] if b else [ring(-h,0),ring(h,0)])

    def lathe(self,mat,x,y,profile,n=12):
        self.loft(mat,[[(x+r*cos(tau*i/n),y+r*sin(tau*i/n),z) for i in range(n)] for z,r in profile])

    def brick(self,x,y,z,w,d,h,mat,chip=.05):
        # 三圈不同轮廓让砖侧面、磨圆顶边和缺口都能受光。
        a,b=w/2,d/2
        cuts=[rand(.32,1.6)*chip for i in range(8)]
        outline=[(-a+cuts[0],-b),(a-cuts[1],-b),(a,-b+cuts[2]),(a,b-cuts[3]),
                 (a-cuts[4],b),(-a+cuts[5],b),(-a,b-cuts[6]),(-a,-b+cuts[7])]
        def ring(s,l):
            return [(x+u*s,y+v*s,z+l+rand(-.005,.005)) for u,v in outline]
        self.loft(mat,[ring(.97,0),ring(1,h-.032),ring(.93,h)])

    def finish(self):
        mesh=bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.v,[],self.f)
        mesh.update()
        uv=mesh.uv_layers.new(name="UVMap")
        uv.data.foreach_set('uv',[v for pair in self.uv for v in pair])
        keys=list(dict.fromkeys(self.keys))
        for key in keys:
            mesh.materials.append(mats[key])
        for face,key in zip(mesh.polygons,self.keys):
            face.material_index=keys.index(key)
        mesh.asset_mark()
        return mesh


def place(mesh,x=0,y=0,z=0,angle=0):
    obj=bpy.data.objects.new(mesh.name,mesh)
    house.objects.link(obj)
    obj.location=(x,y,z)
    obj.rotation_euler.z=angle
    return obj


# 石台和两级踏步。地基上口与柱底共用 0.55 米标高。
p=Part("01_Foundation")
p.box(shade,0,0,-.08,5.05,3.44,1.18)
for k in range(2):
    for sign in (-1,1):
        for count,span in [(8+k,5.29),(5+k,3.21)]:
            pitch=span/count
            for j in range(count):
                s=(j+.5)*pitch-span/2
                x,y,w,d=(s,sign*1.73,pitch-.01,.25) if span>4 else (sign*2.515,s,.25,pitch-.01)
                p.brick(x,y,k*.274,w,d,.274,rng.choice(stone),.024)
place(p.finish())
p=Part("02_EntrySteps")
for k in range(2):
    for j in (-1,1):
        p.brick(.403*j,-.19-k*.357,0, .8,.441,.53-.266*k,stone[2 if j==1 else 0],.043)
place(p.finish(),-1.16,-1.84)

p=Part("03_Pillar")
p.box(wood,0,0,.99,.21,.23,1.98,.012)
for z,w,d,h in [(.08,.27,.29,.16),(1.77,.29,.4,.09),(1.88,.34,.49,.12),(1.98,.37,.58,.09)]:
    p.box(trim,0,0,z,w,d,h,.014)
post=p.finish()
for x in (-2.48,-.18,2.48):
    for y in (-1.7,1.7):
        place(post,x,y,.55)
p=Part("04_EaveBeam")
p.box(wood,2.48,0,0,5.31,.28,.19,.015)
p.box(trim,2.48,-.012,-.107,5.35,.295,.036)
beam=p.finish()
place(beam,-2.48,-1.7,2.47)
place(beam,2.48,1.7,2.47,pi)

# 开间以左柱中心为原点，墙的两端预留半根柱宽。
def panel(name,width,style):
    part=Part(name)
    def wall(l,r,b=.55,t=2.46):
        part.box(lime,(l+r)/2,0,(b+t)/2,r-l,.157,t-b)
    if style=='door':
        wall(.1,.60)
        wall(2.04,width-.1)
        wall(.6,2.04,2.28)
        for x in (.673,1.967):
            part.box(trim,x,-.042,1.42,.15,.22,1.76,.012)
        part.box(wood,1.32,-.042,2.265,1.65,.24,.15,.013)
    else:
        part.box(wood,width/2,0,.613,width-.2,.2,.126,.009)
        if style=='window':
            wall(.1,.419)
            wall(width-.419,width-.1)
            wall(.419,width-.419,.66,1.055)
            wall(.419,width-.419,2.245)
            for z in (1.064,2.25):
                part.box(trim,1.33,-.046,z,2.04,.259,.12,.013)
            for x in (.44,2.22):
                part.box(wood,x,-.031,1.65,.102,.192,1.16,.01)
            part.box(paper,1.33,.014,1.655,1.73,.034,1.1)
            for i in range(1,11):
                part.box(trim,.48+i*1.7/11,-.049,1.65,.026,.06,1.08)
            for j in range(1,7):
                part.box(trim,1.33,-.055,1.12+j*1.07/7,1.74,.06,.03)
        else:
            wall(.10,width-.10,.66)
    return part.finish()

place(panel('05_DoorBay',2.30,'door'),-2.48,-1.7)
place(panel('06_WindowBay',2.66,'window'),-.18,-1.7)
place(panel('07_BlankBay230',2.30,'blank'),-.18,1.7,angle=pi)
place(panel('08_BlankBay266',2.66,'blank'),2.48,1.7,angle=pi)
p=Part("09_Door")
for i in range(6):
    p.box(wood,.095+.19*i,0,.83,.186,.085,1.66,.009)
for z in (.148,1.53):
    p.box(trim,.57,-.06,z,1.15,.066,.113,.012)
    for i in range(5):
        p.box(iron,.10+i*.233,-.1,z,.039,.026,.038,.006)
p.box(iron,.879,-.068,.84,.122,.066,.118,.009)
for i in range(16):
    a=tau*i/16
    p.box(gold if i in (6,7,8,9,10,11) else iron,.879+.08*cos(a),-.12,.758+.08*sin(a),.039,.033,.039,.005)
place(p.finish(),-1.73,-1.72,.55)

# 两侧山墙和顺坡的封檐板共用镜像旋转件。
def height(x,t):
    return 4.0 - 1.48*(1.36*t-.36*t*t) + .30*t*t*(abs(x)/3.14)**6

p=Part("10_Gable")
p.box(lime,1.70,0,1.52,3.2,.16,1.94)
for z in (.62,1.10,2.465):
    p.box(wood,1.70,0,z,3.29,.209,.146,.013)
p.box(wood,1.7,0,3.17,.153,.2,1.4,.01)
for j in range(20):
    x=j*.17
    def gable_section(t):
        return height(2.48,abs(t-1.7)/2.38)-.105
    for mat,half in ((lime,.078),(trim,.125)):
        rings=[]
        for u in (x,x+.17):
            top=gable_section(u)
            bottom=2.465 if mat==lime else top-.128
            rings.append([(u,-half,bottom),(u,half,bottom),(u,half,top),(u,-half,top)])
        p.loft(mat,rings)
gable=p.finish()
place(gable,2.48,-1.7,angle=pi/2)
place(gable,-2.48,1.7,angle=-pi/2)

# 屋面单张连续曲网，弧形截面随坡向走，瓦搭接与小缺损交给共享纹理。
p=Part("11_RoofSlope")
cols,rows=24,12
n=cols*6
for j in range(rows+1):
    t=j/rows
    for i in range(n+1):
        x=(i/n-.5)*6.28
        p.v.append((x,-2.38*t,height(x,t)+.089*sin(pi*i/6)**2))
for j in range(rows):
    for i in range(n):
        a=j*(n+1)+i
        u=i/96
        v=1-j*10/(15*rows)
        dv=10/(15*rows)
        p.face(roof,[a,a+n+1,a+n+2,a+1],[(u,v),(u,v-dv),(u+1/96,v-dv),(u+1/96,v)])
# 檐底和两条边沿封闭，保持侧看厚度。
for j in range(rows+1):
    t=j/rows
    for i in range(n+1):
        x=(i/n-.5)*6.28
        p.v.append((x,-2.38*t,height(x,t)-.106))
offset=(rows+1)*(n+1)
for j in range(rows):
    for i in range(n):
        a=offset+j*(n+1)+i
        p.face(wood,[a,a+1,a+n+2,a+n+1])
    for i in [0,n]:
        a=j*(n+1)+i
        ids=[a,a+offset,a+offset+n+1,a+n+1]
        p.face(ridge,ids if i==0 else ids[::-1])
for j in (0,rows):
    for i in range(n):
        a=j*(n+1)+i
        ids=[a,a+1,a+offset+1,a+offset]
        p.face(cap,ids if j==0 else ids[::-1])
for side in (-1,1):
    rings=[]
    for j in range(13):
        t=j/12
        x=3.093*side
        z=height(x,t)
        rings.append([(x+dx,-2.38*t,z+dz) for dx,dz in [(-.071,-.10),(.071,-.10),(.071,.119),(-.071,.119)]])
    p.loft(ridge,rings)
# 零星聚集的苔斑贴着瓦面走，不做悬空贴片。
lichen=Random(404)
for i,t in [(3,.77),(7,.21),(9,.34),(16,.61),(18,.79),(19,.23),(21,.33)]:
    for _ in range(9):
        xx=(i+lichen.uniform(.26,.71))/cols
        yy=t+lichen.uniform(-.039,.039)
        x=(xx-.5)*6.28
        phase=(xx*cols%1)*6
        k=int(phase)
        val=lambda m:sin(pi*m/6)**2
        wave=val(k)+(val(k+1)-val(k))*(phase-k)
        p.box(moss,x,-2.38*yy,height(x,yy)+wave*.089,.036,.042,.027)
slope=p.finish()
slope.transform(Matrix.Translation((0,0,-4)))
place(slope,z=4)
place(slope,z=4,angle=pi)

p=Part("12_TileEnds")
for i in range(cols):
    x=6.28*((i+.5)/cols-.5)
    z=height(x,1)
    for mat,y,r in ((ridge,-2.398,.102),(cap,-2.417,.076)):
        p.loft(mat,[[(x+r*cos(tau*k/10),dy,z-.008+r*sin(tau*k/10)) for k in range(10)]
                    for dy in (y+.061,y)])
    p.box(wood,x,-2.245,z-.14,.115,.267,.135,.009)
    p.box(trim,x,-2.383,z-.146,.071,.022,.071)
    p.box(ridge,x,-2.42,z-.012,.052,.018,.05)
ends=p.finish()
ends.transform(Matrix.Translation((0,2.38,-2.52)))
place(ends,y=-2.38,z=2.52)
place(ends,y=2.38,z=2.52,angle=pi)
p=Part("13_Ridge")
p.box(cap,0,0,4.067,5.98,.32,.186,.013)
for i in range(-7,8):
    p.brick(i*.381,0,4.074,.376,.367,.18,ridge,.028)
for x in (-2.927,2.927):
    p.brick(x,0,4.058,.372,.44,.335,ridge,.04)
    p.brick(x,0,4.365,.302,.334,.068,stone[0],.024)
crest=p.finish()
crest.transform(Matrix.Translation((0,0,-4)))
place(crest,z=4)

# 灯具原点位于吊点，陶罐和木桶可以直接移到其他房屋旁。
p=Part("14_Lantern")
p.lathe(iron,0,0,[(-.165,.012),(0,.012)],8)
p.lathe(lit,0,0,[(-.532,.089),(-.47,.143),(-.218,.143),(-.16,.089)],16)
for z in (-.554,-.173):
    p.lathe(wood,0,0,[(z,.106),(z+.04,.106)])
for z in (-.477,-.417,-.357,-.297,-.237):
    p.lathe(bamboo,0,0,[(z,.145),(z+.012,.145)],16)
for i in range(8):
    a=tau*i/8
    p.box(bamboo,.142*cos(a),.142*sin(a),-.346,.01,.01,.263)
lamp=p.finish()
for x in (-2.455,2.455):
    place(lamp,x,-2.137,2.42)
p=Part("15_Jar")
p.lathe(clay,0,0,[(0,.153),(.08,.2),(.33,.264),(.45,.23),(.55,.151),(.58,.181),(.622,.181),(.625,.132),(.521,.13)],16)
p.lathe(iron,0,0,[(.541,.13),(.555,.13)])
place(p.finish(),-.041,-2.204,.041)
p=Part("16_Bucket")
p.lathe(walnut,0,0,[(0,.172),(.44,.236),(.44,.197),(.051,.151)])
for i in range(12):
    a=tau*i/12
    p.loft(wood,[[(r*cos(a)+.006*cos(k*pi/2),r*sin(a)+.006*sin(k*pi/2),z)
                  for k in range(4)] for z,r in ((0,.172),(.44,.236))])
p.lathe(shade,0,0,[(.17,.176),(.182,.176)])
for z,r in ((.086,.194),(.37,.237)):
    p.lathe(iron,0,0,[(z,r),(z+.037,r+.003)])
place(p.finish(),1.939,-2.15,.041)

# 四种不规则整砖和两种半砖，底部嵌入土里。固定排布便于复用和编辑。
tiles=[]
for i in range(6):
    p=Part(f"17_Paver_{i+1}")
    p.brick(0,0,0,.603 if i<4 else .292,.428,.119,stone[i%4],.065 if i<4 else .043)
    if i in (1,3,5):
        for j in range(8):
            p.box(moss,rand(-.10,.1),rand(.115,.174),.119,rand(.018,.051),rand(.024,.056),.009)
    tiles.append(p.finish())
for j in range(15):
    y=(j-7)*.431
    for k in range(-6,7):
        x=k*.61+(j%2)*.305
        if abs(x)<2.37 and abs(y)<1.65:
            continue
        if (abs(y)>2.85 and (abs(x)>2.83 or rng.random()<.22)) or abs(x)>3.78 or (abs(x)>3.2 and abs(y)>2.19 and rng.random()<.65):
            continue
        half=abs(x)>3.35 and j%2==0
        if half:
            x-=.153 if x>0 else -.153
        obj=place(rng.choice(tiles[4:] if half else tiles[:4]),x,y,rand(-.091,-.069),rng.choice([0,pi])+rand(-.031,.031))
        obj.rotation_euler.x=rand(-.024,.024)
        obj.rotation_euler.y=rand(-.022,.022)

# 路沿的石缝草保留少量立体剪影，避免盖住砖的轮廓。
p=Part("18_SeamGrass")
for i in range(18):
    x,y=rand(-.12,.12),rand(-.046,.046)
    h,dx,dy=rand(.065,.20),rand(-.09,.09),rand(-.046,.046)
    p.loft(moss,[[(x+dx*t+cos(a)*r,y+dy*t+sin(a)*r,z) for a in (0,2.1,4.2)]
                 for t,r,z in ((0,.013,-.03),(.36,.017,h*.46),(1,.002,h))])
grass=p.finish()
for x,y in [(-3.36,-2.36),(-3.12,-2.61),(-2.58,-1.99),(-2.72,-2.06),(-.24,-2.53),
            (.8,-2.82),(2.52,-1.97),(2.7,-1.95),(2.69,-.49),(2.76,.48),
            (3.39,.67),(3.13,.65),(-3.4,.13),(-2.85,1.24),(2.75,1.94)]:
    place(grass,x,y,.047,rand(-.5,.5)).scale=(1,1,rand(.53,1.2))

# 门外只留入口定位，室内和切换逻辑交给独立场景。
entry=bpy.data.objects.new("EntryAnchor",None)
house.objects.link(entry)
entry.location=(-1.16,-2.75,.04)
entry.empty_display_type='ARROWS'
entry.empty_display_size=.21
entry["description"]="门前交互定位点，面向屋外为 Godot +Z"

def export(path,objects):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,
                              export_image_format='NONE',export_extras=True,export_cameras=False)

# 母版用原始局部坐标导出。组合文件保留实际摆放和共享网格关系。
for mesh in list(bpy.data.meshes):
    prototype=place(mesh)
    export(OUT/(mesh.name+'.glb'),[prototype])
    bpy.data.objects.remove(prototype,do_unlink=True)
export(HERE/'cottage_kit.glb',house.objects)

# 独立棚拍，地面和灯光不进导出件。
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.012))
ground=bpy.context.object
ground.name="PreviewGround"
ground.data.materials.append(mats[floor_mat])
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
cam.data.type="ORTHO"
def view(eye, target, span):
    cam.location=eye
    cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=span

view((6.3,-15,9.35),(0,0,1.84),10.17)
bpy.ops.object.light_add(type='SUN',location=(-5,-7,9))
sun=bpy.context.object
sun.rotation_euler=Vector((4,6,-10)).to_track_quat('-Z','Y').to_euler()
sun.data.energy=1.83
sun.data.angle=.36
sun.data.color=(1,.95,.87)
scene.world=bpy.data.worlds.new("BlueSky")
scene.world.color=(.79,.81,.90)
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.max_bounces=3
scene.cycles.use_denoising=True
scene.render.resolution_percentage=100
scene.render.resolution_x=1088
scene.render.resolution_y=864
scene.render.filter_size=.42
scene.view_settings.view_transform='Standard'
scene.render.image_settings.file_format='PNG'
scene.render.filepath=str(HERE/'cottage_front.png')
bpy.ops.object.select_all(action="DESELECT")
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            sp=area.spaces.active
            sp.region_3d.view_perspective='CAMERA'
            sp.overlay.show_overlays=False
            sp.shading.color_type='MATERIAL'
bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'qinglan_cottage.blend'))
bpy.ops.render.render(write_still=True)
sun.rotation_euler=Vector((4,-6,-10)).to_track_quat('-Z','Y').to_euler()
view((-10,14,8.1),(0,0,1.82),10.51)
scene.render.filepath=str(HERE/'cottage_rear.png')
bpy.ops.render.render(write_still=True)

# 用同一批网格排出拆件视图。只在原稿保存后重排，避免影响源文件。
for obj in house.objects:
    obj.hide_render=True
def display(name,x,y,scale=1.0,angle=-.18):
    mesh=bpy.data.meshes[name]
    ob=place(mesh,angle=angle)
    ob.scale=(scale,)*3
    bpy.context.view_layer.update()
    corners=[ob.matrix_world @ Vector(c) for c in ob.bound_box]
    ob.location=Vector((x,y,.01))-Vector(((max(c.x for c in corners)+min(c.x for c in corners))/2,
                     (max(c.y for c in corners)+min(c.y for c in corners))/2,min(c.z for c in corners)))
for args in [('11_RoofSlope',-1.88,4,.67),('13_Ridge',2.62,4.85,.64),
             ('12_TileEnds',2.62,3.36,.64),('05_DoorBay',-3.5,.38,.94),
             ('09_Door',-1.38,.38,1),('06_WindowBay',.93,.38,.94),('10_Gable',3.64,.38,.65),
             ('04_EaveBeam',-2.58,-1.43,.74),('03_Pillar',.14,-2,.84),
             ('14_Lantern',1.52,-2,2.6),('15_Jar',2.86,-2,1.7),('16_Bucket',4.14,-2,1.9),
             ('02_EntrySteps',-3.3,-3.74,1.32)]:
    display(*args)
for i in range(6):
    display('17_Paver_'+str(i+1),-1.4+i*1.16,-3.81,1.55)
sun.rotation_euler=Vector((3,5,-10)).to_track_quat('-Z','Y').to_euler()
scene.render.resolution_x=1240
scene.render.resolution_y=988
view((0,-15,14.8),(0,0,.61),10.94)
scene.render.filepath=str(HERE/'cottage_parts.png')
bpy.ops.render.render(write_still=True)

