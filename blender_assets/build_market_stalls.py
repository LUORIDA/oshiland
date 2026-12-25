"""Build the tea and produce stalls as standalone Blender review assets."""

from math import cos, exp, pi, sin, tau
from pathlib import Path
from random import Random
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import v2_architecture as arch
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "blender_assets" / "market_review"
UP = Vector((0, 0, 1))
FRONT_EDGE = -1.11
BACK_EDGE = 1.08
ROOF_HALF_WIDTH = 1.64


def material(name, color, roughness=0.92):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1)
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Specular IOR Level"].default_value = 0.12
    return mat


def pbr(name, prefix, color, normal_strength):
    mat = material(name, color)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    textures = ROOT / "assets" / "textures" / "pbr"
    for suffix in ("albedo.jpg", "normal.png", "arm.jpg"):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(textures / f"{prefix}_{suffix}"))
        if not suffix.startswith("albedo"):
            tex.image.colorspace_settings.name = "Non-Color"
        if max(tex.image.size) > 2048:
            factor = 2048 / max(tex.image.size)
            tex.image.scale(*(round(side * factor) for side in tex.image.size))
            tex.image.pack()
        if suffix.startswith("albedo"):
            if prefix == "pavilion_wood":
                tint_cedar(tex.image)
            links.new(tex.outputs["Color"], shader.inputs["Base Color"])
        else:
            if suffix.startswith("normal"):
                normal = nodes.new("ShaderNodeNormalMap")
                normal.inputs["Strength"].default_value = normal_strength
                links.new(tex.outputs["Color"], normal.inputs["Color"])
                links.new(normal.outputs["Normal"], shader.inputs["Normal"])
            else:
                channels = nodes.new("ShaderNodeSeparateColor")
                links.new(tex.outputs["Color"], channels.inputs["Color"])
                links.new(channels.outputs["Green"], shader.inputs["Roughness"])
    return mat


def tint_cedar(image):
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    rgb = pixels.reshape((-1, 4))[:, :3]
    lightness = rgb @ np.array((0.30, 0.58, 0.12), dtype=np.float32)
    rgb[:] = (rgb * 0.48 + lightness[:, None] * 0.52) * (0.68, 0.63, 0.60)
    image.pixels.foreach_set(pixels)
    image.update()
    image.pack()


