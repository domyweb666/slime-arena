"""搭羅馬大競技場第二版（橢圓）、烘光影。用法：blender --background --python rome_build.py   輸出 WORK/arena_rome.npz
跟第一版一樣：座標是 Blender 的（鏡頭在 -Y），靠鏡頭那側矮、遠側高。不一樣：橢圓、牆高一號、場內有立體的東西（柱、像）。"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rome_shape as E
import s2
s2.SUN = np_sun = __import__("numpy").array((.50, -.46, -.73))       # 太陽比第一版低：柱子和人像的影子拉得長
s2.SUN /= (np_sun ** 2).sum() ** .5
import rome_tilemap                                                  # 順便把 tools/art/arena 加進路徑
import arena_common as ac
import mesh_kit as mk
_frame = mk.frame                                                    # 真的角度，場內的東西用
ac.polar = mk.polar = E.polar
mk.frame = lambda pos, deg, tilt=0.0: _frame(pos, E.yaw(deg), tilt)  # 圓周角，牆上的東西用
from a2_parts import *
import a2_parts as parts
import bpy

s = B.Arena(28)
s.R = E.R
parts.use(s)
k, R, r = s.k, s.R, mk.rng
W1 = (1, 1, 1)
at = lambda d, a, z=0.0: E.polar(R + d, a, z)


def pillar(node, p, h, rad, n=8, yaw=0.0, cap="marble", broken=False):
    """白石圓柱。broken＝斷掉的，上面歪斜露出石心"""
    p = np.asarray(p, float)
    block(k, node, _frame(p, yaw), (rad * 3.0, rad * 3.0, rad * .7), "marble", "marble", cham=.05)
    z0 = rad * .7
    tube(k, node, [p + V(0, 0, z0), p + V(0, 0, z0 + rad * .35)], [rad * 1.32, rad * 1.18], n, "marble", (1, .97, .92))
    z0 += rad * .35
    if broken:
        x = np.array([np.cos(2 * np.pi * j / n) for j in range(n)])
        y = np.array([np.sin(2 * np.pi * j / n) for j in range(n)])
        top = h + rad * .75 * x * r.choice((-1, 1)) + r.uniform(-.16, .16, n)
        lo = [p + V(x[j] * rad * 1.05, y[j] * rad * 1.05, z0) for j in range(n)]
        hi = [p + V(x[j] * rad * .94, y[j] * rad * .94, top[j]) for j in range(n)]
        c = p + V(0, 0, top.mean() + .06)
        for j in range(n):
            q = (j + 1) % n
            nn = [V(x[i], y[i], 0) for i in (j, q, q, j)]
            k.poly(node, [lo[j], lo[q], hi[q], hi[j]], [(j / n, 1), ((j + 1) / n, 1), ((j + 1) / n, 0), (j / n, 0)], "column", W1, nn)
            k.poly(node, [hi[j], hi[q], c], [(x[j] * .4 + .5, y[j] * .4 + .5), (x[q] * .4 + .5, y[q] * .4 + .5), (.5, .5)], "rub1", (1, .95, .86), face=V(0, 0, 1))
        return
    tube(k, node, [p + V(0, 0, z0), p + V(0, 0, h * .45), p + V(0, 0, h - rad * 1.5)], [rad * 1.05, rad, rad * .86], n, "column")
    tube(k, node, [p + V(0, 0, h - rad * 1.55), p + V(0, 0, h - rad * 1.1), p + V(0, 0, h - rad * .4)], [rad * .95, rad * 1.05, rad * 1.5], n, cap, [W(.8, .74, .68), W(1, .97, .9), W1])
    block(k, node, _frame(p + V(0, 0, h - rad * .42), yaw), (rad * 3.1, rad * 3.1, rad * .44), "marble", "marble")


def drum(p, rad, L, yaw, node="Pit"):
    """倒在地上的一截柱身，兩頭都看得到石心"""
    a = np.radians(yaw)
    d = V(np.cos(a), np.sin(a), 0)
    q = np.asarray(p, float) + V(0, 0, rad * .86)
    tube(k, node, [q - d * L / 2, q + d * L / 2], [rad, rad * .96], 9, "column", cap="rub2")
    k.poly(node, [q - d * L / 2 + (V(-d[1], d[0], 0) * np.cos(t) + V(0, 0, 1) * np.sin(t)) * rad for t in np.linspace(0, 2 * np.pi, 10)[:-1]],
           [(.5 + .48 * np.cos(t), .5 + .48 * np.sin(t)) for t in np.linspace(0, 2 * np.pi, 10)[:-1]], "rub3", W1, face=-d)


def course(node, p, yaw, size, n, tile, top="mslab", tint=W1):
    """一排石塊拼成的橫條（臺基、橫梁）：每塊長短高低差一點，頂面才不是一大片白"""
    M, o = _frame(p, yaw)
    sx, sy, sz = size
    c = np.linspace(-sx / 2, sx / 2, n + 1) + np.r_[0, r.uniform(-.12, .12, n - 1) * sx / n, 0]
    for a, b in zip(c, c[1:]):
        block(k, node, (M, o + M @ V((a + b) / 2, r.uniform(-.02, .02), 0)), (b - a - .02, sy * r.uniform(.96, 1.02), sz * r.uniform(.94, 1.06)), tile, top, np.array(tint) * r.uniform(.84, 1.0), .01, min(.04, sz * .2))


def rubble(p, n, spread, size, node="Pit"):
    for _ in range(n):
        a, q, z = r.uniform(0, 6.28), spread * np.sqrt(r.random()), size * r.uniform(.45, 1.15)
        F = _frame(np.asarray(p, float) + V(np.cos(a) * q, np.sin(a) * q, -z * .12), r.uniform(0, 360), r.uniform(-.25, .25))
        block(k, node, F, (z * r.uniform(.9, 1.5), z, z * r.uniform(.55, .9)), "rub%d" % r.integers(4), None, W(1, .97, .9) * r.uniform(.86, 1), .10, z * .16)


# ================= 大劍客的石像：拿遊戲裡的角色擺姿勢、減面 =================
def hero_mesh(action, frame_at, faces):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(s2.REPO, "assets/gladiator/gladiator.glb"))
    rig = bpy.data.objects["GladiatorRig"]
    act = bpy.data.actions[action]
    rig.animation_data_create()
    for t in list(rig.animation_data.nla_tracks):
        rig.animation_data.nla_tracks.remove(t)
    rig.animation_data.action = act
    if hasattr(rig.animation_data, "action_slot") and act.slots:
        rig.animation_data.action_slot = act.slots[0]
    f0, f1 = act.frame_range
    bpy.context.scene.frame_set(int(f0 + (f1 - f0) * frame_at))
    dg = bpy.context.evaluated_depsgraph_get()
    vs, fs, lum = [], [], []
    img = bpy.data.images.load(os.path.join(s2.REPO, "assets/gladiator/gladiator_base.png"))
    px = np.array(img.pixels[:], np.float32).reshape(img.size[1], img.size[0], -1)[..., :3].mean(-1)
    for n in ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Sword"):
        o = bpy.data.objects[n].evaluated_get(dg)
        m = o.to_mesh()
        b = len(vs)
        vs += [tuple(o.matrix_world @ v.co) for v in m.vertices]
        lv = np.zeros(len(m.vertices))
        for lp, uvd in zip(m.loops, m.uv_layers.active.data):
            x, y = int(uvd.uv[0] % 1 * img.size[0]), int(uvd.uv[1] % 1 * img.size[1])
            lv[lp.vertex_index] = px[max(y - 3, 0):y + 4, max(x - 3, 0):x + 4].mean()
        lum += list(lv)
        fs += [tuple(b + i for i in p.vertices) for p in m.polygons]
    me = bpy.data.meshes.new("st")
    me.from_pydata(vs, [], fs)
    ob = bpy.data.objects.new("st", me)
    bpy.context.collection.objects.link(ob)
    w = ob.modifiers.new("w", "WELD")
    w.merge_threshold = .004
    d = ob.modifiers.new("d", "DECIMATE")
    d.ratio = min(1, faces / sum(len(f) - 2 for f in fs))
    m = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    P = np.array([v.co[:] for v in m.vertices])
    Nn = np.array([v.normal[:] for v in m.vertices])
    F = [tuple(p.vertices) for p in m.polygons]
    P[:, 2] -= P[:, 2].min()
    print("ARENA statue", action, len(F), P.min(0).round(2), P.max(0).round(2))
    from mathutils.kdtree import KDTree
    tr = KDTree(len(vs))
    for i, v in enumerate(vs):
        tr.insert(v, i)
    tr.balance()
    Lm = np.array([np.mean([lum[i] for _, i, _ in tr.find_n(v.co, 3)]) for v in m.vertices])
    lo, hi = np.percentile(Lm, (8, 92))
    return P, Nn, F, np.clip((Lm - lo) / (hi - lo), 0, 1)


def hero(node, mesh, p, z, yaw, tile="marble", tint=(1, .98, .93)):
    P, Nn, F, Lm = mesh
    M, o = _frame(p, yaw)
    M = np.stack([M[:, 0], M[:, 1], M[:, 2]], 1)
    Nn = np.where(np.linalg.norm(Nn, axis=1)[:, None] < .5, V(0, 0, 1), Nn)
    Q_, N_ = o + (P * z) @ M.T, Nn @ M.T
    for f in F:
        i = list(f)
        uv = [((P[j, 0] + P[j, 1] * .6) * .35 + .5, 1 - P[j, 2] / 2.6) for j in i]
        k.poly(node, Q_[i], uv, tile, np.clip(W(*tint) * (.66 + .40 * Lm[i][:, None]), 0, 1), N_[i])


def masonry(node, F, size, top="mslab", tint=W1, unit=1.3):
    """砌石的方柱：一層一層疊，石塊的比例才不會被拉長"""
    M, o = F
    sx, sy, sz = size
    n = max(int(round(sz / (unit / 2))), 1)
    c = [V(-sx / 2, -sy / 2, 0), V(sx / 2, -sy / 2, 0), V(sx / 2, sy / 2, 0), V(-sx / 2, sy / 2, 0)]
    for i in range(4):
        a, b = c[i], c[(i + 1) % 4]
        m = max(int(round(np.linalg.norm(b - a) / unit)), 1)
        w = min(np.linalg.norm(b - a) / m / unit, 1)
        for j in range(n):
            for x in range(m):
                p, q_ = a + (b - a) * x / m, a + (b - a) * (x + 1) / m
                u = (.31 * j + .17 * i + .43 * x) % 1 * (1 - w)
                z0, z1 = V(0, 0, sz * j / n), V(0, 0, sz * (j + 1) / n)
                k.poly(node, [o + M @ (p + z0), o + M @ (q_ + z0), o + M @ (q_ + z1), o + M @ (p + z1)], [(u, 1), (u + w, 1), (u + w, 0), (u, 0)], "marblewall", tint, face=M @ np.cross(b - a, V(0, 0, 1)))
    k.poly(node, [o + M @ (p + V(0, 0, sz)) for p in c], Q, top, tint, face=V(0, 0, 1))


def pier(a, h, w, d, top="mslab"):
    F = lambda z: _frame(at(d / 2, a, z), E.yaw(a))
    masonry("Wall", F(0), (w, d, h))
    block(k, "Wall", F(0), (w + .14, d + .10, .24), "marble", "marble", cham=.05)
    block(k, "Wall", F(h - .30), (w + .06, d + .04, .10), "gold", "gold")
    block(k, "Wall", F(h), (w + .18, d + .12, .16), "marble", top, cham=.04)
    return at(d / 2, a, h + .16)


def plinth(node, p, w, h, yaw=0.0):
    """石像底座：兩階、刻字的一面朝鏡頭、金邊"""
    p = np.asarray(p, float)
    block(k, node, _frame(p, yaw), (w * 1.45, w * 1.45, .20), "mslab", "mslab", cham=.03)
    block(k, node, _frame(p + V(0, 0, .20), yaw), (w * 1.18, w * 1.18, .16), "marble", "mslab", cham=.03)
    masonry(node, _frame(p + V(0, 0, .36), yaw), (w, w, h - .58))
    block(k, node, _frame(p + V(0, 0, h - .30), yaw), (w * 1.03, w * 1.03, .10), "gold", "gold")
    block(k, node, _frame(p + V(0, 0, h - .22), yaw), (w * 1.22, w * 1.22, .22), "marble", "mslab", cham=.05)
    disc(node, p + V(0, -w / 2 - .02, h * .52), w * .30, V(0, -1, .05), bulge=.05, n=12)


# ================= 牆與看台 =================
KINDS = ["noble", "stout", "woman", "woman", "elder", "youth", "farmer", "noble"]
FLAT = lambda c: np.clip(W(*c), 0, 1)


def seats(d0, dep, z0, rise, n, a0, a1, step, fills, lods, stand, skip):
    """一排一排的人。間隔照實際弧長算，尖的那兩端才不會特別稀"""
    for i in range(n):
        d, z, a = d0 + dep * i + dep - .06, z0 + rise * i, a0 + 1.0
        while a < a1 - 1.0:
            per = np.linalg.norm(at(d, a + .5) - at(d, a - .5))
            a += step[i] * r.uniform(.82, 1.18) / per
            if r.random() > fills[i] or any(abs((a - q + 180) % 360 - 180) < w for q, w in skip):
                continue
            b, pose, c1, c2, hat = s.pick(i, KINDS, ROMAN)
            up = r.random() < stand[i]
            pose = "cheer" if up and pose in ("rest", "clap") else pose
            person(k, s.chunk(a), at(d - (.28 if up else 0) + r.uniform(-.05, .05), a, z if up else z - .04), a, b, pose, not up, lods[i], c1, c2, None if hat == "straw" else hat, r.uniform(-.3, .3))


def stand(a0, a1, h, z0, rise, n, dep, D0, back, segs, aisles=()):
    """牆後面的階梯座位。回傳最外緣與頂端高度"""
    P = [(R + D0 - .35, h, R + D0 - .34, z0, "marblewall", 4, (.7, .66, .68)), (R + D0 - .34, z0, R + D0 + dep, z0, "mslab", 1, (.90, .86, .83))]
    for i in range(1, n):
        q = R + D0 + dep * i
        P += [(q, z0 + rise * (i - 1), q, z0 + rise * i, "coping", 2, (.92, .88, .86)), (q, z0 + rise * i, q + dep, z0 + rise * i, "mslab", 1, (1, .97, .94))]
    e, ze = D0 + dep * n, z0 + rise * (n - 1)
    P += [(R + e, ze, R + e, ze + back, "marblewall", 4, W1)]
    sweep(k, "Stands", a0, a1, segs, P, caps=False)
    for a in aisles:
        s.stairs(a, [(R + D0 + dep * i, z0 + rise * i) for i in range(n)], "mslab", .95)
    return e, ze + back


BOX = 11.2                                                           # 皇帝包廂佔的角度（左右各）
GATES = (140, 220)
FAR = (82, 278)
H, Z0, RISE, DEP, D0 = 2.42, 1.86, .50, .92, .95
aisles = [100, 120, 155, 205, 240, 260]
# 牆面：底座凸一階、大拱門一座接一座、簷口、欄杆
for a0, a1 in ((FAR[0], 180 - BOX), (180 + BOX, FAR[1])):
    n = int(round((a1 - a0) / 2.6))
    sweep(k, "Wall", a0, a1, n, [
        (R + .30, 0, R + .30, 2.02, "marblewall", 4, (.98, .94, .90)),
        (R + .30, 2.02, R + .10, 2.05, "marble", 2, (.6, .56, .56)), (R + .10, 2.05, R + .10, 2.24, "cornice", 3, W1),
        (R + .10, 2.24, R + .04, 2.24, "marble", 2, (.8, .76, .74)), (R + .04, 2.24, R + .04, H, "frieze", 2, W1),
        (R + .04, H, R + .60, H, "coping", 2, W1)], caps=False)
for sg in (1, -1):
    for i, a in enumerate((90, 100, 110, 120, 130, 150, 160)):
        a = 180 - sg * (180 - a)
        s.R = R + .30                                                # panel 貼在退後的牆面上
        s.panel("Wall", a, 2.02, 0, 2.02, "bigarch", .012, 4)
        s.R = R
    for i, a in enumerate((85, 95, 105, 115, 125, 155, 165.5)):
        a = 180 - sg * (180 - a)
        p = at(.20, a)
        pillar("Wall", p, 2.06, .155, 7, E.yaw(a), "gold")
        if i % 2 == 1:
            s.flag(at(.02, a), 2.36, .74, 1.62, "flag3", E.yaw(a) - 180, pole=False, tatter=0, wall=True)
        elif i:
            disc("Wall", at(-.03, a, 1.46), .30, -E.polar(1, a) + V(0, 0, .1), bulge=.10, n=10)
e, top = 0, 0
for a0, a1 in ((FAR[0], 180 - BOX), (180 + BOX, FAR[1])):
    segs = int(round((a1 - a0) / 3))
    e, top = stand(a0, a1, H, Z0, RISE, 4, DEP, D0, .5, segs, [a for a in aisles if a0 < a < a1])
    seats(D0, DEP, Z0, RISE, 4, a0, a1, (.84, .84, .86, .90), (.98, .97, .95, .92), (2, 3, 4, 4), (.35, .3, .3, .5), [(a, 1.9) for a in aisles] + [(g, 7.6) for g in GATES])
# 最上層：一圈高拱廊（黑的拱洞、柱、金簷、紅瓦）
for a0, a1 in ((FAR[0], FAR[1]),):
    segs = int(round((a1 - a0) / 4))
    if a0 < 180 < a1:                                                # 包廂後面也接起來
        sweep(k, "Stands", 180 - BOX, 180 + BOX, 8, [(R + 3.0, 0, R + 3.0, top, "marblewall", 3, (.9, .86, .84)), (R + 3.0, top, R + e, top, "mslab", 1, (.9, .86, .84))], caps=False)
    sweep(k, "Stands", a0, a1, segs, [
        (R + e, top, R + e, top + 2.5, "gallery", 1, (1, .95, .88)), (R + e - .12, top + 2.5, R + e - .12, top + 2.78, "cornice", 2, W1),
        (R + e - .12, top + 2.78, R + e - .16, top + 3.05, "frieze", 2, W1), (R + e - .30, top + 3.04, R + e + 1.3, top + 3.55, "roof", 2, W1),
        (R + e + 1.3, top + 3.55, R + e + 1.32, 0, "marblewall", 3, (.85, .82, .82))], caps=False)
    for a in np.arange(a0, a1 + .1, 8.0):
        pillar("Stands", at(e - .06, a, top), 2.52, .20, 6, E.yaw(a), "gold")

# 高看台兩端：側牆封起來，拱廊收在一座方塔上
for a, sg in ((FAR[0], -1), (FAR[1], 1)):
    for i in range(5):                                               # 一階一階往外升高
        d0, d1 = ((.30, D0) if i == 0 else (D0 + DEP * (i - 1), D0 + DEP * i))
        F = _frame(at((d0 + d1) / 2, a), E.yaw(a))
        zt = H if i == 0 else Z0 + RISE * (i - 1) + .62
        masonry("Wall", F, (.30, d1 - d0, zt), "coping")
    F = lambda z: _frame(at(e + .45, a, z), E.yaw(a))
    masonry("Wall", F(0), (2.0, 2.2, top + 3.9))
    block(k, "Wall", F(top + 3.5), (2.2, 2.4, .26), "cornice", "mslab")
    block(k, "Wall", F(top + 3.9), (2.3, 2.5, .22), "gold", "mslab")
    bowl(at(e + .45, a, top + 4.3), 1.5, "Props", "gold")
    s.flag(at(e + .45, a) + V(0, -1.12, 0), top + 3.2, 1.2, 3.2, "flag3", 0, pole=False, tatter=0, wall=True)

# 兩側高低交界：方墩加大火盆
for a, h in ((FAR[0], 2.75), (FAR[1], 2.75)):
    p = pier(a, h, 1.25, 1.2)
    bowl(p + V(0, 0, .20), 1.45, "Props", "gold")
for sg in (1, -1):                                                   # 側面那一段矮一點
    a0, a1 = sorted((180 - sg * 122, 180 - sg * (180 - FAR[0])))
    segs = int(round((a1 - a0) / 3))
    sweep(k, "Wall", a0, a1, segs, [(R + .06, 0, R + .06, 1.05, "relief", 3, W1), (R + .06, 1.05, R + .02, 1.25, "frieze", 2, W1), (R + .02, 1.25, R + .60, 1.25, "coping", 2, W1)], caps=False)
    e2, _ = stand(a0, a1, 1.25, .78, .40, 3, .90, .75, .45, segs)
    sweep(k, "Stands", a0, a1, segs, [(R + e2, 2.02, R + e2 + .5, 2.02, "coping", 3, W1), (R + e2 + .5, 2.02, R + e2 + .52, 0, "marblewall", 3, (.85, .82, .84))], caps=False)
    seats(.75, .90, .78, .40, 3, a0, a1, (.86, .88, .9), (.95, .93, .9), (2, 3, 3), (.3, .3, .4), [])
    p = pier(180 - sg * 122, 1.45, 1.0, 1.0)
    bowl(p + V(0, 0, .18), 1.2, "Props", "gold")
# 靠鏡頭：矮牆、兩排人（背對鏡頭）
sweep(k, "Wall", -58, 58, 40, [(R + .04, 0, R + .04, .46, "relief", 3, W1), (R + .04, .46, R + .02, .60, "frieze", 2, W1), (R + .02, .60, R + .60, .60, "coping", 2, W1)], caps=False)
e3, _ = stand(-58, 58, .60, .20, .26, 3, .88, .72, .5, 40, (-36, -12, 12, 36))
sweep(k, "Stands", -58, 58, 40, [(R + e3, 1.22, R + e3 + .5, 1.22, "coping", 3, W1), (R + e3 + .5, 1.22, R + e3 + .52, 0, "marblewall", 3, (.85, .82, .84))], caps=False)
seats(.72, .88, .20, .26, 3, -58, 58, (.92, .94, .96), (.86, .86, .82), (3, 4, 4), (.10, .10, .2), [(a, 2.0) for a in (-36, -12, 12, 36)])
for a in (-24, 24):
    bowl(pier(a, .80, .72, .62) + V(0, 0, .15), .95, "Props", "gold")

# ================= 兩座凱旋門：左上、右上 =================
stA = hero_mesh("victory", .55, 1900)
stB = hero_mesh("idle", .3, 1900)
stC = (lambda m: m)(hero_mesh("victory", .55, 520))
for a in GATES:
    Y = E.yaw(a)
    M, o = _frame(at(0, a), Y)
    q = lambda x, d, z: o + M @ V(x, d, z)
    n_ = -E.polar(1, a)
    face = lambda x0, x1, z0, z1, d, tile, t=W1, node="Wall": k.poly(node, [q(x0, d, z0), q(x1, d, z0), q(x1, d, z1), q(x0, d, z1)], [(0, 1), (1, 1), (1, 0), (0, 0)], tile, t, face=n_)
    masonry("Wall", (M, q(0, .95, 0)), (4.3, 1.8, 3.30))
    face(-1.28, 1.28, 0, 2.56, .035, "bigarch")
    face(-1.95, 1.95, 2.62, 3.10, .030, "inscr")
    for x in (-1.72, 1.72):
        pillar("Wall", q(x, -.02, 0), 2.62, .21, 9, Y, "gold")
    block(k, "Wall", (M, q(0, .85, 3.28)), (4.75, 2.2, .24), "cornice", "mslab")
    block(k, "Wall", (M, q(0, .95, 3.52)), (3.6, 1.4, .55), "relief", "mslab", cham=.05)
    for x in (-1.95, 1.95):
        bowl(q(x, .5, 3.70), 1.05, "Props", "gold")
    hero("Wall", stC, q(0, .95, 4.07), 1.0, Y - 180)
    for x in (-2.62, 2.62):
        s.flag(q(x, -.04, 0), 3.05, .86, 2.3, "flag3", Y - 180, pole=False, tatter=0, wall=True)

# ================= 皇帝包廂 =================
q = lambda x, y, z: V(0, E.B, 0) + V(x, y, z)
fl = 1.62
block(k, "ImperialBox", _frame(q(0, 1.75, 0), 180), (6.0, 3.3, fl + .02), "marblewall", "mosaic")
pf = lambda x0, x1, z0, z1, d, tile: k.poly("ImperialBox", [q(x0, d, z0), q(x1, d, z0), q(x1, d, z1), q(x0, d, z1)], Q, tile, W1, face=V(0, -1, 0))
for x in (-1.9, 0, 1.9):
    pf(x - .72, x + .72, 0, 1.44, .08, "bigarch" if x else "door")
for x in (-2.85, -.95, .95, 2.85):
    pillar("ImperialBox", q(x, .06, 0), 1.46, .14, 7, 0, "gold")
pf(-3.0, 0, 1.42, 1.72, .02, "frieze")
pf(0, 3.0, 1.42, 1.72, .02, "frieze")
k.poly("ImperialBox", [q(-.8, .62, fl + .03), q(.8, .62, fl + .03), q(.8, 3.2, fl + .03), q(-.8, 3.2, fl + .03)], Q, "carpet")
for x in np.arange(-2.7, 2.8, .54):
    p = q(x, .28, fl)
    tube(k, "ImperialBox", [p, p + V(0, 0, .18), p + V(0, 0, .40)], [.06, .12, .06], 5, "marble")
block(k, "ImperialBox", _frame(q(0, .28, fl + .40), 180), (5.8, .32, .12), "gold", "gold")
for x in (-2.6, 2.6):
    for y in (.95, 3.0):
        pillar("ImperialBox", q(x, y, fl), 2.45, .20, 8, 0, "gold")
X = np.linspace(-3.1, 3.1, 9)
zf = lambda x, t: fl + 2.50 + .52 * t - .10 * np.sin(np.pi * t) + .22 * np.cos(x / 3.1 * np.pi / 2)
for i in range(8):
    odd = i % 2 == 0
    for j in range(2):
        c = [(X[i], j / 2), (X[i + 1], j / 2), (X[i + 1], (j + 1) / 2), (X[i], (j + 1) / 2)]
        k.poly("Awning", [q(x, 1.10 + 2.3 * t, zf(x, t)) for x, t in c], [((x - X[i]) / (X[1] - X[0]), 1 - t) for x, t in c], "canvas", (.90, .12, .16) if odd else (1.0, .74, .26), face=V(0, 0, 1))
    a, b = q(X[i], 1.10, zf(X[i], 0)), q(X[i + 1], 1.10, zf(X[i + 1], 0))
    k.poly("Awning", [a - V(0, 0, .22), (a + b) / 2 - V(0, 0, .46), b - V(0, 0, .22), b, a], [(0, .5), (.5, 1), (1, .5), (1, 0), (0, 0)], "canvas", (1.0, .74, .26) if odd else (.90, .12, .16), face=V(0, -1, 0))
disc("ImperialBox", q(0, 1.02, fl + 2.95), .50, V(0, -1, .4), n=14)
block(k, "ImperialBox", _frame(q(0, 1.20, fl), 180), (1.0, .7, .42), "gold", "carpet")
block(k, "ImperialBox", _frame(q(0, 1.58, fl), 180), (1.15, .18, 1.55), "gold", "gold", cham=.08)
person(k, "ImperialBox", q(0, 1.20, fl), 180, "noble", "point", True, 0, (1.0, .95, .86), (.74, .12, .18), "laurel", 0, headtile=7, scale=1.12)
for x, b, po, c in ((-1.35, "woman", "clap", (.98, .80, .56)), (1.35, "stout", "clap", (.96, .90, .78)), (-1.95, "noble", "rest", (.60, .72, .88)), (2.0, "elder", "rest", (.86, .74, .62))):
    person(k, "ImperialBox", q(x, .85, fl), 180, b, po, False, 0, c, (.80, .24, .22), "laurel" if b != "woman" else None, 0)
for x in (-3.55, 3.55):
    p = q(x, .55, 0)
    masonry("ImperialBox", _frame(p, 0), (.95, .95, 2.5))
    bowl(p + V(0, 0, 2.66), 1.25, "Props", "gold")
    s.flag(q(x, .06, 0), 2.40, .78, 1.75, "flag3", 0, pole=False, tatter=0, wall=True)

# ================= 遮陽布 =================
for a0, a1 in ((88, 112), (116, 132), (148, 166), (194, 212), (228, 244), (248, 272)):
    n = int(round((a1 - a0) / 4))
    A = np.linspace(a0, a1, n + 1)
    r0, r1, zt = 2.7, e - .05, top + 2.45
    ff = lambda t, a, o_: at(r0 + (r1 - r0) * t + (.24 if o_ else 0) * (1 - t), a, zt - .55 * (1 - t) - .22 * np.sin(np.pi * t))
    for i in range(n):
        for j in range(3):
            c = [(j / 3, i), (j / 3, i + 1), ((j + 1) / 3, i + 1), ((j + 1) / 3, i)]
            k.poly("Awning", [ff(t, A[m], m % 2) for t, m in c], [(m - i, 1 - t) for t, m in c], "canvas", (.92, .16, .18) if i % 2 == 0 else (1.0, .94, .80), face=V(0, 0, 1))
        a, b = ff(0, A[i], i % 2), ff(0, A[i + 1], (i + 1) % 2)
        k.poly("Awning", [a, b, (a + b) / 2 - V(0, 0, .30)], [(0, 0), (1, 0), (.5, 1)], "canvas", (1.0, .76, .30), face=-E.polar(1, A[i]))
    for a in A[::3]:
        tube(k, "Awning", [at(r0 - .02, a, zt - .57), at(r1 + .2, a, zt + .1)], [.03, .03], 3, "gold", (.9, .8, .7))

# ================= 場內：左上斷掉的門、右上斷柱、左右石像、下面兩截矮柱 =================
P1, P2, P3, P4, P5, P6 = V(-6.7, 4.7, 0), V(6.7, 4.7, 0), V(-10.2, -.4, 0), V(10.2, -.4, 0), V(-6.9, -5.4, 0), V(6.9, -5.4, 0)
course("Pit", P1 + V(0, .38, 0), 6, (4.4, .76, .16), 4, "marble")
course("Pit", P1 - V(0, .38, 0), 6, (4.5, .76, .16), 5, "marble")
pillar("Pit", P1 + V(-1.45, .15, .16), 3.0, .36, 10, 6)
pillar("Pit", P1 + V(1.35, -.10, .16), 3.0, .36, 10, 6)
M, o = _frame(P1 + V(-.25, .05, 3.16), 5)
course("Pit", o, 5, (3.7, .95, .42), 4, "marblewall")
course("Pit", o + V(-.42, -.02, .42), 5, (2.5, .84, .40), 3, "relief")
block(k, "Pit", _frame(o + V(-1.05, .05, .82), 12), (.95, .74, .34), "rub1", None, W1, .08, .06)
for x0, x1, z0 in ((-1.7, -1.2, 3.9), (1.5, 1.1, 3.5)):                 # 藤蔓：石頭之間一點綠
    vine("Pit", [P1 + V(x0 + (x1 - x0) * t + .10 * np.sin(t * 9), -.50 - .06 * np.sin(t * 7), z0 * (1 - t) + .5 * t) for t in np.linspace(0, 1, 5)], .032, 24)
vine("Pit", [P1 + V(-1.6 + 2.2 * t, -.52, 3.62 + .10 * np.sin(t * 8)) for t in np.linspace(0, 1, 5)], .032, 20)
vine("Pit", [P2 + V(.44 * np.sin(t * 5 - 1), -.48 * np.cos(t * 5 - 1), .3 + 2.1 * t) for t in np.linspace(0, 1, 7)], .032, 24)
rubble(P1 + V(1.9, -.75, 0), 5, .55, .42)
course("Pit", P2 + V(0, .5, 0), -8, (2.0, 1.0, .16), 2, "marble")
course("Pit", P2 - V(0, .5, 0), -8, (2.1, 1.0, .16), 3, "marble")
pillar("Pit", P2 + V(0, 0, .16), 2.7, .46, 11, -8, broken=True)
drum(P2 + V(1.75, -.55, 0), .43, 1.35, 24)
drum(P2 + V(-1.55, .75, 0), .42, .85, -50)
rubble(P2 + V(.7, -1.1, 0), 5, .6, .40)
for p, m, yw in ((P3, stA, 14), (P4, stB, -14)):
    plinth("Pit", p, 1.25, 1.35, yw * .4)
    hero("Pit", m, p + V(0, 0, 1.35), 1.22, yw)
rubble(P3 + V(.9, -.9, 0), 3, .4, .30)
pillar("Pit", P5, 1.05, .42, 10, 12, broken=True)
drum(P5 + V(-1.3, .35, 0), .40, 1.1, 66)
rubble(P5 + V(.7, -.6, 0), 4, .5, .36)
pillar("Pit", P6, 1.30, .42, 10, -5, broken=True)
rubble(P6 + V(-.8, -.4, 0), 4, .5, .36)

# ================= 地門（平貼在地上）與散落的斷劍破盾 =================
for x, y, w in ((0, 7.35, 1.9), (0, -7.35, 1.9), (-13.6, 0, 1.9), (13.6, 0, 1.9)):
    g = np.linspace(-w / 2, w / 2, 3)
    for i in range(2):
        for j in range(2):
            k.poly("Pit", [V(x + g[i], y + g[j], .012), V(x + g[i + 1], y + g[j], .012), V(x + g[i + 1], y + g[j + 1], .012), V(x + g[i], y + g[j + 1], .012)],
                   [(i / 2, 1 - j / 2), ((i + 1) / 2, 1 - j / 2), ((i + 1) / 2, .5 - j / 2), (i / 2, .5 - j / 2)], "hatch", W1)


def sword(p, yaw, L, broken=True):
    a = np.radians(yaw)
    d, w = V(np.cos(a), np.sin(a), 0), V(-np.sin(a), np.cos(a), 0)
    p = np.asarray(p, float) + V(0, 0, .02)
    tip = [p + d * L + w * .09, p + d * (L + .16) - w * .03, p + d * L * .97 - w * .10] if broken else [p + d * L + w * .08, p + d * (L + .28), p + d * L - w * .08]
    k.poly("Pit", [p - w * .11, p + w * .11] + [t + V(0, 0, .05) for t in tip], [(0, 1), (0, 0), (.86, .1), (1, .5), (.86, .9)], "blade", W1, face=V(0, 0, 1))
    if broken != 2:
        beam(k, "Pit", p - w * .30 + V(0, 0, .03), p + w * .30 + V(0, 0, .03), .10, .09, "gold", (.9, .84, .76))
        beam(k, "Pit", p + V(0, 0, .03), p - d * .42 + V(0, 0, .02), .08, .07, "log", (.8, .6, .5))


def spear(p, yaw, L):
    a = np.radians(yaw)
    d = V(np.cos(a), np.sin(a), 0)
    p = np.asarray(p, float) + V(0, 0, .05)
    tube(k, "Pit", [p, p + d * L], [.035, .03], 4, "log", (.9, .8, .7))
    tube(k, "Pit", [p + d * L, p + d * (L + .10), p + d * (L + .42)], [.03, .08, 0], 4, "iron", flat=(1, .5))


for x, y, yw, L in ((-4.6, 1.9, 24, .9), (5.0, -2.6, 158, .8), (3.0, 6.0, -30, .9), (-9.2, -4.2, 70, .9), (11.6, 3.6, 205, .8), (-3.2, -6.6, 10, .7), (12.4, -4.0, 130, .9), (-12.2, 3.4, -40, .9)):
    sword((x, y, 0), yw, L)
for x, y, z, tx, ty, tl in ((-5.2, 1.3, .52, .30, -.15, "shield"), (5.2, 1.5, .46, -.15, -.35, "shield"), (8.6, -3.9, .52, .1, -.35, "shield"), (-13.2, -3.6, .5, .3, -.2, "shield")):
    f = V(tx, ty, 1) / np.linalg.norm((tx, ty, 1))                   # 斜插在沙裡，一邊埋住
    disc("Pit", V(x, y, z * np.hypot(tx, ty) * .55), z, f, tl, tint=(.78, .66, .52), bulge=.16, n=12)
    tube(k, "Pit", [V(x, y, z * np.hypot(tx, ty) * .55) + f * .06, V(x, y, z * np.hypot(tx, ty) * .55) + f * .24], [z * .26, z * .12], 8, "gold", (.9, .84, .74), cap="gold")
for x, y, yw in ((4.3, 4.0, 200), (-11.6, 4.6, -20), (8.4, 1.9, 60), (-4.4, -3.6, 140)):
    spear((x, y, 0), yw, 1.7)
for a in np.linspace(0, 360, 26)[:-1]:                               # 牆腳零星碎石
    if r.random() < .55:
        rubble(at(-.45, a + r.uniform(-5, 5)), 2, .3, .20)

# ================= 場外（只有靠牆往下看時露一點） =================
for a in (-52, -40, -28, 28, 40, 52):
    cypress(at(6.2, a), 1.0)
for a in (-46, -16, 0, 16, 46):
    bush(at(5.4, a), 1.1)
for a in (-34, -8, 8, 34):
    pillar("Props", at(5.0, a), 1.9, .24, 7)

# 旗子併成一個節點，少畫幾次；下緣的飄動數字（alpha）留著
piv = k.nodes["_pivot"]
for n in [n for n in k.nodes if n.startswith("Flag_")]:
    k.nodes.setdefault("Flags", []).extend(k.nodes.pop(n))
    piv.pop(n, None)
g = {n: k.tris(n) for n in k.nodes if n != "_pivot" and not n.startswith("Fire")}
out, piv = parts.bake(s)

# 不分牆或座位，同材質的照方位併塊：畫面外的不畫、畫面內的一塊一次
data = {}
AREA = ("Near", "Right", "FarR", "FarL", "Left")


def put(n, P, U, C, I, O=(0, 0, 0)):
    for t, x in zip("PUCIO", (P, U, C, I, np.array(O))):
        data[n + "|" + t] = x


pool = {}
for n, (P, U, C, I) in out.items():
    if n.startswith("Fire"):
        put(n, P, U, C, I, piv.get(n, (0, 0, 0)))
        continue
    if n == "Pit":
        put(n, P, U, C, I)
        continue
    c = P[I].mean(1)
    side = np.where((c[:, 1] < -5) & (np.abs(c[:, 0]) < 12.5), 0, np.where(c[:, 0] > 12.5, 1, np.where(c[:, 0] < -12.5, 4, np.where(c[:, 0] > 0, 2, 3))))
    kind = "Crowd" if n.startswith("Crowd") else "Awning" if n in ("Awning", "Flags") else "Stone"
    for i in range(5):
        if (side == i).any():
            pool.setdefault(("%s_%s" % (kind, AREA[i])) if kind != "Awning" else "Awning_" + ("L" if i in (3, 4) else "R"), []).append((P, U, C, I[side == i]))
for n, xs in pool.items():
    off = np.cumsum([0] + [len(x[0]) for x in xs])
    P, U, C = (np.concatenate([x[j] for x in xs]) for j in range(3))
    I = np.concatenate([x[3] + b for x, b in zip(xs, off)])
    use, inv = np.unique(I, return_inverse=True)
    put(n, P[use], U[use], C[use], inv.reshape(I.shape))
np.savez(s2.WORK + "/arena_rome.npz", **data)
print("ARENA rome tris", sum(g.values()), g)
