"""第十二步：三張故事圖，2532×1170，留一側給文字，圖上不放字。

用法：blender --background --python 12_story.py -- [start] [promote] [free] [draft]
輸出 assets/gladiator/story/story_*.png。free 會讀 assets/arena/arena_28.glb 當背景（只讀）。
"""
import os
import sys
import math
import random
import importlib
import bpy
import bmesh
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
sys.argv = sys.argv[:1] + ["--", "none"]
S = importlib.import_module("6_shots")
from common import *
from bl_util import *

DRAFT = "draft" in ARGS
WANT = [a for a in ARGS if a != "draft"] or ["start", "promote", "free"]
DEST = WORK if DRAFT else OUT + "/story"
os.makedirs(DEST, exist_ok=True)
W, H = (1266, 585) if DRAFT else (2532, 1170)
SAND = [(0, (120, 78, 50)), (0.35, (186, 136, 84)), (0.6, (222, 174, 108)), (1, (250, 216, 152))]
RSTONE = [(0, (58, 40, 40)), (0.3, (128, 104, 88)), (0.5, (182, 156, 126)), (0.72, (220, 198, 162)), (1, (250, 236, 206))]


def begin(sun_dir, sun, sun_col, amb, top, low, haze=0.0, clouds=0.5):
    """開場景、打光、畫天空。top、low 是天頂和地平線的顏色"""
    S.fresh("all.blend")
    random.seed(11)
    o = setup(W, H, 40 if DRAFT else 220, amb=amb, sun=sun, sun_dir=sun_dir, sun_col=sun_col)
    o.data.angle = math.radians(2.0)
    nt = bpy.context.scene.world.node_tree
    bg = [n for n in nt.nodes if n.type == "BACKGROUND" and not n.outputs[0].links[0].to_socket.identifier.endswith("Shader")][0]
    N = nt.nodes.new
    tc, sp, cr = N("ShaderNodeTexCoord"), N("ShaderNodeSeparateXYZ"), N("ShaderNodeValToRGB")
    nt.links.new(tc.outputs["Generated"], sp.inputs[0])
    nt.links.new(sp.outputs[2], cr.inputs[0])
    cr.color_ramp.elements[0].color = (*lin(low), 1)
    cr.color_ramp.elements[1].color = (*lin(top), 1)
    cr.color_ramp.elements[1].position = 0.42
    mp, nz, c2, mx = N("ShaderNodeMapping"), N("ShaderNodeTexNoise"), N("ShaderNodeValToRGB"), N("ShaderNodeMix")
    mp.inputs["Scale"].default_value = (2.2, 2.2, 9.0)
    nz.inputs["Scale"].default_value = 1.6
    nz.inputs["Detail"].default_value = 5
    nt.links.new(tc.outputs["Generated"], mp.inputs[0])
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    nt.links.new(nz.outputs[0], c2.inputs[0])
    c2.color_ramp.elements[0].position, c2.color_ramp.elements[1].position = 0.52, 0.72
    c2.color_ramp.elements[1].color = (clouds, clouds, clouds, 1)
    mx.data_type = "RGBA"
    nt.links.new(c2.outputs[0], mx.inputs["Factor"])
    nt.links.new(cr.outputs[0], mx.inputs[6])
    mx.inputs[7].default_value = (*lin([min(1, x * 1.12 + 0.10) for x in low]), 1)
    for l in list(bg.inputs[0].links):
        nt.links.remove(l)
    nt.links.new(mx.outputs[2], bg.inputs[0])
    if haze:
        volume(haze, sun_col)


def volume(density, col):
    """空氣裡的沙塵，讓光看得到、遠的東西淡掉"""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 10, 9))
    o = bpy.context.object
    o.scale = (90, 80, 22)
    m = bpy.data.materials.new("haze")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    v_, mo = nt.nodes.new("ShaderNodeVolumeScatter"), nt.nodes.new("ShaderNodeOutputMaterial")
    v_.inputs["Color"].default_value = (*col, 1)
    v_.inputs["Density"].default_value = density
    v_.inputs["Anisotropy"].default_value = 0.35
    nt.links.new(v_.outputs[0], mo.inputs["Volume"])
    o.data.materials.append(m)


def team(name):
    return team_material(name, TEAM[name]), team_material(name + "_gear", TEAM[name], "/gear/gear")


