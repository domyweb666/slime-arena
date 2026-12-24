"""第十一步：六件裝備的圖示，512×512 透明背景，給二選一畫面用。

用法：blender --background --python 11_icons.py
輸出 assets/gladiator/gear/icons/<裝備名>.png（隊伍色用玩家自己的綠色，跟 scripts/art/team_palette.gd 第一個一致）
"""
import os
import sys
import math
import importlib
import bpy
import numpy as np
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.argv = sys.argv[:1] + ["--", "none"]
S = importlib.import_module("6_shots")
from common import *
from bl_util import *

N = 512
PAD = 34
S.fresh("all.blend")
mat = team_material("player", TEAM["player"], "/gear/gear")
setup(N * 2, N * 2, 96, amb=0.85, sun=3.3, sun_dir=(-0.40, 0.75, -0.62), transparent=True)
rim = bpy.data.objects.new("rim", bpy.data.lights.new("rim", "SUN"))
rim.data.energy = 2.2
rim.data.color = (0.75, 0.86, 1.0)
rim.rotation_euler = Vector((0.7, -0.6, -0.25)).to_track_quat("-Z", "Y").to_euler()
bpy.context.scene.collection.objects.link(rim)
c = camera()
rig = bpy.data.objects["GladiatorRig"]
slot = rig.data.bones["handslot.r"].matrix_local.inverted()
R = lambda a, ax: Matrix.Rotation(math.radians(a), 4, ax)
# 大劍攤平成正面（劍尖朝上），再斜放；其他件照身體方向轉一個角度
flat = R(90, "X") @ slot
VIEW = dict(sword_heavy=R(-42, "Y") @ R(20, "Z") @ flat, sword_swift=R(-42, "Y") @ R(20, "Z") @ flat,
            helmet_wall=R(32, "Z"), helmet_wing=R(26, "Z"), armor_plate=R(24, "Z"), armor_light=R(-148, "Z"))
LOOK = dict(sword=(0, -1, 0.0), helmet=(0, -1, 0.30), armor=(0, -1, 0.42))
os.makedirs(OUT + "/gear/icons", exist_ok=True)


def outline(path):
    """描一圈深色邊，縮到 512"""
    im = bpy.data.images.load(path)
    w, h = im.size
    a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    al = a[..., 3]
    r, grow = 9, al.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dx * dx + dy * dy <= r * r:
                grow = np.maximum(grow, np.roll(np.roll(al, dy, 0), dx, 1))
    ink = np.array([0.085, 0.050, 0.060], np.float32)
    rgb = a[..., :3] * al[..., None] + ink * (1 - al[..., None])
    pre = np.concatenate([rgb * grow[..., None], grow[..., None]], -1)
    pre = pre.reshape(h // 2, 2, w // 2, 2, 4).mean((1, 3))
    k = pre[..., 3:]
    out = np.concatenate([np.where(k > 0, pre[..., :3] / np.maximum(k, 1e-5), 0), k], -1)
    res = bpy.data.images.new("o", w // 2, h // 2, alpha=True)
    res.pixels = out.ravel()
    res.filepath_raw, res.file_format = path, "PNG"
    res.save()
    bpy.data.images.remove(res)


for n, M in VIEW.items():
    src = bpy.data.objects[n]
    me = src.data.copy()
    me.transform(M)
    me.materials.clear()
    me.materials.append(mat)
    o = bpy.data.objects.new("icon", me)
    bpy.context.scene.collection.objects.link(o)
    d = Vector(LOOK[n.split("_")[0]]).normalized()
    look(c, d * 6, (0, 0, 0), ortho=1)
    bpy.context.view_layer.update()
    inv = c.matrix_world.inverted()
    p = np.array([(inv @ q.co)[:] for q in me.vertices])
    lo, hi = p.min(0), p.max(0)
    mid = (lo + hi) / 2
    c.location = c.matrix_world @ Vector((mid[0], mid[1], 0))
    c.data.ortho_scale = max(hi[0] - lo[0], hi[1] - lo[1]) * N / (N - 2 * PAD)
    f = OUT + "/gear/icons/%s.png" % n
    render(f)
    outline(f)
    bpy.data.objects.remove(o)
print("ICONS DONE")
