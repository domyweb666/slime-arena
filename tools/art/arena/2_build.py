"""第二步：搭場地、把光影算進頂點色。

用法：blender --background --python 2_build.py -- 16 20 24 28
輸出 WORK/arena_XX.npz（每個節點的角點、貼圖座標、烘好的顏色）
"""
import os
import sys
import time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from mathutils import Vector, noise as mnoise
from mathutils.bvhtree import BVHTree
import mesh_kit as mk
from mesh_kit import *

ARGS = [int(a) for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else [16, 20, 24, 28]

# 村民、市民的衣服：灰土色系，避開十種隊伍色的鮮豔
VILLAGE = [(.80, .64, .44), (.62, .64, .44), (.88, .77, .58), (.70, .48, .38), (.56, .64, .74), (.80, .52, .38), (.78, .74, .66)]
TOWN = VILLAGE + [(.94, .87, .74), (.74, .56, .60), (.86, .70, .42), (.58, .72, .64)]
ROMAN = [(1.0, .96, .87), (.96, .87, .72), (.92, .70, .52), (.82, .52, .44), (.66, .72, .78), (1.0, .91, .74), (.88, .76, .50), (.76, .60, .66), (.95, .80, .68)]
STRIPE = [(.74, .56, .40), (.84, .76, .62), (.60, .42, .34), (.56, .56, .50)]


class Arena:
    def __init__(s, d):
        s.d, s.R, s.k, s.fires, s.flags = d, d / 2, Kit(), [], 0
        mk.seed(d * 101)

    r = property(lambda s: mk.rng)

    # ---- 共用零件 ----
    def torch(s, p, h, pole=True, bowl=1.0, node="Props"):
        k = s.k
        p = np.asarray(p, float)
        if pole:
            tube(k, node, [p, p + V(0, 0, h)], [.065, .05], 5, "log", (.72, .64, .60))
        c = p + V(0, 0, h)
        tube(k, node, [c - V(0, 0, .10), c + V(0, 0, .02), c + V(0, 0, .13)], [.06 * bowl, .15 * bowl, .19 * bowl], 7, "iron", (.95, .9, .95), cap="iron")
        s.fire(c + V(0, 0, .06), bowl)

    def fire(s, c, size=1.0):
        s.fires.append(c + V(0, 0, .3 * size))
        n = "Fire_%02d" % len(s.fires)
        for x, y, r, h, m, v0 in ((0, 0, .15, .62, 5, 0), (.075, -.06, .085, .38, 4, .22), (-.085, -.045, .08, .30, 4, .30)):
            r, h, b = r * size, h * size, c + V(x, y, 0) * size
            w = .16 * r if x == 0 else x * .6
            tube(s.k, n, [b, b + V(0, 0, h * .26), b + V(w, 0, h * .62), b + V(-w * .6, 0, h)], [r * .7, r, r * .52, 0], m, "flame", (1, 1, 1),
                 alpha=[0, .2, .6, 1], vr=[1, .84, .5, v0], phase=.3)
        s.k.nodes.setdefault("_pivot", {})[n] = c

    def flag(s, base, h, w, ln, tile, yaw, pole=True, tatter=.25, belly=.16, wall=False):
        """旗面掛在橫桿上；yaw 0＝面向鏡頭。alpha 上緣 0、下緣 1"""
        k, r = s.k, s.r
        s.flags += 1
        node = "Flag_%02d" % s.flags
        base = np.asarray(base, float)
        a = np.radians(yaw)
        ax, fw = V(np.cos(a), np.sin(a), 0), V(np.sin(a), -np.cos(a), 0)
        top = base + V(0, 0, h)
        if pole:
            tube(k, "Props", [base, base + V(0, 0, h + .22), base + V(0, 0, h + .38)], [.055, .042, 0], 5, "log", (.70, .62, .58))
        off = .02 if wall else .07
        tube(k, "Props", [top - ax * w * .58 + fw * off, top + ax * w * .58 + fw * off], [.028, .028], 4, "log" if not wall else "gold", (.8, .7, .66))
        C, R_ = 6, 6
        ends = [1 - tatter * (r.random() if i % 2 else r.random() * .4) for i in range(C + 1)]
        sd = r.random() * 9
        P = [[None] * (C + 1) for _ in range(R_ + 1)]
        for i in range(R_ + 1):
            for c in range(C + 1):
                u, t = c / C - .5, i / R_ * ends[c]
                g = off + (.015 if wall else belly * t * t + .07 * np.sin(u * 7 + sd + t * 3) * t)
                P[i][c] = (top + ax * u * w * (1 - .05 * t) - V(0, 0, .02 + ln * t) + fw * g, t, u + .5)
        for i in range(R_):
            for c in range(C):
                q = [P[i + 1][c], P[i + 1][c + 1], P[i][c + 1], P[i][c]]
                k.poly(node, [x[0] for x in q], [(x[2], x[1]) for x in q], tile, (1, 1, 1), None, [x[1] for x in q], face=fw)
        k.nodes.setdefault("_pivot", {})[node] = top

    def rock(s, p, size, tint=(1, 1, 1), node="Props"):
        """幾面的大石頭"""
        n, r = 7, s.r
        rows = []
        for z, q in ((0, 1.0), (.42, .95), (.78, .62)):
            rows.append([np.asarray(p, float) + V(np.cos(2 * np.pi * j / n) * q * r.uniform(.84, 1.12), np.sin(2 * np.pi * j / n) * q * r.uniform(.7, .95), z * r.uniform(.85, 1.12)) * size for j in range(n)])
        t = "stone%d" % r.integers(4)
        for a, b in zip(rows, rows[1:]):
            for j in range(n):
                q = (j + 1) % n
                s.k.poly(node, [a[j], a[q], b[q], b[j]], Q, t, tint)
        s.k.poly(node, rows[-1], [(.5 + .5 * np.cos(2 * np.pi * j / n), .5 + .5 * np.sin(2 * np.pi * j / n)) for j in range(n)], t, tint)

    def leaves(s, p, rad, tint=(1, 1, 1), node="Props", sub=1):
        """樹叢的一球：壓扁、表面凹凸的多面體"""
        import bmesh
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub + 1, radius=1)
        sd = Vector(s.r.random(3) * 50)
        for v in bm.verts:
            v.co *= 1 + .38 * mnoise.noise(v.co * 1.9 + sd)
        for f in bm.faces:
            c = f.calc_center_median()
            if c.z < -.45:
                continue
            u0, v0 = s.r.random() * .6, s.r.random() * .5
            pts = [np.array(v.co) for v in f.verts]
            g = [np.clip(.62 + .42 * q[2], .4, 1.05) for q in pts]
            s.k.poly(node, [np.asarray(p, float) + q * V(rad, rad, rad * .82) for q in pts], [(u0, v0 + .4), (u0 + .4, v0 + .4), (u0 + .2, v0)], "leaf", [np.clip(np.asarray(tint) * x, 0, 1) for x in g])
        bm.free()

    def bush(s, p, z=1.0):
        for i in range(3):
            a = i * 2.1 + s.r.random()
            s.leaves(np.asarray(p, float) + V(np.cos(a) * .42 * z, np.sin(a) * .36 * z, (.30 + .1 * i) * z), .52 * z * s.r.uniform(.8, 1.1), (.92, .95, .86))

    def tree(s, p, z=1.0):
        p = np.asarray(p, float)
        tube(s.k, "Props", [p, p + V(.05, 0, .9 * z), p + V(.1, .05, 2.1 * z)], [.24 * z, .16 * z, .13 * z], 6, "log", (.62, .54, .5))
        for dx, dy, dz, r in ((0, 0, 3.0, 1.25), (.95, -.25, 2.35, .9), (-.9, .1, 2.45, .95), (.1, -.85, 2.2, .85)):
            s.leaves(p + V(dx, dy, dz) * z, r * z, (.95, .98, .9), sub=1)

    def barrel(s, p, z=1.0):
        p = np.asarray(p, float)
        tube(s.k, "Props", [p, p + V(0, 0, .25) * z, p + V(0, 0, .60) * z, p + V(0, 0, .86) * z], [.28 * z, .35 * z, .35 * z, .28 * z], 9, "boards", cap="logend", urep=.8)
        for h, r in ((.2, .35), (.62, .358)):
            tube(s.k, "Props", [p + V(0, 0, h) * z, p + V(0, 0, h + .08) * z], [r * z, r * z], 9, "iron")

    def crate(s, p, yaw, z=.8):
        F = frame(p, yaw)
        block(s.k, "Props", F, (z, z, z * .85), "door", "door", (.9, .85, .8), .02)

    def hay(s, p, yaw, z=1.0):
        block(s.k, "Props", frame(p, yaw), (1.05 * z, .66 * z, .56 * z), "hay", "hay", (1, .97, .92), .05, .06)

    def pot(s, p, z=1.0):
        p = np.asarray(p, float)
        tube(s.k, "Props", [p + V(0, 0, h) * z for h in (0, .12, .30, .46, .54, .60)], [.10 * z, .20 * z, .25 * z, .18 * z, .10 * z, .13 * z], 8, "clay", cap="iron")

    def tuft(s, p, h, dry=.0):
        """一叢草，三片"""
        for j in range(3):
            a = s.r.uniform(-.6, .6)
            w = V(np.cos(a), np.sin(a), 0) * .045
            t = V((j - 1) * .11 + s.r.uniform(-.05, .05), s.r.uniform(-.05, .05), h * s.r.uniform(.7, 1.1))
            b = np.asarray(p, float) + V((j - 1) * .05, 0, 0)
            g = np.array((.70, .78, .36)) * (1 - dry) + np.array((.86, .72, .40)) * dry
            s.k.poly("Props", [b - w, b + w, b + t], [(0, 1), (1, 1), (.5, 0)], "white", [g * .42, g * .42, g], np.repeat(V(0, -.3, .95)[None], 3, 0), face=V(0, -1, .3))

    # ---- 觀眾 ----
    def pick(s, i, kinds, pal):
        """體型、姿勢、帽子錯開，隔壁不會一樣"""
        r = s.r
        for _ in range(12):
            b = kinds[r.integers(len(kinds))]
            pose = ("cheer", "fist", "clap", "point", "cup", "rest", "rest", "clap")[r.integers(8)]
            c = r.integers(len(pal))
            if (b, pose) not in s.hist[-3:] and c not in s.hc[-2:]:
                break
        s.hist.append((b, pose))
        s.hc.append(c)
        hat = {"farmer": ("straw", None, "cap", "straw"), "stout": (None, "cap", "straw"), "woman": ("scarf", None, "scarf"), "elder": (None, "scarf", None), "youth": (None, "cap", None), "noble": ("laurel", None, None)}[b]
        hat = hat[r.integers(len(hat))]
        c2 = None
        if b in ("elder", "noble", "stout") or (b == "woman" and r.random() < .6):
            c2 = np.clip(np.array(pal[(c + r.integers(2, len(pal))) % len(pal)]) * 1.08, 0, 1)
        return b, pose, tuple(np.clip(np.array(pal[c]) * r.uniform(.9, 1.1), 0, 1)), c2, hat
    hist, hc = [], []

    def chunk(s, deg):
        deg %= 360
        return "Crowd_Near" if deg < 60 or deg >= 300 else "Crowd_Right" if deg < 140 else "Crowd_Far" if deg < 220 else "Crowd_Left"

    def row(s, r, z, a0, a1, step, fill, lod, kinds, pal, seat=.42, stand=.3, skip=(), wide=2.0, hats=True):
        """沿著一階坐一排人。r＝屁股的位置"""
        n = max(int(np.radians(a1 - a0) * r / step), 1)
        for i in range(n):
            a = a0 + (a1 - a0) * (i + .5 + s.r.uniform(-.22, .22)) / n
            if s.r.random() > fill or any(abs((a - q + 180) % 360 - 180) < wide for q in skip):
                continue
            b, pose, c1, c2, hat = s.pick(i, kinds, pal)
            up = s.r.random() < stand
            if up and pose == "rest":
                pose = "fist"
            if not hats and hat == "straw":
                hat = None
            rr = r - (.28 if up else 0) + s.r.uniform(-.06, .06)
            person(s.k, s.chunk(a), polar(rr, a, z if up else z + seat - .46), a, b, pose, not up, lod, c1, c2, hat, s.r.uniform(-.35, .35))

    def stairs(s, a, rows, tile, w=.9, tint=(1, 1, 1)):
        """走道：每一階中間再墊半階"""
        for (r0, z0), (r1, z1) in zip(rows, rows[1:]):
            block(s.k, "Stands", frame(polar(r1 - .17, a, z0), a), (w, .34, (z1 - z0) * .5), tile, tile, tint)
        for r0, z0 in rows:      # 走道踩得比較亮，看得出是一條樓梯
            F = frame(polar(r0, a, z0 + .012), a)
            s.k.poly("Stands", [F[1] + F[0] @ V(x, y, 0) for x, y in ((-w / 2, 0), (w / 2, 0), (w / 2, .92), (-w / 2, .92))], Q, tile, tint)


    def panel(s, node, a, w, z0, z1, tile, off=.012, n=4, tint=(1, 1, 1), x0=0.0):
        """貼著牆面弧度的一片：門、拱門"""
        r = s.R - off
        A = [a - np.degrees((x0 - w / 2 + w * i / n) / s.R) for i in range(n + 1)]
        for i in range(n):
            s.k.poly(node, [polar(r, A[i], z0), polar(r, A[i + 1], z0), polar(r, A[i + 1], z1), polar(r, A[i], z1)], [(i / n, 1), ((i + 1) / n, 1), ((i + 1) / n, 0), (i / n, 0)], tile, tint, face=-polar(1, a))


