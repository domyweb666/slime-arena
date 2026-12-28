"""出圖：blender -b -P 2_shots.py -- [near] [game] [moves] [quick]。原圖存在 素材/，標字與拼版是 3_sheet.py。"""
import sys, os; sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, math, bpy, stage, people4 as people
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view as seen
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []; quick = "quick" in ARGS; OUT = stage.HERE + "素材/"; ALL = not {"near", "game", "moves"} & set(ARGS)
NEW = ("hunter", "champion", "crack", "triple")
def shoot(name, cast, wide, high, cam, blend=None, rome=True):
    s = stage.start(wide, high, 12 if quick else 48); stage.MATS.clear(); spots = {}
    if rome: stage.rome()
    else: s.world.node_tree.nodes["Background"].inputs[0].default_value = (.60, .43, .25, 1)
    if not rome: bpy.ops.mesh.primitive_plane_add(size=80); f = bpy.data.materials.new("sand"); f.use_nodes = True; n = f.node_tree; n.nodes.clear(); e = n.nodes.new("ShaderNodeEmission"); e.inputs[0].default_value = (.60, .43, .25, 1); n.links.new(e.outputs[0], n.nodes.new("ShaderNodeOutputMaterial").inputs[0]); bpy.context.object.data.materials.append(f)   # 沙地：插進地裡的看得出來
    for i, (who, x, z, yaw, *pose) in enumerate(cast):
        key = who if len({c[0] for c in cast}) == len(cast) else "%s_%d" % (who, i); people.GROUP["now"] = g = bpy.data.collections.new(key); s.collection.children.link(g); people.put(who, (x, 0, z), yaw, *pose); stage.shadow(x + .12, z + .02, .85 * people.SIZE[who] * (1.25 if who in ("wall", "big", "bull", "champion", "crack") else 1)); spots[key] = (x, z)
    c = stage.camera(*cam); bpy.context.view_layer.update(); stage.outline(c, high); at = {}
    for key, (x, z) in spots.items():
        top = max((o.bound_box[k][2] for o in bpy.data.collections[key].objects for k in range(8)), default=2); at[key] = [[p.x * wide, (1 - p.y) * high] for p in (seen(s, c, Vector((x, -z, h))) for h in (0, top))]
    print("面數", {k: sum(len(o.data.polygons) for o in bpy.data.collections[k].objects if not o.name.endswith("_ink")) for k in spots}); json.dump(at, open(OUT + name + ".json", "w")); stage.render(OUT + name + ".png")
    if blend and not quick: bpy.ops.file.pack_all(); bpy.ops.wm.save_as_mainfile(filepath=stage.HERE + "../" + blend, compress=True)
    if name == "game":
        people_ = {o.name for k in spots for o in bpy.data.collections[k].objects}
        for o in s.objects: o.hide_render = o.hide_render or o.name not in people_
        s.render.film_transparent = True; s.render.image_settings.color_mode = "RGBA"; stage.render(OUT + "game_mask.png")
if ALL or "near" in ARGS: shoot("near", [("hero", -6.0, .1, 14), ("hunter", -3.0, 0, 10), ("champion", .15, 0, 4), ("crack", 3.35, .1, -4), ("triple", 6.25, .1, -10)], 2800, 1240, (24, (.15, 0, 1.50), 16.0, 25), "四隻_近看.blend")
if ALL or "game" in ARGS:
    cast = [("shield", -8.0, -4.6, 8), ("lancer", -5.3, -4.8, 5), ("recruit", -2.7, -4.7, 3), ("hero", 0, -4.9, 0), ("bomber", 2.5, -4.7, -3), ("big", 5.2, -4.7, -5), ("bull", 8.6, -4.6, -8),
            ("net", -8.0, .2, 8), ("wall", -3.9, .5, 4), ("spin", 1.7, .2, 0), ("monkey", 5.6, -.2, -6), ("hunter", -5.4, 5.3, 6), ("champion", -1.0, 5.5, 2), ("crack", 2.7, 5.4, -3), ("triple", 5.5, 4.6, -8)]
    shoot("game", cast, 1920, 1080, (35, (0, 0, .4), 6 / math.tan(math.radians(17.5)), 42), "四隻_遊戲鏡頭.blend")
SPECIAL = {"hunter": ("spear_ready", .55), "champion": ("champion_wave", .3), "crack": ("crack_stuck", .5), "triple": ("triple_tired", .6)}
if ALL or "moves" in ARGS:
    for who in NEW:
        k = people.SIZE[who]; row = [("idle", .3, 0), ("run", .16, 0), ("run", .5, 0), ("leap_start", .1, 0), ("leap_air", .2, -14), ("leap_slam", .2, 8.6), (*SPECIAL[who], 0), ("death", 1.2, 0)]
        shoot("move_" + who, [(who, (i - 3.4) * 3.3 * k + (.5 * k if i == 7 else 0), 0, 24 if c != "death" else 60, c, t, lean) for i, (c, t, lean) in enumerate(row)], 3700, 620, (16, (0, 0, 1.02 * k), 16.6 * k, 24), None, False)
