"""Build and render the two standalone tree assets for art review."""

from math import atan2, cos, pi, sin, tau
from pathlib import Path
from random import Random

import bpy
import numpy as np
from mathutils import Vector


ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "blender_assets" / "tree_review" / "refined"
UP = Vector((0, 0, 1))


class Geometry:
    def __init__(self):
        self.vertices, self.faces, self.uv, self.colors, self.normals = [], [], [], [], []

    def tube(self, points, sides, phase=0.0):
        start = len(self.vertices)
        distance = 0.0
        for i, (point, radius) in enumerate(points):
            before = points[max(0, i - 1)][0]
            after = points[min(i + 1, len(points) - 1)][0]
            tangent = (after - before).normalized()
            axis = Vector((0, 1, 0)) if abs(tangent.y) < 0.9 else Vector((1, 0, 0))
            sideways = axis.cross(tangent).normalized()
            other = tangent.cross(sideways)
            distance += (point - before).length
            for j in range(sides):
                angle = tau * j / sides
                flute = 1 + 0.10 * sin(5 * angle + phase + i * 0.11) + 0.070 * cos(3 * angle - phase)
                self.vertices.append(point + radius * flute * (cos(angle) * sideways + sin(angle) * other))
                self.uv.append((j / sides, distance * 0.8))
        for i in range(len(points) - 1):
            for j in range(sides):
                ring = start + i * sides
                next_j = (j + 1) % sides
                self.faces.append((ring + j, ring + next_j, ring + sides + next_j, ring + sides + j))
        self.faces.append(tuple(start + j for j in reversed(range(sides))))
        self.faces.append(tuple(start + (len(points) - 1) * sides + j for j in range(sides)))

    def leaf(self, position, forward, size, color, normal, willow):
        forward = forward.normalized()
        right = forward.cross(UP)
        if right.length_squared < 0.01:
            right = forward.cross(Vector((0, 1, 0)))
        right.normalize()
        raised = right.cross(forward).normalized()
        if willow:
            outline = [(0, 0), (-0.16, 0.26), (-0.13, 0.59), (0.04, 1),
                       (0.14, 0.56), (0.17, 0.24)]
            ridge = (0.02, 0.36, 0.10)
        else:
            outline = [(0, 0), (-0.46, 0.55), (-0.56, 0.76), (-0.39, 0.92),
                       (-0.15, 1), (0, 0.89), (0.17, 1), (0.44, 0.91),
                       (0.56, 0.73)]
            ridge = (0, 0.57, 0.13)
        start = len(self.vertices)
        self.vertices.extend(position + size * (x * right + y * forward) for x, y in outline)
        self.vertices.append(position + size * (ridge[0] * right + ridge[1] * forward + ridge[2] * raised))
        center = start + len(outline)
        for i in range(len(outline)):
            self.faces.append((start + (i + 1) % len(outline), start + i, center))
        self.colors.extend([(*(channel * (0.78 + y * 0.22) for channel in color), 1)
                            for _, y in outline] + [(*color, 1)])
        smooth_normal = (normal * 0.85 + raised * 0.15).normalized()
        self.normals.extend([smooth_normal] * (len(outline) + 1))

    def object(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        for face in mesh.polygons:
            face.use_smooth = True
        if self.uv:
            layer = mesh.uv_layers.new()
            for face in mesh.polygons:
                coords = [self.uv[mesh.loops[i].vertex_index] for i in face.loop_indices]
                seam = len(coords) == 4 and max(u for u, _ in coords) - min(u for u, _ in coords) > 0.55
                for index, (u, v) in zip(face.loop_indices, coords):
                    layer.data[index].uv = (1.0 if seam and u == 0 else u, v)
        if self.colors:
            layer = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
            for element, color in zip(layer.data, self.colors):
                element.color = color
            mesh.normals_split_custom_set_from_vertices(self.normals)
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def polar(angle):
    return Vector((cos(angle), sin(angle), 0))


def smooth_path(points):
    result = []
    for i, (start, radius) in enumerate(points[:-1]):
        previous = points[max(0, i - 1)][0]
        end, end_radius = points[i + 1]
        following = points[min(len(points) - 1, i + 2)][0]
        for t in (0, 1 / 3, 2 / 3):
            position = 0.5 * (2 * start + (end - previous) * t
                              + (2 * previous - 5 * start + 4 * end - following) * t**2
                              + (-previous + 3 * start - 3 * end + following) * t**3)
            result.append((position, radius + (end_radius - radius) * t))
    return result + points[-1:]


def material(name, color):
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*color, 1)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = 0.92
    shader.inputs["Specular IOR Level"].default_value = 0.11
    return result, shader


