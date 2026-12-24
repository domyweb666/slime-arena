"""四個場地共用的零件：石塊、木樁、火盆、旗桿、樹、草……以及把光影烘進頂點色。只在 Blender 裡用（要 mathutils）。

每個零件都寫進目前的場地，先呼叫 use(arena)。形狀的規則：胖一點、歪一點、同一排東西的高矮粗細都不同。
"""
import importlib.util
import os
import sys
import time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "arena")]
import a2_tilemap
import s2
import mesh_kit as mk
from mesh_kit import *

_argv, sys.argv = sys.argv, [sys.argv[0], "--"]          # 只借 2_build.py 的函式，不要它動工
_spec = importlib.util.spec_from_file_location("build2", os.path.join(HERE, "..", "arena", "2_build.py"))
B = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(B)
sys.argv = _argv
W = lambda *c: np.array(c, float)
s = k = r = None
R = 0.0


# ================= 觀眾：胖一號、頭大、衣服亮 =================
FOLK = [(.94, .48, .24), (.62, .70, .32), (.98, .80, .44), (.78, .34, .28), (.44, .62, .80), (.92, .60, .34), (.92, .86, .72)]
CITY = FOLK + [(1.0, .92, .74), (.74, .46, .64), (.96, .74, .36), (.40, .68, .60)]
ROMAN = [(1.0, .97, .88), (.98, .88, .70), (.96, .60, .38), (.86, .34, .30), (.60, .74, .88), (1.0, .92, .72), (.96, .78, .36), (.78, .54, .72), (1.0, .82, .66)]
_person, _head, _cone = mk.person, mk._head, mk._cone
for _b in mk.BODY.values():
    for _q in ("ch", "wa", "hi"):
        _b[_q] = tuple(1.18 * x for x in _b[_q])
    _b["sh"] *= 1.14
mk._head = lambda K, node, W_, M, c, big, *a: _head(K, node, W_, M, c + V(0, 0, .02), big * 1.24, *a)
mk._cone = lambda K, node, W_, M, c, prof, *a, **q: _cone(K, node, W_, M, c + V(0, 0, .045), [(x * 1.18, z * 1.12) for x, z in prof], *a, **q)
B.person = lambda *a, **q: _person(*a, **{**q, "scale": q.get("scale", 1.0) * 1.14})
person = B.person


def use(arena):
    global s, k, r, R
    s, k, R, r = arena, arena.k, arena.R, mk.rng
    B.Arena.hist, B.Arena.hc = [], []


def _fire(self, c, size=1.0):
    """火的位置與大小。畫面上的火由載入器換成會動的光，這裡只留一片撐出高度"""
    c = np.asarray(c, float)
    self.fires.append(c + V(0, 0, .3 * size))
    n = "Fire_%02d" % len(self.fires)
    self.k.poly(n, [c + V(-.12 * size, 0, 0), c + V(.12 * size, 0, 0), c + V(0, 0, .62 * size)], [(0, 1), (1, 1), (.5, 0)], "flame", (1, 1, 1), None, [0, 0, 1], face=V(0, -1, 0))
    self.k.nodes.setdefault("_pivot", {})[n] = c


B.Arena.fire = _fire


