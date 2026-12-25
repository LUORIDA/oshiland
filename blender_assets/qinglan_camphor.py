"""Qinglan camphor. Trace branches in the approved view and give each fork its own depth.
The reference is sampled during authoring only. All foliage is closed, opaque geometry.
"""
from math import sin, cos, tan, radians, tau
from pathlib import Path
from random import Random

from array import array

import bpy
from mathutils import Vector

REVIEW = Path(__file__).resolve().parent / "market_review/v2_grove/camphor_01"
# The original 25-degree camera and the transform of HeroTrees/CenturyCamphor.
S, C = sin(radians(23.5)), cos(radians(23.5))
F = 470.5 / tan(radians(12.5))
SCALE = .78
RIGHT = Vector((cos(radians(18)), sin(radians(18)), 0))
FRONT = Vector((RIGHT.y, -RIGHT.x, 0))
UP = Vector((0, 0, 1))


def joint(u, v, front):
    """Intersect a reference ray with a vertical plane, in metres ahead of the trunk."""
    slope = (470.5 - v) / F
    depth = (19.2 * C - (.1 + front * SCALE)) / (C - slope * S)
    x = (1.3 + (u - 836) / F * depth) / SCALE
    z = (2.85 + 19.2 * S + depth * (slope * C - S)) / SCALE
    return RIGHT * x + FRONT * front + UP * z