# ================= 16 鄉下沙坑 =================
def a16():
    s = Arena(16)
    k, R, r = s.k, s.R, mk.rng
    # 粗石矮牆
    for row in range(2):
        d = row * 2.7
        end = d + 360
        while d < end - 2:
            w = r.uniform(4.6, 6.8)
            if end - d - w < 3:
                w = end - d
            m = d + w / 2
            f = np.cos(np.radians(m - 180))      # 1＝遠側
            if abs((m % 360) - 180) < 9.6 or (row and f < -.25 and True) or (row and r.random() < .05):
                d += w
                continue
            h = r.uniform(.34, .42) if row == 0 else r.uniform(.24, .34)
            th = r.uniform(.52, .62) - .10 * row
            block(k, "Wall", frame(polar(R + th / 2 + .03 * row, m, row * .37), m + r.uniform(-2, 2)), (np.radians(w) * (R + .3) * 1.03, th, h),
                  "stone%d" % r.integers(4), "stone%d" % r.integers(4), np.clip(np.array((1, .97, .93)) * r.uniform(.86, 1.05), 0, 1), .045, .07, inner_flat=True)
            d += w
    # 後半圈削尖木樁
    d = 80
    while d < 281:
        if not 169 < d < 191:
            q = polar(R + .92 + r.uniform(-.04, .04), d)
            rr, h = r.uniform(.12, .15), r.uniform(1.0, 1.3)
            tl = V(r.uniform(-.05, .05), r.uniform(-.05, .05), 1)
            tube(k, "Wall", [q, q + tl * h, q + tl * (h + .30)], [rr, rr * .92, 0], 5, "log", np.array((1, .95, .92)) * r.uniform(.74, 1.0), phase=r.random(), urep=.5)
        d += 1.95
    for a in np.arange(81, 280, 9.0):
        if 160 < a < 191:
            continue
        beam(k, "Wall", polar(R + .77, a, .80), polar(R + .77, a + 9.2, .80 + r.uniform(-.04, .04)), .07, .13, "plank%d" % r.integers(5))
    # 前半圈：矮柱加一道橫木
    for a in np.arange(-78, 79, 12.0):
        q = polar(R + .92, a)
        tube(k, "Wall", [q, q + V(0, 0, .72)], [.12, .11], 6, "log", (.8, .74, .7), cap="logend")
        if a < 77:
            beam(k, "Wall", polar(R + .92, a, .56 + r.uniform(-.03, .03)), polar(R + .92, a + 12, .56 + r.uniform(-.03, .03)), .08, .13, "plank%d" % r.integers(5))
    # 大門
    for sx in (-1, 1):
        q = polar(R + .75, 180 + 11 * sx)
        tube(k, "Gate", [q, q + V(0, 0, 2.7)], [.22, .19], 8, "log", (.72, .64, .6), cap="logend")
        block(k, "Gate", frame(q, 180), (.8, .8, .5), "stone1", "stone2", jit=.05, cham=.08)
        block(k, "Gate", frame(q + V(0, 0, .5), 180), (.6, .6, .32), "stone0", "stone3", jit=.05, cham=.08)
    beam(k, "Gate", polar(R + .75, 180 - 14, 2.42), polar(R + .75, 180 + 14, 2.42), .24, .28, "plank6")
    for i in range(8):
        t = (i + .5) / 8
        q = polar(R + .75, 170.4) * (1 - t) + polar(R + .75, 189.6) * t
        beam(k, "Gate", q + V(0, 0, .05), q + V(0, 0, 1.75 + .10 * np.sin(i * 5)), .08, .30, "plank%d" % (i % 5), (.92, .9, .88))
    for z in (.5, 1.35):
        beam(k, "Gate", polar(R + .72, 170, z) + V(0, -.1, 0), polar(R + .72, 190, z) + V(0, -.1, 0), .05, .14, "plank7")
    s.flag(polar(R + 1.2, 153), 2.75, .95, 1.55, "flag0", 0)
    s.flag(polar(R + 1.2, 207), 2.75, .95, 1.55, "flag0", 0)
    s.flag(polar(R + 1.3, 113), 2.5, .85, 1.35, "flag1", 20, tatter=.35)
    s.flag(polar(R + 1.3, 247), 2.5, .85, 1.35, "flag1", -20, tatter=.35)
    s.flag(polar(R + 1.5, 82), 2.2, .7, 1.1, "flag0", 25, tatter=.4)
    s.flag(polar(R + 1.5, 278), 2.2, .7, 1.1, "flag1", -25, tatter=.4)
    for a in (164, 196, 131, 229, 95, 265):
        s.torch(polar(R + .80, a), 1.55)
    for a in (62, -62, 24, -24):
        s.torch(polar(R + 1.02, a), 1.0)
    # 長凳
    for a0, a1, rr in ((134, 148, 2.0), (212, 226, 2.0), (99, 110, 2.05), (250, 261, 2.05), (118, 128, 3.2), (232, 242, 3.2), (66, 76, 1.95), (-76, -66, 1.95), (-46, -34, 2.0), (33, 45, 2.0)):
        beam(k, "Stands", polar(R + rr, a0, .42), polar(R + rr, a1, .42), .40, .09, "plank%d" % r.integers(5))
        for a in (a0 + 1.5, a1 - 1.5):
            beam(k, "Stands", polar(R + rr, a, 0), polar(R + rr, a, .38), .30, .12, "plank6")
    P = lambda a, rr, b, pose, sit, c, c2=None, hat=None, t=0.0: person(k, s.chunk(a), polar(R + rr, a, 0), a, b, pose, sit, 0, VILLAGE[c], VILLAGE[c2] if c2 is not None else None, hat, t)
    P(136, 1.98, "farmer", "clap", True, 0, None, "straw"); P(140, 2.0, "woman", "cheer", True, 5, 2, "scarf"); P(145, 1.96, "stout", "rest", True, 1, 3)
    P(156.5, 1.75, "farmer", "fist", False, 4, None, "cap"); P(214, 2.0, "elder", "rest", True, 6, 3); P(219, 1.98, "youth", "cheer", True, 2)
    P(223.5, 2.0, "farmer", "point", True, 3, None, "straw"); P(202, 1.8, "woman", "cup", False, 1, 6)
    P(101, 2.02, "stout", "cheer", True, 2, 5, "straw"); P(107, 2.05, "woman", "clap", True, 4, None, "scarf", .3); P(253, 2.05, "farmer", "cheer", True, 5)
    P(258.5, 2.03, "elder", "clap", True, 0, 6, "scarf"); P(121, 3.2, "farmer", "rest", True, 6, None, "straw", .2); P(125, 3.15, "woman", "rest", True, 2, 0, None, -.3)
    P(234, 3.2, "stout", "fist", True, 3, 1); P(239.5, 3.2, "youth", "rest", True, 5, None, "cap")
    P(117, 1.75, "youth", "cheer", False, 3); P(243.5, 1.7, "farmer", "cup", False, 0, None, "straw"); P(88, 1.8, "elder", "point", False, 6, 1, None, -.1)
    P(271.5, 1.75, "stout", "clap", False, 1, 2, "cap"); P(69, 1.95, "farmer", "clap", True, 2, None, "straw"); P(73.5, 1.93, "youth", "point", True, 4)
    P(-69, 1.93, "woman", "rest", True, 0, 5, "scarf"); P(-74, 1.95, "farmer", "fist", True, 6)
    P(-37, 2.0, "stout", "rest", True, 5, 2, "straw"); P(-43, 2.0, "youth", "cheer", True, 1, None, "cap"); P(36, 2.0, "elder", "clap", True, 3, 6); P(41.5, 2.0, "woman", "fist", True, 6, 4, "scarf")
    P(12, 1.65, "farmer", "clap", False, 0, None, "straw", .2); P(-9, 1.7, "youth", "point", False, 2, None, None, .2); P(-14, 1.75, "woman", "rest", False, 4, 0, "scarf", -.2)
    # 雜物
    s.barrel(polar(R + 2.0, 82)); s.barrel(polar(R + 2.6, 85)); s.barrel(polar(R + 2.7, 79.5), .9)
    for a, rr, y, z in ((279, 2.6, 20, 0), (275, 3.5, -10, 0), (277.5, 3.0, 35, .56), (57, 2.9, 50, 0), (-57, 2.8, -30, 0), (55, 4.0, 10, 0), (166, 3.1, 4, 0), (190, 4.2, 40, 0)):
        s.hay(polar(R + rr, a, z), y)
    for a, rr, z in ((-83, 2.0, 1.0), (-80, 2.3, .8), (94, 2.9, .9), (18, 2.3, .8)):
        s.pot(polar(R + rr, a), z)
    s.crate(polar(R + 2.5, -28), 12); s.crate(polar(R + 2.7, 25), -20, .7)
    for a, rr, z in ((53, 5.6, .9), (-58, 4.8, 1.0), (95, 7, 1.1), (265, 6.4, .9), (141, 6.2, .8), (222, 7, 1.1), (70, 8.5, 1.3), (-68, 9, 1.2), (10, 4.6, .7), (-21, 5.0, .8), (172, 7.5, .8)):
        s.rock(polar(R + rr, a, -.1), z)
    for a, rr, z in ((62, 5.8, 1.1), (-64, 6.2, 1.2), (105, 5.8, 1.1), (253, 5.4, 1.2), (150, 5.4, 1.0), (207, 5.6, 1.1), (82, 9.5, 1.5), (277, 9.2, 1.4), (45, 5.8, 1.0), (-45, 5.8, 1.0), (30, 4.7, .9), (-34, 5.3, .9)):
        s.bush(polar(R + rr, a), z)
    for a, rr, z in ((119, 7.6, 1.1), (240, 7.9, 1.15), (160, 8.0, 1.0), (198, 8.6, 1.05), (98, 11.5, 1.2), (262, 11.8, 1.2), (135, 11.5, 1.2), (224, 12, 1.2)):
        s.tree(polar(R + rr, a), z)
    for _ in range(620):
        a, rr = r.uniform(0, 360), R + 2.4 + 11 * r.random() ** 1.2
        if abs((a % 360) - 180) < 9 and r.random() < .9:
            continue
        s.tuft(polar(rr, a), r.uniform(.16, .30), r.random() * .5)
    return s