# ================= 石 =================
def chunk(node, a, rr, z, w, d, h, tint=1.0, n=7, tile=None, clamp=True, yaw=8.0, tight=1.0):
    """一塊劈出來的石頭：底大頂小、每個面的斜度都不同、頂面歪。rr＝朝場內那一面的半徑"""
    M, o = frame(polar(rr + d / 2, a, z), a + r.uniform(-yaw, yaw))
    ph, lean = r.random(), r.uniform(-.09, .09, 2) * tight
    base = []
    for j in range(n):
        u = 2 * np.pi * (j + ph + r.uniform(-.22, .22) * tight) / n
        c_, s_ = np.cos(u), np.sin(u)
        e = (abs(c_) ** 4 + abs(s_) ** 4) ** (-1 / 4) * r.uniform(.90, 1.04)
        base.append((c_ * e, s_ * e))
    tilt = r.uniform(-.14, .14, 2) * tight
    rows = []
    for t, q in ((0, .96), (.70, 1.0), (1.0, .70)):
        ring = []
        for x, y in base:
            f = q * (1 + (r.uniform(-.07, .07) if 0 < t < 1 else r.uniform(-.10, .06) if t == 1 else 0) * tight)
            zz = t * h * (1 + (tilt[0] * x + tilt[1] * y) * (t > 0)) + (r.uniform(-.07, .07) * h * tight if 0 < t < 1 else 0)
            p = o + M @ V(x * w / 2 * f + lean[0] * t, y * d / 2 * f + lean[1] * t, zz)
            if clamp:
                L = np.hypot(p[0], p[1])
                if L < R + .005:
                    p[:2] *= (R + .005) / L
            ring.append(p)
        rows.append(ring)
    t = tile or "stone%d" % r.integers(4)
    tn = np.clip(W(1, .98, .95) * tint * r.uniform(.84, 1.12), 0, 1)
    for i in range(2):
        for j in range(n):
            q = (j + 1) % n
            u0 = (j / n * 2) % 1
            u1 = min(u0 + 2 / n, 1)
            v0, v1 = ((1, .25), (.25, 0))[i]
            k.poly(node, [rows[i][j], rows[i][q], rows[i + 1][q], rows[i + 1][j]], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], t, tn)
    k.poly(node, rows[2], [(.5 + .44 * np.cos(2 * np.pi * (j + ph) / n), .5 - .44 * np.sin(2 * np.pi * (j + ph) / n)) for j in range(n)], t if tile else "stone%d" % r.integers(4), np.clip(tn * 1.12, 0, 1))


def blocks_row(node, a0, a1, rr, z, d, h, wid, tile, tint=1.0, jit=.02, gap=.0, skip=()):
    """一排切好的石塊（牆頂壓石、城垛）：寬窄、高低、前後都差一點"""
    d_ = a0
    while d_ < a1 - .3:
        w = np.degrees(wid * r.uniform(.72, 1.28) / (rr + d / 2))
        if a1 - d_ - w < w * .5:
            w = a1 - d_
        m = d_ + w / 2
        d_ += w + np.degrees(gap / rr)
        if any(abs((m - q + 180) % 360 - 180) < e for q, e in skip):
            continue
        hh = h * r.uniform(1 - jit * 5, 1 + jit * 5)
        block(k, node, frame(polar(rr + d / 2 + r.uniform(0, jit), m, z), m + r.uniform(-.6, .6)), (np.radians(w) * (rr + d / 2) * .985, d, hh), tile, tile, np.clip(W(1, .98, .95) * tint * r.uniform(.86, 1.10), 0, 1), .012, min(.05, h * .3))


def rubble(node, p, size, tint=1.0):
    s.rock(p, size, np.clip(W(1, .98, .95) * tint * r.uniform(.85, 1.1), 0, 1), node)


# ================= 木 =================
def stake(node, a, rr, h, rad, out=.18, tint=1.0, side=0.0):
    """往外彎的胖木樁，削尖"""
    b, o, t_ = polar(rr, a), polar(1, a), polar(1, a + 90)
    P = [b, b + V(0, 0, h * .45) + o * out * .15, b + V(0, 0, h * .80) + o * out * .55 + t_ * side * .5, b + V(0, 0, h * 1.12) + o * out * 1.25 + t_ * side]
    c = np.clip(W(1, .95, .92) * tint * r.uniform(.86, 1.12), 0, 1)
    tube(k, node, P, [rad * 1.12, rad, rad * .84, 0], 6, "log", [c * .8, c, c, np.clip(c * 1.15, 0, 1)], phase=r.random(), urep=.6)


def post(node, p, h, rad, n=7, tint=1.0, bands=(), wrap=(), lean=.03, spike=False, cap="logend"):
    """粗木柱：底胖頂細、歪一點，可以加鐵箍、麻繩、尖頂"""
    p = np.asarray(p, float)
    d = V(r.uniform(-lean, lean), r.uniform(-lean, lean), 0) * h
    c = np.clip(W(1, .94, .90) * tint * r.uniform(.88, 1.1), 0, 1)
    P = [p, p + d * .45 + V(0, 0, h * .5), p + d + V(0, 0, h)]
    tube(k, node, P, [rad * 1.14, rad, rad * .95], n, "log", [c * .85, c, c], cap=cap, phase=r.random(), urep=.8)
    for z in bands:
        band(node, p + d * z / h + V(0, 0, z), rad * 1.10, .13, n + 1)
    for z in wrap:
        ropewrap(node, p + d * z / h + V(0, 0, z), rad * 1.02, .20, n)
    top = p + d + V(0, 0, h)
    if spike:
        tube(k, node, [top, top + V(0, 0, .10), top + V(0, 0, .42 + rad)], [rad * .7, rad * .8, 0], 6, "iron", (1, 1, 1))
    return top


