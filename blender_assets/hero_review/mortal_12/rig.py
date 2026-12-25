"""凡人换装母版，沿用第九版动作。用 Blender 后台执行，Z 向上，-Y 朝前。造型单位为像素。"""
import bpy, json
from mathutils import Vector as V, Matrix as M
from math import sin, cos, tau, pi, sqrt, radians
from pathlib import Path
out=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.render.fps=24
tones={
 'rust':'321b29 582234 7e3036 a33e35 ca6044',
 'edge':'181526 241b29 322134 42293a 583144',
 'wine':'23192a 402034 652634 873337 ad4636',
 'gold':'50322b 925432 c68b4f f0bf75 fde4ac',
 'ink':'181823 191925 211d28 211d28 28222f',
 'hair':'171723 242230 322d39 433a42 5f5051',
 'shine':'2d2935 423942 54474b 716061 92726a',
 'skin':'904841 c97655 eba073 ffc790 ffe3b7',
 'lip':'6b3531 82443c 984f41 a15a46 ab6351',
 'ear':'874139 b95f4e d6785d ef9768 f9b17e',
 'eye':'2a1f2a 38212a 572e26 74402f 9a6244',
 'white':'b69678 dec3a2 ffe8c0 fff3de fff9e6',
 'coat':'1c2b40 284664 386586 548ca5 8bbcca',
 'fold':'1c293f 293e59 365e7c 497f99 719eae',
 'trim':'172236 26364a 334962 446582 61899d',
 'linen':'57433c 907866 c9ae87 ebd3a5 fff0c9',
 'wrap':'4b403f 827568 bca788 e4d2ae f7eacc',
 'pants':'191c2b 252a3c 343e54 48536a 5c7186',
 'boot':'161825 292531 3b3138 52403d 705647',
 'hide':'341f26 562f2a 85452f ac6541 d39157',
 'cord':'481f28 752e2c a84530 ce633a f09453',
 'brass':'5c3731 895232 c18a4a eab968 ffdf8c'}
mats={}
for k,row in tones.items():
    mat=bpy.data.materials.new(k)
    c=row.split()[3]
    mat.diffuse_color=(*[(int(c[i:i+2],16)/255)**2.2 for i in (0,2,4)],1)
    mats[k]=mat
rig=bpy.data.objects.new('凡人 · 动作母版',bpy.data.armatures.new('Humanoid'))
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active=rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
def bone(name,p,q,parent=None):
    b=rig.data.edit_bones.new(name); b.head=p; b.tail=q
    if parent: b.parent=rig.data.edit_bones[parent]
bone('Root',(0,0,0),(0,0,5))
bone('Hip',(0,0,39),(0,0,48),'Root')
bone('Spine',(0,0,48),(0,0,65),'Hip')
bone('Head',(0,0,65),(0,0,79),'Spine')
bone('Blink',(0,-4.69,73.12),(0,-4.9,74),'Head')
bone('Tail',(0,3.5,80.2),(0,7.7,76),'Head')
bone('Tip',(0,8.3,71.24),(-2,12,62),'Tail')
bone('Sash',(4,-2,48),(6,-4,35),'Hip')
for s,k in [(-1,'R'),(1,'L')]:
    bone('Arm'+k,(8*s,0,61),(9*s,0,49.85),'Spine')
    bone('Elbow'+k,(9*s,0,49.85),(9.5*s,-1,36),'Arm'+k)
    bone('Hand'+k,(9.5*s,-1,36),(9.5*s,-1,32),'Elbow'+k)
    bone('Leg'+k,(4.5*s,0,39),(4.5*s,0,21),'Hip')
    bone('Knee'+k,(4.5*s,0,21),(4.5*s,0,3),'Leg'+k)
    bone('Foot'+k,(4.5*s,0,3),(4.5*s,-5,2),'Knee'+k)
    bone('Hem'+k,(3*s,0,47),(4*s,0,35),'Hip')
bpy.ops.object.mode_set(mode='OBJECT')
rig.show_in_front=False
rig.data.display_type='STICK'
data={}
# 同一骨骼上的皮肤、布料、配件分别装到不同集合，0 表示露出对应素体。
slots={'Hair':['束发'],'Top':['交领衫','赤褐短褂'],'Wrap':['护臂'],'Belt':['腰封'],'Pants':['长裤'],'Boots':['短靴']}
for slot,choices in slots.items():
    initial=int(slot=='Hair')
    rig[slot]=initial
    rig.id_properties_ui(slot).update(min=0,max=len(choices),default=initial,description='0 卸下 / '+' / '.join(f'{i} {v}' for i,v in enumerate(choices,1)))
def garment(part,mat):
    if part=='Head':return 'Core' if mat in ('skin','ear') else 'Hair1'
    if part in ('Tail','Tip'):return 'Hair1'
    if part.startswith('Hand') or mat=='skin':return 'Core'
    if part.startswith('Foot') or mat=='boot' or (part.startswith('Knee') and mat=='hide'):return 'Boots1'
    if mat=='pants':return 'Pants1'
    if part=='Sash' or (part=='Hip' and mat in ('hide','cord')):return 'Belt1'
    if part.startswith('Elbow') or mat=='wrap':return 'Wrap1'
    return 'Top1'
override=None
def geom(mat,v,f):
    key=(override or garment(part,mat),part)
    vs,fs=data.setdefault(key,([],[])); start=len(vs)
    vs.extend(v)
    for face in f: fs.append(([start+i for i in face],mat))
def rings(mat,rows,n=12):
    vs=[];fs=[]
    for z,w,d,*xy in rows:
        x,y=xy or (0,0)
        for i in range(n):
            a=tau*(i+.5)/n
            vs.append((x+w*cos(a),y+d*sin(a),z))
    fs.append(list(reversed(range(n))))
    for j in range(len(rows)-1):
        for i in range(n):
            a=j*n+i; b=j*n+(i+1)%n
            fs.append([a,b,b+n,a+n])
    fs.append(list(range(len(vs)-n,len(vs))))
    geom(mat,vs,fs)
