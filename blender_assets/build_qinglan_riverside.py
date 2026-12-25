"""Local Blender 5.2 source for Qinglan's three riverbank studies. No changes to the active scene."""
from math import sin, cos, tau
from pathlib import Path
from random import Random
import bpy
import bmesh
from mathutils import Vector

OUT = Path(__file__).resolve().parent / "market_review/v2_grove/riverside"
UP = Vector((0, 0, 1))
rng = Random(2841)


def radial(a):
    return Vector((cos(a), sin(a), 0))


class Plant:
    def __init__(self):
        self.vertices, self.faces, self.colors = [], [], []

    def stem(self, points, radii, color, sides=4):
        # Rings normal to the local direction, with square/triangular cross-sections.
        side = (points[-1] - points[0]).cross(UP)
        if side.length < 0.0001:
            side = Vector((1, 0, 0))
        side.normalize()
        first = len(self.vertices)
        for i, (p, radius) in enumerate(zip(points, radii)):
            tangent = (points[min(i+1, len(points)-1)] - points[max(0, i-1)]).normalized()
            front = tangent.cross(side).normalized()
            base = len(self.vertices)
            for j in range(sides):
                a = tau*j/sides
                self.vertices.append(p + radius*(side*cos(a) + front*sin(a)))
                self.colors.append(color)
                if i:
                    v, w = base+j, base+(j+1)%sides
                    self.faces.append((v-sides, w-sides, w, v))
        self.faces.append(tuple(reversed(range(first, first+sides))))
        self.faces.append(tuple(range(base, base+sides)))

    def leaf(self, start, mid, end, width, color, twist=0.):
        across = (end-start).cross(UP).normalized()
        ridge = (end-start).cross(across).normalized()
        axis = across*cos(twist) + ridge*sin(twist)
        i = len(self.vertices)
        self.vertices.extend([start, mid+axis*width, end, mid-axis*width,
                              mid-ridge*width*.39, mid+ridge*width*.19])
        self.colors.extend([color]*6)
        for j in range(4):
            a, b = i+j, i+(j+1)%4
            self.faces.extend([(a,b,i+4), (b,a,i+5)])

    def object(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        ink = mesh.color_attributes.new(name="Pigment", type="BYTE_COLOR", domain="POINT")
        for elem, rgb in zip(ink.data, self.colors):
            elem.color_srgb = (*[n/255 for n in rgb], 1.0)
        mesh.materials.append(material)
        return bpy.data.objects.new(name, mesh)


def reeds():
    plant = Plant()
    for i in range(17):
        a = i*2.4
        d = radial(a)
        base = d*rng.uniform(.02,.19)
        height = rng.uniform(.34,.8)
        lean = rng.uniform(.10,.28)
        plant.leaf(base-UP*.19, base+d*lean*.32+UP*height*.58,
                   base+d*lean+UP*height, rng.uniform(.019,.042),
                   rng.choice([(74,105,54),(123,144,62),(151,157,73),(95,132,66)]), .24)
    for j, h in enumerate([1.18,.83,1.04]):
        direction = radial(j*2.18)
        base = direction*.12
        tip = base + UP*h + direction*.12
        plant.stem([base-UP*.27,base+UP*.45,tip], [.014,.012,.006], (123,139,73))
        # Overlapping, swept seed spikes with broken silhouettes.
        for k in range(7):
            u = k/7
            p = tip + (direction*.12+UP*.28)*(u-.6)
            out = radial(k*2.4)*(.065-.04*u) + direction*.052
            plant.leaf(p,p+out*.6+UP*.072,p+out+UP*.16,.026-.012*u,
                       [(181,139,73),(212,174,99),(248,223,153)][k//3],.24)
    return plant


def fern():
    plant = Plant()
    for i in range(8):
        a = i*2.4
        d, side = radial(a), radial(a+tau/4)
        span = rng.uniform(.33,.53)
        rise = .19+.021*i
        def spine(t):
            return d*span*t + UP*(rise*t + .138*sin(t*3.65))
        plant.stem([spine(t) for t in [-.18,.25,.55,.8,1.]],
                   [.016,.011,.009,.007,.003],(96,128,60),3)
        for k in range(5):
            for sign in [-1,1]:
                u = .18+k*.146+sign*.019
                p = spine(u)
                length = .123*(1-.62*u*u)
                v = (d*.68 + side*sign + UP*(.64-u))*length
                plant.leaf(p,p+v*.46+UP*.012,p+v,.038-.018*u,
                           [(43,91,59),(68,119,62),(105,147,66),(144,166,75)][(k+i%2)//2],sign*.18)
        plant.leaf(spine(.82),spine(.97),spine(1.14),.027,(143,169,74))
    return plant


def trailing_vine():
    plant = Plant()
    for j, length in enumerate([.51,.91,.66]):
        def path(t):
            return Vector(((j-1)*.17+.059*sin(7*t+j),-.067*t-.061*sin(3*t),-length*t))
        plant.stem([path(i/10) for i in range(11)],[.012-i*.0008 for i in range(11)],(80,93,44))
        for i in range(10):
            t = .08+.092*i
            p = path(t)
            v = Vector(((-1)**i*.102,-.069,-.109))*(1.19-.44*t)
            plant.leaf(p,p+.41*v-UP*.014,p+v,.062-.022*t,
                       rng.choice([(73,112,56),(110,142,63),(54,93,53)]),(-1)**i*.75)
    return plant


def build():
    if not bpy.app.background:
        raise RuntimeError("Use a separate Blender background process")
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    study = bpy.context.scene
    study.name = "Qinglan Riverside"
    bpy.context.preferences.filepaths.save_version = 0
    mat = bpy.data.materials.new("QinglanPigment")
    mat.use_nodes = True
    nt = mat.node_tree
    shader = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Roughness'].default_value = .96
    paint = nt.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = 'Pigment'
    nt.links.new(paint.outputs['Color'], shader.inputs['Base Color'])
    models = []
    try:
        for name, generator, x, z in [('Reeds',reeds,-1.3,0),('Fern',fern,0,0),('Vine',trailing_vine,1.25,1.02)]:
            obj = generator().object(name,mat)
            study.collection.objects.link(obj)
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.export_scene.gltf(filepath=str(OUT / ('qinglan_'+name.lower()+'.glb')),
                                      use_selection=True, use_active_scene=True, export_vertex_color='ACTIVE',
                                      export_materials='NONE', export_active_vertex_color_when_no_material=True)
            obj.select_set(False)
            obj.location = (x,0,z)
            models.append(obj)
        path = OUT/'qinglan_riverside.blend'
        for area in bpy.context.screen.areas:
            if area.type == 'VIEW_3D':
                area.spaces.active.shading.color_type = 'VERTEX'
                area.spaces.active.region_3d.view_distance = 4.3
                area.spaces.active.region_3d.view_location = (0,0,.5)
        bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)
        print(path, [o.name for o in models])
    finally:
        bpy.context.view_layer.update()


if __name__ == "__main__":
    build()
