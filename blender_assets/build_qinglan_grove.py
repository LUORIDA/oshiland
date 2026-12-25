"""Solid willow sprays, buttress roots and small repeatable meadow elements for Qinglan."""
import sys
from pathlib import Path
from math import sin, cos, tau, pi
from random import Random
sys.path.insert(0, str(Path(__file__).resolve().parent))
from v2_architecture import Batches, hoop

rng = Random(1138)
rand = rng.uniform


def taper(batch, mat, points, n=8):
    batch.loft(mat, [hoop(x,y,z,r,n,i*.09) for i,(x,y,z,r) in enumerate(points)])


def roots(batch, bark, top, floor, spread):
    for i in range(10):
        a = tau*i/10 + rand(-.19,.19)
        r = rand(.82,1.08)*spread
        taper(batch,bark,[(r*cos(a), floor-.20, r*sin(a), .055),
                           (.91*r*cos(a), floor+.084, .91*r*sin(a), .13),
                           (.58*r*cos(a+.16),floor+.29,.58*r*sin(a+.16),.20),
                           (.35*r*cos(a+.28),floor+.57,.35*r*sin(a+.28),.185),
                           (.21*r*cos(a+.34),top*rand(.78,1.18),.21*r*sin(a+.34),.09)],6)


# Approved weeping willow lives in `blender_assets/market_review/v2_grove/willow_01/build_willow.py`.
# Skip exporting legacy `qinglan_willow.glb` unless `--overwrite-willow` is explicitly passed.
if "--overwrite-willow" in sys.argv:
    tree = Batches()
    bark = "WillowBark"
    leaves = "WillowSprays"
    proxy = "ShadowProxy"
    taper(tree,bark,[(0,-1.1,0,.54),(0,.1,0,.43),(.04,.63,.02,.34),
                     (-.31,1.42,.07,.28),(-.44,2.15,.10,.27),(-.12,2.81,0,.22),
                     (.21,3.45,-.12,.18),(.16,4.60,-.28,.09),(-.14,5.31,-.48,.044)],10)
    roots(tree,bark,1.38,.01,.92)
    for tier,(height,reach,count) in enumerate([(4.11,2.62,8),(4.96,1.96,6),(5.63,1.12,4)]):
        for i in range(count):
            a = i*tau/count + tier*1.09 + rand(-.18,.18)
            h = height + rand(-.32,.34)
            d = reach * rand(.76,1.09)
            x,z = d*cos(a)-.13,d*sin(a)
            if tier == 0 and z>1.0 and -2.1<x<.54:
                continue
            start = [(-.41,1.96,.11,.151),(.04,3.03,-.03,.128),(.1,4.30,-.25,.072)][tier]
            taper(tree,bark,[start,(.42*x-.24,h-1.11,.42*z,.106),
                             (.60*x-.06,h-.28,.62*z,.071),(.85*x,h-.05,.85*z,.031)],6)
            taper(tree,proxy,[(.91*x,h-1.34,.91*z,.16),(.9*x,h-.48,.9*z,.54),
                              (.79*x,h-.04,.79*z,.18)],6)
            for j in range(11):
                theta = a + j*tau/11 + rand(-.19,.19)
                length = rand(.94,2.68) * (1.0-.092*tier)
                w = rand(.037,.074)
                def strand(t):
                    span = .08 + .58*sin(min(1.,t*2.5)*1.57) + .083*sin(t*6.0+i+j)
                    return (.79*x+span*cos(theta)+t*.29*cos(a), h+.09-length*t, .79*z+span*sin(theta)+t*.16*sin(a))
                taper(tree,leaves,[(*strand(t),w*k) for t,k in
                                   [(0,.46),(.14,1.52),(.35,1.09),(.66,.82),(.93,.35),(1,.047)]],5)
                # Drop small, pointed leaflets along the flanks. Each has a triangular cross section.
                for k in range(9):
                    t = .108+.104*k+rand(-.016,.016)
                    px,py,pz = strand(t)
                    phase = theta + (-1 if k%2 else 1) * rand(.68,1.75)
                    ux,uz = cos(phase),sin(phase)
                    r = w*(1.-.58*t)
                    taper(tree,leaves,[(px+r*.42*ux,py,pz+r*.42*uz,.017),
                                       (px+(r+.044)*ux,py-.087,pz+(r+.044)*uz,.055),
                                       (px+(r+.127)*ux,py-rand(.22,.38),pz+(r+.127)*uz,.007)],3)
    tree.export("qinglan_willow",{bark:"WillowBentTrunkAndRoots",leaves:"WillowPendantLeafSprays",proxy:"Willow_CanopyShadowProxy"})
else:
    print("Skipping qinglan_willow.glb (protected; managed by market_review/v2_grove/willow_01/build_willow.py)")

# 古樟盘根随 build_pixel_trees.py -- --camphor-only 独立导出。
# 保留老生成器消耗的随机数，避免后面的草、花和碎石跟着变形。
for _ in range(30):
    rng.random()

# Mesh prototypes share an origin at the sampled soil. Each blade is a solid wedge.
for kind in ("sedge","bloom","scree"):
    batch = Batches()
    if kind == "scree":
        for x,z,r in [(0,0,.56),(.53,.14,.29),(-.29,-.36,.25)]:
            shape = [(cos(a)*rand(.8,1.2),sin(a)*rand(.78,1.12)) for a in [i*tau/7 for i in range(7)]]
            batch.loft(kind,[[(x+r*(u*s+lean),r*(y+u*.12+v*.14),z+r*v*s) for u,v in shape]
                             for s,y,lean in [(.89,-1.44,.1),(1.04,.05,0),(.83,.92,-.15),(.53,1.23,-.19)]])
    else:
        for i in range(9 if kind=="sedge" else 4):
            a = i*2.40
            d = rand(.02,.19)
            h = rand(.13,.28) if kind=="sedge" else rand(.26,.43)
            x,z = d*cos(a),d*sin(a)
            tilt = .075 if kind=="sedge" else .034
            xx,zz = x+tilt*cos(a), z+tilt*sin(a)
            taper(batch,kind,[(x,-.088,z,.016),(x*.98,h*.49,z*.98,.019 if kind=="sedge" else .012),
                              (xx,h,zz,.003)],3)
            if kind=="bloom":
                taper(batch,kind,[(xx,h-.023,zz,.018),(xx,h+.011,zz,.058),(xx,h+.023,zz,.026)],5)
    batch.export("qinglan_"+kind,{kind:kind.capitalize()+"Cluster"})

# Short chestnut hurdle on the shoulder above the mill.
fence = Batches()
for j,x in enumerate((-1.56,-.52,.52,1.56)):
    fence.post("WarmTimber",x,0,[(-.58,.078),(.79+.035*sin(j*3.6),.069)],7)
    if j<3:
        for h in (.23,.61):
            fence.beam("WarmTimber",(x-.04,h,0),(x+1.08,h+.018,-.01),.084,.105)
        fence.beam("WeatheredPlank",(x,.22,.034),(x+1,.59,.037),.047,.058)
fence.export("qinglan_hurdle",{"WarmTimber":"HurdlePosts","WeatheredPlank":"DiagonalLaths"})