def horn(node, p, d, up, L, rad, n=6):
    """彎角：根部粗，往上勾，越尖越亮"""
    d, up = np.asarray(d, float), np.asarray(up, float)
    P = [np.asarray(p, float) + d * L * np.sin(t * 1.5) * .62 + up * L * (1 - np.cos(t * 1.75)) * .62 for t in (0, .3, .6, .85, 1)]
    tube(k, node, P, [rad, rad * .88, rad * .62, rad * .32, 0], n, "bone", [W(.55, .5, .5), W(.75, .7, .66), W(.95, .9, .82), W(1, 1, .92), W(1, 1, 1)])


def ropewrap(node, p, rad, h=.16, n=7):
    p = np.asarray(p, float)
    tube(k, node, [p - V(0, 0, h / 2), p - V(0, 0, h * .2), p + V(0, 0, h * .2), p + V(0, 0, h / 2)], [rad, rad * 1.16, rad * 1.16, rad], n, "rope", (1, .94, .86))


def band(node, p, rad, h=.12, n=8, tile="iron"):
    p = np.asarray(p, float)
    tube(k, node, [p - V(0, 0, h / 2), p + V(0, 0, h / 2)], [rad, rad], n, tile, (1, 1, 1))


def disc(node, c, rad, face, tile="shield", n=12, tint=(1, 1, 1), bulge=.12):
    """掛著的圓盾：中間鼓起來。face＝朝哪邊"""
    c, f = np.asarray(c, float), np.asarray(face, float) / np.linalg.norm(face)
    x = np.cross(V(0, 0, 1), f)
    x /= np.linalg.norm(x)
    y = np.cross(f, x)
    A = 2 * np.pi * np.arange(n) / n
    ring = [c + (x * np.cos(t) + y * np.sin(t)) * rad for t in A]
    uv = [(.5 + .48 * np.cos(t), .5 - .48 * np.sin(t)) for t in A]
    top = c + f * rad * bulge * 2
    for j in range(n):
        q = (j + 1) % n
        k.poly(node, [ring[j], ring[q], top], [uv[j], uv[q], (.5, .5)], tile, tint, face=f)


# ================= 火盆、旗 =================
def bowl(p, z=1.0, node="Props", metal="iron", horns=True, size=1.75, n=9):
    """火盆：外翻的盆沿、盆裡一層炭火（比盆沿低，火才像從裡面冒出來）、五根彎角"""
    c = np.asarray(p, float)
    tube(k, node, [c - V(0, 0, .16) * z, c, c + V(0, 0, .20) * z, c + V(0, 0, .28) * z], [.10 * z, .27 * z, .35 * z, .36 * z], n, metal, [W(.55, .55, .65), W(.8, .8, .9), W(1, 1, 1), W(1, .95, .9)])
    A = 2 * np.pi * np.arange(n) / n
    rim, coal = [c + V(np.cos(t) * .36 * z, np.sin(t) * .36 * z, .28 * z) for t in A], [c + V(np.cos(t) * .27 * z, np.sin(t) * .27 * z, .15 * z) for t in A]
    for j in range(n):
        q = (j + 1) % n
        k.poly(node, [rim[j], rim[q], coal[q], coal[j]], [(0, 0), (1, 0), (1, 1), (0, 1)], metal, W(.9, .6, .45), face=-V(np.cos(A[j]), np.sin(A[j]), -.6))
    k.poly(node, coal, [(.5 + .45 * np.cos(t), .5 + .45 * np.sin(t)) for t in A], "ember", (1, 1, 1), face=V(0, 0, 1))
    if horns:
        for i in range(5):
            a = i * 1.2566
            d = V(np.cos(a), np.sin(a), 0)
            tube(k, node, [c + d * .31 * z + V(0, 0, .14) * z, c + d * .45 * z + V(0, 0, .38) * z], [.06 * z, 0], 4, "bone" if metal == "iron" else metal, (1, .95, .9))
    s.fire(c + V(0, 0, .17) * z, size * z)