# ================= 20 木造鬥場 =================
def a20():
    s = Arena(20)
    k, R, r = s.k, s.R, mk.rng
    W = (1, 1, 1)
    zones = [  # 起訖角、牆高、第一排腳踩的高度、每階高、幾階
        (-58, 58, .52, .22, .26, 2), (58, 84, .90, .50, .36, 3), (84, 276, 1.25, .78, .46, 3), (276, 302, .90, .50, .36, 3)]
    D0, DEP = .30, 1.0
    zs = {}
    for a0, a1, h, z0, rise, n in zones:
        segs = int(round((a1 - a0) / 3.0))
        prof = [(R, 0, R, h, "boards", 6, W), (R, h, R + .16, h, "coping", 4, (.92, .74, .52)), (R + .16, h, R + .18, z0, "boards2", 6, (.7, .66, .64))]
        P2 = lambda q, z, t: [(q, z, q + DEP / 2, z, "plank%d" % mk.rng.integers(5), 4, t), (q + DEP / 2, z, q + DEP, z, "plank%d" % mk.rng.integers(5), 4, t)]
        prof = prof[:2] + P2(R + D0, z0, (.78, .75, .74))
        for i in range(1, n):
            q = R + D0 + DEP * i
            prof += [(q, z0 + rise * (i - 1), q, z0 + rise * i, "boards2", 6, (.86, .82, .82))] + P2(q, z0 + rise * i, (.88, .85, .84))
        e, ze = R + D0 + DEP * n, z0 + rise * (n - 1)
        prof += [(e, ze, e, ze + .5, "boards2", 6, W), (e, ze + .5, e + .12, ze + .5, "seatwood", 6, W), (e + .12, ze + .5, e + .13, 0, "boards2", 6, (.8, .76, .74))]
        inner = [(R + .16, h, R + D0, h - .001, "seatwood", 6, (.5, .46, .44))]
        sweep(k, "Wall", a0, a1, segs, prof[:2])
        for q in (a0, a1):  # 牆板端面
            pts = [polar(R, q, 0), polar(R + D0, q, 0), polar(R + D0, q, h), polar(R, q, h)]
            for f in (1, -1):
                k.poly("Wall", pts, Q, "boards2", W, face=polar(1, q + 90) * f)
        sweep(k, "Stands", a0, a1, segs, [(R + .16, h, R + D0, z0, "boards2", 6, (.55, .5, .5))] + prof[2:], capt="boards2")
        zs[(a0, a1)] = [(R + D0 + DEP * i, z0 + rise * i) for i in range(n)]
        # 立柱
        for a in np.arange(a0, a1 + .1, 9.6 if a1 - a0 > 100 else (a1 - a0) / max(round((a1 - a0) / 10), 1)):
            if abs(a - 180) < 9:
                continue
            q = polar(R + .10, a)
            tube(k, "Wall", [q, q + V(0, 0, h + .16)], [.10, .10], 6, "log", (.80, .72, .68), cap="logend", phase=.5)
        # 觀眾
        far = a0 > 80 and a0 < 200
        skip = (180,) if far else ()
        kinds = ["farmer", "farmer", "stout", "woman", "woman", "elder", "youth"]
        for i, (rr, z) in enumerate(zs[(a0, a1)]):
            fill = (.92, .84, .70)[i] if n == 3 else (.90, .78)[i]
            s.row(rr + DEP - .06, z, a0 + 1.2, a1 - 1.2, (.82, .86, .92)[i], fill, i + 1, kinds, TOWN, .42, (.42, .25, .4)[i], skip, 10.5 if i == 0 else 8.5 if far else 0)
    # 走道
    for a in (130, 230):
        s.stairs(a, zs[(84, 276)], "door", 1.0, (.95, .9, .86))
    # 大門
    for sx in (-1, 1):
        q = polar(R + .22, 180 + 9.3 * sx)
        tube(k, "Gate", [q, q + V(0, 0, 2.75)], [.21, .19], 8, "log", (.72, .64, .6), cap="logend")
        for z in (.55, 1.9):
            tube(k, "Gate", [q + V(0, 0, z), q + V(0, 0, z + .16)], [.225, .225], 8, "iron")
    beam(k, "Gate", polar(R + .22, 168.5, 2.5), polar(R + .22, 191.5, 2.5), .26, .30, "plank6")
    block(k, "Gate", frame(polar(R + .12, 180, 2.66), 180), (.8, .16, .8), "shield", "gold", ends=True)
    for sx in (-1, 1):
        s.panel("Gate", 180, 1.42, .0, 1.95, "door", .02, 2, W, .72 * sx)
    block(k, "Gate", frame(polar(R + .10, 180, 1.25), 180), (2.9, .20, .72), "door", "seatwood", (.9, .86, .82))
    # 帆布棚：架在最後一排上面
    for i, (a0, a1) in enumerate(((94, 106), (109, 121), (139, 151), (209, 221), (239, 251), (254, 266))):
        cols = [(.80, .46, .34), (.88, .80, .66)] if i % 2 else [(.88, .80, .66), (.70, .60, .40)]
        n, r0, r1 = 6, R + 2.35, R + 4.1
        A = np.linspace(a0, a1, n + 1)
        zf = lambda t, u: 3.4 + .55 * t - .16 * np.sin(np.pi * t) - .10 * np.sin(np.pi * u) + .05 * np.sin(u * 9)
        for c in range(n):
            for m in range(3):
                q = [(m / 3, c), (m / 3, c + 1), ((m + 1) / 3, c + 1), ((m + 1) / 3, c)]
                k.poly("Awning", [polar(r0 + (r1 - r0) * t, A[j], zf(t, j / n)) for t, j in q], [(j - c, 1 - t) for t, j in q], "canvas", cols[c % 2], face=V(0, 0, 1))
            a, b = polar(r0, A[c], zf(0, c / n)), polar(r0, A[c + 1], zf(0, (c + 1) / n))
            k.poly("Awning", [a, b, (a + b) / 2 - V(0, 0, .32)], [(0, 0), (1, 0), (.5, 1)], "canvas", np.array(cols[c % 2]) * .95, face=-polar(1, A[c]))
        for a in (a0, a1):
            for q, z in ((polar(r0, a), 3.4), (polar(r1, a), 3.9)):
                tube(k, "Awning", [q, q + V(0, 0, z)], [.05, .045], 5, "log", (.74, .66, .62))
    # 旗、火
    for a, t in ((165, "flag0"), (195, "flag0"), (134.5, "flag1"), (225.5, "flag1"), (89, "flag0"), (271, "flag0")):
        s.flag(polar(R + 3.45, a), 3.6 if a not in (89, 271) else 3.2, .95, 1.5, t, (a - 180) * -.3 if 90 < a < 270 else (25 if a < 180 else -25), tatter=.18)
    for a in (168.6, 191.4, 151, 209, 124, 236, 99, 261):
        q = polar(R + .10, a, 1.25)
        s.torch(q, .55, True, .95)
    for a in (71, -71, 45, -45, 15, -15):
        s.torch(polar(R + .10, a, .9 if abs(a) > 58 else .5), .42, True, .8)
    # 場外：院子裡的雜物
    for a, rr, z in ((78, 4.6, 1), (81, 5.2, 1), (-79, 4.7, 1), (28, 3.6, .9), (-31, 3.5, .9), (-34, 4.0, .8)):
        s.barrel(polar(R + rr, a), z)
    for a, rr, y, z in ((66, 4.6, 20, 0), (-66, 4.8, -20, 0), (-64, 4.4, 20, .56), (8, 3.4, 5, 0), (-6, 3.6, -14, 0), (1, 3.5, 30, .56), (48, 3.7, 0, 0)):
        s.hay(polar(R + rr, a, z), y)
    for a, rr, z in ((38, 3.6, .8), (41, 4.2, .7), (-45, 3.7, .8), (-20, 3.6, .7), (60, 5.4, .9)):
        s.crate(polar(R + rr, a), r.uniform(-30, 30), z)
    for a, rr, z in ((102, 7.5, 1.1), (258, 7.4, 1.1), (135, 8, 1.0), (225, 8.2, 1.1), (80, 9, 1.1), (280, 9, 1.1)):
        s.tree(polar(R + rr, a), z)
    for a, rr, z in ((92, 6, 1.1), (268, 6, 1.1), (55, 7, 1.1), (-55, 7, 1.2), (20, 5.2, .9), (-14, 5.4, .9)):
        s.bush(polar(R + rr, a), z)
    for _ in range(330):
        s.tuft(polar(R + 4.2 + 8 * r.random(), r.uniform(0, 360)), r.uniform(.16, .30), r.random() * .6)
    return s


