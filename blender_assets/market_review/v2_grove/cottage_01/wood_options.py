"""从原版同一台相机渲染木色，保留原稿。"""
from pathlib import Path
import sys
import bpy

ROOT = Path(__file__).resolve().parent
palettes = {
    "ash_light": ("39322c 554a40 6d6051 867762 a18f77 c1b093", "443a30 615445 7c6a57 968267 af9c80 cdb999"),
    "ash": ("2c2625 453b35 594e44 716456 8c7d69 af9e84", "382e28 504438 685849 82705b 9a876e bba688"),
    "walnut": ("1d191a 2b2120 392c28 4b3930 604a3b 846952", "2b2220 392b27 503a30 694b38 83614c a78162"),
    "elm": ("503521 73543a 966e49 af875a c39e6b dabc89", "62432a 825a36 9b7147 b2885b cca877 e3c990"),
    "lacquer": ("32191a 4e2320 662b23 80372b 974638 b76246", "452321 632b24 81382c 984531 b25b42 c47b52")
}

def recolor(key):
    for slot, colors in zip(("DarkCedar","InnJoinery"),palettes[key]):
        mat = bpy.data.materials["Mat_"+slot]
        ramp = next(n.color_ramp for n in mat.node_tree.nodes if n.type=="VALTORGB")
        for el,h in zip(ramp.elements, colors.split()):
            el.color=tuple((int(h[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
        mat.diffuse_color=ramp.elements[3].color

if __name__=="__main__":
    for key in sys.argv[sys.argv.index("--")+1:]:
        recolor(key)
        bpy.context.scene.render.filepath=str(ROOT/("wood_"+key+".png"))
        if key == "ash_light":
            bpy.context.preferences.filepaths.save_version=0
            bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"qinglan_cottage_light.blend"), copy=True)
        bpy.ops.render.render(write_still=True)