def soften_bark(image, tint):
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    rgba = pixels.reshape((height, width, 4))
    rgb = rgba[:, :, :3].copy()
    # Preserve long vertical grain and blend away the small high-contrast spots.
    soft = sum(np.roll(rgb, offset, axis=1) for offset in (-9, -5, -2, 0, 2, 5, 9)) / 7
    luma = soft @ np.array((0.30, 0.58, 0.12), dtype=np.float32)
    rgba[:, :, :3] = np.clip(luma[:, :, None] * 0.47 + np.array(tint) * 0.55
                            + (rgb - soft) * 0.12, 0, 1)
    image.pixels.foreach_set(pixels)
    image.update()
    image.pack()


def bark_material(name, willow):
    result, shader = material(name, (0.24, 0.18, 0.12))
    nodes, links = result.node_tree.nodes, result.node_tree.links
    textures = ROOT / "assets" / "textures" / "pbr"
    for suffix in ("albedo.jpg", "normal.png", "arm.jpg"):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(textures / f"maple_bark_{suffix}"))
        if not suffix.startswith("albedo"):
            tex.image.colorspace_settings.name = "Non-Color"
        if max(tex.image.size) > 2048:
            factor = 2048 / max(tex.image.size)
            tex.image.scale(*(round(size * factor) for size in tex.image.size))
            tex.image.pack()
        if suffix.startswith("albedo"):
            soften_bark(tex.image, (0.36, 0.30, 0.22) if willow else (0.34, 0.25, 0.16))
            links.new(tex.outputs["Color"], shader.inputs["Base Color"])
        else:
            if suffix.startswith("normal"):
                normal = nodes.new("ShaderNodeNormalMap")
                normal.inputs["Strength"].default_value = 0.32
                links.new(tex.outputs["Color"], normal.inputs["Color"])
                links.new(normal.outputs["Normal"], shader.inputs["Normal"])
            else:
                channels = nodes.new("ShaderNodeSeparateColor")
                links.new(tex.outputs["Color"], channels.inputs["Color"])
                links.new(channels.outputs["Green"], shader.inputs["Roughness"])
    return result


def leaf_material(name):
    result, shader = material(name, (0.5, 0.5, 0.25))
    vertex_color = result.node_tree.nodes.new("ShaderNodeVertexColor")
    vertex_color.layer_name = "Col"
    result.node_tree.links.new(vertex_color.outputs["Color"], shader.inputs["Base Color"])
    return result


def gradient(dark, light, value):
    return tuple(a + (b - a) * value for a, b in zip(dark, light))


def crown_pads(wood, willow, rng):
    if willow:
        trunk = [((0, 0, -1.14), 0.47), ((-0.10, 0, -0.22), 0.59),
                 ((-0.43, 0, 0.40), 0.44), ((-0.53, 0.03, 0.99), 0.39),
                 ((-0.21, 0.09, 1.69), 0.36), ((0.41, 0.14, 2.38), 0.31),
                 ((0.74, 0.15, 2.97), 0.25), ((0.71, 0.10, 3.58), 0.18),
                 ((0.40, 0.06, 4.18), 0.10), ((0.34, 0.18, 4.87), 0.028)]
        branches = [
            (5, (-2.65, -0.74, 4.43)), (6, (3.32, 0.20, 4.54)),
            (6, (-1.76, 1.61, 4.84)), (6, (1.84, -1.76, 4.28)),
            (7, (-2.30, -0.33, 5.25)), (7, (2.46, 1.26, 5.11)),
            (7, (0.45, 2.04, 5.18)), (8, (-0.78, -1.42, 5.72)),
            (8, (1.41, 0.38, 5.86)), (8, (-0.02, 0.69, 6.12)),
        ]
    else:
        trunk = [((0, 0, -1.20), 0.48), ((0, 0, -0.25), 0.64),
                 ((0.03, 0.02, 0.28), 0.48), ((0.00, 0.04, 1.00), 0.38),
                 ((-0.04, 0.03, 1.90), 0.35), ((0.13, -0.04, 2.62), 0.32),
                 ((0.40, 0.08, 3.44), 0.26), ((0.15, 0.13, 4.35), 0.19),
                 ((0.01, 0.08, 5.45), 0.11), ((0.28, -0.04, 6.70), 0.029)]
        branches = [
            (5, (-2.82, -0.71, 3.28)), (6, (2.96, 0.36, 3.58)),
            (6, (-0.76, -2.15, 4.33)), (6, (1.47, 1.89, 4.46)),
            (6, (-3.24, 0.64, 4.96)), (7, (3.06, 0.76, 5.34)),
            (7, (-2.06, -1.36, 5.71)), (7, (1.32, -1.35, 5.80)),
            (8, (-0.98, 0.85, 6.57)), (8, (0.62, 0.15, 7.15)),
        ]
    trunk = [(Vector(point), radius) for point, radius in trunk]
    wood.tube(smooth_path(trunk), 20, 0.4)
    for i in range(10):
        ray = polar(i * tau / 10 + rng.uniform(-0.20, 0.20))
        side = ray.cross(UP)
        span = rng.uniform(0.85, 1.60)
        root_height = rng.uniform(0.54, 0.76)
        trunk_center = Vector((-0.46, 0.02, 0)) if willow else Vector((0.02, 0.03, 0))
        wood.tube(smooth_path([(trunk_center + ray * 0.11 + UP * root_height, 0.15),
                   (trunk_center * 0.55 + ray * (span * 0.43) + UP * 0.14, 0.15),
                   (ray * (span * 0.80) + side * 0.12 - UP * 0.03, 0.086),
                   (ray * span + side * 0.19 - UP * 0.51, 0.05),
                   (ray * (span + 0.20) + side * 0.16 - UP * rng.uniform(0.90, 1.25), 0.014)]),
                  7, i)

    pads = []
    for i, (level, target) in enumerate(branches):
        base, radius = trunk[level]
        tip = Vector(target)
        sideways = (tip - base).cross(UP).normalized()
        arc = 0.38 if willow else -0.23
        elbow = base.lerp(tip, 0.43) + sideways * rng.uniform(-0.28, 0.28) + UP * arc
        arch = base.lerp(tip, 0.76) + sideways * rng.uniform(-0.19, 0.19) + UP * (arc * 0.8)
        wood.tube(smooth_path([(base, radius * 0.71), (elbow, radius * 0.49),
                               (arch, radius * 0.25), (tip, 0.012)]), 9, i)
        for j, (spread, advance) in enumerate(((-1, 0.62), (0, 1.0), (1, 0.81))):
            end = base.lerp(tip, advance) + sideways * (spread * rng.uniform(0.50, 0.87))
            if spread:
                end += UP * rng.uniform(0.36, 0.67)
                middle = elbow.lerp(end, 0.56) + UP * (0.16 if willow else -0.06)
                wood.tube(smooth_path([(elbow, radius * 0.30), (middle, 0.034), (end, 0.009)]), 6, j)
            outward = end.copy()
            outward.z = 0.0
            angle = atan2(outward.y, outward.x)
            pads.append((end, angle, i))
    return pads