# ================= 石造的兩個場地共用 =================
def stone_bowl(s, zones, D0, DEP, wall, riser, tread, cope, frieze=None, step=3.0, wspan=2, wtint=(1, 1, 1)):
    k, R = s.k, s.R
    out = {}
    for a0, a1, h, z0, rise, n in zones:
        segs = int(round((a1 - a0) / step))
        hc = .16
        prof = [(R, 0, R, h - hc if not frieze else h - hc - .24, wall, wspan, wtint)]
        if frieze:
            prof += [(R, h - hc - .24, R, h - hc, frieze, 2, (1, 1, 1))]
        prof += [(R, h - hc, R, h, cope, 2, (1, .98, .95)), (R, h, R + .42, h, cope, 2, (1, 1, 1))]
        sweep(k, "Wall", a0, a1, segs, prof, capt=wall)
        q = R + D0
        st_ = [(R + .42, h, R + .43, z0, wall, wspan, (.7, .66, .68)), (R + .43, z0, q + DEP, z0, tread, 1, (.80, .74, .70))]
        for i in range(1, n):
            q = R + D0 + DEP * i
            st_ += [(q, z0 + rise * (i - 1), q, z0 + rise * i, riser, 1, (.86, .79, .74)), (q, z0 + rise * i, q + DEP, z0 + rise * i, tread, 1, (.96, .90, .83))]
        e, ze = R + D0 + DEP * n, z0 + rise * (n - 1)
        st_ += [(e, ze, e, ze + .75, wall, wspan, wtint), (e, ze + .75, e + .4, ze + .75, cope, 2, (1, 1, 1)), (e + .4, ze + .75, e + .42, 0, wall, wspan, (.8, .78, .8))]
        sweep(k, "Stands", a0, a1, segs, st_, capt=wall)
        out[(a0, a1)] = dict(rows=[(R + D0 + DEP * i, z0 + rise * i) for i in range(n)], end=e, top=ze + .75, h=h)
    return out


