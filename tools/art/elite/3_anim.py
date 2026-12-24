"""第三步：一次做一個菁英的骨架、全部動作，匯出 glb。

用法：blender --background --python 3_anim.py -- <id 或 items>
輸出 assets/gladiator/elite/<id>.glb、WORK/elite/<id>.blend（出圖用）
"""
import os
import sys
import math
import json
import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elite_common import *
from bl_util import image, extern_images

ID = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.open_mainfile(filepath=EW + "/parts.blend")
for o in list(bpy.data.objects):
    if o.type == "MESH" and not (o.name.startswith(ID + "/") or (ID == "items" and (o.name.startswith("item/") or o.name == "spear/Sword"))):
        bpy.data.objects.remove(o)
rig = bpy.data.objects["GladiatorRig"]
mat = bpy.data.materials.new("Elite")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
bs, mo, tx = (nt.nodes.new(t) for t in ("ShaderNodeBsdfPrincipled", "ShaderNodeOutputMaterial", "ShaderNodeTexImage"))
tx.image = image(ELITE_OUT + "/elite_base.png")
nt.links.new(tx.outputs[0], bs.inputs["Base Color"])
nt.links.new(bs.outputs[0], mo.inputs[0])
bs.inputs["Roughness"].default_value = .9
mat.use_backface_culling = False
GLTF = dict(export_format="GLB", export_yup=True, export_all_influences=False, export_image_format="AUTO", export_extras=True)


def clean(o):
    o.data.validate()
    o.data.materials.clear()
    o.data.materials.append(mat)
    for a in ("mat", "par", "par2", "srchalf"):
        if a in o.data.attributes:
            o.data.attributes.remove(o.data.attributes[a])
    for k in ("group", "space"):
        if k in o:
            del o[k]


def box_of(objs):
    p = np.array([tuple(q.co) for o in objs for q in o.data.vertices])
    return p.min(0), p.max(0)


if ID == "items":
    for nm in ("net_flying", "net_on_body"):
        o = bpy.data.objects["item/" + nm]
        o.name = o.data.name = nm
        clean(o)
        del o["bone"]
    # 飛出去的長矛：中心在握把，尖端朝 Godot 的 +Z，尾巴一個空節點給繩子接
    sp = bpy.data.objects["spear/Sword"]
    sp.modifiers.clear()
    sp.vertex_groups.clear()
    sp.data.transform(rig.data.bones["handslot.r"].matrix_local.inverted())
    k = ELITES["spear"]["k"]
    # 掛點座標 +Y 是尖端；Blender 的 -Y 匯出後是 Godot 的 +Z
    sp.data.transform(Matrix.Scale(k, 4) @ Matrix.Rotation(math.pi, 4, "Z"))
    sp.name = sp.data.name = "spear_flying"
    clean(sp)
    if "bone" in sp:
        del sp["bone"]
    tail = bpy.data.objects.new("rope", None)
    tail.location = (0, .77 * k, 0)
    bpy.context.scene.collection.objects.link(tail)
    tail.parent = sp
    for nm in ("net_flying", "net_on_body", "spear_flying"):
        bpy.ops.object.select_all(action="DESELECT")
        o = bpy.data.objects[nm]
        o.select_set(True)
        for c in o.children:
            c.select_set(True)
        bpy.ops.export_scene.gltf(filepath=ELITE_OUT + "/%s.glb" % nm, use_selection=True, export_animations=False, export_skins=False, **GLTF)
        extern_images(ELITE_OUT + "/%s.glb" % nm)
        print("ITEM", nm, len(o.data.polygons), [round(float(x), 2) for x in np.concatenate(box_of([o]))])
    bpy.ops.wm.save_as_mainfile(filepath=EW + "/items.blend")
    raise SystemExit

E = ELITES[ID]
HOLD, K_ = E["hold"], E["k"]
LEFT_ITEM = HOLD in ("dual", "shield")
if ID == "spin":  # 六條布條各一根骨頭
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for i in range(6):
        a = math.radians(30 + 60 * i)
        b = rig.data.edit_bones.new("ribbon.%d" % (i + 1))
        d = Vector((math.sin(a), -math.cos(a), 0))
        b.head, b.tail = d * .222 + Vector((0, 0, .985)), d * .31 + Vector((0, 0, .32))
        b.parent = rig.data.edit_bones["hips"]
        b.align_roll(d)
    bpy.ops.object.mode_set(mode="OBJECT")