def ginkgo_leaves(wood, leaves, pads, rng):
    for center, angle, level in pads:
        ray = polar(angle)
        for twig in range(8):
            direction = polar(angle + (twig - 3.5) * 0.69)
            crown = center + direction * rng.uniform(0.26, 0.83) + UP * rng.uniform(-0.22, 0.46)
            wood.tube([(center, 0.014), (center.lerp(crown, 0.5) + UP * 0.07, 0.008),
                       (crown, 0.003)], 4, twig)
            for i in range(13):
                facing = polar(rng.uniform(0, tau))
                height = rng.uniform(-0.24, 0.35)
                position = center.lerp(crown, rng.uniform(0.15, 1.10)) + facing * rng.uniform(0.02, 0.18) + UP * height
                normal = (facing * 0.53 + ray * 0.26 + UP * (0.65 + height)).normalized()
                color = gradient((0.30, 0.105, 0.006), (0.78, 0.40, 0.020),
                                 rng.uniform(0.36, 0.75) + (height + 0.20) * 0.21)
                leaves.leaf(position, direction * 0.56 + facing * 0.73 + UP * rng.uniform(-0.75, 0.90),
                            rng.uniform(0.31, 0.48) * (1 - level * 0.013), color, normal, False)


def willow_leaves(wood, leaves, pads, rng):
    for center, angle, level in pads:
        for spray in range(10):
            direction = polar(angle + (spray - 4.5) * 0.40 + rng.uniform(-0.15, 0.15))
            spread = direction.cross(UP) * rng.uniform(-0.26, 0.26)
            start = center + spread - direction * rng.uniform(0.04, 0.23)
            span = rng.uniform(0.39, 0.94)
            drop = min(rng.uniform(1.96, 3.15) - level * 0.04, center.z - 1.12)
            def curve(t):
                return start + direction * (span * sin(1.41 * t)) + UP * (0.56 * sin(pi * t) - drop * t**2)
            if spray % 3 == 0:
                wood.tube([(curve(i / 4), 0.010 * (1 - i / 5)) for i in range(5)], 4, spray)
            for i in range(17):
                t = ((i + 1) / 18) ** 0.84
                side = direction.cross(UP) * (1 if i % 2 else -1) + direction * rng.uniform(-0.29, 0.46)
                position = curve(t)
                tint = rng.uniform(0.25, 0.58) + 0.14 * t
                color = gradient((0.038, 0.080, 0.018), (0.24, 0.39, 0.105), tint)
                normal = (direction * 0.58 + side * 0.29 + UP * 0.55).normalized()
                leaves.leaf(position, side * (0.82 - 0.48 * t) - UP * (0.55 + t),
                            rng.uniform(0.39, 0.62) * (1 - 0.32 * t), color, normal, True)