def brazier(p, z=1.0, h=.75, node="Props", metal="iron"):
    """三隻彎爪撐著的火盆"""
    p = np.asarray(p, float)
    c = p + V(0, 0, h)
    for i in range(3):
        a = i * 2.094 + .5
        d = V(np.cos(a), np.sin(a), 0)
        tube(k, node, [c + d * .16 * z, c + d * .34 * z - V(0, 0, h * .35), p + d * .20 * z + V(0, 0, h * .15), p + d * .42 * z], [.055 * z, .07 * z, .055 * z, 0], 4, metal, (.85, .82, .9))
    bowl(c, z, node, metal)


def banner(p, h, w, ln, tile, yaw, pole="log", horns=True, tatter=.42, belly=.22, node="Props", rad=.12):
    """旗桿：下粗上細、橫桿（彎角或金桿）、尖矛頭"""
    b = np.asarray(p, float)
    y = np.radians(yaw)
    ax = V(np.cos(y), np.sin(y), 0)
    tube(k, node, [b, b + V(0, 0, h * .5), b + V(0, 0, h + .25)], [rad, rad * .75, rad * .6], 6, pole, (.95, .88, .86) if pole == "log" else (1, 1, 1))
    tip = "iron" if horns else "gold"
    tube(k, node, [b + V(0, 0, h + .22), b + V(0, 0, h + .36), b + V(0, 0, h + .85)], [.06, .13, 0], 5, tip, (1, 1, 1))
    if horns:
        ropewrap(node, b + V(0, 0, h), rad * .85, .24)
        for sg in (-1, 1):
            horn(node, b + V(0, 0, h - .02) + ax * sg * .05, ax * sg, V(0, 0, 1), w * .92, .08, 5)
    else:
        q = b + V(0, 0, h - .04)
        tube(k, node, [q - ax * w * .62, q - ax * w * .56, q + ax * w * .56, q + ax * w * .62], [0, .055, .055, 0], 5, tip, (1, 1, 1))
        band(node, b + V(0, 0, h), rad * .9, .16, 7, tip)
    s.flag(b, h - .06, w, ln, tile, yaw, pole=False, tatter=tatter, belly=belly)


# ================= 植物 =================
def vine(node, pts, rad=.05, leaves=6):
    pts = [np.asarray(p, float) for p in pts]
    tube(k, node, pts, [rad * (1 - .7 * i / (len(pts) - 1)) for i in range(len(pts))], 4, "vine", (.9, .95, .8))
    for i in range(leaves):
        q = (i + .5) / leaves * (len(pts) - 1)
        j = int(q)
        p = pts[j] + (pts[j + 1] - pts[j]) * (q - j)
        a, L = r.uniform(0, 6.28), r.uniform(.15, .25)
        d = V(np.cos(a), np.sin(a), .25)
        w = V(-np.sin(a), np.cos(a), 0) * L * .42
        k.poly(node, [p, p + d * L * .45 - w, p + d * L, p + d * L * .45 + w], [(.2, .2), (.4, .3), (.5, .6), (.3, .5)], "leaf", [W(.7, .75, .6), W(1, 1, .9), W(1, 1, .8), W(1, 1, .9)], face=V(0, -.2, 1))


def ivy(node, a0, ln, z, amp=.16, rr=None, leaves=11, inner=.30):
    """沿著牆頂爬的藤"""
    P = [polar((rr or R + .28) + inner * np.sin(q * 1.3 + a0), a0 + ln * q / 7, z + amp * np.sin(q * 1.9 + a0)) for q in range(8)]
    P[0][2] = P[-1][2] = .1
    vine(node, P, .06, leaves)


