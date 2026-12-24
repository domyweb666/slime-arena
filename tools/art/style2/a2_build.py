"""搭四個場地、烘光影。用法：blender --background --python a2_build.py -- 16 20 24 28    輸出 WORK/arena_XX.npz

尺寸規則跟 assets/arena/README.md 一樣：牆內緣在半徑上、場內沒有立體的東西、靠鏡頭那側矮、遠側高、節點名不變。
四級一眼分得出來：16 粗石＋木樁＋草／20 粗木柱＋茅草棚＋橘旗／24 厚石牆＋城垛＋火盆＋藍旗／28 白石拱門＋柱廊＋紅瓦＋金。
"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from a2_parts import *
import a2_parts as parts

ARGS = [int(a) for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else [16, 20, 24, 28]
LEAFS = [(.86, .42, .10), (.66, .26, .10), (.80, .62, .16), (.46, .50, .14)]
STRAWS = [(.92, .74, .36), (.74, .54, .24), (.60, .42, .20)]
PETALS = [(.80, .14, .16), (.92, .30, .24), (.94, .78, .50)]


def start(d):
    s = B.Arena(d)
    parts.use(s)
    return s, s.k, s.R, mk.rng


def folk(s, pal):
    """站在地上、坐在長凳上的人，一個一個擺"""
    def put(a, rr, b, pose, sit, c, c2=None, hat=None, t=0.0):
        person(s.k, s.chunk(a), polar(s.R + rr, a, 0), a, b, pose, sit, 0, pal[c], pal[c2] if c2 is not None else None, hat, t)
    return put


def crowd(s, rows, a0, a1, dep, steps, fills, lods, kinds, pal, stand, skip, wide, hats=1):
    for i, (rr, z) in enumerate(rows):
        s.row(rr + dep - .06, z, a0 + 1.2, a1 - 1.2, steps[i], fills[i], lods[i], kinds, pal, .42, stand[i], skip, wide if np.isscalar(wide) else wide[i], hats=i >= hats)


# ================= 16 鄉下沙坑 =================
def a16():
    s, k, R, r = start(16)
    near = lambda m: np.cos(np.radians(m - 180))                 # 1＝遠側、-1＝靠鏡頭
    # 亂石牆：內外兩排大小差很多的石頭，互相錯開，縫裡塞小石，偶爾立一塊高的
    for row, (lo, hi, dep, off) in enumerate(((.42, 1.18, .50, 0), (.50, 1.05, .52, .42))):
        d = row * 2.3
        end = d + 360
        while d < end - 1.5:
            m_ = r.choice((r.uniform(lo, lo + .22), r.uniform(hi - .35, hi)))
            w = np.degrees(m_ / (R + .3))
            if end - d - w < 2.5:
                w = end - d
            m = d + w / 2
            d += w
            f = near(m % 360)
            if abs((m % 360) - 180) < 10.8 or (row and f < -.45 and r.random() < .45):
                continue
            top = (.34, .56) if row == 0 else (.52, .84) if f > -.2 else (.36, .50)
            h = r.uniform(*top)
            if row and f > .1 and r.random() < .10:
                h = r.uniform(1.05, 1.35)
            chunk("Wall", m, R + off, 0, np.radians(w) * (R + .3) * (1.06 if row == 0 else 1.12), dep * r.uniform(.9, 1.2), h, 1.08 if h < 1 else 1.0, 7)
    for _ in range(64):                                           # 牆縫與牆頂的小石頭
        a = r.uniform(0, 360)
        if abs(a - 180) > 12:
            rubble("Wall", polar(R + r.uniform(.42, .62), a, r.uniform(.22, .40)), r.uniform(.13, .24), 1.12)
    for _ in range(34):
        a = r.uniform(0, 360)
        if abs(a - 180) > 13:
            rubble("Props", polar(R + r.uniform(1.0, 1.7), a, -.05), r.uniform(.14, .34))
    # 後半圈木樁
    d, i = 78, 0
    while d < 283:
        if not 166.5 < d < 193.5:
            big = i % 7 == 3
            stake("Wall", d, R + 1.16 + r.uniform(-.06, .06), r.uniform(1.95, 2.35) if big else r.uniform(1.05, 1.80), r.uniform(.25, .30) if big else r.uniform(.15, .21), r.uniform(.25, .5), 1.05, r.uniform(-.14, .14))
            if big:
                band("Wall", polar(R + 1.21, d, .95), .30, .14, 7)
                for sg in (-1, 1):
                    horn("Wall", polar(R + 1.19, d, 1.32), polar(1, d + 90) * sg * .8 - polar(1, d) * .5, V(0, 0, 1), .62, .085, 5)
            d += 3.6 if big else 2.7
        else:
            d += 2.6
        i += 1
    for a0, a1 in ((79, 166), (194, 282)):                        # 一道粗麻繩，在樁子之間往下垂
        A = np.arange(a0, a1, 3.5)
        tube(k, "Wall", [polar(R + 1.02 + .02 * (q % 2), a, 1.02 + .06 * np.sin(q * 1.1)) for q, a in enumerate(A)], [.07] * len(A), 5, "rope", (1, .94, .86), vr=[(q * .5) % 1 for q in range(len(A))])
    for a in np.arange(-76, 77, 13.8):                            # 前半圈：矮胖木樁加彎的橫木
        q = polar(R + 1.16, a)
        post("Wall", q, .84, .18, wrap=(.56,), lean=.05)
        if a < 74:
            tube(k, "Wall", [polar(R + 1.14, a + 13.8 * t, .58 - .10 * np.sin(np.pi * t) + r.uniform(-.02, .02)) for t in (0, .33, .66, 1)], [.075, .085, .08, .07], 5, "log", (1, .92, .9), urep=.5)
    for a0, ln in ((92, 10), (118, 12), (149, 10), (205, 11), (236, 12), (263, 10), (40, 9), (-48, 10), (-75, 8), (4, 8)):
        ivy("Wall", a0, ln, .60 + (.16 if 90 < a0 % 360 < 270 else 0), .14, inner=.26, leaves=12)
    # 大門：兩根樹幹、獸角、一排尖木
    for sg in (-1, 1):
        q = polar(R + .85, 180 + 12.2 * sg)
        tx = V(sg if q[0] * sg > 0 else -sg, 0, 0)
        P = [q, q + V(0, 0, 1.0) + tx * .16, q + V(0, 0, 2.1) + tx * .10, q + V(0, 0, 3.05) - tx * .16]
        tube(k, "Gate", P, [.40, .31, .29, .25], 8, "log", (1, .92, .9), cap="logend")
        for i in range(5):
            a = i * 1.2566
            e = V(np.cos(a), np.sin(a), 0)
            tube(k, "Gate", [q + e * .25 + V(0, 0, .62), q + e * .48 + V(0, 0, .22), q + e * .80], [.13, .11, 0], 5, "log", (.86, .78, .8))
        band("Gate", P[1] + V(0, 0, .1), .345, .20)
        band("Gate", P[2] + V(0, 0, .2), .315, .20)
        vine("Gate", [q + V(np.cos(t * 1.5) * .40, np.sin(t * 1.5) * .40, .25 + t * .30) + tx * .1 for t in range(9)], .07, 9)
        horn("Gate", P[3] - V(0, 0, .28), tx, V(0, 0, 1), 1.35, .17, 7)
        horn("Gate", P[2] + V(0, -.1, .15), tx * .5 + V(0, -.8, 0), V(0, 0, 1), .75, .11, 6)
        p = polar(R + 1.45, 180 + 20.5 * sg)
        bowl(post("Props", p, 1.55, .15, 6, bands=(.4,)) + V(0, 0, .16), 1.05)
    bx, yy = abs(polar(R + .85, 167.8)[0]), polar(R + .85, 180)[1]
    tube(k, "Gate", [V(-bx - .75, yy, 2.62), V(-bx * .5, yy, 2.42), V(0, yy, 2.36), V(bx * .5, yy, 2.42), V(bx + .75, yy, 2.62)], [.12, .23, .27, .23, .12], 7, "log", (1, .94, .9))
    for x in np.linspace(-1.05, 1.05, 5):
        tube(k, "Gate", [V(x, yy - .12, 2.24), V(x, yy - .16, 1.98), V(x + .03, yy - .10, 1.72 + .10 * abs(x))], [.09, .07, 0], 5, "bone", (1, .95, .88))
    disc("Gate", V(0, yy - .28, 2.42), .44, V(0, -1, .25))
    for i in range(9):
        x = -bx * .84 + bx * 1.68 * i / 8
        h = 1.62 + .16 * np.sin(i * 2.3) + .12 * r.random()
        b = V(x, yy + .02, 0)
        tube(k, "Gate", [b, b + V(0, 0, h * .85), b + V(r.uniform(-.03, .03), 0, h + .16)], [.165, .155, 0], 6, "log", np.clip(W(1, .92, .86) * r.uniform(.88, 1.1), 0, 1), phase=r.random(), urep=.6)
    for z_ in (.45, 1.22):
        beam(k, "Gate", V(-bx * .92, yy - .19, z_), V(bx * .92, yy - .19, z_), .07, .20, "iron", (1, 1, 1))
        for i in range(9):
            x = -bx * .84 + bx * 1.68 * i / 8
            tube(k, "Gate", [V(x, yy - .22, z_), V(x, yy - .32, z_)], [.055, 0], 4, "gold")
    for a, h, w, ln, t, y in ((152, 3.3, 1.35, 2.0, "flag0", 4), (208, 3.3, 1.35, 2.0, "flag0", -4), (111, 3.0, 1.15, 1.75, "flag0", 24), (249, 3.0, 1.15, 1.75, "flag0", -24), (79, 2.7, 1.0, 1.45, "flag0", 30), (281, 2.7, 1.0, 1.45, "flag0", -30)):
        banner(polar(R + 1.75, a), h, w, ln, t, y)
    for a in (131, 229, 93, 267):
        brazier(polar(R + 1.70, a), .95, h=1.2)
    for a in (62, -62, 24, -24):
        brazier(polar(R + 1.60, a), .85, h=.42)
    # 剖半的樹幹當長凳
    for a0, a1, rr in ((134, 148, 2.3), (212, 226, 2.3), (98, 109, 2.4), (251, 262, 2.4), (118, 128, 3.6), (232, 242, 3.6), (66, 76, 2.3), (-76, -66, 2.3), (-46, -34, 2.35), (33, 45, 2.35)):
        P = [polar(R + rr, a0 + (a1 - a0) * t, .40 - .03 * np.sin(np.pi * t)) for t in (-.06, .5, 1.06)]
        for u, v_ in zip(P, P[1:]):
            beam(k, "Stands", u, v_, .46, .13, "plank%d" % r.integers(5))
        for a in (a0 + 1.5, a1 - 1.5):
            q = polar(R + rr, a)
            tube(k, "Stands", [q, q + V(0, 0, .36)], [.24, .20], 7, "log", (1, .92, .9))
    P = folk(s, FOLK)
    for a in ((136, 2.28, "farmer", "clap", True, 0, None, "straw"), (140.5, 2.3, "woman", "cheer", True, 5, 2, "scarf"), (145.5, 2.26, "stout", "fist", True, 1, 3), (157, 2.15, "farmer", "fist", False, 4, None, "cap"),
              (214, 2.3, "elder", "cheer", True, 6, 3), (219, 2.28, "youth", "cheer", True, 2), (224, 2.3, "farmer", "point", True, 3, None, "straw"), (203, 2.2, "woman", "cup", False, 1, 6),
              (101, 2.42, "stout", "cheer", True, 2, 5, "straw"), (106.5, 2.45, "woman", "clap", True, 4, None, "scarf", .3), (253, 2.45, "farmer", "cheer", True, 5), (259, 2.43, "elder", "clap", True, 0, 6, "scarf"),
              (121, 3.6, "farmer", "rest", True, 6, None, "straw", .2), (125.5, 3.55, "woman", "rest", True, 2, 0, None, -.3), (234, 3.6, "stout", "fist", True, 3, 1), (239.5, 3.6, "youth", "rest", True, 5, None, "cap"),
              (117, 2.15, "youth", "cheer", False, 3), (243.5, 2.15, "farmer", "cup", False, 0, None, "straw"), (88, 2.2, "elder", "point", False, 6, 1, None, -.1), (272, 2.15, "stout", "clap", False, 1, 2, "cap"),
              (68.5, 2.3, "farmer", "clap", True, 2, None, "straw"), (74, 2.28, "youth", "point", True, 4), (-68.5, 2.28, "woman", "rest", True, 0, 5, "scarf"), (-74, 2.3, "farmer", "fist", True, 6),
              (-37, 2.35, "stout", "rest", True, 5, 2, "straw"), (-43, 2.35, "youth", "cheer", True, 1, None, "cap"), (36, 2.35, "elder", "clap", True, 3, 6), (42, 2.35, "woman", "fist", True, 6, 4, "scarf"),
              (12, 2.1, "farmer", "clap", False, 0, None, "straw", .2), (-9, 2.15, "youth", "point", False, 2, None, None, .2), (-14.5, 2.2, "woman", "rest", False, 4, 0, "scarf", -.2)):
        P(*a)
    for a, rr, z in ((84, 3.0, 1.15), (87.5, 3.7, 1.15), (81.5, 3.8, 1.0), (163, 3.2, 1.1), (17, 2.9, 1.0)):
        s.barrel(polar(R + rr, a), z)
    for a, rr, y, z in ((276, 3.3, 20, 0), (272, 4.2, -10, 0), (274.5, 3.7, 35, .60), (57, 3.6, 50, 0), (-57, 3.5, -30, 0)):
        hay(polar(R + rr, a, z), y)
    cart(polar(R + 5.0, 54), 35)
    for a, rr, z in ((-83, 2.6, 1.2), (-79.5, 3.0, .95), (95, 3.6, 1.1), (19, 2.5, .8)):
        s.pot(polar(R + rr, a), z)
    for a, rr, y, z in ((-28, 3.0, 12, 1.0), (25, 3.3, -20, .85), (196, 3.4, 15, 1.0)):
        s.crate(polar(R + rr, a), y, z)
    for a, rr, z in ((49, 6.8, 1.2), (-58, 5.6, 1.3), (95, 7, 1.4), (265, 6.4, 1.1), (141, 5.6, 1.0), (222, 6.4, 1.4), (70, 8.5, 1.6), (-68, 9, 1.5), (10, 4.8, .9), (-21, 5.2, 1.0), (172, 6.0, 1.2), (188, 4.8, .8)):
        chunk("Props", a, R + rr, -.1, z * 1.7, z * 1.4, z * .95, 1.0, 8, clamp=False, yaw=60)
        chunk("Props", a + 4.5, R + rr + .3, -.1, z * .8, z * .7, z * .5, 1.05, 7, clamp=False, yaw=60)
    for a, rr, z in ((62, 5.2, 1.3), (-64, 5.6, 1.4), (105, 5.4, 1.3), (253, 5.2, 1.4), (150, 4.8, 1.2), (207, 5.0, 1.3), (82, 8.0, 1.6), (277, 7.8, 1.6), (45, 5.6, 1.2), (-45, 5.4, 1.2), (30, 4.6, 1.1), (-34, 5.0, 1.1), (166, 5.2, 1.1), (195, 6.0, 1.2), (0, 4.2, 1.1)):
        bush(polar(R + rr, a), z)
    for a, rr, z in ((121, 6.2, 1.0), (239, 6.4, 1.05), (157, 6.9, 1.0), (203, 7.3, 1.05), (99, 8.4, 1.1), (261, 8.6, 1.1), (136, 9.6, 1.15), (224, 10, 1.15), (180, 8.8, 1.0)):
        tree(polar(R + rr, a), z)
    for _ in range(260):
        a = r.uniform(0, 360)
        if abs(a - 180) > 11:
            tuft(polar(R + r.uniform(.95, 1.45), a), r.uniform(.22, .42), dry=r.random() * .5, n=4)
    for _ in range(190):
        a = r.uniform(0, 360)
        if abs(a - 180) > 12 and np.sin(a * .21 + 1) + np.sin(a * .083) > -.3:
            tuft(polar(R - r.uniform(-.02, .10), a), r.uniform(.12, .24), "Wall", r.random() * .4, 3)
    for _ in range(520):
        a, rr = r.uniform(0, 360), R + 2.2 + 9 * r.random() ** 1.3
        if abs(a - 180) > 9:
            tuft(polar(rr, a), r.uniform(.22, .48), dry=r.random() * .4, n=4)
    scraps(150, LEAFS)
    return s


# ================= 20 木造鬥場 =================
def a20():
    s, k, R, r = start(20)
    zones = [(-58, 58, .52, .22, .26, 2), (58, 84, .90, .50, .36, 3), (84, 276, 1.25, .78, .46, 3), (276, 302, .90, .50, .36, 3)]
    D0, DEP, zs = .42, 1.0, {}
    for a0, a1, h, z0, rise, n in zones:
        segs = int(round((a1 - a0) / 3.0))
        big = h > 1
        # 牆：一根挨一根的粗圓木，頂面露出年輪，高低不齊
        d = a0
        while d < a1 - .2:
            rad = r.uniform(.155, .205)
            w = np.degrees(rad * 1.92 / (R + rad))
            if not (big and abs(d + w / 2 - 180) < 9.2):
                q = polar(R + rad + .01, d + w / 2)
                c = np.clip(W(1, .94, .90) * r.uniform(.84, 1.14), 0, 1)
                hh = h * r.uniform(.94, 1.10)
                tube(k, "Wall", [q, q + V(0, 0, hh)], [rad * 1.02, rad], 7, "log", [c * .8, c], cap="logend", phase=r.random(), urep=.7)
            d += w
        for a_, b_ in ([(a0, 170.2), (189.8, a1)] if big else [(a0, a1)]):       # 橫的麻繩把圓木綁成一排
            A = np.linspace(a_ + .4, b_ - .4, max(int((b_ - a_) / 3.2), 2))
            for z in ((.42, .92) if big else (h * .62,)):
                tube(k, "Wall", [polar(R + .06, a, z + .02 * np.sin(q * 1.7)) for q, a in enumerate(A)], [.06] * len(A), 4, "rope", (1, .94, .86), vr=[(q * .5) % 1 for q in range(len(A))])
        P2 = lambda q, z, t: [(q, z, q + DEP / 2, z, "plank%d" % r.integers(8), 3, t), (q + DEP / 2, z, q + DEP, z, "plank%d" % r.integers(8), 3, t)]
        prof = [(R + .30, z0 - .05, R + D0, z0, "boards2", 6, (.6, .55, .55))] + P2(R + D0, z0, (.86, .82, .80))
        for i in range(1, n):
            q = R + D0 + DEP * i
            prof += [(q, z0 + rise * (i - 1), q, z0 + rise * i, "boards2", 5, (.92, .86, .85))] + P2(q, z0 + rise * i, (.96, .92, .9))
        e, ze = R + D0 + DEP * n, z0 + rise * (n - 1)
        prof += [(e, ze, e, ze + .5, "boards", 5, (1, 1, 1)), (e, ze + .5, e + .16, ze + .5, "seatwood", 5, (1, 1, 1)), (e + .16, ze + .5, e + .17, 0, "boards2", 6, (.85, .8, .78))]
        sweep(k, "Stands", a0, a1, segs, prof, capt="boards2")
        rows = [(R + D0 + DEP * i, z0 + rise * i) for i in range(n)]
        zs[(a0, a1)] = dict(rows=rows, end=e, top=ze + .5, h=h)
        # 大木柱：每隔一段一根，比牆高出一截，鐵箍加麻繩
        step = 12.0 if big else (a1 - a0) / max(round((a1 - a0) / 13), 1)
        for i, a in enumerate(np.arange(a0, a1 + .1, step)):
            if abs(a - 180) < 13 or (a in (58, 84, 276) and not big and a0 > 0):
                continue
            t = post("Wall", polar(R + .29, a), h + (.62 if big else .42), .27 if big else .22, 8, 1.05, (h * .55,), (h + .12,), .03, spike=big and i % 2 == 1)
            if big and i % 2 == 0:
                bowl(t + V(0, 0, .14), .92)
            elif big:
                disc("Wall", polar(R - .012, a, h * .80), .36, -polar(1, a) + V(0, 0, .15), bulge=.02)
            elif i % 2 == 1:
                bowl(t + V(0, 0, .12), .74)
        far = a0 == 84
        kinds = ["farmer", "farmer", "stout", "woman", "woman", "elder", "youth"]
        crowd(s, rows, a0, a1, DEP, (.92, .94, .98), (.94, .88, .78) if n == 3 else (.90, .80), (1, 2, 3), kinds, CITY, (.42, .3, .45), (180,) if far else (), [10.5, 8.5, 8.5] if far else 0, hats=0)
    far = zs[(84, 276)]
    for a in (130, 230):
        s.stairs(a, far["rows"], "door", 1.0, (1, .95, .9))
    # 看台後排的高柱與棚子：茅草與補丁帆布輪流
    for i, (a0, a1) in enumerate(((92, 107), (110, 125), (138, 153), (207, 222), (235, 250), (253, 268))):
        thatch = i in (1, 4)
        r0, r1, n = R + 2.15, R + 4.35, 6
        A = np.linspace(a0, a1, n + 1)
        cols = [(1.0, .56, .22), (1.0, .92, .76)]
        zf = lambda t, u: 3.25 + .75 * t + (.0 if thatch else -.18 * np.sin(np.pi * t) - .10 * np.sin(np.pi * u))
        for c in range(n):
            for m in range(3):
                q = [(m / 3, c), (m / 3, c + 1), ((m + 1) / 3, c + 1), ((m + 1) / 3, c)]
                P = [polar(r0 + (r1 - r0) * t, A[j], zf(t, j / n) + (.06 * ((j * 7 + m * 3) % 3) if thatch else 0)) for t, j in q]
                k.poly("Awning", P, [((c % 3 + j - c) / 3, 1 - t) for t, j in q] if thatch else [(j - c, 1 - t) for t, j in q], "thatch" if thatch else "canvas", (1, .95, .88) if thatch else cols[c % 2], face=V(0, 0, 1))
            a, b = polar(r0, A[c], zf(0, c / n)), polar(r0, A[c + 1], zf(0, (c + 1) / n))
            if thatch:
                k.poly("Awning", [a + V(0, 0, .02), b + V(0, 0, .02), b * W(.985, .985, 1) - V(0, 0, .32), a * W(.985, .985, 1) - V(0, 0, .26)], [(c / n, .8), ((c + 1) / n, .8), ((c + 1) / n, 1), (c / n, 1)], "thatch", (.92, .85, .78), face=-polar(1, A[c]))
            else:
                k.poly("Awning", [a, b, (a + b) / 2 - V(0, 0, .38)], [(0, 0), (1, 0), (.5, 1)], "canvas", np.array(cols[c % 2]) * .95, face=-polar(1, A[c]))
        for a in (a0, a1):
            tube(k, "Stands", [polar(r0, a), polar(r0, a, 3.42)], [.10, .075], 6, "log", (1, .93, .9))
            tube(k, "Stands", [polar(r1, a), polar(r1, a, 4.25)], [.11, .08], 6, "log", (1, .93, .9))
        tube(k, "Stands", [polar(r0, a0 - .8, 3.30), polar(r0 - .03, (a0 + a1) / 2, 3.24), polar(r0, a1 + .8, 3.30)], [.07, .08, .07], 5, "log", (1, .93, .9))
    # 大門：兩座圓木塔
    for sg in (-1, 1):
        q = polar(R + .42, 180 + 11.0 * sg)
        tx = V(np.sign(q[0]), 0, 0)
        t = post("Gate", q, 3.35, .42, 9, 1.05, (.65, 2.35), (1.5,), .01)
        for a in (0, 2.1, 4.2):
            post("Gate", q + V(np.cos(a) * .52, np.sin(a) * .30 + .30, 0), 2.3 + .4 * r.random(), .20, 6, .92, lean=.02)
        horn("Gate", t - V(0, 0, .35), tx, V(0, 0, 1), 1.30, .17, 7)
        bowl(t + V(0, 0, .16), 1.05)
        for m in (0, 1):                                            # 門板：左右各兩片
            s.panel("Gate", 180, .82, .0, 1.72, "door", .02, 2, (1, .96, .92), sg * (.42 + .84 * m))
    yy = R + .42
    tube(k, "Gate", [V(-2.7, yy, 2.62), V(-1.2, yy, 2.50), V(1.2, yy, 2.50), V(2.7, yy, 2.62)], [.20, .27, .27, .20], 8, "log", (1, .94, .9), cap="logend")
    tube(k, "Gate", [V(-1.9, yy - .12, 1.92), V(1.9, yy - .12, 1.92)], [.17, .17], 7, "log", (1, .94, .9))
    for x in np.linspace(-1.5, 1.5, 7):
        tube(k, "Gate", [V(x, yy - .16, 2.40), V(x, yy - .20, 2.08), V(x, yy - .16, 1.72)], [.08, .07, 0], 5, "bone", (1, .95, .88))
    disc("Gate", V(0, yy - .34, 2.62), .58, V(0, -1, .3))
    # 高旗桿：這個場地最多旗
    for a, h, y in ((160, 4.6, 6), (200, 4.6, -6), (131.5, 4.3, 14), (228.5, 4.3, -14), (108.5, 4.2, 20), (251.5, 4.2, -20), (87, 3.9, 26), (273, 3.9, -26)):
        banner(polar(R + 3.75, a), h, 1.30, 2.1, "flag1", y, tatter=.24, rad=.14)
    for a in (71, -71):
        banner(polar(R + 3.7, a), 3.0, 1.0, 1.5, "flag1", 30 if a > 0 else -30, tatter=.24)
    # 場外
    cart(polar(R + 4.7, 36), 20)
    cart(polar(R + 4.6, -40), -35, "barrel")
    for a, rr, z in ((78, 4.8, 1.1), (81, 5.4, 1.1), (-79, 4.9, 1.1), (24, 3.9, 1.0), (-27, 3.8, 1.0), (-30, 4.4, .9)):
        s.barrel(polar(R + rr, a), z)
    for a, rr, y, z in ((66, 4.8, 20, 0), (-66, 5.0, -20, 0), (-64, 4.6, 20, .6), (8, 3.7, 5, 0), (-6, 3.9, -14, 0), (1, 3.8, 30, .6), (52, 4.2, 0, 0)):
        hay(polar(R + rr, a, z), y)
    for a, rr, z in ((44, 3.7, .9), (47, 4.4, .8), (-52, 3.9, .9), (-17, 3.8, .8), (60, 5.6, 1.0)):
        s.crate(polar(R + rr, a), r.uniform(-30, 30), z)
    for a, rr, z in ((102, 7.0, 1.1), (258, 7.0, 1.1), (135, 7.4, 1.0), (225, 7.6, 1.1), (80, 8.4, 1.1), (280, 8.4, 1.1), (180, 7.6, 1.1), (158, 7.8, 1.0), (203, 7.6, 1.0)):
        tree(polar(R + rr, a), z)
    for a, rr, z in ((92, 6, 1.3), (268, 6, 1.3), (55, 7, 1.3), (-55, 7, 1.4), (20, 5.4, 1.1), (-14, 5.6, 1.1), (118, 6, 1.2), (242, 6, 1.2)):
        bush(polar(R + rr, a), z)
    for _ in range(330):
        tuft(polar(R + 4.4 + 7 * r.random(), r.uniform(0, 360)), r.uniform(.22, .46), dry=r.random() * .6, n=4)
    for _ in range(90):
        a = r.uniform(0, 360)
        if abs(a - 180) > 11 and np.sin(a * .17) > -.2:
            tuft(polar(R - r.uniform(0, .08), a), r.uniform(.12, .22), "Wall", .3 + r.random() * .6, 3)
    scraps(190, STRAWS, .75, (.10, .22), 3.6, 5.5)
    return s


# ================= 石造的兩個場地共用：碗形看台 =================
def bowl_stands(s, zones, D0, DEP, wall, low_wall, riser, tread, back, frieze=None, step=3.0, span=4):
    k, R, out = s.k, s.R, {}
    for a0, a1, h, z0, rise, n in zones:
        segs = int(round((a1 - a0) / step))
        hc = .10
        top = h - hc - (.24 if frieze else 0)
        prof = [(R, 0, R, top, wall if h > .8 else low_wall, span, (1, 1, 1))]
        if frieze:
            prof += [(R, top, R, h - hc, frieze, 3, (1, 1, 1))]
        sweep(k, "Wall", a0, a1, segs, prof, caps=False)
        for q in (a0, a1):
            pts = [polar(R, q, 0), polar(R + D0, q, 0), polar(R + D0, q, h - hc), polar(R, q, h - hc)]
            for f in (1, -1):
                k.poly("Wall", pts, [(0, 1), (.4, 1), (.4, 0), (0, 0)], wall, (1, 1, 1), face=polar(1, q + 90) * f)
        q = R + D0
        P = [(R + .50, h - hc, R + .51, z0, wall, span, (.7, .66, .68)), (R + .51, z0, q + DEP, z0, tread, 1, (.86, .82, .80))]
        for i in range(1, n):
            q = R + D0 + DEP * i
            P += [(q, z0 + rise * (i - 1), q, z0 + rise * i, riser, 2, (.90, .86, .84)), (q, z0 + rise * i, q + DEP, z0 + rise * i, tread, 1, (.98, .95, .92))]
        e, ze = R + D0 + DEP * n, z0 + rise * (n - 1)
        P += [(e, ze, e, ze + .75, back, span, (1, 1, 1)), (e, ze + .75, e + .5, ze + .75, "seatstone" if back != "marblewall" else "coping", 3, (1, 1, 1)), (e + .5, ze + .75, e + .52, 0, back, span, (.85, .82, .84))]
        sweep(k, "Stands", a0, a1, segs, P, capt=wall)
        out[(a0, a1)] = dict(rows=[(R + D0 + DEP * i, z0 + rise * i) for i in range(n)], end=e, top=ze + .75, h=h)
    return out


def tower(s, node, a, rr, w, d, h, tile, cap, tint=1.0, merlon=True):
    """方塔：底寬頂窄、出簷、四角城垛。回傳頂面中心"""
    k, r = s.k, mk.rng
    F = frame(polar(rr + d / 2, a), a)
    t = np.clip(W(1, .98, .95) * tint, 0, 1)
    block(k, node, F, (w * 1.10, d * 1.06, h * .22), tile, cap, t, .01, .05, inner_flat=True)
    block(k, node, (F[0], F[1]), (w, d, h), tile, cap, t, .008)
    G = (F[0], F[1] + V(0, 0, h))
    block(k, node, G, (w * 1.20, d * 1.14, .20), cap, cap, t, .01, .04)
    if merlon:
        for x in (-1, 1):
            for y in (-1, 1):
                block(k, node, (F[0], F[1] + F[0] @ V(x * w * .44, y * d * .40, h + .20)), (w * .30, d * .30, .30 * r.uniform(.8, 1.2)), cap, cap, t, .03, .05)
    return F[1] + V(0, 0, h + .20)


# ================= 24 石造競技場 =================
def a24():
    s, k, R, r = start(24)
    zones = [(-57, 57, .55, .20, .26, 3), (57, 81, 1.05, .60, .36, 3), (81, 279, 1.70, 1.15, .44, 4), (279, 303, 1.05, .60, .36, 3)]
    D0, DEP = .85, .95
    Z = bowl_stands(s, zones, D0, DEP, "blocks", "mason", "seatstone", "slab", "mason", span=4)
    aisles = [101, 125, 150, 210, 235, 259, 69, 291, -38, 0, 38]
    gates = [(180, 7.6), (113, 5.4), (247, 5.4)]
    for (a0, a1), q in Z.items():
        far = a0 == 81
        # 牆頂：一塊一塊厚石，遠側再疊城垛
        blocks_row("Wall", a0, a1, R + .003, q["h"] - .10, .56, .16, .95, "slab", 1.14, .02, skip=gates[:1] if far else ())
        if far:
            d = a0 + 2
            while d < a1 - 1:
                if abs(d - 180) > 9:
                    block(k, "Wall", frame(polar(R + .17, d, q["h"] + .05), d + r.uniform(-2, 2)), (r.uniform(.42, .58), .32, r.uniform(.22, .34)), "stone%d" % r.integers(4), "slab", np.clip(W(1, .98, .95) * r.uniform(.95, 1.15), 0, 1), .03, .06, inner_flat=True)
                d += r.uniform(4.0, 5.2)
        kinds = ["farmer", "stout", "woman", "woman", "elder", "youth", "farmer", "noble"]
        crowd(s, q["rows"], a0, a1, DEP, (.88, .90, .90, .92), (.96, .94, .90, .84), (1, 2, 3, 4), kinds, CITY + ROMAN[:3], (.35, .25, .25, .5), aisles + ([180] if far else []), 2.6)
        for a in aisles:
            if a0 < a < a1 or a0 < a - 360 < a1:
                s.stairs(a, q["rows"], "slab", 1.0, (1.0, 1.0, 1.0))
    # 牆面扶壁：上窄下寬的石柱貼著牆，頂上輪流放火盆與鐵尖
    for i, a in enumerate((92, 104, 122, 134, 146, 158, 202, 214, 226, 238, 256, 268)):
        F = frame(polar(R + .38, a), a)
        block(k, "Wall", F, (.80, .74, 1.98), "mason", "slab", (1, .99, .96), .012, .08, inner_flat=True)
        p = polar(R + .38, a, 1.98)
        if i % 2 == 0:
            bowl(p + V(0, 0, .17), 1.05)
        else:
            block(k, "Wall", (F[0], p), (.52, .50, .22), "stone1", "slab", (1.0, .98, .95), .02, .08)
            tube(k, "Wall", [p + V(0, 0, .20), p + V(0, 0, .34), p + V(0, 0, .80)], [.10, .15, 0], 6, "iron")
    # 高低交界的方塔加大火盆
    for a, h in ((57, 1.45), (81, 2.35), (279, 2.35), (303, 1.45)):
        bowl(tower(s, "Wall", a, R + .003, 1.05, 1.05, h, "blocks", "slab") + V(0, 0, .17), 1.35)
    for a in (-28, 28, -9.5, 9.5):
        p = B.pier(s, a, .78, .72, .66, "mason", "slab")
        if abs(a) > 20:
            bowl(p + V(0, 0, .15), .95)
    # 正門：兩座厚塔、鐵柵門、門楣大盾；兩個側門
    for sg in (-1, 1):
        t = tower(s, "Gate", 180 + 9.4 * sg, R + .003, 1.25, 1.35, 3.10, "blocks", "slab", 1.04)
        bowl(t + V(0, 0, .17), 1.25)
        horn("Gate", polar(R - .02, 180 + 9.4 * sg, 2.55) + V(0, .05, 0), V(0, -.55, 0) + V(np.sign(polar(1, 180 + 9.4 * sg)[0]) * .8, 0, 0), V(0, 0, 1), .85, .13, 6)
        s.flag(polar(R - .02, 180 + 9.4 * sg), 2.25, .78, 1.55, "flag2", 0, pole=False, tatter=0, wall=True)
    s.panel("Gate", 180, 2.95, 0, 1.95, "bars", -.02, 4)
    block(k, "Gate", frame(polar(R + .48, 180, 1.90), 180), (3.0, .86, .66), "blocks", "slab", (1, .99, .96), 0, .05, inner_flat=True)
    for x in np.arange(-1.2, 1.3, .6):
        block(k, "Gate", frame(polar(R + .30, 180, 2.54) + V(x, 0, 0), 180), (.34, .40, .32), "stone2", "slab", (1, .99, .96), .03, .05)
    disc("Gate", polar(R - .03, 180, 2.24), .46, V(0, -1, .12))
    for a in (113, 247):
        s.panel("Gate", a, 1.75, 0, 1.52, "arch", .012, 4, (.80, .82, .92))
        for sg in (-1, 1):
            block(k, "Gate", frame(polar(R + .30, a + 5.0 * sg), a), (.46, .62, 1.92), "stone%d" % r.integers(4), "slab", (1, .99, .96), .02, .08, inner_flat=True)
    for a in (98, 128, 140, 164, 196, 220, 232, 262):               # 牆上的長旗
        s.flag(polar(R - .004, a), 1.58, .80, 1.36, "flag2", a - 180, pole=False, tatter=0, wall=True)
    # 後排：城牆、方塔、藍旗
    far = Z[(81, 279)]
    e, t = far["end"], far["top"]
    TW = (84, 107, 130, 155, 205, 230, 253, 276)
    for a in TW:
        p = tower(s, "Stands", a, e - .12, 1.15, 1.10, t + 1.45, "mason", "slab")
        if a in (107, 155, 205, 253):
            bowl(p + V(0, 0, .17), 1.15)
    for a0, a1 in zip(TW, TW[1:]):
        n = max(int(round((a1 - a0 - 5) / 3.0)), 2)
        sweep(k, "Stands", a0 + 2.6, a1 - 2.6, n, [(e + .02, t, e + .02, t + .62, "mason", 4, (1, 1, 1)), (e + .02, t + .62, e + .62, t + .62, "seatstone", 3, (1, 1, 1)), (e + .62, t + .62, e + .64, 0, "mason", 4, (.8, .78, .8))], caps=False)
        for i in range(n):
            a = a0 + 2.6 + (a1 - a0 - 5.2) * (i + .5) / n
            block(k, "Stands", frame(polar(e + .18, a, t + .60), a), (.50, .34, r.uniform(.30, .42)), "stone%d" % r.integers(4), "slab", (1, .99, .96), .03, .05)
    for a in (95, 118, 142, 168, 192, 218, 242, 265):
        banner(polar(e + .70, a, t - .6), 3.0, 1.15, 1.90, "flag2", (a - 180) * .6, "iron", False, .12, .12, "Stands", .10)
    for a in (69, 291):
        z = Z[(57, 81) if a == 69 else (279, 303)]
        for q in (-8, 8):
            p = tower(s, "Stands", a + q, z["end"] - .06, .72, .70, z["top"] + .35, "mason", "slab")
            bowl(p + V(0, 0, .15), .95)
    for a in (-46, -18, 18, 46):
        z = Z[(-57, 57)]
        tower(s, "Stands", a, z["end"] - .06, .80, .74, z["top"] + .18, "mason", "slab")
    for a0, ln in ((86, 9), (116, 9), (150, 9), (207, 9), (241, 9), (266, 8)):   # 藤從牆頂垂下來
        a = a0
        for j in range(4):
            aa = a + j * ln / 4
            vine("Wall", [polar(R + .30, aa, 1.72), polar(R - .015, aa + .5, 1.66), polar(R - .02, aa + .2 * j, 1.62 - .22 * (1 + j % 3)), polar(R - .02, aa + .7, 1.50 - .34 * (1 + j % 3))], .045, 7)
    # 場外
    for a, rr, z in ((12, 5.6, 1.1), (-20, 6, 1.2), (44, 6, 1.2), (-48, 6.2, 1.2), (30, 7.5, 1.3), (64, 7, 1.2), (-66, 7, 1.2)):
        bush(polar(R + rr, a), z)
    for a, rr in ((-8, 4.8), (22, 4.9), (24.5, 5.4), (-36, 4.9)):
        s.pot(polar(R + rr, a), 1.4)
    for a, rr in ((4, 5.0), (-14, 5.1), (52, 5.0), (-54, 5.1)):
        s.crate(polar(R + rr, a), r.uniform(-30, 30), .95)
    for a, rr, z in ((16, 6.6, 1.1), (-27, 7.0, 1.2), (57, 6.2, 1.0), (-60, 6.0, 1.1), (37, 5.0, .8)):
        chunk("Props", a, R + rr, -.05, z * 1.6, z * 1.2, z * .8, 1.05, 8, clamp=False, yaw=60)
    cart(polar(R + 6.0, -3), 12, "barrel")
    for _ in range(170):
        tuft(polar(R + 4.4 + 6 * r.random(), r.uniform(-75, 75)), r.uniform(.18, .36), dry=r.random() * .6, n=4)
    for _ in range(60):
        a = r.uniform(0, 360)
        if abs(a - 180) > 11 and np.sin(a * .23) > 0:
            tuft(polar(R - r.uniform(0, .06), a), r.uniform(.12, .22), "Wall", .2 + r.random() * .6, 3)
    scraps(70, LEAFS, .7, (.08, .14), 2.6, 5)
    return s


# ================= 28 羅馬大競技場 =================
def pillar(s, node, p, h, rad, n=8, face=None):
    """白石圓柱：方座、溝紋柱身、金色柱頭"""
    k = s.k
    p = np.asarray(p, float)
    a = np.degrees(np.arctan2(p[0], -p[1])) if face is None else face
    block(k, node, frame(p, a), (rad * 2.9, rad * 2.9, .18), "marble", "marble", cham=.04)
    tube(k, node, [p + V(0, 0, .18), p + V(0, 0, h * .45), p + V(0, 0, h - .34)], [rad * 1.06, rad, rad * .84], n, "column")
    tube(k, node, [p + V(0, 0, h - .36), p + V(0, 0, h - .28), p + V(0, 0, h - .12)], [rad * .92, rad * 1.02, rad * 1.50], n, "gold", [W(.75, .65, .6), W(1, .96, .9), W(1, 1, 1)])
    block(k, node, frame(p + V(0, 0, h - .13), a), (rad * 3.1, rad * 3.1, .14), "marble", "marble")


def statue(s, node, p, a, z=1.0, flip=1):
    """金色的鬥士像：舉劍、扶盾（原創剪影，沒有臉）"""
    k = s.k
    M, o = frame(p, a)
    q = lambda x, y, h: o + M @ V(x * flip, y, h) * z
    block(k, node, (M, o), (.62 * z, .62 * z, .34 * z), "marble", "marble", cham=.05)
    for x in (-.11, .12):
        tube(k, node, [q(x, 0, .34), q(x * .9, 0, .88)], [.075 * z, .095 * z], 5, "gold", (.8, .76, .72))
    tube(k, node, [q(0, 0, .74), q(0, 0, 1.02), q(0, 0, 1.32), q(0, 0, 1.42)], [.24 * z, .16 * z, .25 * z, .08 * z], 7, "gold", [W(.8, .76, .72), W(.9, .86, .8), W(1, 1, 1), W(1, 1, 1)])
    tube(k, node, [q(0, 0, 1.40), q(0, 0, 1.52), q(0, 0, 1.70)], [.09 * z, .125 * z, 0], 6, "gold")
    for d in (-.05, .05):
        tube(k, node, [q(0, d - .10, 1.62), q(0, d, 1.84), q(0, d + .12, 1.62)], [.03 * z, .05 * z, 0], 4, "carpet", (1, .8, .8))
    tube(k, node, [q(.22, 0, 1.28), q(.42, 0, 1.52), q(.36, 0, 1.82)], [.08 * z, .07 * z, .055 * z], 5, "gold")
    tube(k, node, [q(.36, 0, 1.80), q(.33, 0, 1.95), q(.24, 0, 2.62)], [.05 * z, .085 * z, 0], 4, "gold", flat=(1, .4))
    tube(k, node, [q(-.22, 0, 1.26), q(-.34, -.06, 1.02)], [.08 * z, .06 * z], 5, "gold")
    disc(node, q(-.36, -.16, .92), .30 * z, -polar(1, a) + V(0, 0, .2), n=9)


def a28():
    s, k, R, r = start(28)
    zones = [(-56, 56, .60, .18, .27, 3), (56, 80, 1.20, .72, .38, 4), (80, 168, 1.72, 1.18, .44, 5), (168, 192, 1.72, 1.38, .44, 5), (192, 280, 1.72, 1.18, .44, 5), (280, 304, 1.20, .72, .38, 4)]
    D0, DEP = .72, .92
    Z = bowl_stands(s, zones, D0, DEP, "marblewall", "relief", "coping", "mslab", "marblewall", "frieze", span=3)
    aisles = [96, 118, 140, 220, 242, 264, 68, 292, -36, -12, 12, 36]
    kinds = ["noble", "stout", "woman", "woman", "elder", "youth", "farmer", "noble"]
    for (a0, a1), q in Z.items():
        box = a0 == 168
        blocks_row("Wall", a0, a1, R + .003, q["h"] - .10, .54, .15, 1.15, "mslab", 1.05, .008)
        rows = q["rows"][3:] if box else q["rows"]
        o = 3 if box else 0
        crowd(s, rows, a0, a1, DEP, (.88, .88, .88, .90, .92)[o:], (.98, .97, .95, .90, .80)[o:], (2, 3, 3, 4, 4)[o:], kinds, ROMAN, (.3, .2, .2, .25, .5)[o:], aisles, 2.0, hats=9)
        for a in aisles:
            if a0 < a < a1 or a0 < a - 360 < a1:
                s.stairs(a, q["rows"], "mslab", .95)
    # 牆面：一圈拱門，拱門之間半圓柱與金盾輪流
    for a in np.arange(84, 277, 8.0):
        if abs(a - 180) >= 13:
            s.panel("Wall", a, 1.36, 0, 1.36, "arch", .010, 3)
    for i, a in enumerate(np.arange(88, 273, 8.0)):
        if abs(a - 180) < 13:
            continue
        for w, z0, z1, tl in ((.44, 0, .16, "marble"), (.32, .16, 1.24, "column"), (.44, 1.24, 1.38, "gold")):
            s.panel("Wall", a, w, z0, z1, tl, .022, 1)
        if i % 2 == 0:
            disc("Wall", polar(R - .024, a, .82), .27, -polar(1, a) + V(0, 0, .1), bulge=.02, n=10)
    # 高低交界與轉角：白石墩、金火盆
    for a, h in ((56, 1.42), (80, 2.10), (168, 2.20), (192, 2.20), (280, 2.10), (304, 1.42)):
        p = B.pier(s, a, h, 1.0, .95, "marblewall", "marble")
        band("Wall", p - V(0, 0, .02), .34, .10, 8, "gold")
        bowl(p + V(0, 0, .19), 1.30, "Props", "gold")
    for a in (-24, 24):
        bowl(B.pier(s, a, .78, .70, .60, "marblewall", "marble") + V(0, 0, .15), .95, "Props", "gold")
    for a in (92, 108, 124, 148, 212, 236, 252, 268):                 # 牆頂的金甕
        p = polar(R + .24, a, 1.76)
        tube(k, "Wall", [p + V(0, 0, z) for z in (0, .10, .24, .44, .54, .62)], [.16, .08, .21, .20, .10, .17], 7, "gold", [W(.7, .62, .6)] + [W(1, 1, 1)] * 5)
    # 皇帝包廂
    q = lambda x, y, z: polar(R, 180) + V(x, y, z)
    fl = 1.38
    block(k, "ImperialBox", frame(q(0, 1.75, 0), 180), (5.6, 2.7, fl + .02), "marblewall", "mosaic")
    for x in (-2.0, -.66, .66, 2.0):
        s.panel("ImperialBox", 180, 1.28, 0, 1.24, "arch" if abs(x) > 1 else "door", .030, 3, (1, 1, 1), x)
    for x in (-2.68, -1.34, 0, 1.34, 2.68):
        s.panel("ImperialBox", 180, .26, 0, 1.30, "column", .040, 1, (1, 1, 1), x)
    s.panel("ImperialBox", 180, 5.5, 1.20, 1.44, "frieze", .046, 8)
    k.poly("ImperialBox", [q(-.7, .62, fl + .03), q(.7, .62, fl + .03), q(.7, 2.9, fl + .03), q(-.7, 2.9, fl + .03)], Q, "carpet")
    for x in np.arange(-2.6, 2.7, .52):
        p = q(x, .30, fl)
        tube(k, "ImperialBox", [p, p + V(0, 0, .18), p + V(0, 0, .40)], [.06, .12, .06], 6, "marble")
    block(k, "ImperialBox", frame(q(0, .30, fl + .40), 180), (5.5, .30, .12), "gold", "gold")
    for x in (-2.45, 2.45):
        for y in (.95, 2.85):
            pillar(s, "ImperialBox", q(x, y, fl), 2.45, .20, 8, 180)
    X = np.linspace(-2.95, 2.95, 9)                                   # 篷頂：深紅加金邊
    zf = lambda x, t: fl + 2.50 + .52 * t - .10 * np.sin(np.pi * t) + .22 * np.cos(x / 2.95 * np.pi / 2)
    for i in range(8):
        odd = i % 2 == 0
        for j in range(2):
            t0, t1 = j / 2, (j + 1) / 2
            c = [(X[i], t0), (X[i + 1], t0), (X[i + 1], t1), (X[i], t1)]
            k.poly("Awning", [q(x, 1.10 + 2.1 * t, zf(x, t)) for x, t in c], [((x - X[i]) / (X[1] - X[0]), 1 - t) for x, t in c], "canvas", (.90, .12, .16) if odd else (1.0, .74, .26), face=V(0, 0, 1))
        a, b = q(X[i], 1.10, zf(X[i], 0)), q(X[i + 1], 1.10, zf(X[i + 1], 0))
        k.poly("Awning", [a - V(0, 0, .22), (a + b) / 2 - V(0, 0, .46), b - V(0, 0, .22), b, a], [(0, .5), (.5, 1), (1, .5), (1, 0), (0, 0)], "canvas", (1.0, .74, .26) if odd else (.90, .12, .16), face=V(0, -1, 0))
    disc("ImperialBox", q(0, 1.02, fl + 2.95), .50, V(0, -1, .4), n=14)
    for sg in (-1, 1):
        horn("ImperialBox", q(sg * .42, 1.06, fl + 2.82), V(sg, 0, 0), V(0, 0, 1), 1.0, .11, 6)
    block(k, "ImperialBox", frame(q(0, 1.20, fl), 180), (1.0, .7, .42), "gold", "carpet")
    block(k, "ImperialBox", frame(q(0, 1.58, fl), 180), (1.15, .18, 1.55), "gold", "gold", cham=.08)
    person(k, "ImperialBox", q(0, 1.20, fl), 180, "noble", "point", True, 0, (1.0, .95, .86), (.74, .12, .18), "laurel", 0, headtile=7, scale=1.12)
    for x, b, po, c in ((-1.35, "woman", "clap", (.98, .80, .56)), (1.35, "stout", "clap", (.96, .90, .78)), (-1.95, "noble", "rest", (.60, .72, .88)), (2.0, "elder", "rest", (.86, .74, .62))):
        person(k, "ImperialBox", q(x, .85, fl), 180, b, po, False, 0, c, (.80, .24, .22), "laurel" if b != "woman" else None, 0)
    for a in (171.5, 188.5):
        s.flag(polar(R - .03, a), 1.70, .74, 1.45, "flag3", a - 180, pole=False, tatter=0, wall=True)
    for a in (100, 116, 132, 148, 212, 228, 244, 260):                # 從牆頂垂下來的紅旗
        s.flag(polar(R - .03, a), 1.76, .66, 1.40, "flag3", a - 180, pole=False, tatter=0, wall=True)
    # 最上層：柱廊、廊裡的人影、金簷、紅瓦、金像
    for (a0, a1) in ((80, 168), (168, 192), (192, 280)):
        z = Z[(a0, a1)]
        e, t = z["end"] + .20, z["top"]
        segs = int(round((a1 - a0) / 4))
        sweep(k, "Stands", a0, a1, segs, [(e + 1.0, t, e + 1.0, t + 2.2, "people", 4, (1, .97, .95))], caps=False)
        sweep(k, "Stands", a0, a1, segs, [(e - .22, t + 2.2, e - .22, t + 2.56, "frieze", 2, (1, 1, 1)), (e - .30, t + 2.56, e - .22, t + 2.70, "gold", 1, (1, 1, 1)), (e - .34, t + 2.68, e + 1.5, t + 3.15, "roof", 2, (1, 1, 1)), (e + 1.5, t + 3.15, e + 1.52, 0, "marblewall", 3, (.85, .82, .82))], caps=False)
        for a in np.arange(a0 + 2, a1, 8.0):
            pillar(s, "Stands", polar(e + .08, a, t), 2.22, .23, 7)
    for i, a in enumerate((86, 106, 128, 150, 210, 232, 254, 274)):
        z = Z[(80, 168)]
        statue(s, "Stands", polar(z["end"] + .12, a, z["top"] + 2.74), a, 1.15, 1 if a < 180 else -1)
    for a in (62, 74, 286, 298):
        z = Z[(56, 80) if a < 180 else (280, 304)]
        pillar(s, "Stands", polar(z["end"] + .25, a, z["top"]), 1.7, .20, 7)
        bowl(polar(z["end"] + .25, a, z["top"] + 1.86), .9, "Stands", "gold")
    # 遮陽布：紅白長布條
    for a0, a1 in ((88, 113), (121, 146), (214, 239), (247, 272)):
        z = Z[(80, 168)]
        n = 7
        A = np.linspace(a0, a1, n + 1)
        r0, r1, zt = R + 3.45, z["end"] - .05, z["top"] + 2.35
        ff = lambda t, a, e: polar(r0 + (r1 - r0) * t + (.24 if e else 0) * (1 - t), a, zt - .70 * (1 - t) - .24 * np.sin(np.pi * t))
        for i in range(n):
            for j in range(3):
                t0, t1 = j / 3, (j + 1) / 3
                c = [(t0, i), (t0, i + 1), (t1, i + 1), (t1, i)]
                k.poly("Awning", [ff(t, A[m], m % 2) for t, m in c], [(m - i, 1 - t) for t, m in c], "canvas", (.92, .16, .18) if i % 2 == 0 else (1.0, .94, .80), face=V(0, 0, 1))
            a, b = ff(0, A[i], i % 2), ff(0, A[i + 1], (i + 1) % 2)
            k.poly("Awning", [a, b, (a + b) / 2 - V(0, 0, .30)], [(0, 0), (1, 0), (.5, 1)], "canvas", (1.0, .76, .30), face=-polar(1, A[i]))
        for a in A[::2]:
            tube(k, "Awning", [polar(r0 - .02, a, zt - .72), polar(r1 + .3, a, zt + .1)], [.03, .03], 3, "gold", (.9, .8, .7))
    # 場外
    for a in np.arange(-48, 49, 16.0):
        if abs(a) > 1:
            pillar(s, "Props", polar(R + 5.2, a), 1.5 if a % 32 else 2.1, .24, 7)
    for a, rr in ((24, 6.6), (-24, 6.6), (56, 6.0), (-56, 6.0), (8, 6.8), (-8, 6.8)):
        cypress(polar(R + rr, a), 1.0)
    for a in (0, 40, -40):
        bush(polar(R + 6.0, a), 1.1)
    for a in (4, -4, 20, -20, 36, -36):
        s.pot(polar(R + 4.7, a), 1.6)
    scraps(110, PETALS, .85, (.07, .12), 3.4, 5)
    return s


for d in ARGS:
    parts.write({16: a16, 20: a20, 24: a24, 28: a28}[d]())
