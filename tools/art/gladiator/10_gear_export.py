"""第十步：把裝備併進有動作的檔案（給出圖用），再一件一件匯出 glb。

用法：blender --background --python 10_gear_export.py
輸入 WORK/anim.blend、WORK/gear.blend，輸出 WORK/all.blend、assets/gladiator/gear/*.glb
"""
import os
import sys
import bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from bl_util import image, extern_images

GEAR = ("sword_heavy", "sword_swift", "helmet_wall", "helmet_wing", "armor_plate", "armor_light", "pauldron_rookie")
bpy.ops.wm.open_mainfile(filepath=WORK + "/anim.blend")
sc = bpy.context.scene
rig = bpy.data.objects["GladiatorRig"]
with bpy.data.libraries.load(WORK + "/gear.blend") as (src, dst):
    dst.meshes = list(GEAR)
    dst.objects = list(GEAR)
mat = bpy.data.materials.new("Gear_base")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
bs, mo, tx = (nt.nodes.new(t) for t in ("ShaderNodeBsdfPrincipled", "ShaderNodeOutputMaterial", "ShaderNodeTexImage"))
tx.image = image(OUT + "/gear/gear_base.png")
nt.links.new(tx.outputs[0], bs.inputs["Base Color"])
nt.links.new(bs.outputs[0], mo.inputs[0])
bs.inputs["Roughness"].default_value = 0.9
mat.use_backface_culling = False
for n in GEAR:
    o = bpy.data.objects[n]
    old = o.modifiers["Armature"].object
    o.modifiers["Armature"].object = rig
    o.parent = rig
    sc.collection.objects.link(o)
    if old and old is not rig:
        bpy.data.objects.remove(old)
    o.data.validate()
    o.data.materials.clear()
    o.data.materials.append(mat)
    for a in ("mat", "par", "par2", "srchalf"):
        if a in o.data.attributes:
            o.data.attributes.remove(o.data.attributes[a])
bpy.ops.wm.save_as_mainfile(filepath=WORK + "/all.blend")

REST = {b.name: b.matrix_local.copy() for b in rig.data.bones}
rig.animation_data_clear()
for n in GEAR:
    o = bpy.data.objects[n]
    path = OUT + "/gear/" + n + ".glb"
    bone = {"s": "handslot.r", "h": "head"}.get(n[0])
    bpy.ops.object.select_all(action="DESELECT")
    if bone:  # 整件不變形：換成骨頭自己的座標，遊戲裡掛 BoneAttachment3D 就好
        o.modifiers.clear()
        o.vertex_groups.clear()
        o.parent = None
        o.data.transform(REST[bone].inverted())
        o.select_set(True)
    else:
        o.select_set(True)
        rig.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                              export_yup=not bone, export_skins=not bone, export_all_influences=False,
                              export_image_format="AUTO", export_extras=False)
    extern_images(path)
print("GEAR EXPORT DONE")