def ball(mat,x,y,z,w,d,h,n=10):
    rings(mat,[(z+h*sin(a),w*cos(a),d*cos(a),x,y) for a in (-1.47,-.93,-.46,0,.46,.93,1.47)],n)
def tube(mat,a,b,r,t=None,n=8):
    p=V(a); q=V(b); axis=(q-p).normalized()
    u=axis.orthogonal().normalized(); v=axis.cross(u)
    vs=[list(o+(cos(i*tau/n)*u+sin(i*tau/n)*v)*size) for o,size in [(p,r),(q,t if t!=None else r)] for i in range(n)]
    geom(mat,vs,[list(reversed(range(n))),list(range(n,2*n))]+[[i,(i+1)%n,(i+1)%n+n,i+n] for i in range(n)])
# 从定稿正面和纯侧面读取对应截面的左右界，换算到同一套骨骼坐标。
# 每行依次是图上纵坐标、正面左/右界、侧面后/前界。脚底为零点。
def hull(material,sections,side=1):
    rings(material,[((958-v)/11,(r-l)/22,(f-b)/22,side*((l+r)*.5-323)/11,(1230-(b+f)*.5)/11)
        for v,l,r,b,f in reversed(sections)],40 if part=='Head' and material=='skin' else 20)

part='Head'
# 面部从额头至下巴使用一个连续的壳，颌线向颈部后收；鼻尖单独做窄截面。
hull('skin',[(86,291,355,1197,1296),(110,279,367,1189,1306),(132,275,371,1188,1305),
 (149,276,370,1196,1301),(160,279,367,1198,1301),(167,281,365,1200,1303),(172,283,363,1206,1298),
 (182,288,358,1216,1299),(187,292,354,1223,1296),(192,298,348,1229,1297),(196,302,344,1236,1295),(204,312,334,1259,1291),(208,318,328,1273,1286)])
# 鼻梁从正中网格推出来，不在脸上叠另一层面。
for i,(x,y,z) in enumerate(data['Core','Head'][0]):
    if y<-5:
        v=958-11*z
        depth=max(0,1-abs(v-160)/22)*max(0,1-abs(x)/1.06)
        data['Core','Head'][0][i]=(x,y-depth*1.23,z)
hull('hair',[(51,311,335,1198,1250),(62,291,355,1173,1282),(78,273,373,1162,1300),(99,263,383,1158,1303),(119,262,384,1158,1281),(152,274,372,1166,1245),(175,288,358,1183,1228),(190,300,346,1197,1217)])
hull('hair',[(22,314,332,1172,1194),(28,303,343,1162,1206),(39,297,349,1156,1211),(56,298,348,1156,1214),(64,303,343,1162,1208)])
hull('cord',[(45,304,342,1155,1216),(51,296,350,1153,1218),(59,300,346,1155,1216)])
# 每一绺发束沿弧线逐渐变细，外缘和两侧保留体积。
def lock(rows,side=1,material='hair'):
    hull(material,[(v,323+x-w,323+x+w,f-d,f+d) for v,x,f,w,d in rows],side)
for s in (-1,1):
    lock([(71,26,1264,13,14),(90,42,1266,14,17),(115,55,1259,12,16),(139,60,1251,8,12),(161,62,1244,.55,1)],s)
    lock([(104,46,1260,9,11),(137,46,1258,7,10),(164,44,1252,6,8),(195,46,1248,4,5),(221,43,1255,.45,.7)],s)
    lock([(79,35,1270,7,8),(99,52,1273,10,12),(118,65,1263,5,6),(128,76,1256,.42,.6)],s)
    lock([(90,36,1224,9,12),(120,53,1216,8,13),(148,55,1202,5,7),(167,59,1193,.4,.6)],s)
    hull('ear',[(138,363,371,1220,1236),(145,363,378,1219,1240),(156,362,377,1224,1245),(169,361,368,1234,1242)],s)
lock([(65,-10,1272,11,13),(81,-19,1290,15,15),(102,-33,1290,13,16),(126,-47,1278,8,10),(142,-59,1261,.6,1)])
lock([(69,7,1288,12,13),(83,-2,1301,12,11),(100,-10,1307,10,9),(121,-12,1307,5,6),(143,-5,1309,.4,.6)])
lock([(65,12,1279,11,14),(79,21,1297,15,14),(92,34,1299,12,12),(110,42,1294,7,9),(136,48,1285,.6,1)])
lock([(74,24,1285,9,9),(93,36,1295,9,11),(112,51,1293,6,9),(131,59,1282,.4,.6)])
part='Tail'
hull('hair',[(56,309,335,1161,1190),(91,295,351,1145,1177),(126,294,352,1140,1171),(155,300,346,1129,1172),(167,302,344,1126,1169)])
tube('cord',(-1.08,4.1,81.2),(-3.7,10.87,74.6),.62,.48)
tube('cord',(-3.7,10.87,74.6),(-4.48,11.42,72.98),.48,.22)
part='Tip'
hull('hair',[(154,300,346,1130,1172),(184,304,344,1126,1158),(215,307,330,1124,1140),(239,312,322,1127,1137),(250,324,329,1143,1149)])
hull('hair',[(157,324,351,1152,1176),(203,339,356,1145,1156),(231,347,351,1160,1164)])
part='Spine'
hull('skin',[(163,298,348,1212,1261),(215,297,349,1213,1260),(259,287,359,1196,1266)])
hull('linen',[(207,298,348,1204,1254),(226,284,362,1200,1257),(277,289,357,1199,1280)])
hull('coat',[(221,294,352,1198,1250),(235,275,371,1191,1257),(251,228,418,1182,1277),
 (267,223,423,1176,1288),(302,242,404,1174,1295),(337,254,392,1180,1296),
 (376,268,378,1188,1297),(391,265,381,1185,1300),(404,273,373,1190,1296)])