def canopy(node, c, rad, layers=3, n=10, tint=1.0, droop=.55, tall=1.0):
    """一球樹冠：由下往上幾層往外垂的尖葉裙"""
    c = np.asarray(c, float)
    for L in range(layers):
        f = 1 - L / layers * .62
        z0 = c + V(0, 0, rad * (.10 + .52 * L) * tall)
        ph = r.random()
        m = max(n - L * 2, 6)
        for j in range(m):
            a = 2 * np.pi * (j + ph + r.uniform(-.18, .18)) / m
            d = V(np.cos(a), np.sin(a), 0)
            t = V(-np.sin(a), np.cos(a), 0)
            L1 = rad * f * r.uniform(.82, 1.18)
            hw = L1 * np.pi / m * 1.45
            b = z0 + V(0, 0, rad * .34 * tall)
            ml, mr = z0 + d * L1 * .60 - t * hw + V(0, 0, rad * .02), z0 + d * L1 * .60 + t * hw + V(0, 0, rad * .02)
            mm = z0 + d * L1 * .62 + V(0, 0, rad * .20)
            tip = z0 + d * L1 - V(0, 0, rad * droop * r.uniform(.4, 1.0))
            u, v = r.random() * .5, r.random() * .45
            g = tint * (.55 + .24 * L) * r.uniform(.86, 1.12)
            c0, c1, c2 = np.clip(W(.55, .62, .6) * g, 0, 1), np.clip(W(.92, .98, .82) * g, 0, 1), np.clip(W(1.25, 1.2, .8) * g, 0, 1)
            nn = lambda q: (q * .8 + V(0, 0, .75))
            for (e, sg) in ((ml, -1), (mr, 1)):
                P = [b, e, tip, mm]
                k.poly(node, P, [(u + .25, v), (u + .25 + .25 * sg, v + .3), (u + .25, v + .52), (u + .25, v + .28)], "leaf", [c0, c1, c2, c1],
                       np.array([V(0, 0, 1), nn(d + t * sg * .5), nn(d), nn(d)]), face=V(0, 0, 1) + d * .5)


def tree(p, z=1.0, balls=5):
    """歪脖子老樹：樹幹扭、樹根爬出來、好幾球樹冠"""
    p = np.asarray(p, float)
    a = r.uniform(0, 6.28)
    d = V(np.cos(a), np.sin(a), 0)
    T = [p, p + V(0, 0, .7) * z + d * .22 * z, p + V(0, 0, 1.5) * z - d * .10 * z, p + V(0, 0, 2.3) * z + d * .15 * z]
    tube(k, "Props", T, [.42 * z, .27 * z, .24 * z, .16 * z], 7, "log", (.86, .80, .82))
    for i in range(4):
        q = a + i * 1.57 + r.uniform(-.3, .3)
        e = V(np.cos(q), np.sin(q), 0)
        tube(k, "Props", [p + V(0, 0, .42) * z + e * .18 * z, p + e * .5 * z + V(0, 0, .14) * z, p + e * .95 * z - V(0, 0, .03)], [.16 * z, .12 * z, 0], 5, "log", (.8, .74, .78))
    for dx, dy, dz, q in ((0, 0, 2.5, 1.35), (1.05, -.3, 1.9, 1.0), (-1.0, .15, 2.0, 1.05), (.1, -1.05, 1.75, .95), (-.2, .9, 2.0, .9))[:balls]:
        canopy("Props", p + V(dx, dy, dz) * z, q * z, 3, 9, r.uniform(.85, 1.08))


def cypress(p, z=1.0):
    """細高的柏樹"""
    p = np.asarray(p, float)
    tube(k, "Props", [p, p + V(0, 0, .6) * z], [.20 * z, .16 * z], 6, "log", (.8, .74, .74))
    for i, (h, q) in enumerate(((.35, .80), (1.15, .72), (1.95, .58), (2.7, .40))):
        canopy("Props", p + V(0, 0, h) * z, q * z, 2, 8, .80 + .07 * i, .9, 1.5)


def bush(p, z=1.0, tint=1.0):
    for i in range(2):
        a = i * 2.9 + r.random()
        canopy("Props", np.asarray(p, float) + V(np.cos(a) * .32 * z, np.sin(a) * .28 * z, .05), .62 * z * r.uniform(.8, 1.1), 3, 8, tint * r.uniform(.85, 1.05), .35)