def slot_matrix(act, loc, yaw, side="r"):
    S.set_pose(act, 0)
    rig = bpy.data.objects["GladiatorRig"]
    return Matrix.Translation(loc) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ rig.pose.bones["handslot." + side].matrix


def spear(M):
    """長矛：掛在右手掛點，+Y 朝上"""
    dw = S.hp("darkwood", S.DARKWOOD, (9, 9, 1.2))
    up = M @ Matrix.Rotation(math.radians(-90), 4, "X")
    S.log(0.024, 2.5, dw, up @ Matrix.Translation((0, 0, -1.15)), tip=False, n=7)
    bm = bmesh.new()
    rows = [(0.0, 0.028, 0.028), (0.07, 0.034, 0.030), (0.12, 0.085, 0.020), (0.22, 0.060, 0.016), (0.42, 0.0, 0.0)]
    vs = [[bm.verts.new((x * a, y * b, z)) for x, y in ((1, 0), (0, 1), (-1, 0), (0, -1))] if a else [bm.verts.new((0, 0, z))] for z, a, b in rows]
    for p, q in zip(vs, vs[1:]):
        for k in range(4):
            bm.faces.new((p[k], p[(k + 1) % 4], q[0]) if len(q) == 1 else (p[k], p[(k + 1) % 4], q[(k + 1) % 4], q[k]))
    S.obj("tip", bm, S.hp("iron", S.IRON, (6, 6, 6)), up @ Matrix.Translation((0, 0, 1.30)))


def ground(stops, size=120, scale=(0.9, 1.6, 1)):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=160, y_subdivisions=160, size=size)
    o = bpy.context.object
    for q in o.data.vertices:
        q.co.z = 0.05 * S.mnoise.noise(q.co * 0.35) if abs(q.co.x) > 3 else 0.02 * S.mnoise.noise(q.co * 0.35)
    o.data.materials.append(S.hp("soil", stops, scale, 0.22, 0.0, 0.0))
    return o


def pebbles(n, box, stops=None):
    m = S.hp("pebble", stops or S.STONE, (9, 9, 9), 0.3, 0.3)
    for _ in range(n):
        s = random.uniform(0.02, 0.07)
        S.rough_block(s * 1.5, s, s * 0.8, m, Matrix.Translation((random.uniform(box[0], box[1]), random.uniform(box[2], box[3]), s * 0.2))
                      @ Matrix.Rotation(random.random() * 6, 4, "Z"), 0.3, 1, 0.6)


def blob(name, bm, stops, M, smooth=True):
    return S.obj(name, bm, S.hp(name, stops, (3, 3, 3), 0.3, 0.1), M, smooth)


