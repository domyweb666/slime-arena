"""出圖。blender -b -P 2_shots.py -- [near] [game] [quick]。原圖存在 素材/，標字與拼版是 3_sheet.py。"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import json, math, bpy, stage, people
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view as seen
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []; quick = "quick" in ARGS; OUT = stage.HERE + "素材/"
def shoot(name, cast, wide, high, cam, blend):
    s = stage.start(wide, high, 12 if quick else 48); stage.MATS.clear(); stage.rome(); spots = {}
    for who, x, z, yaw in cast:
        people.GROUP["now"] = g = bpy.data.collections.new(who); s.collection.children.link(g); people.put(who, (x, 0, z), yaw); stage.shadow(x + .12, z + .02, .85 * people.SIZE[who] * (1.25 if who in ("wall", "big", "bull") else 1))
    c = stage.camera(*cam); bpy.context.view_layer.update(); stage.outline(c, high)
    for who, x, z, _ in cast:
        top = max((o.bound_box[k][2] for o in bpy.data.collections[who].objects for k in range(8)), default=2); u = [seen(s, c, Vector((x, -z, h))) for h in (0, top)]; spots[who] = [[p.x * wide, (1 - p.y) * high] for p in u]
    print("面數", {w: sum(len(o.data.polygons) for o in bpy.data.collections[w].objects if not o.name.endswith("_ink")) for w, *_ in cast}); json.dump(spots, open(OUT + name + ".json", "w")); stage.render(OUT + name + ".png")
    if blend and not quick: bpy.ops.file.pack_all(); bpy.ops.wm.save_as_mainfile(filepath=stage.HERE + "../" + blend, compress=True)
    if name == "game":                                                  # 剪影：只留人，拿透明度
        for o in s.objects: o.hide_render = o.hide_render or not any(o.name in people_.objects for people_ in bpy.data.collections)
        s.render.film_transparent = True; s.render.image_settings.color_mode = "RGBA"; stage.render(OUT + "game_mask.png")
if "near" in ARGS or "game" not in ARGS: shoot("near", [("hero", -4.7, 0, 14), ("wall", -1.65, 0, 6), ("spin", 1.6, .1, -8), ("net", 4.95, 0, -12)], 2400, 1050, (22, (.12, 0, 1.38), 13.2, 25), "樣張_近看.blend")
if "game" in ARGS or "near" not in ARGS:
    cast = [("shield", -7.0, -2.0, 8), ("lancer", -4.6, -2.2, 5), ("recruit", -2.3, -2.0, 3), ("hero", 0, -2.5, 0), ("bomber", 2.3, -2.1, -3), ("big", 4.7, -2.0, -5), ("bull", 7.5, -1.9, -8), ("net", -3.6, 3.5, 5), ("wall", 0.1, 3.8, 0), ("spin", 3.7, 3.7, -5), ("monkey", 6.6, 3.2, -8)]
    shoot("game", cast, 1920, 1080, (35, (0, 0, .4), 6 / math.tan(math.radians(17.5)), 42), "樣張_遊戲鏡頭.blend")