# 背领和背部的受力折线，正面衣纹随胸骨一起转动。
for s in (-1,1):
    tube('fold',(s*3,2.45,65.9),(s*7.32,1.53,64.1),.82,.14)
    tube('fold',(s*5.81,3.2,59),(s*1.76,3.55,51.64),.15,.62)
    tube('trim',(s*2.67,2.02,66.6),(0,3.51,65.2),.63,.66)
part='Hip'
hull('pants',[(414,278,368,1193,1271),(497,266,380,1188,1273),(572,273,373,1193,1271)])
hull('hide',[(397,270,376,1181,1299),(417,272,374,1180,1298),(432,272,374,1179,1298)])
# 中襟跟随骨盆，压在左右开衩内侧。腰结独立于飘带。
hull('coat',[(418,274,372,1183,1293),(488,264,382,1172,1301),(536,260,386,1173,1302)])
ball('cord',3.45,-5.8,49.1,1.24,1.19,1.1)
part='Sash'
hull('cord',[(412,357,369,1291,1297),(417,350,378,1291,1306),(434,354,376,1290,1305),
 (513,361,380,1312,1321),(570,367,381,1329,1336)])
hull('cord',[(429,357,363,1293,1302),(516,348,362,1311,1320)])
for s,k in [(-1,'R'),(1,'L')]:
    x=s*4.5
    part='Hem'+k
    # 把裙摆做成贴合腰封的半圆片，前后中心略有交叠。
    vs=[];fs=[];steps=20
    for v,w,d,offset in [(556,85,87,8),(504,75,79,4),(457,63,69,1),(422,50,56,0)]:
        for i in range(steps+1):
            a=-tau*.25+tau*.5*i/steps
            vs.append((s*(cos(a)*w-2.1)/11,(sin(a)*d-offset-1.25*s-abs(sin(2*a))*6)/11,(958-v)/11))
    for j in range(3):
        for i in range(steps):
            a=j*(steps+1)+i
            fs.append([a,a+1,a+steps+2,a+steps+1][::s])
    geom('coat',vs,fs)
    part='Arm'+k
    hull('coat',[(248,390,402,1205,1234),(260,385,424,1187,1247),(281,385,430,1180,1253),
     (319,388,438,1176,1257),(336,389,446,1178,1256),(345,389,439,1180,1249)],s)
    hull('wrap',[(332,394,435,1187,1241),(366,393,436,1185,1238),(386,402,444,1186,1236),(409,405,440,1183,1237)],s)
    part='Elbow'+k
    hull('wrap',[(390,405,442,1184,1234),(410,400,448,1182,1238),(426,406,448,1189,1237),
      (449,409,450,1192,1240),(468,418,446,1201,1242),(518,417,446,1210,1242)],s)
    hull('trim',[(466,417,448,1200,1240),(477,418,448,1204,1243)],s)
    tube('trim',(s*11.01,-.24,44.04),(s*12.17,-.57,42.9),.39,.22)
    tube('trim',(s*11.23,-.34,44),(s*11.83,-.78,41.33),.35,.21)
    part='Hand'+k
    hull('skin',[(510,419,445,1212,1241),(529,410,447,1214,1251),(554,414,447,1221,1260),
     (573,411,436,1220,1257),(580,412,424,1233,1250)],s)
    tube('skin',(s*8.76,-.81,38.87),(s*7.86,-1.65,35.71),.61,.44)
    part='Leg'+k
    hull('pants',[(498,331,375,1195,1263),(559,332,390,1195,1263),(582,333,397,1189,1275),(615,334,400,1184,1278),
        (675,341,398,1181,1263),(700,347,403,1177,1261),(740,346,401,1174,1257)],s)
    part='Knee'+k
    hull('pants',[(691,347,400,1178,1261),(715,347,406,1174,1259),(737,343,404,1179,1252),
       (756,349,412,1174,1250),(770,345,417,1165,1253),(788,351,409,1170,1243),(811,356,403,1176,1233)],s)
    hull('boot',[(803,354,409,1170,1240),(826,355,410,1171,1237),(835,361,405,1178,1231),
       (877,367,403,1181,1229),(892,363,408,1177,1232),(934,365,405,1175,1234)],s)
    for z in (12.9,):
        rings('hide',[(z,2.61,3.08,s*5.32,2.06),(z+1.12,2.59,3.06,s*5.32,2.06)])
    part='Foot'+k
    hull('boot',[(895,371,404,1177,1232),(920,365,416,1171,1253),(941,364,432,1171,1290),(956,366,434,1170,1291)],s)
    hull('ink',[(949,365,434,1170,1291),(958,366,435,1170,1292)],s)