def pier(s, a, h, w=.62, d=.6, tile="mason", top="marble", node="Wall", tint=(1, 1, 1), z=0.0, inn=0.0):
    k, R = s.k, s.R
    F = frame(polar(R + d / 2 - inn, a, z), a)
    block(k, node, F, (w, d, h - z), tile, top, tint)
    F = frame(polar(R + d / 2 - inn + .02, a, h), a)
    block(k, node, F, (w + .10, d + .04, .14), top, top, (1, .98, .94), cham=.04)
    return polar(R + d / 2 - inn, a, h + .14)


def column(s, p, h, rad=.2, node="Stands", lod=8):
    k = s.k
    p = np.asarray(p, float)
    a = np.degrees(np.arctan2(p[0], -p[1]))
    block(k, node, frame(p, a), (rad * 2.9, rad * 2.9, .16), "marble", "marble", cham=.03)
    tube(k, node, [p + V(0, 0, .16), p + V(0, 0, h * .5), p + V(0, 0, h - .22)], [rad, rad * .95, rad * .82], lod, "column")
    tube(k, node, [p + V(0, 0, h - .26), p + V(0, 0, h - .10)], [rad * .84, rad * 1.35], lod, "marble", (1, .96, .88))
    block(k, node, frame(p + V(0, 0, h - .10), a), (rad * 3.0, rad * 3.0, .14), "marble", "marble")


