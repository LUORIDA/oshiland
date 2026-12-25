"""Build the four Qinglan shrubs with closed leafy crowns and mesh flowers."""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from solid_foliage import LeafMass
from build_pixel_trees import OUT_DIR, reset_scene_clean, make_mat


def build_shrub_asset(filename, obj_prefix, lobes, seed, blossoms=0):
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_leaf = make_mat("Mat_True3D_SouthShrub", (0.28, 0.46, 0.22), use_vcol=True)
    mat_blossom = make_mat("Mat_ShrubBlossom", (0.96, 0.94, 0.86))
    mat_shad = make_mat("Mat_ShadowProxy", (0.18, 0.22, 0.14))
    rng = random.Random(seed)
    foliage = LeafMass(seed, shrub=True)
    bm_shad = bmesh.new()
    bm_flw = bmesh.new()
    centers = []
    for cx, cy, cz, rx, ry, rz, count in lobes:
        center = Vector((cx, -cz, cy))
        centers.append(center)
        foliage.clump(center, (rx, rz, ry), count)
        sphere = bmesh.ops.create_icosphere(bm_shad, subdivisions=1, radius=1.0)
        for v in sphere["verts"]:
            v.co = Vector((v.co.x * rx * .72, v.co.y * rz * .72, v.co.z * ry * .68)) + center

    ob_fol = foliage.to_object(col, f"{obj_prefix}_PixelFoliage", mat_leaf)
    if blossoms:
        # Place buds on the new surface, including the smaller side lobes of the hedge.
        tree = BVHTree.FromPolygons(foliage.points, foliage.faces, all_triangles=True)
        for i in range(blossoms):
            ang = i * 2.39996 + rng.uniform(-.2, .2)
            elev = rng.uniform(.42, 1.18)
            direction = Vector((math.cos(ang)*math.cos(elev), -math.sin(ang)*math.cos(elev), math.sin(elev)))
            center = centers[i % len(centers)]
            hit, _, _, _ = tree.ray_cast(center + direction * 1.18, -direction)
            bud = bmesh.ops.create_icosphere(bm_flw, subdivisions=1, radius=rng.uniform(.065, .095))
            for v in bud["verts"]:
                v.co = Vector((v.co.x * 1.15, v.co.y * 1.15, v.co.z * .68)) + hit

    # Finalize shadow proxy
    bmesh.ops.recalc_face_normals(bm_shad, faces=bm_shad.faces)
    me_s = bpy.data.meshes.new("CanopyShadowProxy")
    bm_shad.to_mesh(me_s)
    bm_shad.free()
    me_s.materials.append(mat_shad)
    ob_sh = bpy.data.objects.new("CanopyShadowProxy", me_s)
    col.objects.link(ob_sh)

    objs_to_export = [ob_fol, ob_sh]
    if len(bm_flw.verts) > 0:
        bmesh.ops.recalc_face_normals(bm_flw, faces=bm_flw.faces)
        me_f = bpy.data.meshes.new(f"{obj_prefix}_Blossoms")
        bm_flw.to_mesh(me_f)
        bm_flw.free()
        for p in me_f.polygons:
            p.use_smooth = True
        me_f.materials.append(mat_blossom)
        ob_fl = bpy.data.objects.new(f"{obj_prefix}_Blossoms", me_f)
        col.objects.link(ob_fl)
        objs_to_export.append(ob_fl)
    else:
        bm_flw.free()

    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs_to_export:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_attributes=True,
    )
    print(f"BUILT_PIXEL_SHRUB {filename} leaf_polys={len(ob_fol.data.polygons)} size={os.path.getsize(out_path)/1024.0:.1f} KB")


def main():
    build_shrub_asset(
        "shrub_leafy_round.glb", "ShrubRound",
        lobes=[(0.0, 0.34, 0.0, 0.68, 0.56, 0.64, 12)],
        seed=4101, blossoms=0
    )
    build_shrub_asset(
        "shrub_white_flower.glb", "ShrubFlower",
        lobes=[(0.0, 0.38, 0.0, 0.72, 0.62, 0.68, 13)],
        seed=4202, blossoms=16
    )
    build_shrub_asset(
        "shrub_hedge_wide.glb", "ShrubHedge",
        lobes=[
            (-0.82, 0.30, 0.06, 0.62, 0.48, 0.54, 9),
            ( 0.00, 0.40, -0.04, 0.74, 0.58, 0.60, 10),
            ( 0.84, 0.32, 0.08, 0.60, 0.50, 0.54, 9),
        ],
        seed=4303, blossoms=8
    )
    build_shrub_asset(
        "shrub_low_herb.glb", "ShrubLow",
        lobes=[(0.0, 0.20, 0.0, 0.52, 0.32, 0.48, 9)],
        seed=4404, blossoms=0
    )


if __name__ == "__main__":
    main()