# 素体按覆盖范围分块。短褂露上臂，护臂只在穿长袖时包到肩下。
override='Hair0'
part='Head'
hull('skin',[(57,318,328,1225,1237),(64,298,348,1200,1274),(81,283,363,1185,1297),(105,275,371,1182,1309),(129,274,372,1183,1308),(141,275,371,1185,1298),(164,282,364,1190,1250),(186,298,348,1211,1245)])
override='Top0'
part='Spine'
rings('skin',[(48,4.3,3.4),(52,4.1,3.25),(56,4.8,3.65),(60,6.25,4.1),(62,6.9,3.7),(63.8,5.6,3.1),(65.4,2.4,2.45)],20)
override='Pants0'
part='Hip'
rings('pants',[(39.7,5.5,3.6),(43.5,5.55,3.85),(47.7,4.65,3.4),(49,4.42,3.38)])
# 没有腰封时填补原版衣裤之间的间隔。
override='Belt0'
rings('trim',[(47.3,4.96,3.85),(49.1,4.88,3.82),(50.7,4.7,3.72)])
for s,k in [(-1,'R'),(1,'L')]:
    part='Arm'+k
    override='ArmBare'
    rings('skin',[(54.8,1.56,1.91,s*8.34,1.1),(58,1.75,2.0,s*7.98,1.05),(61,2.02,2.55,s*7.32,.7),(62.7,1.57,2,s*6.96,.5),(63.5,.67,1.2,s*6.62,.4)])
    override='Wrap0'
    rings('skin',[(49.1,1.55,1.83,s*9.1,1.8),(52.7,1.85,2.14,s*8.72,1.67),(56.8,1.68,2,s*8.27,1.2)])
    part='Elbow'+k
    rings('skin',[(39.3,1.13,1.31,s*9.75,.24),(43,1.38,1.56,s*9.8,.64),(47.9,1.8,2.14,s*9.34,1.34),(51.3,1.46,1.84,s*9.07,1.7)])
    override='Pants0'
    part='Leg'+k
    rings('pants',[(35.7,2.69,3.68,s*3.13,0),(39,2.8,3.79,s*2.99,0),(43,2.64,3.66,s*2.81,0)])
    rings('skin',[(20,1.86,2.41,s*4.65,1.01),(24,2.01,2.6,s*4.25,.9),(32,2.38,3.21,s*3.46,.35),(38,2.45,3.25,s*3.08,.15)])
    part='Knee'+k
    rings('skin',[(12.7,1.82,2.38,s*5.15,1.97),(16.3,2.01,2.54,s*4.96,1.66),(22.6,1.79,2.42,s*4.65,1.08)])
    override='Boots0'
    rings('skin',[(1.6,1.35,1.62,s*5.78,2.38),(7.7,1.43,1.81,s*5.59,2.1),(14.6,1.85,2.35,s*5.18,1.92)])
    part='Foot'+k
    rings('skin',[(0,1.77,4.76,s*6.32,.29),(.98,1.84,4.81,s*6.28,.32),(2.25,1.58,3.3,s*6,1.44),(3.8,1.28,1.56,s*5.76,2.33)])
# 第二件上衣独立建模，右衽、深色滚边、短开衩。
override='Top2'
part='Spine'
rings('rust',[(49,4.9,4.05),(51,4.98,4.18),(53,4.67,3.99),(58,5.94,4.6),(61.6,7,4.36),(63.4,6.63,3.38),(65.5,2.92,2.88)],20)
rings('wine',[(50,5,4.12),(51.05,5.06,4.25)])
rings('edge',[(64.7,3.05,3.06),(66,2.87,2.94)])
for s in (-1,1):
    tube('wine',(s*4.83,2.99,60.5),(s*1.62,4.38,56.6),.42,.09)
    tube('wine',(s*4.68,1.48,52.6),(s*.88,4.12,51.2),.45,.14)
tube('wine',(4.57,-2.04,53.21),(-.53,-4.11,51.63),.51,.17)
for s in (-1,1):
    tube('edge',(s*2.43,-2.04,65.5),(s*.06,-4.41,59.4),.77,.79)
    tube('gold',(s*2.02,-2.6,65.38),(s*.02,-5.08,59.49),.19,.2)
    tube('wine',(s*6.38,-1,63.43),(s*5.43,-2,57.95),.68,.41)
tube('edge',(.16,-4.46,59.64),(-3.76,-2.82,50),.86,.72)
tube('gold',(.2,-5.07,59.6),(-3.54,-3.43,50),.18,.16)
for z in (57.5,55.6,53.7):
    tube('gold',(1,-4.37,z),(2.37,-3.86,z),.18)
part='Hip'
rings('rust',[(42,6.4,5.05),(45.5,5.8,4.65),(49.7,4.95,4.13)],20)
rings('wine',[(41.8,6.44,5.13),(43.1,6.26,5.02)],20)
override=None

# UV 只绑定静置网格，不按观察方向或三角形法线切换。
ref=bpy.data.images.load(str(out.parent/'mortal_05'/'concept.png'))
ref.pack()
def paint(mat,photo=False):
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    nodes.clear()
    link=mat.node_tree.links.new
    emit=nodes.new('ShaderNodeEmission')
    emit.inputs[0].default_value=mat.diffuse_color
    dest=nodes.new('ShaderNodeOutputMaterial');dest.location=(240,0)
    link(emit.outputs[0],dest.inputs[0])
    if photo:
        tex=nodes.new('ShaderNodeTexImage')
        tex.image=ref;tex.interpolation='Closest';tex.location=(-360,0)
        nodes.active=tex
        link(tex.outputs[0],emit.inputs[0])
for mat in mats.values():paint(mat)
art=bpy.data.materials.new('青岚 · 彩绘')
paint(art,True)

def uv(name,m,x,y,z):
    if slot.endswith('0') or slot in ('Top2','ArmBare'):return None
    u=323+11*x;v=958-11*z
    if name=='Head':
        if m=='skin' and y>-4.43:return 306+min(22,max(-3,4*x)),173+min(4,max(-3,x))
        if m=='skin':
            # 脸颊外缘延伸到耳前，锁住双眼距离、下巴尖和嘴线。
            w=max(5,min(34,35-max(0,v-154)*.49-max(0,v-180)*.52))
            u=323+min(w,max(-w,(9.61 if v>173 else 11.38)*x))
            return u,min(199,v)
        if m=='ear':return 1230-5*(y+.1),max(145,min(160,v))
        if m=='cord':return 323+x*5,51
        # 每绺头发只在同一块深色发片内取色，避免跨过画布底色与发绳。
        if v<47:return 329+min(12,max(-12,x*3)),74+2*y
        return 323+min(34,max(-34,7*x-2*y)),max(69,min(97,79+(v-77)*.19+1.55*y-1.24*x))
    if name in ('Tail','Tip'):
        if m!='hair':return None
        return 1153+x*3,118+(v-60)*.19
    if name=='Spine':
        if m in ('skin','linen'):return 323+x*7,min(259,max(212,v))
        if m!='coat':return None
        w=47 if v>361 else 58
        return 323+min(w,max(-w,x*10.9)),min(v,397)
    if name=='Hip' and m=='cord':return 364+5*(x-3.68),418-4*(z-49)
    if name=='Hip' and m=='hide':return 318+6*x,max(401,min(427,v))
    if name=='Sash':return 373+min(4,max(-4,(x-4)*3)),max(496,min(548,v))
    if name=='Hip' and m=='coat':return 321+x*4.72,max(435,min(v,549))
    if name.startswith('Hem'):
        return 322+(abs(x)-3.6)*5.94,max(434,min(551,v+y*1.38))
    if name.startswith('Arm') and m=='coat':
        return 411+min(10,max(-10,(abs(x)-8)*5+1.2*y)),max(277,min(v-3.8*y,335))
    if m=='wrap':
        return 428+min(12,max(-12,7*(abs(x)-9.45))),min(510,max(352,v))
    if name.startswith('Hand'):
        return 1237+min(15,max(-13,(-y-.48)*7.7+(abs(x)-9.45)*6)),max(528,min(572,v))
    if m=='pants' and name!='Hip':
        # 两条裤腿共用侧面布褶，沿腿围展开，避免正面阴影被拉成黑圈。
        mid=1228-min(20,max(0,(v-575)*.10))
        return mid+max(-24,min(24,-6.8*(y-1.5)+4.6*(abs(x)-4.8))),min(797,max(588,v+3.5*(abs(x)-4.7)))
    if m=='boot':
        return 383+min(15,max(-15,(abs(x)-5.4)*7-1.6*y)),min(945,max(827,v))
    return None

