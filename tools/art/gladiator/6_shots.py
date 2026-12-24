"""第六步：搭鄉下沙坑、擺角色、出樣張。

用法：blender --background --python 6_shots.py -- [close] [battle] [seq] [draft]
"""
import os
import sys
import math
import random
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix, noise as mnoise
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from bl_util import *

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["close", "battle", "seq"]
DRAFT = "draft" in ARGS
os.makedirs(SHOTS, exist_ok=True)
OUTDIR = WORK if DRAFT else SHOTS
random.seed(5)


def fresh(blend="anim.blend"):
    """gear.blend 那步之後可以改開 all.blend，裡面多了裝備"""
    bpy.ops.wm.open_mainfile(filepath=WORK + "/" + blend)
    _mats.clear()  # 換檔之後舊材質就沒了
    _vil.clear()
    for o in bpy.data.objects:
        o.hide_render = True
    return bpy.context.scene


def set_pose(action, frame):
    rig = bpy.data.objects["GladiatorRig"]
    act = bpy.data.actions[action]
    rig.animation_data.action = act
    if act.slots:
        rig.animation_data.action_slot = act.slots[0]
    bpy.context.scene.frame_set(int(frame), subframe=frame - int(frame))


PARTS_ALL = ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Sword")


def snapshot(action, frame, mats, loc=(0, 0, 0), yaw=0, parts=PARTS_ALL, scale=(1, 1, 1), name="g"):
    """把某一格姿勢存成靜態網格擺進場景。yaw 0＝面向鏡頭（-Y）"""
    set_pose(action, frame)
    dg = bpy.context.evaluated_depsgraph_get()
    grp = []
    M = Matrix.Translation(loc) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Diagonal((*scale, 1))
    for p in parts:
        src = bpy.data.objects[p]
        me = bpy.data.meshes.new_from_object(src.evaluated_get(dg))
        o = bpy.data.objects.new(name + "_" + p, me)
        o.matrix_world = M @ src.matrix_world
        me.materials.clear()
        if isinstance(mats, tuple):  # （本體材質, 裝備材質）
            me.materials.append(mats[p not in PARTS_ALL])
        else:
            for m in (mats if isinstance(mats, list) else [mats]):
                me.materials.append(m)
        bpy.context.scene.collection.objects.link(o)
        grp.append(o)
    return grp


# ================= 手繪感材質（場景道具用） =================
_mats = {}