# ================= 開場：被押進鄉下沙坑 =================
def start():
    # 傍晚，太陽在門後面，人影往鏡頭拉長
    begin((0.42, -0.80, -0.36), 4.6, (1.0, 0.70, 0.42), 0.50, (0.30, 0.34, 0.52), (0.99, 0.66, 0.36), 0.010, 0.55)
    S.arena()
    # 原本關著的門板拿掉，換成往裡推開的兩扇
    for o in list(bpy.data.objects):
        if o.name.startswith("beam") and abs(o.location.x) < 1.62 and 8.2 < o.location.y < 9.3 and o.location.z < 2.2:
            bpy.data.objects.remove(o)
    plank, iron = S.hp("plank", S.WOOD, (1.3, 9, 9)), S.hp("iron", S.IRON)
    for sx in (-1, 1):
        h = Vector((1.52 * sx, 8.55, 0))
        d = Vector((0.95 * sx, -0.62, 0)).normalized()
        for k in range(5):
            p = h + d * (0.16 + 0.33 * k)
            S.beam(p + Vector((0, 0, 0.06)), p + Vector((0, 0, 2.15 + 0.12 * math.sin(k * 4))), 0.09, 0.30, plank)
        for z in (0.55, 1.6):
            S.beam(h + Vector((-0.06 * sx, 0, z)), h + d * 1.65 + Vector((-0.06 * sx, 0, z)), 0.05, 0.15, iron)
    # 門外的路和兩排樹
    for x, y, s in ((-4.6, 16, 1.2), (5.2, 17, 1.3), (-7.5, 22, 1.6), (8.4, 24, 1.7), (-3.4, 27, 1.5), (3.8, 29, 1.6)):
        S.tree(Vector((x, y, 0)), s)
    hero, guard = team("player"), team("guard")
    hx, hy, hyaw = 1.15, 3.2, -14
    S.snapshot("story_captive", 0, hero, (hx, hy, 0), hyaw, ("Body",))
    # 手上的繩子，一頭牽在前面那個守衛手裡
    M = slot_matrix("story_captive", (hx, hy, 0), hyaw)
    rope = S.hp("rope", S.STRAW, (20, 20, 20), 0.5, 0.2)
    c0 = M @ Vector((0, -0.12, 0))
    for k in (-0.045, 0.0, 0.045):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.115, minor_radius=0.024, major_segments=18, minor_segments=8,
                                         location=c0 + (M.to_3x3() @ Vector((0, k, 0))) + Vector((0, 0.02, 0.02)))
        t_ = bpy.context.object
        t_.rotation_euler = (M.to_3x3() @ Vector((0, 1, 0))).to_track_quat("Z", "Y").to_euler()
        t_.data.materials.append(rope)
    gl, gy = (2.75, 4.3, 0), -24
    S.snapshot("story_guard", 0, guard, gl, gy, ("Body", "Helmet", "Pauldron_L", "Pauldron_R"))
    spear(slot_matrix("story_guard", gl, gy))
    g2, y2 = (-0.55, 5.1, 0), 12
    S.snapshot("story_guard", 0, guard, g2, y2, ("Body", "Helmet", "Pauldron_L", "Pauldron_R"))
    spear(slot_matrix("story_guard", g2, y2))
    # 門邊探頭看的人
    for i, (act, fr, x, y, yaw) in enumerate((("victory", 20, -4.4, 9.9, 24), ("idle", 0, -3.2, 10.3, 14), ("hit", 3, 4.3, 10.0, -20), ("victory", 34, 5.6, 9.7, -30), ("victory", 8, -6.2, 9.0, 36))):
        S.villager(i, act, fr, Vector((x, y, 0.35)), yaw, 0.92, i % 2 == 0)
    S.dust((hx - 0.1, hy + 0.7, 0), 6, 0.45, 0.20)
    S.dust((gl[0], gl[1] + 0.5, 0), 5, 0.35, 0.18)
    c = camera()
    look(c, (0.15, -3.6, 1.15), (-0.72, 4.0, 1.72), fov=31)
    render(DEST + "/story_start.png")