rest={b.name:b.matrix_local.copy() for b in rig.data.bones}
model={}
groups={}
for (slot,name),(verts,faces) in data.items():
    label=slot+'.'+name
    source=verts
    if name.startswith(('Leg','Knee','Foot')):
        sign=1 if name.endswith('L') else -1
        verts=[(x-sign*(min(1.35,max(0,(33-z)*.061))),y-min(2.07,max(0,(31-z)*.12)),z) for x,y,z in source]
    mesh=bpy.data.meshes.new(label)
    mesh.from_pydata(verts,[],[f for f,k in faces])
    keys=list(dict.fromkeys(k for f,k in faces))
    for k in keys:mesh.materials.append(mats[k])
    mesh.materials.append(art)
    layer=mesh.uv_layers.new(name='角色彩绘')
    for poly,(indices,m) in zip(mesh.polygons,faces):
        poly.use_smooth=True
        xy=[uv(name,m,*source[i]) for i in indices]
        if xy[0] is None or (name=='Spine' and m=='coat' and poly.center.y>1.64) or (name=='Head' and m=='skin' and poly.center.y>-.9):
            poly.material_index=keys.index(m)
            continue
        poly.material_index=len(keys)
        for idx,(u,v) in zip(poly.loop_indices,xy):
            layer.data[idx].uv=(u/1536,1-v/1024)
    mesh.update()
    ob=bpy.data.objects.new(label,mesh)
    if slot not in groups:
        group=bpy.data.collections.new(slot)
        scene.collection.children.link(group)
        groups[slot]=group
    groups[slot].objects.link(ob)
    if slot!='Core':
        prop='Top' if slot=='ArmBare' else slot[:-1]
        for channel in ('hide_render','hide_viewport'):
            driver=ob.driver_add(channel).driver
            var=driver.variables.new();var.name='choice'
            var.targets[0].id=rig
            var.targets[0].data_path=f'["{prop}"]'
            driver.expression='choice == 1' if slot=='ArmBare' else 'choice != '+slot[-1]
    ob.parent=rig
    group=ob.vertex_groups.new(name=name);group.add(list(range(len(verts))),1,'REPLACE')
    if name.startswith('Hem'):
        belt=ob.vertex_groups.new(name='Hip')
        for i,(_,_,z) in enumerate(verts):
            # 腰封处始终贴着骨盆，过渡到膝上方的自由下摆。
            mix=max(0,min(1,(48.2-z)/9))
            belt.add([i],1-mix,'REPLACE')
            group.add([i],mix,'REPLACE')
    mod=ob.modifiers.new('Rig','ARMATURE');mod.object=rig
    mesh.calc_loop_triangles()
    texcoords=[list(uv(name,m,*source[j])) if (uv(name,m,*source[j]) is not None and poly.material_index==len(keys)) else None for poly,(indices,m) in zip(mesh.polygons,faces) for j in indices]
    model[label]=[verts,[[*tri.vertices,faces[tri.polygon_index][1],*[texcoords[i] for i in tri.loops]] for tri in mesh.loop_triangles]]
T=M.Translation
def rot(angle,axis='X'):return M.Rotation(radians(angle),4,axis)
def pivot(p,r):return T(p)@r@T(-V(p))
def align(name,a,b):
    base=rig.data.bones[name]
    q=(base.tail_local-base.head_local).rotation_difference(V(b)-V(a))
    return T(a)@q.to_matrix().to_4x4()@T(-base.head_local)

# 以右侧视图设定 16 个姿势。每行是踝前后、离地量、脚尖俯角、上臂摆角、肘部屈曲。
# 前后距离以髋部为原点，负数为前。换脚相差半个周期。
# 每半周期 8 帧。支撑脚在地面匀速后移，摆动脚从支撑腿下方收回。
WALK=[
 (-13,0,-13,18,-12),(-10,0,-5,18,-11),(-7,0,0,16,-10),(-3,0,0,13,-10),
 (0,0,0,8,-11),(4,0,0,3,-13),(7,0,4,-3,-15),(10,0,10,-8,-17),
 (13,0,21,-12,-19),(14,.55,33,-13,-21),(12,1.6,34,-11,-23),(7.2,2.45,25,-7,-22),
 (.8,2.83,10,-2,-20),(-5.8,2.65,1,5,-17),(-11.3,1.5,-10,12,-15),(-13.8,.6,-16,16,-13)]
RUN=[
 (-12,0,-7,36,-55),(-4,0,0,34,-53),(5,0,5,29,-52),(14,0,20,21,-53),
 (20,.5,38,10,-55),(21.5,2.9,50,0,-59),(20,6.5,59,-9,-63),(17.2,9.6,61,-15,-65),
 (12.8,11.2,53,-17,-67),(7.3,10.9,38,-16,-68),(.9,9.6,24,-11,-68),(-5.1,8,13,-3,-66),
 (-10.4,6.1,4,7,-62),(-14.6,4.1,-4,18,-59),(-16.5,2.4,-10,28,-57),(-15,.96,-11,34,-56)]