def tuft(p, h, node="Props", dry=0.0, n=5):
    """一撮草：從同一點往外散，根暗尖亮"""
    p = np.asarray(p, float)
    g = np.array((.40, .66, .16)) * (1 - dry) + np.array((.70, .60, .24)) * dry
    for j in range(n):
        a = r.uniform(0, 6.28)
        d = V(np.cos(a), np.sin(a), 0)
        w = V(-np.sin(a), np.cos(a), 0) * h * .16
        L = h * r.uniform(.7, 1.15)
        t = p + d * L * r.uniform(.35, .85) + V(0, 0, L)
        k.poly(node, [p - w, p + w, t], [(0, 1), (1, 1), (.5, 0)], "white", [g * (.25, .32, .5), g * (.25, .32, .5), np.clip(g * 1.25, 0, 1)], np.repeat(V(0, 0, 1)[None], 3, 0), face=V(0, -1, .5))


def scraps(count, cols, inner=.5, size=(.09, .16), reach=2.6, out=7.0):
    """平貼在地上的小東西（落葉、乾草、花瓣）：牆邊多、場中央沒有"""
    for _ in range(count):
        a, rr = r.uniform(0, 360), (R - reach * r.random() ** 1.8 - .15) if r.random() < inner else R + r.uniform(1.0, out)
        p, q, L = polar(rr, a, .012), r.uniform(0, 6.28), r.uniform(*size)
        d, w = V(np.cos(q), np.sin(q), 0) * L, V(-np.sin(q), np.cos(q), 0) * L * .42
        c = np.array(cols[r.integers(len(cols))]) * r.uniform(.7, 1.1)
        up = np.repeat(V(0, 0, 1)[None], 3, 0)
        k.poly("Props", [p - d, p + w, p + d], [(0, 0), (1, 0), (1, 1)], "white", [c * .6, c, np.clip(c * 1.1, 0, 1)], up, face=V(0, 0, 1))
        k.poly("Props", [p - d, p + d, p - w], [(0, 0), (1, 0), (1, 1)], "white", [c * .45, c * .7, c * .6], up, face=V(0, 0, 1))


# ================= 雜物 =================
def hay(p, yaw, size=(1.3, .86, .72)):
    block(k, "Props", frame(p, yaw), size, "hay", "hay", (1, .96, .9), .08, .14)


def wheel(c, rad, ax, n=10):
    """木輪：厚輪圈、鐵皮、六根輻條"""
    c, f = np.asarray(c, float), np.asarray(ax, float) / np.linalg.norm(ax)
    x = np.cross(V(0, 0, 1), f)
    x /= np.linalg.norm(x)
    y = np.cross(f, x)
    P = [c + (x * np.cos(t) + y * np.sin(t)) * rad for t in np.linspace(0, 2 * np.pi, n + 1)]
    for a, b in zip(P, P[1:]):
        beam(k, "Props", a, b, .10, .13, "seatwood", (.9, .84, .8), .02)
    for i in range(3):
        t = i * np.pi / 3 + .3
        d = (x * np.cos(t) + y * np.sin(t)) * rad
        beam(k, "Props", c - d, c + d, .06, .08, "plank0", (.9, .84, .8))
    tube(k, "Props", [c - f * .12, c + f * .12], [.13, .10], 7, "iron", cap="iron")


def cart(p, yaw, load="hay"):
    """兩輪板車"""
    M, o = frame(p, yaw)
    q = lambda x, y, z: o + M @ V(x, y, z)
    for y in (-.36, 0, .36):
        beam(k, "Props", q(-1.0, y, .62), q(1.0, y, .66), .34, .08, "plank%d" % r.integers(6))
    for y in (-.52, .52):
        beam(k, "Props", q(-1.0, y, .84), q(1.0, y, .88), .08, .34, "plank%d" % r.integers(6))
        beam(k, "Props", q(.9, y * .8, .60), q(2.1, y * .8, .18), .08, .10, "plank5")
        wheel(q(-.15, y * 1.42, .52), .52, M @ V(0, 1, 0))
    if load == "hay":
        block(k, "Props", (M, q(-.3, 0, .70)), (1.2, .84, .56), "hay", "hay", (1, .96, .9), .06, .12)
    else:
        s.barrel(q(-.5, -.1, .70), .8)
        s.barrel(q(.3, .12, .70), .8)