# ================= 升級：走向更大的競技場大門 =================
def arch(x, y, w, h, depth, mat, dark, keys=11):
    """拱門：兩側石柱加一圈楔形石"""
    r = w / 2
    for sx in (-1, 1):
        z = 0.0
        while z < h - 0.05:
            hh = min(0.75, h - z)
            S.rough_block(0.85, depth, hh * 1.0, mat, Matrix.Translation((x + sx * (r + 0.36), y, z + hh / 2)), 0.05, 2, 0.10)
            z += hh
    for k in range(keys):
        a = math.pi * (k + 0.5) / keys
        ln = 1.12 if k == keys // 2 else 0.88
        M = Matrix.Translation((x + math.cos(a) * (r + ln / 2 - 0.06), y - (0.10 if k == keys // 2 else 0), h + math.sin(a) * (r + ln / 2 - 0.06))) \
            @ Matrix.Rotation(-(a - math.pi / 2), 4, "Y")
        S.rough_block(math.pi * (r + 0.4) / keys * 1.04, depth * 1.04, ln, mat, M, 0.05, 2, 0.12)


def promote():
    # 清晨，門裡面透出來的光
    begin((-0.55, 0.62, -0.56), 3.6, (1.0, 0.86, 0.66), 0.62, (0.34, 0.56, 0.84), (0.98, 0.84, 0.64), 0.006, 0.75)
    ground(SAND)
    pebbles(130, (-9, 9, -6, 9))
    stone, light_ = S.hp("rstone", RSTONE, (3, 3, 3), 0.24, 0.36, 0.09), S.hp("marble", [(0, (92, 78, 84)), (0.4, (186, 172, 160)), (0.65, (228, 218, 200)), (1, (255, 250, 236))], (4, 4, 1.2), 0.22, 0.3, 0.03)
    dark = S.hp("shade", [(0, (18, 12, 18)), (1, (62, 42, 42))], (3, 3, 3))
    Y, GX, GW, GH = 13.0, 2.6, 4.6, 4.2
    # 牆：一層層石塊，門洞和小拱留空
    small = [(-15.2, 2.0, 2.3), (-10.9, 2.0, 2.3), (-6.6, 2.0, 2.3), (11.8, 2.0, 2.3), (16.1, 2.0, 2.3)]

    def solid(x, z, hw):
        if abs(x - GX) < GW / 2 + 0.55 + hw and (z < GH or math.hypot(x - GX, z - GH) < GW / 2 + 0.55 + hw * 0.7):
            return False
        for lv in (0.0, 5.4):
            for sx, w, h in small:
                if z > lv - 0.1 and abs(x - sx) < w / 2 + 0.5 + hw * 0.7 and (z - lv < h or math.hypot(x - sx, z - lv - h) < w / 2 + 0.5 + hw * 0.5):
                    return False
        return True
    z, row = 0.0, 0
    while z < 10.6:
        x = -21.0 + (row % 2) * 0.7
        while x < 22:
            w = random.uniform(1.15, 1.6)
            if solid(x + w / 2, z + 0.33, w / 2):
                S.rough_block(w * 0.985, 1.2, 0.66, stone, Matrix.Translation((x + w / 2, Y + random.uniform(-0.04, 0.04), z + 0.33)), 0.05, 2, 0.08)
            x += w
        z += 0.66
        row += 1
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, Y + 0.75, 5.2), rotation=(math.pi / 2, 0, 0))
    bk = bpy.context.object
    bk.scale = (46, 10.5, 1)
    bk.data.materials.append(dark)
    # 大門那塊挖掉，透出裡面的光
    bpy.context.view_layer.update()
    bpy.data.objects.remove(bk)
    for x0, x1 in ((-22, GX - GW / 2 - 0.3), (GX + GW / 2 + 0.3, 23)):
        bpy.ops.mesh.primitive_plane_add(size=1, location=((x0 + x1) / 2, Y + 0.7, 5.2), rotation=(math.pi / 2, 0, 0))
        b_ = bpy.context.object
        b_.scale = (x1 - x0, 10.5, 1)
        b_.data.materials.append(dark)
    arch(GX, Y - 0.35, GW, GH, 1.9, light_, dark, 13)
    for lv in (0.0, 5.4):
        for sx, w, h in small:
            arch(sx, Y - 0.12, w, h + 0.0, 1.35, light_, dark, 7) if lv == 0 else None
            if lv:
                for k in range(7):
                    a = math.pi * (k + 0.5) / 7
                    S.rough_block(math.pi * (w / 2 + 0.3) / 7 * 1.05, 1.35, 0.55, light_, Matrix.Translation((sx + math.cos(a) * (w / 2 + 0.2), Y - 0.12, lv + h + math.sin(a) * (w / 2 + 0.2)))
                                  @ Matrix.Rotation(-(a - math.pi / 2), 4, "Y"), 0.05, 2, 0.12)
                S.rough_block(w + 1.0, 1.7, 0.26, light_, Matrix.Translation((sx, Y - 0.15, lv + 0.02)), 0.03, 2, 0.08)
    # 腰線、簷口、半圓柱
    for zz, d, hh in ((5.0, 1.75, 0.34), (10.75, 1.9, 0.46), (11.2, 2.2, 0.26)):
        x = -21.0
        while x < 22:
            if zz > 6 or abs(x + 1.2 - GX) > GW / 2 + 1.3:
                S.rough_block(2.38, d, hh, light_, Matrix.Translation((x + 1.2, Y - 0.1, zz)), 0.03, 2, 0.06)
            x += 2.4
    for x in (-17.35, -13.05, -8.75, -4.45, GX - GW / 2 - 1.35, GX + GW / 2 + 1.35, 9.65, 13.95, 18.25):
        big = abs(x - GX) < 4
        for z0, h_ in ((0.0, 4.8), (5.2, 5.3)):
            r = 0.46 if big else 0.36
            S.rough_block(r * 2.7, r * 2.7, 0.34, light_, Matrix.Translation((x, Y - 0.85, z0 + 0.16)), 0.03, 2, 0.08)
            S.log(r, h_ - 0.55, light_, Matrix.Translation((x, Y - 0.85, z0 + 0.28)), tip=False, n=14, taper=0.90)
            S.rough_block(r * 2.6, r * 2.6, 0.32, light_, Matrix.Translation((x, Y - 0.85, z0 + h_ - 0.16)), 0.03, 2, 0.08)
    # 門裡：吊起一半的鐵柵、發亮的競技場
    iron = S.hp("iron", S.IRON, (6, 6, 6))
    for k in range(9):
        x = GX - GW / 2 + GW * (k + 0.5) / 9
        S.beam((x, Y + 0.45, GH + 0.75 - 0.05), (x, Y + 0.45, GH + 2.6), 0.10, 0.10, iron)
        S.log(0.065, 0.30, iron, Matrix.Translation((x, Y + 0.45, GH + 0.78)) @ Matrix.Rotation(math.pi, 4, "X"), tip=True, n=5)
    for zz in (GH + 1.0, GH + 1.7):
        S.beam((GX - GW / 2, Y + 0.40, zz), (GX + GW / 2, Y + 0.40, zz), 0.10, 0.14, iron)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, "assets", "arena", "arena_24.glb"))
    top = [o for o in bpy.data.objects if o not in before and o.parent is None]
    drop = ("Crowd_Near", "Ground", "Stands", "Crowd_Left", "Crowd_Right", "Props")
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.name.split(".")[0] in drop[:1] + drop[1:2] + drop[5:]:
            bpy.data.objects.remove(o)
    for o in top:
        try:
            o.location = Vector((GX, Y + 20.0, -0.1))
        except ReferenceError:
            pass
    l = bpy.data.lights.new("in", "AREA")
    l.energy, l.color, l.size = 2600, (1.0, 0.82, 0.52), 4.2
    lo = bpy.data.objects.new("in", l)
    lo.location = (GX, Y + 5.5, 4.6)
    lo.rotation_euler = Vector((0, -1, -0.42)).to_track_quat("-Z", "Y").to_euler()
    lo.visible_camera = False
    bpy.context.scene.collection.objects.link(lo)
    # 旗、火盆、守門的人
    GREEN = (0.72, 0.10, 0.08)
    for sx in (-1, 1):
        S.flag(Vector((GX + sx * (GW / 2 + 1.35), Y - 1.55, 5.4)), 4.6, 1.5, 3.4, GREEN, 0, 3 + sx, pole=False)
        S.torch(Vector((GX + sx * (GW / 2 + 1.35), Y - 2.6, 0)), 1.5)
    guard = team("guard")
    for sx in (-1, 1):
        p, yw = (GX + sx * 2.2, Y - 2.1, 0), 14 * sx
        S.snapshot("story_guard", 0, guard, p, yw, ("Body", "Helmet", "Pauldron_L", "Pauldron_R"), (sx * -1, 1, 1))
    hero = team("player")
    hp_, hyaw = (1.55, 1.2, 0), 172
    S.snapshot("story_march", 0, hero, hp_, hyaw, PLAIN)
    S.dust((1.6, 0.6, 0), 6, 0.36, 0.17)
    for i, (x, y, yaw) in enumerate(((7.2, 9.6, -70), (8.1, 8.6, -80), (-2.8, 10.6, 60), (9.0, 10.3, -60))):
        S.villager(i, ("victory", "victory", "idle", "victory")[i], (20, 34, 0, 8)[i], Vector((x, y, 0)), yaw, 0.92, i % 2 == 0)
    c = camera()
    look(c, (0.1, -6.6, 1.05), (-0.75, 6.0, 2.85), fov=38)
    render(DEST + "/story_promote.png")