def motion(clip,i):
    w=tau*i/16; c=cos(w); a=sin(w)
    run=clip=='run'; jump=clip=='jump'; walk=clip=='walk'
    punch=clip in ('punch1','punch2','punch3')
    breath=sin(w)
    bob=lean=twist=sway=trail=lift=roll=pelvis=0
    def sample_kf(pts):
        if i<=pts[0][0]: return pts[0][1]
        for idx in range(len(pts)-1):
            t0,v0=pts[idx]; t1,v1=pts[idx+1]
            if i<=t1:
                u=(i-t0)/max(1e-6,t1-t0)
                u=u*u*(3-2*u)
                return v0+(v1-v0)*u
        return pts[-1][1]
    if walk:
        # 触地、缓冲、经过、高位。重心先压向承重脚，后脚跟抬起时升高。
        bob=[-2.28,-2.42,-1.88,-1.26,-.83,-.71,-.97,-1.57][i%8]
        lean=2+.58*sin(w*2);twist=5.2*cos(w-.27);sway=.84*sin(w+.04)
        pelvis=-6*cos(w-.05);roll=1.65*sin(w)
        trail=6+3.2*sin(w*2-.38)
    elif run:
        # 日常小跑，前四帧着地承重，后四帧蹬离地面。
        bob=[-1.68,-3.1,-3.46,-2.55,-1.18,.24,.72,.03][i%8]
        lean=9.4+1.5*sin(w*2-.3);twist=8.1*cos(w+.22);sway=.68*sin(w+.4)
        pelvis=-7.8*cos(w+.31);roll=2.6*sin(w+.44)
        trail=19+5*sin(w*2-.22)
    elif jump:
        bob=[-.5,-3,-7,-5,0,1,2,2,2,2,2,1,0,-6,-3,-.5][i]
        lean=[0,9,25,18,3,-3,1,8,14,16,13,9,8,26,14,2][i]
        lift=[0,0,0,0,1,5,9,12,13,12,10,6,1,0,0,0][i]
        trail=[0,9,22,12,-8,-5,3,7,16,29,41,49,57,52,26,5][i]
        lean*=.56; lift*=.69; trail*=.55; twist=lift*.51
    elif punch:
        # 凡人拳脚三连：发力峰值对齐命中窗(第 4~7 帧)，支撑脚落地不浮空，位移由控制器负责。
        if clip=='punch1':
            # 左直拳：左脚前探踏稳，蓄力右拧后迅速左肩前送出直拳，右手护颌。
            bob=sample_kf([(0,-.8),(2,-2.2),(5,-2.9),(7,-2.4),(11,-1.2),(15,-.4)])
            lean=sample_kf([(0,2.5),(2,4.5),(5,10.5),(7,9.0),(11,4.0),(15,1.5)])
            pelvis=sample_kf([(0,2),(2,7),(5,-12),(7,-10),(11,-3),(15,0)])
            twist=sample_kf([(0,4),(2,12),(5,-22),(7,-18),(11,-6),(15,-3)])
            sway=sample_kf([(0,.4),(2,-.4),(5,.8),(7,.5),(15,.4)])
            roll=sample_kf([(0,0),(2,-2.0),(5,2.5),(11,.5),(15,-.5)])
            trail=sample_kf([(0,3),(2,5),(5,24),(8,18),(12,7),(15,2)])
        elif clip=='punch2':
            # 右勾拳：重心压向前脚，右胯发力带动右臂横勾扫过中线，左臂收护。
            bob=sample_kf([(0,-1.4),(2,-2.6),(5,-3.5),(7,-3.1),(11,-1.5),(15,-.5)])
            lean=sample_kf([(0,4),(2,6),(5,11.5),(7,10.0),(11,4.5),(15,1.5)])
            pelvis=sample_kf([(0,-6),(2,-14),(5,16),(7,14),(11,4),(15,0)])
            twist=sample_kf([(0,-10),(2,-25),(5,30),(7,26),(11,7),(15,-3)])
            sway=sample_kf([(0,.6),(2,-1.0),(5,1.1),(7,.8),(15,.4)])
            roll=sample_kf([(0,.8),(2,2.5),(5,-3.2),(11,-.8),(15,-.5)])
            trail=sample_kf([(0,5),(2,8),(6,28),(9,20),(12,8),(15,2)])
        else:
            # 重拳：深沉蓄力拉拳至腰侧，蹬后脚转胯拧身直轰重拳，左拳回扯蓄劲(一出一收)。
            bob=sample_kf([(0,-1.4),(3,-4.4),(6,-3.8),(8,-3.2),(12,-1.5),(15,-.5)])
            lean=sample_kf([(0,3.5),(3,5.0),(6,15.5),(8,13.5),(12,5.0),(15,1.5)])
            pelvis=sample_kf([(0,-8),(3,-18),(6,22),(8,18),(12,5),(15,0)])
            twist=sample_kf([(0,-12),(3,-30),(6,34),(8,28),(12,8),(15,-3)])
            sway=sample_kf([(0,.5),(3,-1.2),(6,1.2),(8,.9),(15,.4)])
            roll=sample_kf([(0,0),(3,3.5),(6,-4.2),(12,-1.0),(15,-.5)])
            trail=sample_kf([(0,4),(3,-5),(6,36),(9,26),(13,9),(15,2)])
    else:
        bob=-.25+.11*breath;lean=1.1+.43*breath;twist=-3.6-.7*breath;sway=.59+.13*breath;trail=2.1*sin(w-.38);roll=-.7
    root=T((sway,0,bob))
    hip=root@pivot((0,0,39),rot(pelvis,'Z')@rot(roll,'Y'))
    chest=root@pivot((0,0,48),rot(lean)@rot(twist,'Z')@rot(-roll*.7,'Y'))
    head=chest@pivot((0,0,65),rot(roll*.63,'Y')@rot(-twist*.84,'Z')@rot(-lean*.81-6.5))
    pose={'Root':M.Identity(4),'Hip':hip,'Spine':chest,'Head':head}
    pose['Blink']=head
    pose['Tail']=head@pivot((0,3.5,80.2),rot(trail*.70)@rot(5*sin(w),'Y'))
    flex=(18 if run else 8 if walk else 4)*sin(w*2-1.48)
    pose['Tip']=pose['Tail']@pivot((0,8.3,71.24),rot(trail*.24+flex)@rot(7*sin(w-.7),'Y'))
    # 飘带在左腿前方，由左侧衣摆决定最小抬起幅度。
    for s,k in [(-1,'R'),(1,'L')]:
        x=4.5*s; y=0; z=3; toe=0; dx=1.07*s
        arm=0; elbow=0; flare=0; arm_yaw=0; arm_push=0
        if walk or run:
            j=(i+(8 if s<0 else 0))%16
            y,clearance,toe,swing,elbow=(RUN if run else WALK)[j]
            # 以鞋跟或前掌为支点滚动，鞋尖着地时不能把整只脚埋进地面。
            rad=radians(toe)
            z=clearance+3*cos(rad)+(7.28 if toe>0 else -2.85)*sin(rad)
            # 脚掌滚动时踝关节并非匀速；让着地点随地面匀速后移。
            if j <= (3 if run else 8):
                pivot_y=-7.28 if toe>0 else 2.85
                y=(-12+8.8*j if run else -13.75+3.45*j)+pivot_y*(1-cos(rad))-3*sin(rad)
            dx=(-1.45 if run else -.67)*s
            arm=swing-lean
            flare=(5 if run else 2)+s*.55
        elif jump:
            y=(-.81 if s==1 else .64)*lift
            z+=lift*(.99 if s==1 else .53)
            toe=lift*(1.2 if s==1 else 2.4)
            arm=[-5,12,34,18,-42,-65,-59,-48,-32,-16,-9,-8,-3,14,6,-5][i]+s*lift*1.9
            arm*=.65;flare=5+lift*.87;elbow=-15-lift*1.6
        elif punch:
            if clip=='punch1':
                # 左直拳：左脚前弓、右脚后蹬，左臂水平直冲肩高，右手紧护下颌
                if s==1:
                    y=sample_kf([(0,-3.5),(2,-7.2),(5,-10.2),(8,-8.4),(15,-1.0)])
                    dx=1.5
                    arm=sample_kf([(0,-18),(2,-32),(5,-100),(7,-92),(11,-26),(15,-4)])
                    elbow=sample_kf([(0,-48),(2,-88),(5,-6),(7,-12),(11,-50),(15,-8)])
                    flare=sample_kf([(0,5),(2,10),(5,-10),(7,-7),(15,2)])
                    arm_push=sample_kf([(0,0),(2,-.6),(5,2.8),(7,1.8),(15,0)])
                else:
                    y=sample_kf([(0,3.5),(2,6.8),(5,9.2),(8,7.2),(15,1.0)])
                    toe=sample_kf([(0,0),(2,5),(5,18),(8,10),(15,0)])
                    dx=-1.4
                    arm=sample_kf([(0,-22),(2,-38),(5,-16),(8,-28),(15,-4)])
                    elbow=sample_kf([(0,-65),(2,-100),(5,-110),(8,-85),(15,-8)])
                    flare=sample_kf([(0,4),(2,7),(5,10),(15,2)])
            elif clip=='punch2':
                # 右勾拳：左脚前定，右脚蹬转，右臂抬平至肩高(flare~78°)后绕竖轴横向横扫中线
                if s==1:
                    y=sample_kf([(0,-5.5),(2,-8.2),(5,-9.8),(8,-8.2),(15,-1.0)])
                    dx=1.6
                    arm=sample_kf([(0,-28),(2,-44),(5,-10),(8,-22),(15,-4)])
                    elbow=sample_kf([(0,-72),(2,-96),(5,-106),(8,-80),(15,-8)])
                    flare=sample_kf([(0,6),(2,10),(5,12),(15,2)])
                else:
                    y=sample_kf([(0,5.0),(2,7.8),(5,9.8),(8,7.8),(15,1.0)])
                    toe=sample_kf([(0,4),(2,12),(5,30),(8,18),(15,0)])
                    dx=-1.6
                    arm=sample_kf([(0,-14),(2,-18),(5,-14),(7,-12),(11,-12),(15,-4)])
                    elbow=sample_kf([(0,-50),(2,-74),(5,-86),(7,-82),(11,-46),(15,-8)])
                    flare=sample_kf([(0,18),(2,72),(5,78),(7,74),(11,34),(15,2)])
                    arm_yaw=sample_kf([(0,-12),(2,-32),(5,66),(7,78),(11,22),(15,0)])
                    arm_push=sample_kf([(0,0),(2,-.6),(5,2.2),(7,1.6),(15,0)])
            else:
                # 重拳：深弓步压低蓄力后水平直轰重拳，左臂猛抽腰侧一出一收
                if s==1:
                    y=sample_kf([(0,-5.0),(3,-9.8),(6,-11.8),(9,-9.6),(15,-1.0)])
                    dx=1.8
                    arm=sample_kf([(0,-32),(3,-68),(6,22),(9,10),(15,-4)])
                    elbow=sample_kf([(0,-50),(3,-34),(6,-98),(9,-78),(15,-8)])
                    flare=sample_kf([(0,6),(3,4),(6,15),(15,2)])
                else:
                    y=sample_kf([(0,5.5),(3,10.8),(6,13.0),(9,10.2),(15,1.0)])
                    toe=sample_kf([(0,4),(3,12),(6,38),(9,22),(15,0)])
                    dx=-1.7
                    arm=sample_kf([(0,-12),(3,26),(6,-104),(8,-96),(12,-26),(15,-4)])
                    elbow=sample_kf([(0,-58),(3,-90),(6,-4),(8,-8),(12,-46),(15,-8)])
                    flare=sample_kf([(0,6),(3,18),(6,-12),(8,-8),(15,2)])
                    arm_push=sample_kf([(0,0),(3,-2.0),(6,3.4),(8,2.6),(15,0)])
            rad=radians(toe)
            z=3*cos(rad)+(7.28 if toe>0 else -2.85)*sin(rad)
        else:
            arm+=1.24*breath+1.8*s;elbow-=3.4+1.25*breath
        # 支撑期足底锁地，摆动期脚踝抬高。膝盖朝前弯曲。
        A=hip@V((x,0,39));B=V((x+dx,y,z))
        if (B-A).length>35.98:
            A.z=B.z+sqrt(max(0,35.98**2-(B.y-A.y)**2-(B.x-A.x)**2))
        axis=(B-A).normalized()
        front=V((s*.11,-1,0));front=(front-axis*front.dot(axis)).normalized()
        K=(A+B)*.5+front*sqrt(max(.01,324-(B-A).length_squared*.25))
        pose['Leg'+k]=align('Leg'+k,A,K)
        pose['Knee'+k]=align('Knee'+k,K,B)
        pose['Foot'+k]=T(B)@rot(s*2,'Z')@rot(toe)@T((-x,0,-3))
        hem=-(K.y-A.y)*2.5+trail*.035
        # 大腿朝 -Y 抬起，布料也绕 X 轴向负角转动。
        pose['Hem'+k]=root@pivot((0,0,39),rot(pelvis*.22,'Z')@rot(roll,'Y'))@pivot((x,0,44),rot(-max(-4,hem*.72))@rot(-s*.7,'Y'))
        if s==1:
            pose['Sash']=hip@pivot((3.6,-5.94,49),rot(-max(1,hem*.61+4,trail*.36))@rot(3*c+1,'Y'))
        # 手臂前摆时稍微内收，避免冲刺时握拳在两侧平行划圈。
        reach=max(0,-arm-lean)/60
        # 肩肘腕一起内移，保留摆臂角度和手臂长度。
        upper=chest@T((0,-arm_push,0))@pivot((s*8,0,61),rot(arm_yaw-s*reach*13,'Z')@rot(arm)@rot(-s*flare,'Y'))
        fore=upper@pivot((s*9,0,49.85),rot(elbow))
        pose['Arm'+k]=upper;pose['Elbow'+k]=fore;pose['Hand'+k]=fore
    return pose