class Crown:
    def __init__(self):
        self.rng = Random(29315)
        self.verts, self.faces, self.tones, self.normals = [], [], [], []
        self.proxies = []
        # 只读取画稿中各簇叶子的相对明度。以原始色值采样，避免叠加两次伽马。
        ref = bpy.data.images.load(str(REVIEW / "qinglan_camphor_01.png"), check_existing=False)
        ref.colorspace_settings.name = "Non-Color"
        self.width, self.height = ref.size[:]
        self.pixels = array("f", [0]) * (self.width * self.height * 4)
        ref.pixels.foreach_get(self.pixels)
        bpy.data.images.remove(ref)

    def value_at(self, p, fallback, weight):
        x = p.dot(RIGHT) * SCALE - 1.3
        y = p.z * SCALE - 2.85
        z = p.dot(FRONT) * SCALE + .1
        scale = F / (19.2 - y * S - z * C)
        u = round((836 + scale * x) * self.width / 1672)
        v = round((470.5 + scale * (y * C - z * S)) * self.height / 941)
        if not (0 <= u < self.width and 0 <= v < self.height):
            return fallback
        i = (v * self.width + u) * 4
        r, g, b = self.pixels[i:i+3]
        # 枝缝后的瓦、土墙和树皮不参与叶色采样。
        if g < r * .98 or g < b * 1.10:
            return fallback
        return fallback + ((g - .072) * 1.12 - fallback) * weight

    def spray(self, origin, axis, size, tone, facing, count):
        # 一根梢上交错生长的实心叶片。叶面沿中脉起伏，两侧宽度略有不同。
        rnd = self.rng.uniform
        side = UP.cross(axis).normalized()
        for k in range(count):
            sign = -1 if k % 2 else 1
            stem = k / count
            spread = 0 if k == count-1 else sign * rnd(.52, 1.65)
            along = (axis + side * spread + UP * rnd(-.53, .49)).normalized()
            wide = (UP.cross(along) + UP * rnd(-.58, .58)).normalized()
            ridge = along.cross(wide).normalized()
            length = size * rnd(.69, 1.17)
            root = origin + axis * (size * .53 * stem)
            mid = root + along * (length * rnd(.41, .58))
            tip = root + along * length - UP * (length * rnd(.03, .25))
            half = wide * (length * rnd(.25, .39))
            tint = self.value_at(mid, tone, facing * .74) + rnd(-.049, .048)
            base = len(self.verts)
            for p, bias in ((root, -.086), (mid - half, -.042), (tip, .043),
                            (mid + half * rnd(.69, 1.15), .012),
                            (mid + ridge * (length * .113), .028),
                            (mid - ridge * (length * .087), -.06)):
                self.verts.append(p)
                self.normals.append((UP + ridge * .44 + axis * .45).normalized())
                self.tones.append((max(.012, min(.99, tint + bias)), .39 + .42 * stem))
            for j in range(4):
                a, b = base+j, base+(j+1)%4
                self.faces.extend(((a, b, base+4), (b, a, base+5)))

    def branch(self, center, width, rise, depth, tilt, wood, tube):
        # 枝干向四周分成高低不同的小枝，沿枝生叶。独立的投影体只参与阴影。
        rnd = self.rng.uniform
        self.proxies.append((tuple(center), (width * .83, depth * .79, rise * .68)))
        n = round(15 + 13 * width * depth)
        phase = rnd(0, tau)
        for i in range(n):
            a = i * 2.39996 + phase + rnd(-.24, .24)
            x, y = cos(a), sin(a)
            ray = RIGHT*x + FRONT*y
            side = UP.cross(ray)
            radius = rnd(.54, .93)
            h = rnd(-.56, .68) - .14 * y
            spread = (RIGHT * (width * x) + FRONT * (depth * y)) * radius
            outer = center + spread + UP * (h * rise + tilt*x*radius)
            elbow = center.lerp(outer, .59) + side*rnd(-.13, .13) + UP*rnd(-.07, .12)
            tube(wood, [(center, .021), (elbow, .013), (outer, .005)], sides=4)
            # 深色内叶互相遮挡，枝梢处逐渐变细、透光，亮部集中在整冠左上方。
            exposure = .27 - .037 * center.dot(RIGHT) + .023 * (center.z - 5.5)
            light = exposure + .19*h - .10*x
            facing = .92 if y > -.35 else .39
            tip = self.value_at(outer, light, facing)
            inner = self.value_at(elbow, exposure - .12, facing * .65)
            self.spray(elbow, (ray + UP * rnd(-.4, .62)).normalized(),
                       rnd(.21, .29), inner - .04, .17, 7)
            heading = (ray + UP*(h+.13) + side*rnd(-.31, .31)).normalized()
            self.spray(outer, heading, rnd(.136, .202), tip, facing, 7)
            # 细梢从枝节处分出，向一侧探出不齐的轮廓。
            fork = elbow.lerp(outer, rnd(.44, .82))
            axis = (heading*.38 + side*(-1 if i % 2 else 1) + UP*rnd(-.4, .94)).normalized()
            self.spray(fork, axis, rnd(.151, .223), self.value_at(fork, light, facing), facing, 6)

    def finish(self, collection, material):
        mesh = bpy.data.meshes.new("WS_Camphor_PixelFoliage")
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        uv = mesh.uv_layers.new(name="LightAndWind")
        color = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
        for el, (t, _) in zip(color.data, self.tones):
            el.color = (.006+.72*t**3, .018+.78*t**2, .013+.094*t, 1.0)
        for loop in mesh.loops:
            t, flex = self.tones[loop.vertex_index]
            uv.data[loop.index].uv = (t, 1-flex)
        for face in mesh.polygons:
            face.use_smooth = True
        mesh.normals_split_custom_set_from_vertices(self.normals)
        mesh.materials.append(material)
        collection.objects.link(bpy.data.objects.new(mesh.name, mesh))