# ================= 破關：接過木劍 =================
def wooden_sword(M):
    w = S.hp("rudis", [(0, (84, 46, 28)), (0.3, (150, 94, 52)), (0.55, (206, 148, 88)), (0.8, (240, 196, 132)), (1, (255, 230, 180))], (26, 2.5, 26), 0.5, 0.45, 0.0)
    bm = bmesh.new()
    pts = [(0.10, 0.055), (0.20, 0.062), (0.70, 0.058), (0.82, 0.040), (0.90, 0.0)]
    rows = []
    for y, hw in pts:
        rows.append([bm.verts.new((x * hw, y, z)) for x, z in ((-1, 0), (0, 0.022), (1, 0), (0, -0.022))] if hw else [bm.verts.new((0, y, 0))])
    for p, q in zip(rows, rows[1:]):
        for k in range(4):
            bm.faces.new((p[k], q[k], q[(k + 1) % 4], p[(k + 1) % 4]) if len(q) > 1 else (p[k], q[0], p[(k + 1) % 4]))
    S.obj("rudis", bm, w, M)
    S.beam(M @ Vector((-0.13, 0.085, 0)), M @ Vector((0.13, 0.085, 0)), 0.05, 0.05, w)
    S.beam(M @ Vector((0, -0.12, 0)), M @ Vector((0, 0.08, 0)), 0.038, 0.038, w)
    S.beam(M @ Vector((0, -0.17, 0)), M @ Vector((0, -0.11, 0)), 0.075, 0.075, w)