def shadow_proxy(name, pads, willow):
    proxy_material, _ = material("Mat_CanopyShadowProxy", (0.20, 0.18, 0.12))
    parts = []
    # Low-poly proxy volumes sit entirely inside the areas they stand in for.
    for first in range(0, len(pads), 3):
        center = pads[first + 1][0]
        for offset in (-1, 1):
            ray = polar(pads[first][1] + pi / 2)
            location = center + ray * offset * 0.30 - UP * (0.51 if willow else 0.22)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, location=location)
            obj = bpy.context.object
            obj.scale = (0.39, 0.42, 0.45) if willow else (0.57, 0.55, 0.36)
            parts.append(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = f"{name}_CanopyShadowProxy"
    obj.data.materials.append(proxy_material)
    return obj


def triangles(obj):
    return sum(len(face.vertices) - 2 for face in obj.data.polygons)


def preview(name, willow, canopy, proxy):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1080
    scene.render.resolution_y = 960
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Review ambient")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.68, 0.76, 0.92, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.48
    foliage_nodes = canopy.data.materials[0].node_tree
    shader = foliage_nodes.nodes.get("Principled BSDF")
    color = next(node for node in foliage_nodes.nodes if node.type == "VERTEX_COLOR")
    transmitted = foliage_nodes.nodes.new("ShaderNodeBsdfTranslucent")
    mix = foliage_nodes.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = 0.18
    foliage_nodes.links.new(color.outputs["Color"], transmitted.inputs["Color"])
    foliage_nodes.links.new(shader.outputs["BSDF"], mix.inputs[1])
    foliage_nodes.links.new(transmitted.outputs["BSDF"], mix.inputs[2])
    foliage_nodes.links.new(mix.outputs[0], foliage_nodes.nodes.get("Material Output").inputs["Surface"])
    floor_mat, _ = material("Warm limestone backdrop", (0.59, 0.54, 0.45))
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.095))
    bpy.context.object.data.materials.append(floor_mat)
    proxy.hide_render = True
    target = Vector((0.0, 0.0, 2.94 if willow else 3.48))
    for label, position, energy, size, color in [
        ("Warm key", (-5, -8, 13), 2600, 9, (1, 0.88, 0.70)),
        ("Sky fill", (6, -3, 8), 1800, 8, (0.74, 0.84, 1)),
        ("Back light", (1, 7, 11), 1700, 8, (1, 0.94, 0.83)),
    ]:
        data = bpy.data.lights.new(label, "AREA")
        data.energy, data.size, data.color = energy, size, color
        light = bpy.data.objects.new(label, data)
        scene.collection.objects.link(light)
        light.location = position
        light.rotation_euler = (target - light.location).to_track_quat("-Z", "Y").to_euler()
    data = bpy.data.cameras.new("Orthographic review")
    data.type = "ORTHO"
    data.ortho_scale = 9.4 if willow else 10.8
    camera = bpy.data.objects.new("Orthographic review", data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    for view, position in [("front", (2.8, -12, 7)), ("side", (12, 0, 7))]:
        camera.location = position
        camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(OUTPUT / f"{name}_{view}.png")
        bpy.ops.render.render(write_still=True)
    camera.location = (2.8, -12, 7)
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(OUTPUT / f"{name}_front.png")
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT / f"{name}.blend"))


def build(name, willow, seed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = Random(seed)
    wood, leaves = Geometry(), Geometry()
    pads = crown_pads(wood, willow, rng)
    if willow:
        willow_leaves(wood, leaves, pads, rng)
    else:
        ginkgo_leaves(wood, leaves, pads, rng)
    bark = wood.object(f"{name}_Wood", bark_material(f"Mat_{name.title()}Bark", willow))
    canopy = leaves.object(f"{name}_Foliage", leaf_material(f"Mat_True3D_{name.title()}Leaves"))
    proxy = shadow_proxy(name, pads, willow)
    assert 8000 <= triangles(bark) <= 12000
    assert triangles(canopy) <= 32_000
    assert 1200 <= triangles(proxy) <= 2000
    assert min(v.co.z for v in bark.data.vertices) <= -1
    print(f"{name}: wood={triangles(bark)}, foliage={triangles(canopy)}, proxy={triangles(proxy)}", flush=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in (bark, canopy, proxy):
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT / f"{name}.glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_normals=True,
                              export_attributes=True)
    preview(name, willow, canopy, proxy)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    build("ginkgo", False, 72)
    build("willow", True, 86)
