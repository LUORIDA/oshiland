"""Stepped creek mill. Keep the inherited scene pivot and independent Z spindle."""
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import v2_architecture as arch

from math import sin, cos, tau

m = arch.Batches()
box, beam, post = m.box, m.beam, m.post
wood, oak, roof, stone = "WarmTimber", "WeatheredPlank", "SlateRoofClean", "BridgeLimestone"
# Plaster infill and exposed frame. The two lower bays each have a single fall.
for x,w,h,z in [(-2.65,1.90,2.10,1.48),(.86,5.12,4.28,1.79),(4.40,1.96,2.1,1.61)]:
    box(stone,x,-.83,0,w+.18,2.33,2*z+.20)
    for i in range(3):
        n = round(w/.67) + i%2
        for k in range(n):
            px = x + w*((k+.5)/n-.5)
            box(stone,px,-.58+i*.37,0,w/n-.018,.354,2*z+.38+.08*sin(k*9+i))
    box("InnLime" if x>0 else oak,x,(h+.33)/2,0,w,h-.33,2*z)
    if h<3:
        s = -1 if x<0 else 1
        def section(dx):
            xx = x+s*dx
            top = 2.56-.37*dx
            return [(xx,h-.12,-z),(xx,top,-z),(xx,top,z),(xx,h-.12,z)]
        m.loft("InnLime" if x>0 else oak,[section(-w/2),section(w/2)])
        for j in range(16):
            zz = -z-.31+j*(2*z+.62)/16
            dz = (2*z+.62)/16
            m.loft(roof,[[(x+s*u,2.65-.37*u+v,zz+t) for t,v in [(0,0),(dz,0),(dz,-.145),(0,-.145)]]
                         for u in (-w/2,w/2+.38)])
            beam(roof,(x-s*w/2,2.67+.37*w/2,zz),(x+s*(w/2+.38),2.67-.37*(w/2+.38),zz),.099,.099,7)
        for f in (-z,z):
            beam(wood,(x-s*w/2,2.46+.37*w/2,f),(x+s*w/2,2.46-.37*w/2,f),.15)
    for side in (-1,1):
        f = side*z
        for dx in ([-2.49,-.86,.86,2.49] if h>3 else [-w*.5+.07,w*.5-.07]):
            box(wood,x+dx,h/2+.16,f,.15,h-.15,.17)
        for y in ([.49,1.46,2.76,h-.08] if h>3 else [.45,h-.10]):
            box(wood,x,y,f,w+.13,.15,.18)
        for dx in ([-1.64,1.64] if h>3 else [0] if x>0 else []):
            cx,cy = x+dx, (3.42 if h>3 else 1.34)
            box("Stall_Iron",cx,cy,f+side*.048,1.06,.91,.068)
            for j in range(-3,4):
                box(wood,cx+j*.168,cy,f+side*.11,.062,.95,.082)
            for j in [-1,1]:
                box(wood,cx,cy+j*.475,f+side*.12,1.26,.105,.21)
        if x<0:
            for j in range(9):
                box(oak,x-.72+j*.18,1.23,f+side*.075,.165,1.43,.07)
        if h>3:
            for dx in (-2.35,-1.25,0,1.25,2.35):
                beam(wood,(x+dx,3.96,f),(x+dx,4.34,f+side*.42),.11)
    for dx in (-w/2,w/2):
        for f in (-z,0,z):
            box(wood,x+dx,h/2+.15,f,.17,h-.16,.16)
        for y in (.43,h-.12):
            box(wood,x+dx,y,0,.17,.15,z*2)
    if x<0:
        for j in range(16):
            box(oak,-3.64,1.24,(j-7.5)*.18,.075,1.38,.168)
        for y in (.81,1.72):
            box(wood,-3.70,y,0,.1,.09,2.94)

# Continuous gable roof. The end frame sits under the tiles, without a hip return.
cx = .86
def tile(u,t,side):
    return (cx+u*3.03, 6.05-1.86*(1.35*t-.35*t*t)+.28*abs(u)**6,side*t*2.37)

for side in (-1,1):
    for j in range(26):
        a,b = j/13-1,(j+1)/13-1
        rings = []
        for i in range(7):
            p,q = tile(a,i/6,side),tile(b,i/6,side)
            rings.append([p,q,(q[0],q[1]-.16,q[2]),(p[0],p[1]-.16,p[2])])
        m.loft(roof,rings)
        beam(wood,tile(a,1,side),tile(b,1,side),.11)
    for s in (-1,1):
        x = cx+s*2.56
        for i in range(6):
            beam(roof,tile(s,i/6,side),tile(s,(i+1)/6,side),.18,.18,8)
        m.loft("InnLime", [[(xx,4.14,0),(xx,5.94,0),(xx,4.34,side*1.79),(xx,4.14,side*1.79)]
                           for xx in (x,x-s*.16)])
        beam(wood,(x,5.87,0),(x,4.18,side*2.04),.15)
        beam(wood,(x,4.84,0),(x,4.84,side*1.32),.135)
        box(wood,x,4.58,side*.92,.14,.87,.12)
    box(wood,cx+side*2.56,5.05,0,.16,1.73,.14)
    beam(roof,(cx+side*2.45,6.10,0),(cx+side*3.20,6.45,0),.21)
box(roof,cx,6.10,0,5.42,.22,.26)
for j in range(9):
    box(oak,.84+(j-4)*.168,1.27,1.89,.16,1.65,.065)
for y in (.58,1.94):
    box(wood,.84,y,1.95,1.65,.12,.07)
beam("Stall_Iron",(.54,-.22,1.68),(.54,-.22,2.51),.38,.38,12)
m.export("waterwheel_mill",{
    stone:"Mill_StonePlinthAndTrim","InnLime":"Mill_PlasterWalls",wood:"Mill_WarmTimberFrame",
    oak:"Mill_OakDeckAndAqueduct",roof:"Mill_CharcoalTiledRoof","Stall_Iron":"Mill_WindowShadow"})

wheel = arch.Batches()
beam = wheel.beam
def spoke(angle,r,z):
    return (r*cos(angle),r*sin(angle),z)
for z in (-.31,.31):
    for j in range(24):
        a,b = tau*j/24,tau*(j+1)/24
        wheel.loft(wood,[[spoke(t,r,z+d) for r,d in [(1.60,-.069),(1.88,-.069),(1.88,.069),(1.60,.069)]] for t in (a,b)])
        if j%3 == 0:
            beam(wood,spoke(a,.17,z),spoke(a,1.73,z),.19)
            beam("Stall_Iron",spoke(a,1.73,z-.09),spoke(a,1.73,z+.09),.082,.082,8)
        if z>0:
            beam(wood,spoke(a,1.78,-.35),spoke(a,1.78,.35),.10)
            beam("Stall_Iron",spoke(a,1.72,.37),spoke(a,1.72,.42),.07,.07,6)
            wheel.loft(oak,[[spoke(t,r,d) for r,d in [(1.57,-.32),(1.96,-.32),(1.96,.32),(1.57,.32)]] for t in (a,a+.04)])
beam(wood,(0,0,-.49),(0,0,.49),.60,.60,12)
beam("Stall_Iron",(0,0,.43),(0,0,.52),.48,.48,10)
wheel.export("waterwheel_wheel",{wood:"Waterwheel_SpokesAndRims",oak:"Waterwheel_Paddles","Stall_Iron":"Waterwheel_HubIron"})