# ================= 光影 =================
# 環境光冷、主光暖、火光重；FILL 是靠鏡頭這側補的暖反光，觀眾和立面吃得最多，不然遠側的人整個背光。
AMB, SUNC, BOUNCE, FIRE = W(.50, .52, .68), W(1.0, .86, .58), W(.16, .11, .08), W(1.25, .55, .14)
FILL, CAM = W(.34, .28, .20), V(0, -.78, .62)
CROWD_FILL, CROWD_GAIN, CROWD_LIFT = W(.62, .52, .38), 1.30, .07
B.SUN = s2.SUN


def bake(a):
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    piv = a.k.nodes.pop("_pivot", {})
    verts, tris = [], []
    for name, ps in a.k.nodes.items():
        if name.startswith("Fire"):
            continue
        for p in ps:
            b = len(verts)
            verts += [Vector(q) for q in p[0]]
            tris += [(b, b + i, b + i + 1) for i in range(1, len(p[0]) - 1)]
    bvh = BVHTree.FromPolygons(verts, tris)
    rg = np.random.default_rng(1)
    sd = -s2.SUN
    sdir = Vector(sd)
    fires = np.array(a.fires)
    out, cache, t0 = {}, {}, time.time()
    for name, ps in a.k.nodes.items():
        P, U, C, I = [], [], [], []
        crowd = name.startswith("Crowd")
        two = name.startswith("Flag") or name == "Awning"
        gold = name == "ImperialBox"
        N = 18 if crowd else 28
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
                        nd, vis = n.dot(sd), 0
                        if nd > 0 or two:
                            for _ in range(4):
                                vis += bvh.ray_cast(Vector(o + (n * .03 if nd > 0 else -n * .09)), sdir + Vector(rg.normal(0, .035, 3)), 30)[0] is None
                            vis /= 4
                        nd = nd if nd > 0 else (-.60 * nd if two else 0)
                        sky = 0.0
                        for d in B.hemi(n, N, rg):
                            if o[2] + d[2] * 3 < 0:
                                sky += .30
                                continue
                            h = bvh.ray_cast(Vector(o), Vector(d), 2.6)
                            sky += 1.0 if h[0] is None else .25 + .5 * min(h[3] / 2.6, 1)
                        sky = (sky / N) ** 1.25
                        cam = max(n.dot(CAM), 0)
                        L = AMB * sky * (.80 + .20 * n[2]) + SUNC * vis * (0 if nd <= 0 else .22 + .78 * nd) + BOUNCE * max(-n[2] * .7 + .35, 0) * .6
                        L = L + (CROWD_FILL if crowd else FILL) * cam * (.35 + .65 * sky)
                        if len(fires):
                            v = fires - o
                            ds = np.linalg.norm(v, axis=1)
                            L = L + FIRE * (np.clip(1 - ds / 2.6, 0, 1) ** 2 * np.clip((v / ds[:, None]) @ n * .7 + .3, 0, 1)).sum()
                        if crowd:
                            L = L * CROWD_GAIN + CROWD_LIFT
                        elif gold:
                            L = L * 1.22 + .05
                        cache[key] = L
                    col = lin(np.clip(tint[i], 0, 1)) * np.clip(L, 0, 1.0)
                P.append(pts[i]); U.append(uv[i]); C.append((*np.clip(col, 0, 1), al[i]))
            I += [(b, b + i, b + i + 1) for i in range(1, len(pts) - 1)]
        out[name] = (np.array(P), np.array(U), np.array(C), np.array(I))
    print("BAKE %.0fs" % (time.time() - t0))
    return out, piv


def write(a):
    """烘好存成 WORK/arena_XX.npz，並印每一類的面數"""
    g = {}
    for n in a.k.nodes:
        if n != "_pivot":
            g[n.split("_")[0]] = g.get(n.split("_")[0], 0) + a.k.tris(n)
    out, piv = bake(a)
    data = {}
    for n, arrays in out.items():
        for t, x in zip("PUCI", arrays):
            data[n + "|" + t] = x
        data[n + "|O"] = np.array(piv.get(n, (0, 0, 0)))
    np.savez(s2.WORK + "/arena_%d.npz" % a.d, **data)
    print("ARENA", a.d, "tris", sum(g.values()), g)