def hp(name, stops, stretch=(6, 6, 6), amp=0.42, edge=0.30, vary=0.10):
    """上亮下暗＋順著物體長軸的筆觸＋受光的邊角，跟角色貼圖同一套畫法"""
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N = lambda t: nt.nodes.new(t)
    L = nt.links.new
    bs, mo = N("ShaderNodeBsdfPrincipled"), N("ShaderNodeOutputMaterial")
    L(bs.outputs[0], mo.inputs[0])
    bs.inputs["Roughness"].default_value = 0.9
    bs.inputs["Specular IOR Level"].default_value = 0.1
    tc, mp = N("ShaderNodeTexCoord"), N("ShaderNodeMapping")
    L(tc.outputs["Object"], mp.inputs[0])
    mp.inputs["Scale"].default_value = stretch
    oi = N("ShaderNodeObjectInfo")
    add = N("ShaderNodeVectorMath")
    sc = N("ShaderNodeVectorMath")
    sc.operation = "SCALE"
    sc.inputs[0].default_value = (13, 7, 29)
    L(oi.outputs["Random"], sc.inputs["Scale"])
    L(mp.outputs[0], add.inputs[0])
    L(sc.outputs[0], add.inputs[1])
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 1.0
    nz.inputs["Detail"].default_value = 3
    L(add.outputs[0], nz.inputs["Vector"])
    geo = N("ShaderNodeNewGeometry")
    sep = N("ShaderNodeSeparateXYZ")
    L(geo.outputs["Normal"], sep.inputs[0])
    bv = N("ShaderNodeBevel")
    bv.inputs["Radius"].default_value = 0.035
    dt = N("ShaderNodeVectorMath")
    dt.operation = "DOT_PRODUCT"
    L(bv.outputs[0], dt.inputs[0])
    L(geo.outputs["Normal"], dt.inputs[1])
    ao = N("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.35
    ao.samples = 8

    def math_(op, a, b):
        n = N("ShaderNodeMath")
        n.operation = op
        for i, x in enumerate((a, b)):
            if isinstance(x, (int, float)):
                n.inputs[i].default_value = x
            else:
                L(x, n.inputs[i])
        return n.outputs[0]
    t = math_("MULTIPLY", sep.outputs[2], 0.16)
    t = math_("ADD", t, 0.40)
    t = math_("ADD", t, math_("MULTIPLY", math_("SUBTRACT", nz.outputs[0], 0.5), amp * 2))
    e = math_("SUBTRACT", 1.0, dt.outputs["Value"])
    t = math_("ADD", t, math_("MULTIPLY", math_("MINIMUM", math_("MULTIPLY", e, 6.0), 1.0), edge))
    t = math_("ADD", t, math_("MULTIPLY", math_("SUBTRACT", ao.outputs["AO"], 1.0), 0.42))
    t = math_("ADD", t, math_("MULTIPLY", math_("SUBTRACT", oi.outputs["Random"], 0.5), vary * 2))
    cr = N("ShaderNodeValToRGB")
    cr.color_ramp.elements[0].position = stops[0][0]
    cr.color_ramp.elements[0].color = (*lin([x / 255 for x in stops[0][1]]), 1)
    cr.color_ramp.elements[1].position = stops[-1][0]
    cr.color_ramp.elements[1].color = (*lin([x / 255 for x in stops[-1][1]]), 1)
    for p, c in stops[1:-1]:
        el = cr.color_ramp.elements.new(p)
        el.color = (*lin([x / 255 for x in c]), 1)
    L(t, cr.inputs[0])
    L(cr.outputs[0], bs.inputs["Base Color"])
    _mats[name] = m
    return m


def glow(name, col, power, alpha=1.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    e, mo = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeOutputMaterial")
    e.inputs[0].default_value = (*lin(col), 1)
    e.inputs[1].default_value = power
    if alpha < 1:
        tr, mx = nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
        at = nt.nodes.new("ShaderNodeVertexColor")
        at.layer_name = "a"
        mu = nt.nodes.new("ShaderNodeMath")
        mu.operation = "MULTIPLY"
        mu.inputs[1].default_value = alpha
        nt.links.new(at.outputs[0], mu.inputs[0])
        nt.links.new(mu.outputs[0], mx.inputs[0])
        nt.links.new(tr.outputs[0], mx.inputs[1])
        nt.links.new(e.outputs[0], mx.inputs[2])
        nt.links.new(mx.outputs[0], mo.inputs[0])
    else:
        nt.links.new(e.outputs[0], mo.inputs[0])
    _mats[name] = m
    return m


WOOD = [(0, (38, 20, 18)), (0.3, (92, 54, 34)), (0.5, (146, 94, 54)), (0.72, (194, 140, 84)), (1, (236, 192, 130))]
DARKWOOD = [(0, (26, 14, 16)), (0.3, (66, 38, 28)), (0.5, (106, 66, 42)), (0.75, (152, 104, 66)), (1, (204, 154, 104))]
STONE = [(0, (44, 34, 44)), (0.3, (98, 86, 84)), (0.5, (146, 132, 118)), (0.72, (190, 176, 150)), (1, (234, 222, 192))]
STRAW = [(0, (92, 56, 24)), (0.35, (168, 118, 44)), (0.6, (220, 174, 78)), (1, (255, 232, 148))]
IRON = [(0, (24, 22, 32)), (0.4, (66, 66, 80)), (0.7, (120, 124, 138)), (1, (190, 196, 204))]
CLAY = [(0, (72, 28, 22)), (0.4, (156, 76, 46)), (0.7, (206, 122, 74)), (1, (244, 180, 126))]
LEAF = [(0, (26, 36, 20)), (0.3, (58, 78, 30)), (0.55, (102, 122, 42)), (0.8, (156, 166, 62)), (1, (214, 210, 106))]


def cloth_stops(c):
    c = np.array(c) * 255
    return [(0, tuple(c * 0.22 + (10, 4, 10))), (0.35, tuple(c * 0.55)), (0.6, tuple(c * 0.9)), (1, tuple(np.minimum(c * 1.15 + 45, 255)))]


def obj(name, bm, mat, M=Matrix(), smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    o.matrix_world = M
    bpy.context.scene.collection.objects.link(o)
    return o


def rough_block(sx, sy, sz, mat, M, wob=0.18, seg=2, rnd=0.35):
    """粗石塊：切幾刀的方塊，角磨圓再歪一歪"""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=seg, use_grid_fill=True)
    sd = Vector((random.random() * 99, random.random() * 99, random.random() * 99))
    for q in bm.verts:
        p = q.co.copy()
        rr = p.normalized() * 0.62
        p = p.lerp(rr, rnd)
        n = mnoise.noise_vector(p * 2.1 + sd)
        p += n * wob * 0.5
        q.co = Vector((p.x * sx, p.y * sy, p.z * sz))
    return obj("stone", bm, mat, M)


def log(r, h, mat, M, tip=True, n=8, taper=0.92):
    bm = bmesh.new()
    prof = [(0, r * 1.05), (h * 0.35, r * random.uniform(0.94, 1.04)), (h * 0.75, r * taper)] + ([(h, 0.0)] if tip else [(h, r * taper), (h, 0)])
    if tip:
        prof[2] = (h - r * 2.6, r * taper)
    rows = []
    for z, rr in prof:
        if rr == 0:
            rows.append([bm.verts.new((random.uniform(-1, 1) * r * 0.2, random.uniform(-1, 1) * r * 0.2, z))])
        else:
            rows.append([bm.verts.new((rr * math.cos(2 * math.pi * k / n) * random.uniform(0.93, 1.07),
                                       rr * math.sin(2 * math.pi * k / n) * random.uniform(0.93, 1.07), z)) for k in range(n)])
    for a, b in zip(rows, rows[1:]):
        for k in range(n):
            if len(b) == 1:
                bm.faces.new((a[k], a[(k + 1) % n], b[0]))
            else:
                bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    return obj("log", bm, mat, M)


def beam(a, b, w, h, mat):
    a, b = Vector(a), Vector(b)
    d = b - a
    q = d.to_track_quat("X", "Z").to_matrix().to_4x4()
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=1, use_grid_fill=True)
    for v_ in bm.verts:
        v_.co = Vector((v_.co.x * d.length, v_.co.y * w * random.uniform(0.9, 1.1), v_.co.z * h * random.uniform(0.88, 1.1)))
    return obj("beam", bm, mat, Matrix.Translation((a + b) / 2) @ q)


def polar(r, deg, z=0):
    """deg 0＝畫面下方（-Y），順著往右轉"""
    a = math.radians(deg)
    return Vector((r * math.sin(a), -r * math.cos(a), z))


def flag(base, h, w, ln, col, yaw, seed, pole=True):
    dw = hp("darkwood", DARKWOOD, (9, 9, 1.2))
    if pole:
        log(0.055, h, dw, Matrix.Translation(base), tip=True, n=6)
    a = math.radians(yaw)
    ax = Vector((math.cos(a), math.sin(a), 0))
    fw = Vector((math.sin(a), -math.cos(a), 0))
    top = Vector(base) + Vector((0, 0, h - 0.28))
    beam(top - ax * w * 0.56, top + ax * w * 0.56, 0.05, 0.05, dw)
    rnd = random.Random(seed)
    C, R_ = 9, 12
    bm = bmesh.new()
    vs = []
    ends = [rnd.uniform(0.72, 1.0) if i % 2 else rnd.uniform(0.86, 1.0) for i in range(C)]
    for r in range(R_):
        row = []
        for c in range(C):
            u, t = c / (C - 1) - 0.5, r / (R_ - 1) * ends[c]
            p = top + ax * (u * w * (1 - 0.06 * t)) + Vector((0, 0, -0.03 - ln * t))
            p += fw * (0.07 + 0.10 * math.sin(u * 7 + seed + t * 3) * t + 0.16 * t * t)
            row.append(bm.verts.new(p))
        vs.append(row)
    for r in range(R_ - 1):
        for c in range(C - 1):
            if rnd.random() < 0.035 and r > 4:  # 破洞
                continue
            bm.faces.new((vs[r][c], vs[r + 1][c], vs[r + 1][c + 1], vs[r][c + 1]))
    o = obj("flag", bm, hp("cloth%s" % str(col), cloth_stops(col), (5, 5, 1.5), 0.5, 0.0, 0.02), smooth=True)
    # 原創的標記：一條淺色橫帶
    bm = bmesh.new()
    vv = []
    for r in (3, 5):
        vv.append([bm.verts.new(vs_co + fw * 0.012) for vs_co in [
            top + ax * ((c / (C - 1) - 0.5) * w * (1 - 0.06 * (r / (R_ - 1) * ends[c]))) + Vector((0, 0, -0.03 - ln * r / (R_ - 1) * ends[c]))
            + fw * (0.07 + 0.10 * math.sin((c / (C - 1) - 0.5) * 7 + seed + r / (R_ - 1) * ends[c] * 3) * r / (R_ - 1) * ends[c] + 0.16 * (r / (R_ - 1) * ends[c]) ** 2)
            for c in range(C)]])
    for c in range(C - 1):
        bm.faces.new((vv[0][c], vv[1][c], vv[1][c + 1], vv[0][c + 1]))
    obj("band", bm, hp("bandcloth", cloth_stops((0.86, 0.74, 0.48)), (5, 5, 2), 0.4, 0, 0.02), smooth=True)
    return o


def torch(p, h):
    dw = hp("darkwood", DARKWOOD, (9, 9, 1.2))
    log(0.06, h, dw, Matrix.Translation(p), tip=False, n=6)
    iron = hp("iron", IRON, (6, 6, 6))
    c = Vector(p) + Vector((0, 0, h))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.08, radius2=0.17, depth=0.22)
    obj("cup", bm, iron, Matrix.Translation(c))
    for r, hh, col, pw, off in ((0.19, 0.62, (1.0, 0.36, 0.06), 2.6, 0), (0.13, 0.46, (1.0, 0.66, 0.14), 3.4, 0.012), (0.075, 0.30, (1.0, 0.95, 0.62), 4.0, 0.03)):
        bm = bmesh.new()
        n = 7
        prof = [(0, r * 0.7), (hh * 0.25, r), (hh * 0.55, r * 0.62), (hh, 0)]
        rows = []
        sway = random.uniform(-0.09, 0.09)
        for z, rr in prof:
            cx = sway * (z / hh) ** 2
            if rr == 0:
                rows.append([bm.verts.new((cx, 0, z))])
            else:
                rows.append([bm.verts.new((cx + rr * math.cos(k * 6.283 / n), rr * math.sin(k * 6.283 / n), z + (0.05 if k % 2 else -0.02))) for k in range(n)])
        for a, b in zip(rows, rows[1:]):
            for k in range(n):
                bm.faces.new((a[k], a[(k + 1) % n], b[0]) if len(b) == 1 else (a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
        o = obj("flame", bm, glow("fl%.2f" % r, col, pw), Matrix.Translation(c + Vector((0, -off * 4, 0.06 + off))))
        o.visible_shadow = False
    l = bpy.data.lights.new("t", "POINT")
    l.energy = 45
    l.color = (1, 0.55, 0.2)
    l.shadow_soft_size = 0.15
    lo = bpy.data.objects.new("t", l)
    lo.location = c + Vector((0, 0, 0.4))
    bpy.context.scene.collection.objects.link(lo)


def barrel(p, s=1.0, tilt=0):
    wd = hp("wood", WOOD, (9, 9, 1.4))
    bm = bmesh.new()
    n = 12
    rows = []
    for z, r in ((0, 0.27), (0.2, 0.33), (0.42, 0.355), (0.64, 0.33), (0.84, 0.27), (0.84, 0.23), (0.79, 0.22)):
        rows.append([bm.verts.new((r * math.cos(k * 6.283 / n), r * math.sin(k * 6.283 / n), z)) for k in range(n)])
    for a, b in zip(rows, rows[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    bm.faces.new(rows[-1])
    M = Matrix.Translation(p) @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Scale(s, 4)
    obj("barrel", bm, wd, M)
    for z, r in ((0.16, 0.327), (0.60, 0.342)):
        bm = bmesh.new()
        a = [bm.verts.new((r * 1.03 * math.cos(k * 6.283 / n), r * 1.03 * math.sin(k * 6.283 / n), z)) for k in range(n)]
        b = [bm.verts.new((r * 1.045 * math.cos(k * 6.283 / n), r * 1.045 * math.sin(k * 6.283 / n), z + 0.075)) for k in range(n)]
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
        obj("hoop", bm, hp("iron", IRON), M)


def hay(p, yaw, s=1.0):
    o = rough_block(1.0 * s, 0.62 * s, 0.56 * s, hp("straw", STRAW, (3, 16, 16), 0.55, 0.25),
                    Matrix.Translation(Vector(p) + Vector((0, 0, 0.27 * s))) @ Matrix.Rotation(math.radians(yaw), 4, "Z"), 0.07, 3, 0.12)
    for x in (-0.25, 0.25):
        rough_block(0.05, 0.66 * s, 0.60 * s, hp("darkwood", DARKWOOD, (9, 9, 1.2)),
                    o.matrix_world @ Matrix.Translation((x * s, 0, 0)), 0.02, 2, 0.12)


def pot(p, s, tilt=0.0):
    bm = bmesh.new()
    n = 12
    rows = []
    for z, r in ((0, 0.10), (0.10, 0.20), (0.26, 0.25), (0.42, 0.19), (0.50, 0.10), (0.56, 0.10), (0.60, 0.14), (0.60, 0.09), (0.5, 0.07)):
        rows.append([bm.verts.new((r * math.cos(k * 6.283 / n), r * math.sin(k * 6.283 / n), z)) for k in range(n)])
    for a, b in zip(rows, rows[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    obj("pot", bm, hp("clay", CLAY, (4, 4, 10)), Matrix.Translation(p) @ Matrix.Rotation(tilt, 4, "Y") @ Matrix.Scale(s, 4), True)


def bush(p, s):
    for i in range(6):
        a = i * 1.05 + random.random()
        q = Vector(p) + Vector((math.cos(a) * 0.38 * s * (i > 0), math.sin(a) * 0.32 * s * (i > 0), (0.34 + 0.26 * (i == 0)) * s))
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.42 * s * random.uniform(0.8, 1.1))
        for v_ in bm.verts:
            v_.co *= 1 + 0.34 * mnoise.noise(v_.co * 5 / s + q * 3) + 0.10 * mnoise.noise(v_.co * 13 / s)
        obj("leaf", bm, hp("leaf", LEAF, (7, 7, 7), 0.55, 0.45), Matrix.Translation(q))


def tree(p, s):
    log(0.20 * s, 2.0 * s, hp("darkwood", DARKWOOD, (9, 9, 1.2)), Matrix.Translation(p), tip=False)
    for dx, dy, dz, r in ((0, 0, 2.7, 1.05), (0.75, -0.2, 2.2, 0.75), (-0.7, 0.1, 2.3, 0.8), (0.1, -0.65, 2.1, 0.7)):
        bush(Vector(p) + Vector((dx * s, dy * s, (dz - 0.5) * s)), r * 1.5 * s)


def trail(action, f0, f1, loc, yaw, col, alpha, drift=(0, 0, 0), y0=0.72):
    """劍揮過的弧光：照動作裡劍真正走過的路徑鋪一條帶子，尾巴淡、頭亮"""
    rig = bpy.data.objects["GladiatorRig"]
    set_pose(action, 0)
    n = 30
    pts = []
    for i in range(n + 1):
        t = i / n
        f = f0 + (f1 - f0) * t
        bpy.context.scene.frame_set(int(f), subframe=f - int(f))
        m = rig.matrix_world @ rig.pose.bones["handslot.r"].matrix
        M = Matrix.Translation(Vector(loc) - Vector(drift) * (f1 - f)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
        w = y0 + (1.42 - y0) * (1 - t) ** 1.4
        pts.append((M @ m @ Vector((0, 1.47, 0)), M @ m @ Vector((0, w, 0)), t))
    bm = bmesh.new()
    cl = bm.loops.layers.color.new("a")
    prev = None
    for p, q, t in pts:
        cur = (bm.verts.new(p), bm.verts.new(q), t)
        if prev:
            f = bm.faces.new((prev[0], prev[1], cur[1], cur[0]))
            for lp, val in zip(f.loops, (prev[2], prev[2] * 0.25, cur[2] * 0.25, cur[2])):
                lp[cl] = (val, val, val, 1)
        prev = cur
    o = obj("arc", bm, glow("arc%s%s" % (col, alpha), col, 1.2, alpha))
    o.visible_shadow = False
    o.visible_diffuse = False


def ring(center, r, w, col, alpha, dash=0):
    bm = bmesh.new()
    cl = bm.loops.layers.color.new("a")
    n = 72
    for i in range(n):
        if dash and (i // dash) % 2:
            continue
        a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        q = [bm.verts.new((rr * math.cos(t), rr * math.sin(t), 0)) for rr, t in ((r - w, a), (r, a), (r, b), (r - w, b))]
        f = bm.faces.new(q)
        for lp in f.loops:
            lp[cl] = (1, 1, 1, 1)
    o = obj("ring", bm, glow("ring%s%s" % (col, alpha), col, 1.0, alpha), Matrix.Translation(center))
    o.visible_shadow = False
    o.visible_diffuse = False


def puff():
    """邊緣淡掉的塵土"""
    if "puff" in _mats:
        return _mats["puff"]
    m = bpy.data.materials.new("puff")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    lw, pw_ = nt.nodes.new("ShaderNodeLayerWeight"), nt.nodes.new("ShaderNodeMath")
    lw.inputs[0].default_value = 0.5
    pw_.operation = "MULTIPLY_ADD"
    pw_.inputs[1].default_value = -1.0
    pw_.inputs[2].default_value = 0.80
    pw_.use_clamp = True
    tr, df, mx, mo = (nt.nodes.new(t) for t in ("ShaderNodeBsdfTransparent", "ShaderNodeEmission", "ShaderNodeMixShader", "ShaderNodeOutputMaterial"))
    df.inputs[0].default_value = (*lin((0.95, 0.80, 0.56)), 1)
    df.inputs[1].default_value = 0.95
    nt.links.new(lw.outputs["Facing"], pw_.inputs[0])
    nt.links.new(pw_.outputs[0], mx.inputs[0])
    nt.links.new(tr.outputs[0], mx.inputs[1])
    nt.links.new(df.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], mo.inputs[0])
    _mats["puff"] = m
    return m


def dust(center, n, spread, s):
    st_ = [(0, (150, 100, 62)), (0.4, (206, 160, 104)), (0.7, (240, 208, 150)), (1, (255, 238, 198))]
    for i in range(n):
        a = i / n * 6.283 + random.random() * 0.4
        r = spread * random.uniform(0.75, 1.15)
        q = Vector(center) + Vector((math.cos(a) * r, math.sin(a) * r * 0.9, random.uniform(0.02, 0.12)))
        k = s * random.uniform(0.6, 1.25)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=k)
        for v_ in bm.verts:
            v_.co *= 1 + 0.45 * mnoise.noise(v_.co * 2.6 / k + q * 5)
            v_.co.z = max(v_.co.z * 0.8, -k * 0.2)
        o = obj("dust", bm, puff(), Matrix.Translation(q), True)
        o.visible_shadow = False


# ================= 場地 =================
def arena():
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 5, 0))
    g = bpy.context.object
    g.scale = (52, 34, 1)
    m = bpy.data.materials.new("ground")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    tx, bs, mo = nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeBsdfDiffuse"), nt.nodes.new("ShaderNodeOutputMaterial")
    tx.image = image(WORK + "/ground.png")
    nt.links.new(tx.outputs[0], bs.inputs[0])
    nt.links.new(bs.outputs[0], mo.inputs[0])
    g.data.materials.clear()
    g.data.materials.append(m)
    stone, wood, dark = hp("stone", STONE, (4, 4, 4), 0.34, 0.42, 0.14), hp("wood", WOOD, (9, 9, 1.4)), hp("darkwood", DARKWOOD, (9, 9, 1.2))
    plank = hp("plank", WOOD, (1.3, 9, 9))
    # 矮石牆一圈，正後方留門
    R0 = 8.35
    for row, (h, zc) in enumerate(((0.42, 0.17), (0.34, 0.50))):
        d = row * 3.0
        while d < 360 + row * 3.0 - 3:
            wdeg = random.uniform(4.2, 6.6)
            mid = d + wdeg / 2
            if not 169 < mid % 360 < 191:
                if row == 0 or random.random() < 0.93:
                    p = polar(R0 + random.uniform(-0.05, 0.05), mid, zc)
                    M = Matrix.Translation(p) @ Matrix.Rotation(math.radians(mid + random.uniform(-3, 3)), 4, "Z")
                    rough_block(math.radians(wdeg) * R0 * 1.02, 0.60 - 0.08 * row, h * random.uniform(0.95, 1.18), stone, M)
            d += wdeg
    # 後半圈：削尖的木樁
    d = 74
    while d < 287:
        if not 168.5 < d < 191.5:
            p = polar(9.0 + random.uniform(-0.04, 0.04), d)
            r = random.uniform(0.115, 0.145)
            M = Matrix.Translation(p) @ Matrix.Rotation(random.uniform(-0.05, 0.05), 4, "X") @ Matrix.Rotation(random.uniform(-0.05, 0.05), 4, "Y")
            log(r, random.uniform(1.15, 1.5), wood, M)
        d += 1.72
    for a in np.arange(76, 286, 9.0):
        if 160 < a < 191:
            continue
        beam(polar(8.86, a, 0.86), polar(8.86, a + 9.0, 0.86), 0.09, 0.13, plank)
    # 前半圈：矮柱加兩道橫木
    for a in np.arange(-72, 73, 12.0):
        log(0.12, 1.02, dark, Matrix.Translation(polar(8.95, a)), tip=False)
        if a < 70:
            for z in (0.62, 0.92):
                beam(polar(8.95, a, z + random.uniform(-.03, .03)), polar(8.95, a + 12, z + random.uniform(-.03, .03)), 0.08, 0.12, plank)
    # 後方大門
    for sx in (-1, 1):
        p = polar(8.8, 180 + 11.5 * sx)
        log(0.24, 3.0, dark, Matrix.Translation(p), tip=False)
        for k in range(3):
            rough_block(0.75 - k * 0.1, 0.75 - k * 0.1, 0.34, stone, Matrix.Translation(p + Vector((0, 0, 0.14 + 0.3 * k))) @ Matrix.Rotation(k, 4, "Z"))
    a, b = polar(8.8, 168.0, 2.75), polar(8.8, 192.0, 2.75)
    beam(a + Vector((0.4, 0, 0)), b - Vector((0.4, 0, 0)), 0.26, 0.28, dark)
    for k in range(9):  # 門板
        t = (k + 0.5) / 9
        p = polar(8.8, 169.8).lerp(polar(8.8, 190.2), t)
        beam(p + Vector((0, 0, 0.05)), p + Vector((0, 0, 1.95 + 0.1 * math.sin(k * 5))), 0.33, 0.09, plank)
    for z in (0.55, 1.5):
        beam(polar(8.8, 169.6, z) - Vector((0, 0.1, 0)), polar(8.8, 190.4, z) - Vector((0, 0.1, 0)), 0.06, 0.15, hp("iron", IRON))
    # 旗子、火把
    RED, OCH = (0.70, 0.10, 0.08), (0.82, 0.50, 0.12)
    flag(polar(9.15, 151), 3.5, 1.05, 1.75, RED, 0, 1)
    flag(polar(9.15, 209), 3.5, 1.05, 1.75, RED, 0, 4)
    flag(polar(9.3, 112), 3.2, 0.9, 1.45, OCH, 18, 7)
    flag(polar(9.3, 248), 3.2, 0.9, 1.45, OCH, -18, 2)
    for a in (163, 197, 128, 232, 88, 272, 40, -40):
        torch(polar(8.75 if a not in (40, -40) else 8.95, a), 1.75 if a not in (40, -40) else 1.45)
    # 雜物
    barrel(polar(10.0, 80)); barrel(polar(10.5, 83.5)); barrel(polar(10.4, 78), 0.9)
    hay(polar(10.6, 278), 20); hay(polar(11.4, 275), -10); hay(polar(10.9, 277) + Vector((0, 0, 0.55)), 35, 0.95)
    hay(polar(10.8, 60), 50); hay(polar(10.7, -63), -30)
    for q, s in ((polar(9.9, -72), 1.0), (polar(10.3, -75), 0.8), (polar(10.0, -78), 0.7)):
        pot(q, s)
    # 觀眾坐的長凳
    for a0, a1, r in ((132, 147, 10.4), (213, 228, 10.4), (98, 110, 10.5), (250, 262, 10.5)):
        beam(polar(r, a0, 0.48), polar(r, a1, 0.48), 0.42, 0.09, plank)
        for a in (a0 + 1.5, a1 - 1.5):
            beam(polar(r, a, 0.0), polar(r, a, 0.45), 0.3, 0.12, dark)
    # 外圈石頭、樹叢
    for a, r, s in ((55, 12.4, 0.9), (-58, 12.2, 1.1), (95, 15, 1.2), (265, 14.6, 1.0), (140, 14.5, 0.8), (222, 15, 1.2), (70, 16.5, 1.4), (-68, 17, 1.3)):
        rough_block(s, s * 0.8, s * 0.75, stone, Matrix.Translation(polar(r, a, s * 0.2)) @ Matrix.Rotation(a, 4, "Z"), 0.34, 3, 0.6)
    for a, r, s in ((62, 13.4, 1.1), (-64, 13.8, 1.2), (105, 14.0, 1.1), (253, 13.6, 1.2), (150, 13.2, 1.0), (206, 13.6, 1.1),
                    (82, 17.5, 1.5), (277, 17.2, 1.4), (47, 14.6, 1.1), (-47, 14.8, 1.0)):
        bush(polar(r, a), s)
    for a, r, s in ((118, 16.0, 1.15), (240, 16.4, 1.2), (162, 16.5, 1.1), (196, 17.5, 1.1), (98, 19.5, 1.2), (262, 19.8, 1.2)):
        tree(polar(r, a), s)


# ================= 觀眾：拿大劍客的身體，拿掉護甲，換成布衣 =================
def villager_mats():
    base = bpy.data.materials.new("vskin")
    base.use_nodes = True
    nt = base.node_tree
    nt.nodes.clear()
    tx, bs, mo = nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeBsdfDiffuse"), nt.nodes.new("ShaderNodeOutputMaterial")
    tx.image = image(OUT + "/gladiator_base.png")
    nt.links.new(tx.outputs[0], bs.inputs[0])
    nt.links.new(bs.outputs[0], mo.inputs[0])
    return base


_vil = {}


def villager(i, act, fr, p, yaw, k, straw_hat=True):
    """一個穿布衣的觀眾。i 決定衣服顏色和左右手"""
    if not _vil:  # 從 model.blend 拿帶材質編號的身體，知道哪些面是護甲、哪些面要換成布衣
        with bpy.data.libraries.load(WORK + "/model.blend") as (src, dst):
            dst.meshes = ["Body"]
        ref = dst.meshes[0]
        mt = np.array([a.value for a in ref.attributes["mat"].data])
        cen = np.array([p.center[:] for p in ref.polygons])
        _vil["drop"] = np.isin(mt, [MATS[k] for k in ("belt", "buckle", "strip", "cloth", "bracer", "strap")])
        _vil["tunic"] = ((mt == 0) & (cen[:, 2] > 0.95) & (cen[:, 2] < 1.70) & (np.abs(cen[:, 0]) < 0.46)) | (mt == MATS["under"])
        _vil["skin"] = villager_mats()
    drop, tunic = _vil["drop"], _vil["tunic"]
    cols = [(0.60, 0.42, 0.24), (0.42, 0.46, 0.28), (0.72, 0.60, 0.40), (0.46, 0.30, 0.24), (0.34, 0.42, 0.52), (0.66, 0.34, 0.20), (0.56, 0.52, 0.46)]
    tm = hp("tunic%d" % (i % len(cols)), cloth_stops(cols[i % len(cols)]), (6, 6, 2), 0.35, 0.0, 0.05)
    mir = -1 if i % 2 else 1
    o = snapshot(act, fr, [_vil["skin"], tm], p, yaw, ("Body",), (0.84 * k * mir, 0.92 * k, k), "v")[0]
    me = o.data
    for pl, t_ in zip(me.polygons, tunic):
        pl.material_index = 1 if t_ else 0
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f, d_ in zip(list(bm.faces), drop) if d_], context="FACES")
    bm.to_mesh(me)
    bm.free()
    if straw_hat:
        hb = bpy.data.objects["GladiatorRig"].pose.bones["head"]
        top = o.matrix_world @ (hb.matrix @ Vector((0, 0.27, 0)))
        up = (o.matrix_world.to_3x3() @ (hb.matrix.to_3x3() @ Vector((0, 1, 0)))).normalized()
        q = up.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bm = bmesh.new()
        n = 14
        rows = []
        for z, rr in ((-0.05, 0.30), (0.0, 0.15), (0.11, 0.115), (0.13, 0.0)):
            rows.append([bm.verts.new((rr * math.cos(j * 6.283 / n), rr * math.sin(j * 6.283 / n), z + 0.012 * math.sin(j * 2))) for j in range(n)] if rr else [bm.verts.new((0, 0, z))])
        for a_, b_ in zip(rows, rows[1:]):
            for j in range(n):
                bm.faces.new((a_[j], a_[(j + 1) % n], b_[0]) if len(b_) == 1 else (a_[j], a_[(j + 1) % n], b_[(j + 1) % n], b_[j]))
        obj("hat", bm, hp("straw", STRAW, (3, 16, 16), 0.55, 0.25), Matrix.Translation(top) @ q)
    return o


def crowd():
    spots = [(135, 10.4), (139.5, 10.5), (144.5, 10.35), (215, 10.4), (220, 10.5), (226, 10.35), (100.5, 10.5), (106, 10.4),
             (252.5, 10.45), (259, 10.5), (156, 10.1), (203.5, 10.2), (118, 10.3), (242, 10.2), (70, 9.9), (-69, 10.0), (147.5, 11.5), (212, 11.6), (90, 9.9)]
    poses = [("victory", 20), ("victory", 8), ("idle", 0), ("victory", 34), ("hit", 3), ("victory", 14)]
    for i, (a, r) in enumerate(spots):
        act, fr = poses[(i * 5 + i // 3) % len(poses)]
        p = polar(r, a)
        villager(i, act, fr, p, math.degrees(math.atan2(-p.x, p.y)) + random.uniform(-14, 14), random.uniform(0.84, 0.97), i % 3 != 1)


# ================= 三組圖 =================
def shot_close():
    fresh()
    sc = bpy.context.scene
    red = team_material("red", TEAM["red"])
    setup(1200, 1500, 24 if DRAFT else 128, bg=(0.235, 0.205, 0.19), amb=0.62, sun=2.9)
    c = camera()
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=0.82, depth=0.10, location=(0, 0, -0.05))
    bpy.context.object.data.materials.append(hp("dust2", [(0, (120, 76, 48)), (0.4, (190, 140, 86)), (0.7, (226, 180, 112)), (1, (250, 220, 160))], (5, 5, 5), 0.25))
    for nm, yaw in (("正面", 18), ("側面", 108), ("背面", 198)):
        g = snapshot("idle", 0, red, (0, 0, 0), yaw)
        look(c, (0, -9, 3.0), (0.06, 0, 1.10), fov=15.6)
        render(OUTDIR + "/a_角色特寫_%s.png" % nm)
        for o in g:
            bpy.data.objects.remove(o)


def shot_battle():
    fresh()
    T = {k: team_material(k, v_) for k, v_ in TEAM.items()}
    setup(2532, 1170, 32 if DRAFT else 192, amb=0.60, sun=3.0)
    arena()
    crowd()
    nohelm = ("Body", "Pauldron_L", "Pauldron_R", "Sword")
    # 紅隊（玩家）跳劈砸向藍隊
    lp = Vector((-0.1, 0.55, 1.45))
    snapshot("leap_slam", 0.95, T["red"], lp, 44, name="red")
    snapshot("hit", 5, T["blue"], (1.75, -2.0, 0), -150, name="blue")
    snapshot("attack_1", 7.3, T["green"], (-4.9, -1.7, 0), 62, name="green")
    snapshot("run", 5, T["purple"], (4.6, 2.6, 0), -38, name="purple", parts=nohelm)
    ring((lp.x, lp.y, 0.02), 0.62, 0.07, (1.0, 0.95, 0.75), 0.85)
    ring((1.35, -1.6, 0.022), 1.45, 0.09, (1.0, 0.86, 0.40), 0.9)
    trail("leap_slam", 0.0, 0.95, lp, 44, (1.0, 0.92, 0.66), 0.9, drift=(0.10, -0.14, 0.05), y0=0.60)
    trail("attack_1", 4.6, 7.3, (-4.9, -1.7, 0), 62, (1.0, 0.97, 0.88), 0.80)
    dust((-1.7, 2.5, 0), 7, 0.50, 0.34)
    dust((5.1, 3.35, 0), 5, 0.28, 0.24)
    dust((-5.2, -1.3, 0), 5, 0.30, 0.20)
    c = camera()
    game_cam(c, (0, 0.35, 0))
    render(OUTDIR + "/b_遊戲畫面_鄉下沙坑.png")
    if not DRAFT:
        bpy.ops.wm.save_as_mainfile(filepath=WORK + "/battle.blend")


def shot_seq():
    for nm, title, items in (
            ("普攻", "attack", [("attack_1", 0, 0), ("attack_1", 3, 0), ("attack_1", 5, 0), ("attack_1", 7, 0), ("attack_1", 10, 0),
                              ("attack_2", 3, 0), ("attack_2", 5, 0), ("attack_2", 7, 0), ("attack_2", 9, 0),
                              ("attack_3", 5, 0), ("attack_3", 7, 0), ("attack_3", 8, 0), ("attack_3", 10, 0), ("attack_3", 17, 0)]),
            ("跳劈", "leap", [("leap_start", 0, 0), ("leap_start", 3, 0), ("leap_start", 6, 0.15), ("leap_air", 0, 0.7), ("leap_air", 6, 1.0),
                            ("leap_slam", 1, 0.6), ("leap_slam", 3, 0), ("leap_slam", 10, 0), ("leap_slam", 14, 0), ("leap_slam", 18, 0)])):
        fresh()
        red = team_material("red", TEAM["red"])
        W_ = 460
        setup(W_, 560, 12 if DRAFT else 64, amb=0.62, sun=2.9)
        bpy.ops.mesh.primitive_plane_add(size=60)
        pl = bpy.context.object
        pl.data.materials.append(hp("sandflat", [(0, (170, 120, 70)), (0.4, (214, 164, 98)), (0.7, (228, 182, 114)), (1, (246, 212, 148))], (1.2, 3, 1), 0.16, 0, 0))
        c = camera()
        for i, (act, fr, up) in enumerate(items):
            g = snapshot(act, fr, red, (0, 0, up), 40)
            game_cam(c, (0.05, 0.1, 1.0 if title == "attack" else 1.25), 5.3)
            render(WORK + "/q_%s_%d.png" % (title, i))
            for o in g:
                bpy.data.objects.remove(o)
        print("SEQ", nm, len(items))


if "close" in ARGS:
    shot_close()
if "battle" in ARGS:
    shot_battle()
if "seq" in ARGS:
    shot_seq()
print("SHOTS DONE")