# ================= 24 石造競技場 =================
def a24():
    s = Arena(24)
    k, R, r = s.k, s.R, mk.rng
    zones = [(-57, 57, .55, .20, .26, 3), (57, 81, 1.05, .60, .36, 3), (81, 279, 1.70, 1.15, .44, 4), (279, 303, 1.05, .60, .36, 3)]
    D0, DEP = .75, .95
    Z = stone_bowl(s, zones, D0, DEP, "mason", "slab", "slab", "coping")
    aisles = [101, 125, 150, 210, 235, 259, 69, 291, -38, 0, 38]
    for (a0, a1), q in Z.items():
        far = a1 - a0 > 150
        n = len(q["rows"])
        kinds = ["farmer", "stout", "woman", "woman", "elder", "youth", "farmer", "noble"]
        for i, (rr, z) in enumerate(q["rows"]):
            s.row(rr + DEP - .06 + (0 if i else 0), z, a0 + 1.5, a1 - 1.5, (.80, .82, .86, .92)[i], (.95, .92, .86, .74)[i], (1, 2, 3, 4)[i], kinds, TOWN + ROMAN[:3], .42, (.35, .2, .25, .5)[i], aisles + ([180] if far else []), 2.6 if not far else 2.4)
        for a in aisles:
            if a0 < a < a1 or a0 < a - 360 < a1:
                s.stairs(a, q["rows"], "slab", 1.0, (1, 1, 1))
    # 高低交界的石墩
    for a, h in ((57, 1.25), (81, 1.95), (279, 1.95), (303, 1.25)):
        p = pier(s, a, h, .8, .8)
        s.torch(p, .0, False, 1.2)
    for a in (-28, 28):
        p = pier(s, a, .70, .6, .55)
        s.torch(p, 0, False, 1.1)
    # 正門與兩個側門：鐵柵
    for a, w, h in ((180, 2.6, 2.35), (113, 1.9, 1.62), (247, 1.9, 1.62)):
        dw = np.degrees((w / 2 + .32) / R)
        main = a == 180
        for sx in (-1, 1):
            p = pier(s, a + sx * dw, h + (.45 if main else .22), .62, .75, node="Gate")
            if main:
                s.torch(p, 0, False, 1.2)
        if main:
            s.panel("Gate", a, w, 0, h - .35, "bars", .012, 4)
            block(k, "Gate", frame(polar(R + .32, a, h - .35), a), (w + .1, .62, .48), "mason", "coping")
            block(k, "Gate", frame(polar(R + .22, a, h - .42), a), (.86, .20, .86), "shield", "gold")
        else:
            s.panel("Gate", a, w, 0, h, "arch", .012, 3)
    # 牆上掛的紅布旗
    for a in (91, 136, 160, 169.5, 190.5, 200, 224, 269):
        M, o = frame(polar(R + .015, a), a)
        s.flag(polar(R + .01, a, 0), 1.62, .82, 1.30, "flag2", np.degrees(np.arctan2(-o[0], o[1])) if False else (a - 180), pole=False, tatter=.0, wall=True)
    # 後排石柱與橫樑，柱間立旗
    far = Z[(81, 279)]
    cols = np.arange(84, 277, 12.0)
    for i, a in enumerate(cols):
        column(s, polar(far["end"] + .2, a, far["top"]), 2.3, .2, lod=7)
        if i < len(cols) - 1:
            block(k, "Stands", frame(polar(far["end"] + .2, a + 6, far["top"] + 2.34), a + 6), (np.radians(12) * (far["end"] + .2) * 1.0, .5, .36), "mason", "coping", (1, .98, .96))
    for a in (90, 114, 138, 162, 198, 222, 246, 270):
        s.flag(polar(far["end"] + .0, a, far["top"] + .1), 2.05, .95, 1.75, "flag2", (a - 180), pole=False, tatter=.05, belly=.10)
    for a in (69, 291):
        z = Z[(57, 81) if a == 69 else (279, 303)]
        for q in (-8, 8):
            p = polar(z["end"] + .2, a + q, z["top"])
            block(k, "Stands", frame(p, a), (.5, .5, .5), "mason", "coping")
            s.torch(p + V(0, 0, .5), 0, False, 1.15)
    # 場外
    for a, rr, z in ((12, 5.6, 1), (-20, 6, 1.1), (44, 6, 1.1), (-48, 6.2, 1.1), (30, 7.5, 1.2), (64, 7, 1.1), (-66, 7, 1.1)):
        s.bush(polar(R + rr, a), z)
    for a, rr in ((-8, 4.8), (22, 4.9), (24.5, 5.4), (-36, 4.9)):
        s.pot(polar(R + rr, a), 1.3)
    for a, rr in ((4, 5.0), (-14, 5.1), (52, 5.0), (-54, 5.1)):
        s.crate(polar(R + rr, a), r.uniform(-30, 30), .8)
    return s