def free():
    begin((0.50, 0.55, -0.67), 4.2, (1.0, 0.92, 0.74), 0.72, (0.30, 0.58, 0.92), (0.88, 0.92, 0.92), 0.004, 0.85)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, "assets", "arena", "arena_28.glb"))
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.name.split(".")[0] in ("Crowd_Near",):
            bpy.data.objects.remove(o)
    # 遊戲裡的地面不吃光，這裡換成會接影子的，人才站得住
    for m in bpy.data.materials:
        if m.name.startswith("arena_ground"):
            nt = m.node_tree
            tx = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
            mo = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
            df, br = nt.nodes.new("ShaderNodeBsdfDiffuse"), nt.nodes.new("ShaderNodeBrightContrast")
            br.inputs[1].default_value = 0.05
            nt.links.new(tx.outputs[0], br.inputs[0])
            nt.links.new(br.outputs[0], df.inputs[0])
            nt.links.new(df.outputs[0], mo.inputs[0])
    hero = team("player")
    loc, yaw = (1.30, 0.0, 0), -16
    S.snapshot("story_receive", 0, hero, loc, yaw, ("Body", "armor_light"))
    r, l = slot_matrix("story_receive", loc, yaw), slot_matrix("story_receive", loc, yaw, "l")
    a, b = r.translation, l.translation
    y_ = (b - a).normalized()
    z_ = (Vector((0, 0, 1)) - y_ * y_.z).normalized()
    M = Matrix((y_.cross(z_), y_, z_)).transposed().to_4x4()
    M.translation = a
    wooden_sword(M @ Matrix.Rotation(math.radians(35), 4, "Y"))
    # 用了一路的大劍插在旁邊的沙裡，頭盔放在腳邊
    for n, M2 in (("sword_heavy", Matrix.Translation((2.62, 0.75, 1.18)) @ Matrix.Rotation(math.radians(9), 4, "Y") @ Matrix.Rotation(math.radians(24), 4, "Z") @ Matrix.Rotation(math.radians(-90), 4, "X")),
                  ("helmet_wing", Matrix.Translation((0.28, -0.25, 0.145)) @ Matrix.Rotation(math.radians(38), 4, "Z") @ Matrix.Rotation(math.radians(-6), 4, "X") @ Matrix.Translation((0, 0, -1.862)))):
        me = bpy.data.objects[n].data.copy()
        if n.startswith("sword"):
            me.transform(bpy.data.objects["GladiatorRig"].data.bones["handslot.r"].matrix_local.inverted())
        me.materials.clear()
        me.materials.append(hero[1])
        o = bpy.data.objects.new("prop", me)
        o.matrix_world = M2
        bpy.context.scene.collection.objects.link(o)
    # 觀眾撒下來的花瓣
    pm = [S.hp("petal%d" % i, c_, (9, 9, 9), 0.2, 0, 0.1) for i, c_ in enumerate((S.cloth_stops((0.90, 0.16, 0.14)), S.cloth_stops((0.98, 0.86, 0.72)), S.cloth_stops((0.98, 0.70, 0.18))))]
    for i in range(230):
        y = random.uniform(-2.2, 9)
        fly = random.random() < 0.62
        p = Vector((random.uniform(-5.5, 6.5), y, random.uniform(0.3, 5.2) if fly else 0.02))
        s = random.uniform(0.045, 0.075)
        bm = bmesh.new()
        q = [bm.verts.new(k) for k in ((-s, 0, 0), (0, -s * 0.6, s * 0.35), (s, 0, 0), (0, s * 0.6, s * 0.35))]
        bm.faces.new(q)
        S.obj("petal", bm, pm[i % 3], Matrix.Translation(p) @ Matrix.Rotation(random.random() * 6, 4, "Z") @ Matrix.Rotation(random.uniform(-1.3, 1.3) if fly else 0, 4, "X"))
    c = camera()
    look(c, (0.05, -6.4, 1.30), (-0.30, 0.0, 1.42), fov=30)
    c.data.dof.use_dof = True
    c.data.dof.focus_distance = 6.5
    c.data.dof.aperture_fstop = 1.4
    render(DEST + "/story_free.png")


for n in WANT:
    globals()[n]()
print("STORY DONE")