def mesh_object(name, verts, faces, mat, smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    if smooth:
        for face in mesh.polygons:
            face.use_smooth = True
    return obj


def box(name, center, size, mat, bevel=0.016, direction=None, grain_axis=2):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if direction is not None:
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = direction.to_track_quat("Z", "Y")
    obj.data.materials.append(mat)
    layer = obj.data.uv_layers.active
    grain_offset = center[0] * 0.61 + center[1] * 0.39 + center[2] * 0.15
    for polygon in obj.data.polygons:
        across = max(range(3), key=lambda i: abs(polygon.normal[i]))
        axes = [i for i in range(3) if i != across]
        if grain_axis in axes:
            axes.remove(grain_axis)
            axes.append(grain_axis)
        for loop_id in polygon.loop_indices:
            point = obj.data.vertices[obj.data.loops[loop_id].vertex_index].co
            layer.data[loop_id].uv = (point[axes[0]] * 0.95 + grain_offset, point[axes[1]] * 0.42)
    if bevel > 0:
        modifier = obj.modifiers.new("Soft worn edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        modifier = obj.modifiers.new("Planar shading", "WEIGHTED_NORMAL")
        modifier.keep_sharp = True
    return obj


def beam(a, b, width, mat, depth=None):
    a, b = Vector(a), Vector(b)
    direction = b - a
    return box("Tenoned timber", (a + b) * 0.5, (width, depth or width, direction.length),
               mat, min(width / 7, 0.022), direction)


def sweep(points, radii, mat, sides=8, name="Bent round stock"):
    points = [Vector(point) for point in points]
    verts, faces = [], []
    for i, point in enumerate(points):
        tangent = (points[min(i + 1, len(points) - 1)] - points[max(0, i - 1)]).normalized()
        reference = UP if abs(tangent.z) < 0.88 else Vector((0, 1, 0))
        across = tangent.cross(reference).normalized()
        other = tangent.cross(across)
        verts.extend(point + radii[i] * (across * cos(tau * j / sides) + other * sin(tau * j / sides))
                     for j in range(sides))
    for i in range(len(points) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            faces.append((i * sides + j, i * sides + k, (i + 1) * sides + k, (i + 1) * sides + j))
    faces.extend([tuple(reversed(range(sides))), tuple((len(points) - 1) * sides + j for j in range(sides))])
    return mesh_object(name, verts, faces, mat, True)


def cord(points, radius, mat, sides=6):
    return sweep(points, [radius] * len(points), mat, sides, "Cord")


def vessel(name, center, profile, mat, sides=24, direction=UP):
    # Closed radial cross section, including a recessed inner wall for bowls and baskets.
    verts, faces = [], []
    for radius, height in profile:
        verts.extend((radius * cos(tau * j / sides), radius * sin(tau * j / sides), height) for j in range(sides))
    for i in range(len(profile)):
        following = (i + 1) % len(profile)
        for j in range(sides):
            k = (j + 1) % sides
            faces.append((i * sides + j, i * sides + k, following * sides + k, following * sides + j))
    obj = mesh_object(name, verts, faces, mat, True)
    obj.location = center
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector(direction).normalized().to_track_quat("Z", "Y")
    return obj


def ellipsoid(name, center, radii, mat, direction=UP):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.scale = radii
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector(direction).normalized().to_track_quat("Z", "Y")
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def stone_foot(x, y, mat):
    verts = []
    for z, half in ((-0.62, 0.145), (0.01, 0.145), (0.16, 0.105)):
        verts.extend((x + dx * half, y + dy * half, z)
                     for dx, dy in [(-1, -1), (1, -1), (1, 1), (-1, 1)])
    faces = [(3, 2, 1, 0), (8, 9, 10, 11)]
    for tier in range(2):
        for j in range(4):
            k = (j + 1) % 4
            faces.append((4 * tier + j, 4 * tier + k, 4 * tier + k + 4, 4 * tier + j + 4))
    obj = mesh_object("Buried stone post footing", verts, faces, mat)
    layer = obj.data.uv_layers.new()
    for polygon in obj.data.polygons:
        along_y = abs(polygon.normal.x) > abs(polygon.normal.y)
        for index in polygon.loop_indices:
            p = obj.data.vertices[obj.data.loops[index].vertex_index].co
            across = p.y if along_y else p.x
            layer.data[index].uv = (across * 0.8, (p.y if polygon.normal.z > 0.9 else p.z) * 0.8)
    bevel = obj.modifiers.new("Weathered footing", "BEVEL")
    bevel.width, bevel.segments = 0.021, 2


def cloth_height(x, y, tea):
    ridge = 0.19 if tea else 0.93
    if y <= ridge:
        t = (y - FRONT_EDGE) / (ridge - FRONT_EDGE)
        height = 2.205 + (0.72 if tea else 0.71) * t - (0.186 if tea else 0.155) * sin(pi * t)
    else:
        t = (y - ridge) / (BACK_EDGE - ridge)
        height = 2.925 - 0.68 * t - 0.10 * sin(pi * t)
    edge = min(1.0, abs(x) / ROOF_HALF_WIDTH)
    from_ridge = abs(y - ridge) / (ridge - FRONT_EDGE if y <= ridge else BACK_EDGE - ridge)
    billow = (1 - edge * edge) * (0.164 + 0.030 * cos(7.7 * x + 1.25 * y))
    longitudinal = (0.046 * sin(10.6 * x + 0.65 * sin(y * 2.4))
                    + 0.016 * cos(16.4 * x - 0.82 * y)) * max(0, sin(pi * from_ridge)) ** 0.8
    ties = 0.016 * sin(41 * (edge + 0.13 * from_ridge)) * exp(-20 * (1 - edge))
    return height + .135 * (1 - edge**4) * from_ridge**.75 - billow * from_ridge**0.88 + (longitudinal + ties) * min(1, from_ridge * 4)


def linen_material(name, color):
    mat = material(name, color, 0.95)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Sheen Weight"].default_value = 0.08
    shader.inputs["Sheen Roughness"].default_value = 0.86
    texture_root = ROOT / "assets" / "textures" / "pbr"
    for suffix in ("albedo.jpg", "normal.jpg", "arm.jpg"):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(texture_root / f"rough_linen_{suffix}"), check_existing=True)
        if suffix == "albedo.jpg":
            tex.image = dye_linen(tex.image, name, color)
            canvas_uv = nodes.new("ShaderNodeUVMap")
            canvas_uv.uv_map = "Canvas color"
            links.new(canvas_uv.outputs["UV"], tex.inputs["Vector"])
            links.new(tex.outputs["Color"], shader.inputs["Base Color"])
            continue
        weave_uv = nodes.new("ShaderNodeUVMap")
        weave_uv.uv_map = "Weave"
        links.new(weave_uv.outputs["UV"], tex.inputs["Vector"])
        if suffix == "normal.jpg":
            tex.image.colorspace_settings.name = "Non-Color"
            normal = nodes.new("ShaderNodeNormalMap")
            normal.uv_map = "Weave"
            normal.inputs["Strength"].default_value = 0.60
            links.new(tex.outputs["Color"], normal.inputs["Color"])
            links.new(normal.outputs["Normal"], shader.inputs["Normal"])
        else:
            tex.image.colorspace_settings.name = "Non-Color"
            channels = nodes.new("ShaderNodeSeparateColor")
            links.new(tex.outputs["Color"], channels.inputs["Color"])
            links.new(channels.outputs["Green"], shader.inputs["Roughness"])
    return mat


def dye_linen(source, name, color):
    width, height = source.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    source.pixels.foreach_get(pixels)
    luma = pixels.reshape((height, width, 4))[:, :, :3] @ np.array((0.30, 0.58, 0.12), dtype=np.float32)
    size = 2048
    x = np.linspace(0, 1, size, endpoint=False, dtype=np.float32)[None, :]
    y = np.linspace(0, 1, size, endpoint=False, dtype=np.float32)[:, None]
    # Tile the scanned yarns while keeping the fading and handling marks unique to each panel.
    tiled = luma[(y * height * 4.3).astype(np.int32) % height, (x * width * 6.0).astype(np.int32) % width]
    weave = np.clip(tiled / max(0.02, np.mean(luma)), 0.46, 1.52)
    thread_color = 1 + 0.60 * (weave - 1)
    patchy_dye = (np.sin(27 * x + 0.82 * np.sin(12 * y)) * np.sin(12 * y + 1.8 * x)
                  + 0.55 * np.cos(47 * x - 4 * y) * np.cos(26 * y - 3 * x))
    faded_edges = 0.13 * (np.exp(-20 * x) + np.exp(-20 * (1 - x)) + np.exp(-17 * y))
    variation = thread_color * (0.93 + 0.082 * patchy_dye + faded_edges)
    dye = np.array([12.92 * c if c <= 0.0031308 else 1.055 * c**(1 / 2.4) - 0.055 for c in color])
    packed = np.ones((size, size, 4), dtype=np.float32)
    packed[:, :, :3] = np.clip(variation[:, :, None] * dye, 0, 1)
    result = bpy.data.images.new(f"{name}_DyedLinen", width=size, height=size)
    result.pixels.foreach_set(packed.ravel())
    result.update()
    result.pack()
    return result


def canopy_sheet(tea, fabric, binding):
    ridge = 0.19 if tea else 0.93
    hem = -1.044 if tea else -0.986
    # One continuous surface shares every vertex at the sewn edges and ridge.
    xs = [-ROOF_HALF_WIDTH] + [-1.59 + 3.18 * i / 40 for i in range(41)] + [ROOF_HALF_WIDTH]
    ys = [FRONT_EDGE, (FRONT_EDGE + hem) * 0.5] + [hem + (ridge - hem) * j / 16 for j in range(17)]
    if tea:
        ys.extend(ridge + (1.026 - ridge) * j / 12 for j in range(1, 13))
        ys.extend([1.052, BACK_EDGE])
    verts = [(x, y, cloth_height(x, y, tea)) for y in ys for x in xs]
    faces, trimmed = [], []
    width = len(xs)
    for j in range(len(ys) - 1):
        for i in range(width - 1):
            a = j * width + i
            faces.append((a, a + 1, a + width + 1, a + width))
            trimmed.append(i in (0, width - 2) or j < 2 or (tea and j >= len(ys) - 3))
    obj = mesh_object("Continuous sewn linen canopy", verts, faces, fabric, True)
    obj.data.materials.append(binding)
    uv = obj.data.uv_layers.new(name="Canvas color")
    weave_uv = obj.data.uv_layers.new(name="Weave")
    for poly, is_binding in zip(obj.data.polygons, trimmed):
        poly.material_index = int(is_binding)
        for index in poly.loop_indices:
            x, y, z = verts[obj.data.loops[index].vertex_index]
            uv.data[index].uv = ((x + ROOF_HALF_WIDTH) / (2 * ROOF_HALF_WIDTH), (y - FRONT_EDGE) / (ys[-1] - FRONT_EDGE))
            weave_uv.data[index].uv = (x / 0.55, (y + 0.18 * z) / 0.50)
    thickness = obj.modifiers.new("Reinforced linen thickness", "SOLIDIFY")
    thickness.thickness = 0.009
    return obj


def awning(tea, wood, rope):
    ridge = 0.19 if tea else 0.93
    fabric = material("Mat_Stall_Flax", (.54,.38,.21))
    binding = material("Mat_Stall_Binding", (.30,.18,.10))
    canopy = canopy_sheet(tea, fabric, binding)
    beam((-1.76, ridge, 2.795), (1.76, ridge, 2.795), 0.105, wood)
    for y in (-1.10, 1.07) if tea else (-1.10,):
        beam((-1.77, y, 2.002), (1.77, y, 2.002), 0.095, wood)
    for x in (-1.52, 1.52):
        sections = [-1.10 + i * (ridge + 1.10) / 5 for i in range(6)]
        if tea:
            sections.extend(ridge + i * (1.08 - ridge) / 4 for i in range(1, 5))
        for a, b in zip(sections, sections[1:]):
            beam((x, a, cloth_height(x, a, tea) - 0.113), (x, b, cloth_height(x, b, tea) - 0.113),
                 0.086, wood)
        for y, z in ((-1.10, 2.067), (ridge, 2.825)):
            for offset in (-0.028, -0.009, 0.010, 0.029):
                pts = [(x + offset + 0.007 * t / 15, y + 0.076 * cos(tau * t / 17),
                        z + 0.100 * sin(tau * t / 17)) for t in range(18)]
                cord(pts, 0.0095, rope)
    edge_y = FRONT_EDGE
    cord([(x / 40, edge_y - 0.004, cloth_height(x / 40, edge_y, tea) - 0.004)
          for x in range(-65, 66)], 0.010, rope)
    if tea:
        seam_y = -0.46
        for row in (-0.013, 0.013):
            for i in range(-22, 23):
                x = i * 0.071
                pts = [(x + dx, seam_y + row + dy,
                        cloth_height(x + dx, seam_y + row + dy, True) + 0.008)
                       for dx, dy in ((-0.011, -0.002), (0.0, 0), (0.011, 0.002))]
                cord(pts, 0.0026, rope, 5)
    return canopy


def frame(tea, wood, stone):
    for x in (-1.47, 1.47):
        for y in (-0.88, 0.85):
            stone_foot(x, y, stone)
            top = 2.12 if tea or y < 0 else 2.755
            beam((x, y, 0.125), (x, y, top), 0.194, wood)
            brace_y = y + (0.42 if y < 0 else -0.42)
            beam((x, y, 1.72), (x, brace_y, 2.032), 0.113, wood)
            outer = -1 if x < 0 else 1
            for height in (1.879, 2.020):
                box("Offset square tenon peg", (x + outer * 0.091, y + 0.012, height),
                    (0.018, 0.032, 0.032), wood, 0.003)
        beam((x, -0.93, 2.040), (x, 0.92, 2.040), 0.117, wood)
        if tea:
            beam((x, 0.19, 2.04), (x, 0.19, 2.79), 0.140, wood)
            beam((x, -0.63, 2.088), (x, 0.19, 2.64), 0.075, wood)
            beam((x, 0.74, 2.088), (x, 0.19, 2.64), 0.075, wood)
    for y in (-0.88, 0.85):
        beam((-1.52, y, 2.032), (1.52, y, 2.032), 0.124, wood)
        for side in (-1, 1):
            beam((1.46 * side, y, 1.69), (1.00 * side, y, 2.002), 0.094, wood)
            box("Transverse beam peg", (1.47 * side, y - 0.091, 2.031),
                (0.036, 0.018, 0.033), wood, 0.004)


def counter(wood, tea):
    xmin, xmax = -1.41, 0.65 if tea else 1.19
    mid, width = (xmin + xmax) / 2, xmax - xmin
    for i in range(4):
        box("Counter top plank", (mid, -0.77 + 0.182 * i, 0.83), (width + 0.09, 0.177, 0.088), wood, grain_axis=0)
    for x in (xmin + 0.06, xmax - 0.06):
        for y in (-0.825, -0.24):
            box("Counter leg", (x, y, 0.406), (0.10, 0.10, 0.808), wood)
    count = 12 if tea else 15
    for i in range(count):
        pitch = (width - 0.18) / count
        box("Counter apron slat", (xmin + 0.09 + pitch * (i + 0.5), -0.817, 0.424),
            (pitch - 0.009, 0.072, 0.66), wood, 0.006)
    box("Recessed apron backing", (mid, -0.772, 0.424), (width - 0.13, 0.030, 0.65), wood, 0.006)
    for x in (xmin + 0.06, xmax - 0.06):
        for y in (-0.70, -0.55, -0.40, -0.25):
            box("Counter return", (x, y, 0.426), (0.068, 0.14, 0.66), wood, 0.006)
    for height in (0.105, 0.752):
        box("Counter apron rail", (mid, -0.86, height), (width, 0.055, 0.087), wood, grain_axis=0)
    for x in (xmin + 0.22, mid, xmax - 0.22):
        box("Counter ledge support", (x, -0.823, 0.746), (0.070, 0.102, 0.127), wood, 0.011)


def seat(center, width, depth, height, wood):
    x, y = center
    for i in range(4):
        pitch = depth / 4
        box("Seat plank", (x, y - depth / 2 + pitch * (i + 0.5), height - 0.025),
            (width, pitch - 0.006, 0.05), wood, 0.011, grain_axis=0)
    for sign in (-1, 1):
        for direction in (-1, 1):
            beam((x + sign * width * 0.42, y + direction * depth * 0.42, 0.014),
                 (x + sign * width * 0.34, y + direction * depth * 0.34, height - 0.037), 0.061, wood)
        beam((x - width * 0.38, y + sign * depth * 0.38, height * 0.38),
             (x + width * 0.38, y + sign * depth * 0.38, height * 0.38), 0.035, wood)
        beam((x + sign * width * 0.38, y - depth * 0.38, height * 0.38),
             (x + sign * width * 0.38, y + depth * 0.38, height * 0.38), 0.035, wood)


def crate(center, size, wood):
    x, y, z = center
    w, d, h = size
    box("Crate floor", (x, y, z + 0.037), (w, d, 0.070), wood, 0.007, grain_axis=0)
    for i in range(4):
        for side in (-1, 1):
            box("Crate face plank", (x + w * (i - 1.5) / 4, y + side * (d / 2 - 0.023), z + h / 2),
                (w / 4 - 0.009, 0.047, h - 0.052), wood, 0.006)
            box("Crate side plank", (x + side * (w / 2 - 0.023), y + d * (i - 1.5) / 4, z + h / 2),
                (0.047, d / 4 - 0.007, h - 0.053), wood, 0.006)
    for side in (-1, 1):
        for height in (z + 0.054, z + h - 0.036):
            box("Crate edging", (x, y + side * d / 2, height), (w + 0.028, 0.045, 0.065), wood, 0.008, grain_axis=0)
        for x_sign in (-1, 1):
            box("Crate corner stile", (x + x_sign * (w / 2 - 0.022), y + side * d / 2, z + h / 2),
                (0.058, 0.049, h), wood, 0.008)


def toroidal_cord(center, radius, strand, mat, rings=36):
    x, y, z = center
    profile = [(radius + cos(tau * j / 7) * strand, sin(tau * j / 7) * strand) for j in range(7)]
    return vessel("Wicker rim", (x, y, z), profile, mat, rings)


def jar_cover(x, y, z, scale, cream, rope):
    rings = ((0.005, 0.019), (0.076, 0.020), (0.103, 0.013), (0.108, -0.013), (0.127, -0.033))
    count = 36
    verts = []
    for index, (radius, height) in enumerate(rings):
        for j in range(count):
            theta = tau * j / count
            fold = sin(9 * theta + 0.4) + 0.35 * cos(5 * theta)
            shape = radius + index**2 * 0.00055 * fold
            vertical = height + index**2 * 0.00052 * fold
            verts.append((x + scale * shape * cos(theta), y + scale * shape * sin(theta), z + scale * vertical))
    faces = [tuple(range(count))]
    for i in range(len(rings) - 1):
        for j in range(count):
            a, b = i * count + j, i * count + (j + 1) % count
            faces.append((a, a + count, b + count, b))
    obj = mesh_object("Gathered linen lid cover", verts, faces, cream, True)
    obj.modifiers.new("Folded cloth thickness", "SOLIDIFY").thickness = 0.004
    toroidal_cord((x, y, z - 0.014 * scale), 0.110 * scale, 0.0065 * scale, rope)


def tea_items(wood, rope, cream):
    clay = material("Mat_Stall_DarkClay", (0.095, 0.058, 0.035), 0.81)
    glaze = material("Mat_Stall_Celadon", (0.30, 0.39, 0.26), 0.63)
    jar_clay = material("Mat_Stall_JarClay", (0.20, 0.105, 0.045), 0.87)
    x, y, z = -1.12, -0.54, 0.877
    vessel("Clay pot body", (x, y, z), [(0.006, 0.004), (0.097, 0.004), (0.122, 0.020), (0.140, 0.043),
           (0.152, 0.075), (0.153, 0.105), (0.147, 0.131), (0.137, 0.160),
           (0.122, 0.182), (0.103, 0.195), (0.077, 0.206), (0.006, 0.206)], clay, 32)
    vessel("Teapot lid", (x, y, z + 0.206), [(0.006, 0), (0.079, 0), (0.079, 0.014),
           (0.042, 0.027), (0.006, 0.028)], clay)
    ellipsoid("Teapot knob", (x, y, z + 0.241), (0.021, 0.021, 0.017), clay)
    sweep([(x + 0.104, y - 0.015, z + 0.096), (x + 0.158, y - 0.027, z + 0.116),
           (x + 0.191, y - 0.039, z + 0.167), (x + 0.242, y - 0.062, z + 0.190)],
          [0.035, 0.027, 0.020, 0.018], clay, 10, "Curved teapot spout")
    handle = [(x + 0.111 * cos(pi * t / 18), y + 0.023, z + 0.172 + 0.145 * sin(pi * t / 18))
              for t in range(19)]
    cord(handle, 0.018, rope, 9)
    for i in range(3):
        vessel("Celadon tea bowl", (-0.75 + i * 0.142, -0.70, 0.875),
               [(0.004, 0.002), (0.029, 0.002), (0.045, 0.025), (0.061, 0.061),
                (0.055, 0.062), (0.041, 0.038), (0.022, 0.015), (0.004, 0.015)], glaze, 20)
    for x, y, scale, mat in ((0.04, -0.44, 1.0, clay), (0.40, -0.38, 0.78, jar_clay)):
        vessel("Tea jar", (x, y, 0.877),
               [(r * scale, z * scale) for r, z in ((0.005, 0), (0.117, 0), (0.162, 0.091),
                (0.158, 0.219), (0.114, 0.294), (0.104, 0.320), (0.005, 0.320))], mat)
        jar_cover(x, y, 0.877 + 0.316 * scale, scale, cream, rope)
    box("Tea tray", (0.184, -0.738, 0.897), (0.36, 0.216, 0.043), rope, 0.012, grain_axis=0)
    for i in range(9):
        box("Tea tray draining slat", (0.035 + i * 0.037, -0.737, 0.927), (0.020, 0.169, 0.018), wood, 0.004, grain_axis=1)
    seat((1.08, 0.40), 0.64, 0.88, 0.71, wood)
    seat((1.08, -0.40), 0.39, 0.34, 0.41, wood)


def corners_and_stores(wood, rope, cream):
    paper = material("Mat_LanternPaper", (1,.64,.24))
    iron = material("Mat_Stall_Iron", (.072,.056,.042))
    for x in (-1.18,1.18):
        for y in (-1.02,1.0):
            vessel("Warm paper",(x,y,1.42),[(.01,0),(.10,.01),(.14,.10),(.14,.29),(.095,.38),(.01,.39)],paper,12)
            for h in (1.405,1.79):
                vessel("Lamp cap",(x,y,h),[(.01,0),(.10,0),(.10,.04),(.01,.04)],iron,10)
            cord([(x,y,1.82),(x,y*.86,2.05)],.014,rope)
            cord([(x,y,1.41),(x,y,1.31)],.018,rope)
    vessel("Stool",(1.78,-.56,0),[(.01,.39),(.23,.39),(.23,.46),(.01,.46)],wood,12)
    for dx in (-.112,.112):
        for dy in (-.112,.112):
            beam((1.78+dx*1.23,-.56+dy*1.23,-.05),(1.78+dx,-.56+dy,.41),.053,wood)
    vessel("Cask",(-1.83,-.43,0),[(.01,-.06),(.23,-.06),(.28,.29),(.24,.59),(.01,.59)],wood,14)
    for h in (.09,.43):
        toroidal_cord((-1.83,-.43,h),.263,.022,rope,16)
    vessel("Grain sack",(-1.81,.16,0),[(.01,-.04),(.24,-.04),(.27,.25),(.18,.51),(.07,.57),(.11,.65),(.01,.65)],cream,10)


def basket(center, radius, height, mat, accent):
    x, y, z = center
    profile = [(0.004, 0.009), (radius * 0.76, 0.009), (radius * 0.83, height * 0.42),
               (radius, height), (radius - 0.018, height), (radius * 0.78, height * 0.41),
               (radius * 0.72, 0.024), (0.004, 0.024)]
    vessel("Shallow wicker bowl", center, profile, mat)
    for t in (.35,.78,1):
        toroidal_cord((x,y,z+height*t),radius*(.77+.23*t),.008,accent,16)


def vegetable_leaf(origin, angle, height, span, width, mat):
    origin = Vector(origin)
    axis = Vector((cos(angle), sin(angle), 0))
    across = axis.cross(UP)
    verts = [origin]
    for t in (0.21, 0.45, 0.67, 0.84):
        center = origin + UP * (height * (1.17 * t - 0.17 * t * t)) + axis * (span * t**1.45)
        w = width * sin(pi * t) ** 0.77
        verts.extend([center - across * w, center - axis * 0.021, center + across * w])
    verts.append(origin + UP * height + axis * span)
    faces = [(0, 1, 2), (0, 2, 3)]
    for i in range(3):
        a = i * 3 + 1
        faces.extend([(a, a + 3, a + 4, a + 1), (a + 1, a + 4, a + 5, a + 2)])
    faces.extend([(10, 13, 11), (11, 13, 12)])
    obj = mesh_object("Folded vegetable leaf", verts, faces, mat, True)
    thickness = obj.modifiers.new("Leaf thickness", "SOLIDIFY")
    thickness.thickness = 0.0025


def produce_items(wood, rope, rng):
    wicker = material("Mat_Stall_Wicker", (0.33, 0.177, 0.066))
    green = material("Mat_Stall_BokChoyGreen", (0.092, 0.21, 0.063))
    green_light = material("Mat_Stall_BokChoyLight", (0.175, 0.29, 0.086))
    stems = material("Mat_Stall_PaleStems", (0.57, 0.57, 0.28))
    carrot = material("Mat_Stall_Carrot", (0.76, 0.205, 0.034))
    eggplant = material("Mat_Stall_Eggplant", (0.132, 0.045, 0.112), 0.71)
    root = material("Mat_Stall_Radish", (0.71, 0.635, 0.41))
    bx, by = -1.05, -0.50
    basket((bx, by, 0.878), 0.274, 0.104, wicker, rope)
    for dx, dy, scale in ((-0.11, -0.068, 0.89), (0.03, -0.102, 0.84),
                           (0.12, 0.005, 0.86), (-0.063, 0.095, 1), (0.04, 0.064, 0.95)):
        for i in range(6):
            a = i * tau / 6 + rng.uniform(-0.20, 0.20)
            x, y = bx + dx, by + dy
            direction = Vector((0.35 * cos(a), 0.35 * sin(a), 0.94))
            ellipsoid("Pale bok choy stem", (x + 0.019 * cos(a), y + 0.019 * sin(a), 0.976),
                      (0.032, 0.029, 0.082 * scale), stems, direction)
            vegetable_leaf((x + 0.024 * cos(a), y + 0.024 * sin(a), 1.010), a,
                           rng.uniform(0.155, 0.245) * scale, rng.uniform(0.070, 0.120),
                           0.052 * scale, green_light if i % 3 == 0 else green)
    bx, by = -0.47, -0.53
    basket((bx, by, 0.878), 0.241, 0.076, wicker, rope)
    for i in range(7):
        x = bx - 0.159 + 0.052 * i
        y = by - 0.127 + rng.uniform(-0.025, 0.029)
        z = 0.912 + (i % 2) * 0.011
        direction = Vector((rng.uniform(-0.18, 0.18), 0.94, 0.23)).normalized()
        vessel("Tapered carrot", (x, y, z), [(0.003, 0), (0.012, 0.035), (0.035, 0.146), (0.043, 0.195),
               (0.033, 0.236), (0.006, 0.241)], carrot, 12, direction)
        top = Vector((x, y, z)) + direction * 0.23
        for j in range(4):
            vegetable_leaf(top, rng.uniform(0, tau), 0.075 + 0.009 * j, 0.069, 0.019, green_light)
    crate((0.108, -0.524, 0.878), (0.42, 0.37, 0.107), wood)
    for i, (dx, dy) in enumerate(((-0.105, -0.070), (0.008, -0.064), (0.104, -0.035), (-0.034, 0.013))):
        direction = Vector(((-1) ** i * 0.33, 0.85, 0.27)).normalized()
        center = Vector((0.108 + dx, -0.524 + dy, 0.99 + (i == 3) * 0.041))
        ellipsoid("Aubergine", center, (0.054, 0.057, 0.110), eggplant, direction)
        crown = center + direction * 0.092
        vessel("Aubergine stem cap", crown, [(0.004, 0.0), (0.030, 0.0), (0.018, 0.029),
               (0.009, 0.039), (0.003, 0.034)], green, 11, direction)
    bx, by = 0.664, -0.50
    basket((bx, by, 0.878), 0.234, 0.116, wicker, rope)
    for i in range(4):
        x, y = bx - 0.141 + i * 0.082, by - 0.087 + (i % 2) * 0.065
        z = 0.910 + (i % 2) * 0.018
        direction = Vector((rng.uniform(-0.28, 0.28), 0.70, 0.56)).normalized()
        vessel("White radish", (x, y, z), [(0.003, 0), (0.026, 0.043), (0.054, 0.098),
               (0.058, 0.150), (0.046, 0.198), (0.008, 0.209)], root, 14, direction)
        top = Vector((x, y, z)) + direction * 0.199
        for j in range(4):
            vegetable_leaf(top, j * 1.55 + i * 0.8, 0.109 + 0.012 * j, 0.052, 0.025, green)
    crate((1.12, 0.50, 0), (0.59, 0.58, 0.55), wood)
    crate((1.12, 0.53, 0.55), (0.49, 0.51, 0.44), wood)
    for i in range(3):
        box("Stacked crate lid", (0.97 + 0.15 * i, 0.53, 0.981), (0.142, 0.475, 0.042), wood,
            0.007, grain_axis=1)


def verify_canopy_clearance(name, canopy, wood):
    depsgraph = bpy.context.evaluated_depsgraph_get()

    def collision_tree(obj):
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        try:
            return BVHTree.FromPolygons(
                [evaluated.matrix_world @ vertex.co for vertex in mesh.vertices],
                [tuple(poly.vertices) for poly in mesh.polygons],
            )
        finally:
            evaluated.to_mesh_clear()

    roof_tree = collision_tree(canopy)
    structural_pieces = [obj for obj in bpy.context.scene.objects if obj.active_material == wood]
    crossing = [obj.name for obj in structural_pieces if roof_tree.overlap(collision_tree(obj))]
    if crossing:
        raise ValueError(f"{name}: timber crosses canopy at {', '.join(crossing)}")
    print(f"{name}: canopy clear of {len(structural_pieces)} timber components", flush=True)


def consolidate(name):
    groups = {}
    for obj in list(bpy.context.scene.objects):
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")
        groups.setdefault(obj.active_material.name, []).append(obj)
    for mat, objects in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if len(objects) > 1:
            bpy.ops.object.join()
        grouped = bpy.context.object
        grouped.name = f"{name}_{mat.removeprefix('Mat_')}"
    objects = list(bpy.context.scene.objects)
    assert 6 <= len(objects) <= 24
    assert min(v.co.z for obj in objects for v in obj.data.vertices) < -0.50
    total = sum(len(face.vertices) - 2 for obj in objects for face in obj.data.polygons)
    print(f"{name}: {len(objects)} material meshes, {total} triangles", flush=True)
    return objects


def render(name):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "AgX"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 980
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("Warm neutral studio")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.67, 0.75, 0.91, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.42
    bpy.ops.mesh.primitive_plane_add(size=200)
    bpy.context.object.name = "Review ground"
    bpy.context.object.data.materials.append(material("Warm studio limestone", (0.54, 0.45, 0.34)))
    target = Vector((0.03, 0, 1.42))
    for label, pos, power, size, color in (
        ("Sun side", (-4.2, -5.5, 7), 780, 5.0, (1.0, 0.88, 0.73)),
        ("Open sky", (4, -3.2, 4.2), 380, 5.0, (0.81, 0.89, 1.0)),
        ("Rim", (0.4, 5, 6), 630, 5.5, (1.0, 0.91, 0.79)),
    ):
        data = bpy.data.lights.new(label, "AREA")
        data.energy, data.size, data.color = power, size, color
        lamp = bpy.data.objects.new(label, data)
        scene.collection.objects.link(lamp)
        lamp.location = pos
        lamp.rotation_euler = (target - lamp.location).to_track_quat("-Z", "Y").to_euler()
    data = bpy.data.cameras.new("Review camera")
    data.type = "ORTHO"
    camera = bpy.data.objects.new("Review camera", data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    for label, pos, look, scale in (
        ("preview", (4.1, -7.9, 4.9), target, 5.58),
        ("front", (0.15, -8.5, 2.85), target, 5.12),
        ("under_eaves", (5.3, -7.8, 2.05), Vector((0.0, 0.0, 1.53)), 5.28),
        ("linen_detail", (1.2, -3.2, 4.10), Vector((-0.54, -0.62, 2.38)), 0.89),
    ):
        camera.location = pos
        camera.rotation_euler = (look - camera.location).to_track_quat("-Z", "Y").to_euler()
        data.ortho_scale = scale
        scene.render.filepath = str(OUTPUT / f"{name}_{label}.png")
        bpy.ops.render.render(write_still=True)
    camera.location = (4.1, -7.9, 4.9)
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    data.ortho_scale = 5.58
    scene.render.filepath = str(OUTPUT / f"{name}_preview.png")


def build(name, tea, game_export=False):
    arch.clear_export_scene()
    # Godot resolves these two material names to the project's shared PBR shaders.
    if game_export:
        wood = material("Mat_DarkCedar", (0.23, 0.115, 0.053))
        stone = material("Mat_CarvedStone", (0.34, 0.31, 0.28))
    else:
        wood = pbr("Mat_DarkCedar", "pavilion_wood", (0.23, 0.115, 0.053), 0.44)
        stone = pbr("Mat_CarvedStone", "carved_stone", (0.34, 0.31, 0.28), 0.48)
    rope = material("Mat_Stall_Hemp", (0.43, 0.27, 0.13))
    cream = material("Mat_Stall_Linen", (0.51, 0.38, 0.24))
    frame(tea, wood, stone)
    canopy = awning(tea, wood, rope)
    verify_canopy_clearance(name, canopy, wood)
    counter(wood, tea)
    if tea:
        tea_items(wood, rope, cream)
    else:
        produce_items(wood, rope, Random(143))
    corners_and_stores(wood, rope, cream)
    objects = consolidate(name)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    if game_export:
        for obj in objects:
            # Legacy instance path. The actual surface stays Mat_Stall_Flax.
            if tea and obj.name == "tea_stall_Stall_Flax":
                obj.name = "tea_stall_Stall_Indigo"
                continue
            if len(obj.data.polygons) < 800 or "Flax" in obj.name:
                continue
            bpy.context.view_layer.objects.active = obj
            mod = obj.modifiers.new("Small wickerwork and pottery", "DECIMATE")
            mod.ratio = .40
            bpy.ops.object.modifier_apply(modifier=mod.name)
    output = ROOT / "assets" / "models" if game_export else OUTPUT
    bpy.ops.export_scene.gltf(filepath=str(output / f"{name}.glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_normals=True, export_attributes=True)
    if game_export:
        return
    render(name)
    bpy.ops.file.pack_all()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT / f"{name}.blend"))


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    game_export = "--game-export" in sys.argv
    build("tea_stall", True, game_export)
    build("produce_stall", False, game_export)
