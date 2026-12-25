import bpy, math
from mathutils import Vector
from pathlib import Path
folder=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=str(folder.parents[3]/'assets/models/market_cottage.glb'))
colors={'CarvedStone':(.29,.29,.26),'DarkCedar':(.09,.043,.023),'InnJoinery':(.17,.09,.05),'InnLime':(.78,.68,.51),'InnWindow':(.99,.56,.17),'PixelTileRoof':(.055,.067,.085),'StepGranite':(.34,.31,.27)}
for m in bpy.data.materials:
    m.use_nodes=False
    m.diffuse_color=(*colors.get(m.name.removeprefix('Mat_'),(.13,.085,.05)),1)
bpy.ops.mesh.primitive_plane_add(size=100)
bpy.ops.object.camera_add(location=(6.4,-15,9.3))
cam=s.camera=bpy.context.object
cam.rotation_euler=(Vector((0,0,2.0))-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.type='ORTHO'
cam.data.ortho_scale=10.6
bpy.ops.object.light_add(type='SUN',location=(-5,-6,9))
sun=bpy.context.object
sun.rotation_euler=Vector((5,6,-9)).to_track_quat('-Z','Y').to_euler()
sun.data.energy=2.25
sun.data.angle=.12
s.world=bpy.data.worlds.new('Sky')
s.world.color=(.47,.49,.53)
s.render.engine='CYCLES'
s.cycles.samples=3
s.cycles.use_denoising=True
s.render.resolution_x=1050
s.render.resolution_y=780
s.render.resolution_percentage=100
s.render.filepath=str(folder/'cottage_input.png')
bpy.ops.render.render(write_still=True)