def grow_roots(roots, tube, smooth):
    # 根颈在树干内部起笔，粗根拐弯后再分细根，末端逐渐没入石座。
    for angle, reach, sweep, girth, start in (
        (-158, 1.44, -.18, .18, 1.58), (-101, 1.68, .25, .24, 2.02),
        (-65, 1.13, -.16, .145, 1.32), (-29, 1.58, -.29, .20, 1.79),
        (12, 1.38, .15, .19, 1.53), (62, 1.66, .22, .24, 2.10),
        (117, 1.59, -.24, .205, 1.73), (154, 1.20, .16, .155, 1.44)
    ):
        a = radians(angle)
        axis = FRONT * cos(a) + RIGHT * sin(a)
        side = UP.cross(axis)
        path = [
            (axis*.205 + side*sweep + UP*start, girth*.60),
            (axis*.422 + side*sweep*.67 + UP*(.90 + .22*start), girth*.86),
            (axis*.59 + side*sweep*.32 + UP*1.02, girth),
            (axis*.79 - side*sweep*.31 + UP*.838, girth*.93),
            (axis*(reach*.81) + side*sweep*.23 + UP*.716, girth*.59),
            (axis*reach + side*sweep*.44 + UP*.602, girth*.165),
            (axis*reach + side*sweep*.43 + UP*.47, .012)
        ]
        tube(roots, smooth(path, 4), sides=11, flute_amp=.128, phase=a)
        if reach > 1.30:
            fork = [(path[3][0], girth*.54),
                    (axis*.93 - side*sweep + UP*.748, girth*.45),
                    (axis*(reach*.75) - side*sweep*1.82 + UP*.67, girth*.24),
                    (axis*(reach*.84) - side*sweep*2.04 + UP*.525, .009)]
            tube(roots, smooth(fork, 3), sides=8, flute_amp=.13, phase=2*a)