exec(open(os.path.join(HERE_E, "anim_core.py"), encoding="utf8").read())
exec(open(os.path.join(HERE_E, "clips.py"), encoding="utf8").read())

# ---- 網格：身體併上附加件、改名、整隻放大 ----
body = bpy.data.objects[ID + "/Body0"]
ex = bpy.data.objects.get(ID + "/Body")
if ex:
    bpy.ops.object.select_all(action="DESELECT")
    ex.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
body["bone"] = ""
meshes = []
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    nm = "Body" if o is body else o.name.split("/")[1]
    o.name = o.data.name = nm
    clean(o)
    meshes.append(o)
# 腳底的點：解腳的時候量有沒有陷進地面。右手武器的握柄範圍：左手只能在這裡面滑
FOOT_PTS = {".l": [], ".r": []}
vg = {g.index: g.name for g in body.vertex_groups}
for q in body.data.vertices:
    b = vg[max(q.groups, key=lambda g: g.weight).group]
    if b.startswith(("foot", "toes")) and q.co.z < .06:
        FOOT_PTS[b[-2:]].append((b, q.co.copy()))
SLIDE = SHAFT[ID]
for o in meshes:
    o.modifiers.clear()
    o.parent = None
    o.matrix_world = Matrix()
    o.data.transform(Matrix.Scale(K_, 4))
    o.data.update()
    if o["bone"] == "":
        del o["bone"]
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
rig.animation_data_create()
rig.data.transform(Matrix.Scale(K_, 4))
for o in meshes:
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = rig
    o.parent = rig
ORDER2 = ["idle", "run", "attack_1", "attack_2", "attack_3", "leap_start", "leap_air", "leap_slam", "hit", "death", "victory"]
ORDER2 += [n for n in C2 if n not in ORDER2]
for n in sorted(ORDER2, key=lambda n: (n != "idle", n != "leap_air")):  # 這兩段先解，別段的頭尾要接它們
    bake(rig, n, C2[n], K_)
# 左手每格握著武器的程度，給 5_check.py 分辨哪些格子本來就單手
json.dump({n: GRIP_W[n] for n in ORDER2}, open(EW + "/grip_%s.json" % ID, "w"))
print("CLIPS", ID, json.dumps({n: [round(C2[n]["n"] / 30, 3), bool(C2[n].get("loop"))] for n in ORDER2}))
print("WARN（搆不到，公尺）", ID, {k: round(a, 3) for k, a in WARN.items()})
rig.animation_data.action = bpy.data.actions["idle"]
bpy.context.scene.frame_set(0)

# ---- 實際尺寸 ----
lo, hi = box_of([o for o in meshes if o.name == "Body"])
al, ah = box_of([o for o in meshes if o.name in ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Mantle", "Pelt")])
co = box_of([o for o in meshes if o.name in ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Mantle", "Pelt")])
P_ = np.array([tuple(q.co) for o in meshes if o.name in ("Body", "Pauldron_L", "Pauldron_R", "Mantle", "Pelt") for q in o.data.vertices])
sh = P_[(P_[:, 2] > 1.36 * K_)]
print("SIZE", ID, json.dumps(dict(k=K_, height=round(float(hi[2]), 2), top=round(float(ah[2]), 2), shoulder=round(float(sh[:, 0].max() - sh[:, 0].min()), 2), tris={o.name: len(o.data.polygons) for o in meshes}, total=sum(len(o.data.polygons) for o in meshes), bones=len(rig.data.bones))))
bpy.ops.wm.save_as_mainfile(filepath=EW + "/%s.blend" % ID)
for tr in list(rig.animation_data.nla_tracks):
    rig.animation_data.nla_tracks.remove(tr)
bpy.ops.export_scene.gltf(filepath=ELITE_OUT + "/%s.glb" % ID, export_animations=True, export_animation_mode="ACTIONS", export_skins=True,
                          export_force_sampling=True, export_optimize_animation_size=True, **GLTF)
extern_images(ELITE_OUT + "/%s.glb" % ID)
print("EXPORT", ID, os.path.getsize(ELITE_OUT + "/%s.glb" % ID))