# ================= 28 羅馬大競技場 =================
def a28():
    s = Arena(28)
    k, R, r = s.k, s.R, mk.rng
    zones = [(-56, 56, .60, .18, .27, 3), (56, 80, 1.20, .72, .38, 4), (80, 168, 1.72, 1.18, .44, 5), (168, 192, 1.72, 1.38, .44, 5), (192, 280, 1.72, 1.18, .44, 5), (280, 304, 1.20, .72, .38, 4)]
    D0, DEP = .72, .92
    Z = stone_bowl(s, zones, D0, DEP, "marblewall", "mslab", "mslab", "coping", "frieze", wspan=2, wtint=(.98, .93, .86))
    aisles = [96, 118, 140, 220, 242, 264, 68, 292, -36, -12, 12, 36]
    kinds = ["noble", "stout", "woman", "woman", "elder", "youth", "farmer", "noble"]
    for (a0, a1), q in Z.items():
        box = a0 == 168
        for i, (rr, z) in enumerate(q["rows"]):
            if box and i < 3:
                continue
            s.row(rr + DEP - .06, z, a0 + 1.2, a1 - 1.2, (.83, .83, .85, .93, .98)[i], (.97, .95, .92, .84, .74)[i], (1, 3, 3, 4, 4)[i], kinds, ROMAN, .42, (.3, .2, .2, .25, .5)[i], aisles, 2.0, hats=i > 1)
        for a in aisles:
            if a0 < a < a1 or a0 < a - 360 < a1:
                s.stairs(a, q["rows"], "mslab", .95)
    # 牆面一整圈拱門（近側牆矮，只留牆頂的金紅飾帶）
    for a in np.arange(84, 277, 8.0):
        if abs(a - 180) < 13:
            continue
        s.panel("Wall", a, 1.42, 0, 1.32, "arch", .012, 3, (1, .97, .92))
    for a in (88, 104, 120, 136, 152, 208, 224, 240, 256, 272):      # 拱門之間的金盾
        M, o = frame(polar(R - .02, a), a)
        n = 10
        k.poly("Wall", [o + M @ V(.26 * np.cos(2 * np.pi * j / n), 0, .92 + .26 * np.sin(2 * np.pi * j / n)) for j in range(n)], [(.5 + .47 * np.cos(2 * np.pi * j / n), .5 - .47 * np.sin(2 * np.pi * j / n)) for j in range(n)], "shield")
    for a, h in ((56, 1.42), (80, 2.0), (168, 2.1), (192, 2.1), (280, 2.0), (304, 1.42)):
        p = pier(s, a, h, .85, .85, "marblewall", tint=(1, .96, .9))
        s.torch(p, 0, False, 1.3)
    for a in (-24, 24):
        p = pier(s, a, .78, .62, .55, "marblewall")
        s.torch(p, 0, False, 1.15)
    # 牆頂的金甕
    for a in (92, 108, 124, 148, 212, 236, 252, 268):
        p = polar(R + .21, a, 1.72)
        tube(k, "Wall", [p + V(0, 0, z) for z in (0, .08, .20, .36, .44, .50)], [.13, .06, .17, .16, .08, .13], 7, "gold")
    # 皇帝包廂
    B = polar(R, 180)
    q = lambda x, y, z: B + V(x, y, z)
    fl = 1.38
    block(k, "ImperialBox", frame(q(0, 1.75, 0), 180), (5.3, 2.7, fl + .02), "marblewall", "mosaic")
    for x in (-2.0, -.62, .62, 2.0):     # 包廂正面
        s.panel("ImperialBox", 180, 1.24, 0, 1.28, "arch" if abs(x) > 1 else "door", .016, 3, (1, .97, .92), x)
    k.poly("ImperialBox", [q(-.62, .62, fl + .03), q(.62, .62, fl + .03), q(.62, 2.9, fl + .03), q(-.62, 2.9, fl + .03)], Q, "carpet")
    for x in np.arange(-2.45, 2.5, .49):   # 矮欄杆
        if abs(x) < 3:
            p = q(x, .30, fl)
            tube(k, "ImperialBox", [p, p + V(0, 0, .18), p + V(0, 0, .40)], [.05, .10, .05], 5, "marble")
    block(k, "ImperialBox", frame(q(0, .30, fl + .40), 180), (5.2, .26, .10), "gold", "gold")
    for x in (-2.35, 2.35):
        for y in (.95, 2.85):
            column(s, q(x, y, fl), 2.35, .17, "ImperialBox", 7)
    # 篷頂：深紅加金邊
    X = np.linspace(-2.65, 2.65, 7)
    zf = lambda x, t: fl + 2.42 + .42 * t - .10 * np.sin(np.pi * t) + .12 * np.cos(x / 2.65 * np.pi / 2)
    for i in range(6):
        for j in range(2):
            t0, t1 = j / 2, (j + 1) / 2
            c = [(X[i], t0), (X[i + 1], t0), (X[i + 1], t1), (X[i], t1)]
            k.poly("Awning", [q(x, 1.25 + 1.9 * t, zf(x, t)) for x, t in c], [((x - X[i]) / (X[1] - X[0]), 1 - t) for x, t in c], "cloth", (.66, .12, .16) if i % 2 else (.80, .60, .28), face=V(0, 0, 1))
        a, b = q(X[i], 1.25, zf(X[i], 0)), q(X[i + 1], 1.25, zf(X[i + 1], 0))
        m = (a + b) / 2 - V(0, 0, .34)
        k.poly("Awning", [a - V(0, 0, .16), m, b - V(0, 0, .16), b, a], [(0, .5), (.5, 1), (1, .5), (1, 0), (0, 0)], "cloth", (.80, .60, .28) if i % 2 else (.66, .12, .16), face=V(0, -1, 0))
    # 王座與皇帝、兩旁的人
    block(k, "ImperialBox", frame(q(0, 1.20, fl), 180), (1.0, .7, .42), "gold", "carpet")
    block(k, "ImperialBox", frame(q(0, 1.58, fl), 180), (1.1, .16, 1.45), "gold", "gold", cham=.06)
    person(k, "ImperialBox", q(0, 1.20, fl), 180, "noble", "point", True, 0, (.92, .88, .80), (.62, .10, .16), "laurel", 0, headtile=7, scale=1.12)
    for x, b, po, c in ((-1.35, "woman", "clap", (.84, .74, .60)), (1.35, "stout", "clap", (.86, .82, .74)), (-1.95, "noble", "rest", (.70, .58, .46)), (2.0, "elder", "rest", (.72, .66, .60))):
        person(k, "ImperialBox", q(x, .85, fl), 180, b, po, False, 0, c, (.66, .20, .20), "laurel" if b != "woman" else None, 0)
    for x in (-3.0, 3.0):
        s.flag(q(x, .33, 0), 1.44, .70, 1.25, "flag3", 0, pole=False, tatter=0, wall=True)
    # 牆上長旗
    for a in (96, 112, 128, 144, 216, 232, 248, 264):
        s.flag(polar(R + .0, a), 1.42, .58, 1.18, "flag3", a - 180, pole=False, tatter=0, wall=True)
    # 最上層：柱廊、廊裡的人影、簷口
    for (a0, a1) in ((80, 168), (168, 192), (192, 280)):
        z = Z[(a0, a1)]
        e, t = z["end"] + .15, z["top"]
        segs = int(round((a1 - a0) / 4))
        sweep(k, "Stands", a0, a1, segs, [(e + .9, t, e + .9, t + 2.1, "people", 4, (.9, .86, .88)), ], caps=False)
        sweep(k, "Stands", a0, a1, segs, [(e - .12, t + 2.1, e - .12, t + 2.5, "frieze", 2, (1, 1, 1)), (e - .12, t + 2.5, e + 1.2, t + 2.62, "coping", 2, (1, .97, .92)), (e + 1.2, t + 2.62, e + 1.21, 0, "marblewall", 4, (.8, .76, .76))], caps=False)
        for a in np.arange(a0 + 2, a1, 8.0):
            tube(k, "Stands", [polar(e + .1, a, t), polar(e + .1, a, t + 2.1)], [.19, .16], 6, "column")
    # 遮陽布：從上層拉出來的長布條，中間留空讓光進來
    for a0, a1 in ((86, 114), (122, 150), (210, 238), (246, 274)):
        z = Z[(80, 168)]
        n = 7
        A = np.linspace(a0, a1, n + 1)
        r0, r1, zt = R + 3.55, z["end"] + .1, z["top"] + 2.5
        for i in range(n):
            for j in range(3):
                t0, t1 = j / 3, (j + 1) / 3
                ff = lambda t, a, e: polar(r0 + (r1 - r0) * t + (.22 if e else 0) * (1 - t), a, zt - .62 * (1 - t) - .22 * np.sin(np.pi * t))
                c = [(t0, i), (t0, i + 1), (t1, i + 1), (t1, i)]
                k.poly("Awning", [ff(t, A[m], m % 2) for t, m in c], [(m - i, 1 - t) for t, m in c], "canvas", (.72, .22, .20) if i % 2 else (.92, .84, .70), face=V(0, 0, 1))
        for a in A[::2]:
            tube(k, "Awning", [polar(r0 - .02, a, zt - .64), polar(r1 + .5, a, zt + .1)], [.02, .02], 3, "log", (.7, .6, .5))
    # 場外
    for a in np.arange(-48, 49, 16.0):
        if abs(a) > 1:
            column(s, polar(R + 5.0, a), 1.5, .2, "Props", 7)
    for a, rr, z in ((24, 5.7, 1.0), (-24, 5.7, 1.0)):
        s.bush(polar(R + rr, a), z)
    for a in (8, -8, 40, -40):
        s.pot(polar(R + 4.7, a), 1.5)
    return s


