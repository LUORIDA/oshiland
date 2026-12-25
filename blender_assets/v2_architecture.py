"""Metre-scale, Y-up architectural solids. Use in a fresh background Blender process."""
from math import sin, cos, tau
from pathlib import Path
from collections import defaultdict
import bpy
import bmesh
from mathutils import Vector

MODELS = Path(__file__).resolve().parents[1] / "assets" / "models"


def clear_export_scene():
    # Never clear a live Blender session.
    if not bpy.app.background:
        raise RuntimeError("Run the builder with blender --background --python")
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mat in list(bpy.data.materials):
        if not mat.users or mat.name.startswith(("Mat_", "Cut_")):
            bpy.data.materials.remove(mat, do_unlink=True)


def hoop(x, y, z, r, n, phase=0):
    return [(x+r*cos(tau*i/n+phase), y, z+r*sin(tau*i/n+phase)) for i in range(n)]


class Batches:
    def __init__(self):
        self.parts = defaultdict(lambda: ([], []))

    def loft(self, mat, rings):
        verts, faces = self.parts[mat]
        start = len(verts)
        n = len(rings[0])
        for i, ring in enumerate(rings):
            assert len(ring) == n
            verts.extend((x, -z, y) for x, y, z in ring)
            a = start + n*i
            if i:
                for j in range(n):
                    p, q = a+j, a+(j+1)%n
                    faces.append((p-n, q-n, q, p))
        faces.append(tuple(reversed(range(start, start+n))))
        faces.append(tuple(range(a, a+n)))

    def box(self, mat, x, y, z, w, h, d):
        self.loft(mat, [[(x+i*w/2, yy, z+j*d/2) for i,j in [(-1,1),(1,1),(1,-1),(-1,-1)]]
                        for yy in (y-h/2, y+h/2)])

    def post(self, mat, x, z, profile, n=12, phase=0):
        self.loft(mat, [hoop(x,y,z,r,n,phase) for y,r in profile])

    def beam(self, mat, a, b, width, height=None, sides=4):
        axis = (Vector(b)-Vector(a)).normalized()
        up = Vector((0,1,0)) if abs(axis.y)<.98 else Vector((0,0,1))
        u = axis.cross(up).normalized()
        v = u.cross(axis)
        scale = 2**-.5 if sides == 4 else .5
        angles = [tau*(i+.5)/sides for i in range(sides)]
        self.loft(mat, [[Vector(p)+scale*(width*cos(t)*u+(height or width)*sin(t)*v)
                         for t in angles] for p in (a,b)])

    def lantern(self, x, z, hook, r=.16):
        y = hook-.43
        self.post("WarmTimber",x,z,[(y-.20,.076),(y+.20,.076),(y+.21,.018),(hook,.018)],8)
        self.post("LanternPaper",x,z,[(y-.17,.58*r),(y-.11,r),(y+.11,r),(y+.17,.58*r)])
        self.post("ClothRed",x,z,[(y-.37,.035),(y-.22,.018),(y-.18,.03)],6)

    def export(self, filename, names):
        clear_export_scene()
        total = 0
        for key,(verts,faces) in self.parts.items():
            mesh = bpy.data.meshes.new(names[key])
            mesh.from_pydata(verts, [], faces)
            assert not mesh.validate(), names[key]
            bm = bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
            assert all(e.is_manifold for e in bm.edges)
            bm.to_mesh(mesh)
            bm.free()
            obj = bpy.data.objects.new(names[key],mesh)
            bpy.context.scene.collection.objects.link(obj)
            obj.data.materials.append(bpy.data.materials.new("Mat_"+key))
            total += sum(len(f.vertices)-2 for f in mesh.polygons)
        print(filename, total, "triangles")
        bpy.ops.export_scene.gltf(filepath=str(MODELS/(filename+".glb")),export_format="GLB",
                                  export_image_format="NONE",export_apply=True)