def grow_camphor(col, wood, leaf_material, trunk, hooks, tube, smooth):
    """Forks are traced in pixels, with the third coordinate measuring depth in metres."""
    crown = Crown()
    rng = Random(2091)

    def limb(start, radius, *knots):
        path = [(start, radius)]
        for u, v, front, r in knots:
            path.append((joint(u, v, front), r))
        tube(wood, smooth(path, 4), sides=11 if radius > .17 else 7,
             flute_amp=.095, phase=rng.uniform(0, tau))
        return [p for p, _ in path]

    def fan(base, u, v, front, width, height, radius, lift):
        # Width / height / lift are measured on the painting. Radius is the
        # horizontal extent towards and away from the viewer in model units.
        center = joint(u, v, front)
        middle = base.lerp(center, .53) + UP*rng.uniform(.02, .17) + FRONT*rng.uniform(-.15, .15)
        fork = [(base, .072), (middle, .052), (center, .018)]
        tube(wood, smooth(fork, 3), sides=6, flute_amp=.08, phase=rng.uniform(0, tau))
        crown.branch(center, width/91, height/86, radius, lift/91, wood, tube)

    # Preserve both lamp axes and the attachment points of the street garlands.
    left_hook, right_hook = (p + UP*.19 for p in hooks)
    for start, hook, bend, tip in (
        (trunk[4][0], left_hook, joint(603, 538, -.16), joint(468, 503, -.53)),
        (trunk[4][0], right_hook, joint(762, 551, .31), joint(911, 515, .88))
    ):
        path = [(start,.292), (bend,.212), (hook,.159), (hook.lerp(tip,.48)+UP*.085,.126), (tip,.076)]
        tube(wood, smooth(path, 4), sides=11, flute_amp=.096, phase=.52)

    # Low left arm with two smaller sprays below the main canopy edge.
    ll = limb(joint(468,503,-.53), .095, (420,480,-.86,.077), (375,469,-.84,.041))
    fan(ll[-1], 371,506,-.37, 55,23,.49,  4)
    fan(ll[-1], 307,450,-.62, 61,25,.63, 19)
    fan(ll[1], 428,418,-1.62, 81,37,1.02,  8)
    fan(left_hook, 515,451,.09, 56,22,.56, -3)
    left = limb(trunk[5][0], .26, (631,482,.28,.22), (575,401,.58,.173),
                (523,365,.79,.122), (470,351,1.24,.082), (382,365,1.68,.042))
    fan(left[-1], 315,376,1.59, 91,37,.80, 27)
    fan(left[-1], 391,392,2.15, 73,30,.79, 10)
    fan(left[4], 429,342,.76, 74,36,.87,  5)
    fan(left[3], 529,302,1.61, 81,37,1.10,-13)
    fan(left[2], 600,347,1.94, 89,32,.93,-19)

    # Main fork and high leader, with open windows under the highest tier.
    leader = limb(trunk[-1][0], .143, (679,194,-.35,.105), (729,132,-.62,.084),
                  (738,78,-.52,.048))
    fan(leader[-1], 731, 71,-.46,113,47,.99,  2)
    fan(leader[2], 821,105,-.60, 79,40,.97,-15)
    fan(leader[1], 686,149,-.08, 94,39,1.04,  9)
    fork = limb(trunk[7][0], .182, (631,281,.08,.134), (562,213,.46,.091),
                (544,141,.56,.051))
    fan(fork[-1], 529,127,.45, 72,42,.86, -4)
    fan(fork[-1], 605,150,1.0, 83,38,.88,  9)
    fan(fork[2], 505,192,.05, 90,37,.92, 14)
    fan(fork[1], 588,207,1.73, 68,32,.81, 16)
    west = limb(trunk[6][0], .167, (557,379,-.66,.113), (478,316,-1.28,.075),
                (397,269,-1.47,.051))
    fan(west[-1], 374,247,-1.28, 84,34,.83,24)
    fan(west[2], 456,268,-.56, 78,34,.86, 7)
    fan(west[1], 528,290,-1.97,101,42,1.0, 2)

    # Upper right bough and the lower horizontal sprays around the lamp.
    east = limb(trunk[5][0], .278, (712,422,-.35,.218), (765,350,-.82,.16),
                (799,276,-1.06,.119), (881,217,-1.22,.088), (914,160,-1.22,.047))
    fan(east[-1], 888,145,-1.32, 94,40,.88, 16)
    fan(east[4], 966,183,-1.24, 81,34,.95,-16)
    fan(east[3], 868,216,-2.53, 80,39,.91,  7)
    fan(east[4], 994,261,-.85, 88,42,1.02,-21)
    fan(east[3], 813,259,-.43, 77,40,.90,-11)
    fan(east[2], 740,252,1.52, 75,34,1.04, 23)
    mid = limb(trunk[5][0], .22, (735,491,1.07,.177), (829,446,1.52,.12),
               (885,395,1.75,.088), (961,345,1.62,.052))
    fan(mid[-1], 931,321,1.28, 92,33,.86, 15)
    fan(mid[-1],1027,328,.38, 61,32,.85,-13)
    fan(mid[2], 775,428,2.38,113,38,1.08, 12)
    fan(mid[2], 860,440,2.31, 89,31,.88, -6)
    low = limb(joint(911,515,.88), .099, (959,502,1.06,.074), (992,448,1.14,.042))
    fan(low[1], 984,500,.54, 64,28,.58, 5)
    fan(low[2],1040,443,1.53, 62,36,.87,-16)
    fan(low[2], 990,420,1.66, 76,32,.80,16)
    fan(low[2],1069,381,.67, 68,30,.70,-11)
    fan(right_hook, 826,499,-.18, 52,21,.55, -8)

    # Give the rear and far shoulder their own structure when orbiting or flying.
    back = limb(trunk[4][0], .196, (677,430,-1.42,.136), (663,335,-2.35,.086),
                (616,270,-3.05,.05))
    fan(back[1], 659,363,-2.82, 63,31,.86,-16)
    fan(back[2], 748,281,-3.20, 93,33,.93, 12)
    fan(back[3], 590,210,-2.79,103,46,.88, 19)
    fan(back[3], 686,159,-2.20, 84,36,.82, 10)
    crown.finish(col, leaf_material)
    return crown.proxies
