"""Closed foliage for the old camphor and low shrubs. Blender Z is up."""
from math import cos, sin, tau
from random import Random

import bmesh
import bpy
from mathutils import Vector

UP = Vector((0, 0, 1))


def radial(angle):
    return Vector((cos(angle), sin(angle), 0))


class LeafMass:
    def __init__(self, seed, shrub=False):
        self.rng = Random(seed)
        self.shrub = shrub
        self.points, self.faces, self.colors, self.normals = [], [], [], []
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1)
        bm.verts.index_update()
        self.directions = [v.co.copy() for v in bm.verts]
        self.tris = [tuple(v.index for v in f.verts) for f in bm.faces]
        bm.free()

    def point(self, p, normal, light, warmth):
        self.points.append(p)
        self.normals.append(normal.normalized())
        # Linear vertex colours also give a usable untextured preview in Blender.
        t = max(0, min(1, light))
        dark = Vector((0.018, 0.064, 0.043))
        mid = Vector((0.101, 0.234, 0.061) if self.shrub else (0.073, 0.187, 0.070))
        tip = Vector((0.362, 0.470, 0.113) if self.shrub else (0.313, 0.425, 0.123))
        c = dark.lerp(mid, t * 2) if t < .5 else mid.lerp(tip, t * 2 - 1)
        self.colors.append((c.x * warmth, c.y, c.z / warmth, 1.0))

    def pad(self, center, radii, turn, tilt, light, parent):
        """Uneven, overlapping shelves with a higher leading edge and a scalloped lip."""
        first = len(self.points)
        u, v = radial(turn), radial(turn + tau / 4)
        a, b, h = radii
        phase = self.rng.uniform(0, tau)
        warmth = self.rng.uniform(.91, 1.09)
        surface = []
        for d in self.directions:
            x, y, z = d
            r = (1 + .116 * sin(x * 4 + y * 3 + phase) * cos(z * 4 - phase)
                 + .074 * sin(y * 6 + phase - x * 2) + self.rng.uniform(-.045, .045))
            span = r * (1 + .10 * z)
            p = center + (u * (a * x + .14 * b * y) + v * (b * y)) * span
            p += UP * (h * z * r + tilt * a * x + .10 * h * sin(4 * y + phase))
            n = (u * x + v * y + UP * (z - tilt * x)).normalized()
            shade = light + .185 * z + .24 * (r - 1) + .04 * x
            self.point(p, n * .55 + parent * .45 + UP * .24, shade, warmth)
            if z > -.56 and p.z > .055:
                surface.append((p, n, shade))
        self.faces.extend(tuple(first + i for i in f) for f in self.tris)
        return surface

    def spray(self, anchor, normal, light, size):
        """A fan of closed, keeled lanceolate leaves, each rooted just inside its pad."""
        rng = self.rng
        side = normal.cross(UP)
        if side.length < .1:
            side = radial(rng.uniform(0, tau))
        side.normalize()
        axis = (normal + UP * rng.uniform(.14, .58) + side * rng.uniform(-.6, .6)).normalized()
        flat = axis.cross(side).normalized()
        base = anchor - normal * (.23 * size)
        for shift in (-1, 0, 1):
            length = size * rng.uniform(.76, 1.14) * (1.12 if shift == 0 else .88)
            along = (axis + side * shift * rng.uniform(.56, 1.02) + flat * rng.uniform(-.36, .36)).normalized()
            width = flat.cross(along).normalized()
            spine = along.cross(width).normalized()
            mid = base + along * (.48 * length)
            edge = width * (length * rng.uniform(.18, .28))
            end = base + along * length - UP * (.14 * length)
            ridge = spine * (.105 * length)
            k = len(self.points)
            n = normal + UP * .53
            tint = rng.uniform(.92, 1.11)
            value = light + rng.uniform(-.07, .07)
            for p, delta, bend in (
                (base, -.13, 0), (mid + edge, .025, .2), (end, .125, 0),
                (mid - edge, -.01, -.2), (mid + ridge, .16, 0), (mid - ridge, -.08, 0)
            ):
                self.point(p, n + width * bend, value + delta, tint)
            for i in range(4):
                j = (i + 1) % 4
                self.faces.extend(((k + i, k + j, k + 4), (k + j, k + i, k + 5)))

    def clump(self, center, radii, count):
        rng = self.rng
        a, b, h = radii
        phase = rng.uniform(0, tau)
        value = .455 if self.shrub else .405 + .047 * (center.z - 4)
        value += rng.uniform(-.055, .045)
        main = self.pad(center, (.86*a, .86*b, .83*h), 0, .06, value - .09, UP)
        for i in range(count):
            angle = phase + i * 2.39996 + rng.uniform(-.21, .21)
            ray = radial(angle)
            z = rng.uniform(.24, .78) if i % 3 == 1 else rng.uniform(-.37, .22)
            reach = rng.uniform(.59, .79) * (1 - .63 * max(z, 0))
            out = Vector((ray.x * a, ray.y * b, 0))
            c = center + out * reach + UP * (z * h)
            dims = (a * rng.uniform(.39, .55), b * rng.uniform(.33, .57), h * rng.uniform(.42, .68))
            normal = (ray + UP * (.36 + z)).normalized()
            skin = self.pad(c, dims, angle + rng.uniform(-.6, .6), rng.uniform(-.32, .26),
                            value + .14 * z + rng.uniform(-.075, .07), normal)
            # Grow sprays only from outward-facing parts of the rim.
            exposed = [s for s in skin if s[1].dot(normal) > .35]
            rng.shuffle(exposed)
            for p, n, light in exposed[:6 if self.shrub else 4]:
                self.spray(p, n, light, rng.uniform(.105, .165) if self.shrub else rng.uniform(.15, .245))
        if self.shrub:
            for p, n, light in main:
                if n.z > .48:
                    self.spray(p, n, light + .06, rng.uniform(.11, .16))

    def to_object(self, collection, name, material):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.points, [], self.faces)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(me)
        bm.free()
        me.update()
        for face in me.polygons:
            face.use_smooth = True
        cl = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
        for vertex, color in zip(cl.data, self.colors):
            vertex.color = color
        me.normals_split_custom_set_from_vertices(self.normals)
        me.materials.append(material)
        ob = bpy.data.objects.new(name, me)
        collection.objects.link(ob)
        return ob