clips={}
rig.animation_data_create()
for clip in ['idle','walk','run','jump','punch1','punch2','punch3']:
    action=bpy.data.actions.new(clip)
    action.use_fake_user=True
    rig.animation_data.action=action
    clips[clip]=[]
    for i in range(17):
        pose=motion(clip,i%16 if clip!='jump' and not clip.startswith('punch') else min(i,15))
        frame=1+i*({'idle':3,'walk':1.2,'run':.96,'jump':1.125,'punch1':.8,'punch2':.85,'punch3':1.0}[clip])
        for bone in rig.pose.bones:
            name=bone.name
            parent=pose[bone.parent.name] if bone.parent else M.Identity(4)
            bone.matrix_basis=rest[name].inverted()@parent.inverted()@pose[name]@rest[name]
            for chan in ['location','rotation_quaternion','scale']:
                bone.keyframe_insert(data_path=chan,frame=frame)
        if i==16:continue
        scene.frame_set(int(frame),subframe=frame-int(frame))
        bpy.context.view_layer.update()
        clips[clip].append({name:[[round(v,6) for v in row] for row in (rig.pose.bones[name].matrix@rest[name].inverted())][:3] for name in rest})
    action.asset_mark()
rig.animation_data.action=bpy.data.actions['idle']
scene.frame_start=1;scene.frame_end=48;scene.frame_set(1)
unit=1.48/85
rig.scale=(unit,unit,unit)
bpy.ops.object.camera_add(location=(0,-200*unit,unit*(42+200*sin(radians(23.5))/cos(radians(23.5)))))
cam=bpy.context.object
cam.rotation_euler=(V((0,0,42*unit))-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.type='ORTHO';cam.data.ortho_scale=96*unit
scene.camera=cam
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
bpy.context.view_layer.objects.active=rig
scene.view_settings.view_transform='Standard'
scene.render.engine='CYCLES'
scene.cycles.samples=5
scene.cycles.use_denoising=False
scene.world=bpy.data.worlds.new('青岚 · 原稿背景')
scene.world.use_nodes=True
next(n for n in scene.world.node_tree.nodes if n.type=='BACKGROUND').inputs[0].default_value=(.77,.698,.57,1)
scene.render.resolution_percentage=100
scene.render.resolution_x=scene.render.resolution_y=960
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.region_3d.view_perspective='CAMERA'
        space.region_3d.view_camera_zoom=10
        space.overlay.show_overlays=False
        space.shading.type='SOLID'
        space.shading.light='FLAT'
        space.shading.color_type='TEXTURE'
        space.shading.show_shadows=False
        space.shading.show_object_outline=False
        space.shading.show_specular_highlight=False
        space.shading.background_type='VIEWPORT'
        space.shading.background_color=(.18,.17,.16)
scene.render.use_freestyle=True
scene.render.line_thickness=1.1
lines=scene.view_layers[0].freestyle_settings.linesets
if not lines:lines.new('轮廓')
ls=lines[0]
if not ls.linestyle:ls.linestyle=bpy.data.linestyles.new('墨线')
ls.select_crease=False
ls.select_border=True
ls.select_silhouette=True
ls.linestyle.color=(.025,.017,.03)
ls.linestyle.thickness=1.35
scene.render.filepath='//portrait.png'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'wardrobe.blend'))
(out/'poses.json').write_text(json.dumps(dict(tones=tones,model=model,clips=clips),separators=(',',':')))