# ================= 把光影算進頂點色 =================
AMB, SUNC, BOUNCE, FIRE = np.array((.43, .42, .52)), np.array((.66, .595, .47)), np.array((.20, .13, .10)), np.array((.60, .28, .08))


def hemi(n, count, r):
    """cosine 分布的方向"""
    u1, u2 = (np.arange(count) + r.random()) / count, (np.arange(count) * .61803 + r.random()) % 1
    rr, ph = np.sqrt(u1), 2 * np.pi * u2
    t = np.cross(n, (0, 0, 1) if abs(n[2]) < .9 else (1, 0, 0))
    t /= np.linalg.norm(t)
    b = np.cross(n, t)
    return rr[:, None] * np.cos(ph)[:, None] * t + rr[:, None] * np.sin(ph)[:, None] * b + np.sqrt(1 - u1)[:, None] * n


def bake(s):
    piv = s.k.nodes.pop("_pivot", {})
    verts, tris = [], []
    for name, ps in s.k.nodes.items():
        if name.startswith("Fire") or name == "Ground":
            continue
        for p in ps:
            b = len(verts)
            verts += [Vector(q) for q in p[0]]
            tris += [(b, b + i, b + i + 1) for i in range(1, len(p[0]) - 1)]
    bvh = BVHTree.FromPolygons(verts, tris)
    r = np.random.default_rng(1)
    sdir = Vector(-SUN)
    out, cache = {}, {}
    fires = np.array(s.fires)
    t0 = time.time()
    for name, ps in s.k.nodes.items():
        P, U, C, I = [], [], [], []
        for pts, uv, tint, nrm, al in ps:
            b, cen = len(P), pts.mean(0)
            for i in range(len(pts)):
                n = nrm[i] / np.linalg.norm(nrm[i])
                if name.startswith("Fire"):
                    col = tint[i]
                else:
                    o = pts[i] + (cen - pts[i]) * .06 + n * .03
                    key = (name,) + tuple(np.round(o, 2)) + tuple(np.round(n, 1))
                    L = cache.get(key)
                    if L is None:
                        two = name.startswith("Flag") or name == "Awning"
                        nd = n.dot(-SUN)
                        vis = 0
                        if nd > 0 or two:
                            for _ in range(4):
                                d = sdir + Vector(r.normal(0, .035, 3))
                                vis += bvh.ray_cast(Vector(o + (n * .03 if nd > 0 else -n * .09)), d, 30)[0] is None
                            vis /= 4
                        nd = nd if nd > 0 else (-.55 * nd if two else 0)
                        N = 28
                        sky = 0.0
                        D = hemi(n, N, r)
                        for d in D:
                            if o[2] + d[2] * 3 < 0:
                                sky += .30
                                continue
                            h = bvh.ray_cast(Vector(o), Vector(d), 2.6)
                            sky += 1.0 if h[0] is None else .25 + .5 * min(h[3] / 2.6, 1)
                        sky = (sky / N) ** 1.25
                        L = AMB * sky * (.80 + .20 * n[2]) + SUNC * vis * (0 if nd <= 0 else .22 + .78 * nd) + BOUNCE * max(-n[2] * .7 + .35, 0) * .6
                        if len(fires):
                            v = fires - o
                            ds = np.linalg.norm(v, axis=1)
                            L = L + FIRE * (np.clip(1 - ds / 2.3, 0, 1) ** 2 * np.clip((v / ds[:, None]) @ n * .7 + .3, 0, 1)).sum()
                        if name.startswith("Crowd"):  # 觀眾提亮一點，免得整片糊在陰影裡
                            L = L * 1.22 + .05
                        if name == "ImperialBox":  # 篷子底下也要看得清楚
                            L = L * 1.30 + .06
                        cache[key] = L
                    col = lin(np.clip(tint[i], 0, 1)) * np.clip(L, 0, 1.0)
                P.append(pts[i]); U.append(uv[i]); C.append((*np.clip(col, 0, 1), al[i]))
            I += [(b, b + i, b + i + 1) for i in range(1, len(pts) - 1)]
        out[name] = (np.array(P), np.array(U), np.array(C), np.array(I))
    print("BAKE %.0fs" % (time.time() - t0))
    return out, piv


for d in ARGS:
    Arena.hist, Arena.hc = [], []
    s = {16: a16, 20: a20, 24: a24, 28: a28}[d]()
    ppl = {n: s.k.tris(n) for n in s.k.nodes if n != "_pivot"}
    out, piv = bake(s)
    save = {}
    for n, (P, U, C, I) in out.items():
        for t, a in zip("PUCI", (P, U, C, I)):
            save[n + "|" + t] = a
        save[n + "|O"] = np.array(piv.get(n, (0, 0, 0)))
    np.savez(WORK + "/arena_%d.npz" % d, **save)
    g = {}
    for n, c in ppl.items():
        g[n.split("_")[0]] = g.get(n.split("_")[0], 0) + c
    print("ARENA", d, "tris", sum(ppl.values()), g)
