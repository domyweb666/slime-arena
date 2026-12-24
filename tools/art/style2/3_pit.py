"""第三步：重搭鄉下沙坑（直徑 16），光影烘進頂點色。
用法：blender --background --python 3_pit.py    輸出 WORK/arena_16.npz

零件（boulder、stake、canopy、vine、horn、brazier、banner）都寫成函式，其他三個場地直接拿去用。
節點名、尺寸規則跟 assets/arena/README.md 一樣：牆內緣在半徑上、場內沒有立體的東西。
"""
import importlib.util
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "arena")]
import numpy as np
import s2
import arena_common as ac
ac.TILE.update(rope=ac.TILE["mosaic"], bone=ac.TILE["carpet"], vine=ac.TILE["earth"])
import mesh_kit as mk
from mesh_kit import *

sys.argv = [sys.argv[0], "--"]           # 只借 2_build.py 的函式，不要它動工
spec = importlib.util.spec_from_file_location("build2", os.path.join(HERE, "..", "arena", "2_build.py"))
B = importlib.util.module_from_spec(spec)
spec.loader.exec_module(B)
B.SUN = s2.SUN
# 環境光冷、主光暖、火光重
B.AMB, B.SUNC, B.BOUNCE, B.FIRE = np.array((.48, .50, .66)), np.array((.98, .84, .56)), np.array((.16, .11, .08)), np.array((1.25, .55, .14))

s = B.Arena(16)
k, R, r = s.k, s.R, mk.rng
W = lambda *c: np.array(c, float)


def boulder(node, a, z, w, d, h, tint=1.0, n=9, rr=None):
    """一顆胖石頭：上窄下寬、四角磨圓、每顆歪的方向不同。內側不會凸進半徑"""
    rad = (R if rr is None else rr) + d / 2
    M, o = frame(polar(rad, a, z), a + r.uniform(-5, 5))
    lean = r.uniform(-.10, .10, 2)
    rows = []
    ph = r.random() * .5
    for t, q in ((0, .92), (.35, 1.04), (.78, .92), (1.0, .60)):
        ring = []
        for j in range(n):
            u = 2 * np.pi * (j + ph) / n
            c_, s_ = np.cos(u), np.sin(u)
            e = (abs(c_) ** 3.2 + abs(s_) ** 3.2) ** (-1 / 3.2)      # 圓角方形
            p = V(c_ * e * w / 2 * q + lean[0] * t, s_ * e * d / 2 * q + lean[1] * t, t * h) * (1 + V(*r.uniform(-.055, .055, 3)))
            q_ = o + M @ p
            L = np.hypot(q_[0], q_[1])
            if L < R + .005:
                q_[:2] *= (R + .005) / L
            ring.append(q_)
        rows.append(ring)
    t = "stone%d" % r.integers(4)
    tn = np.clip(W(1, .98, .95) * tint * r.uniform(.82, 1.12), 0, 1)
    for i in range(3):
        for j in range(n):
            q = (j + 1) % n
            u0 = (j / n * 2) % 1
            k.poly(node, [rows[i][j], rows[i][q], rows[i + 1][q], rows[i + 1][j]], [(u0, 1 - i / 3), (min(u0 + 2 / n, 1), 1 - i / 3), (min(u0 + 2 / n, 1), .67 - i / 3), (u0, .67 - i / 3)], t, tn)
    k.poly(node, rows[3], [(.5 + .42 * np.cos(2 * np.pi * j / n), .5 + .42 * np.sin(2 * np.pi * j / n)) for j in range(n)], "stone%d" % r.integers(4), np.clip(tn * 1.1, 0, 1))


def stake(node, a, rr, h, rad, out=.18, tile="log", tint=1.0, side=0.0):
    """往外彎的胖木樁，削尖、尖端燻黑"""
    b = polar(rr, a)
    o, t_ = polar(1, a), polar(1, a + 90)
    P = [b, b + V(0, 0, h * .45) + o * out * .15, b + V(0, 0, h * .80) + o * out * .55 + t_ * side * .5, b + V(0, 0, h * 1.12) + o * out * 1.25 + t_ * side]
    c = np.clip(W(1, .95, .92) * tint * r.uniform(.78, 1.08), 0, 1)
    tube(k, node, P, [rad * 1.12, rad, rad * .84, 0], 6, tile, [c * .8, c, c * 1.05, c * 1.25], phase=r.random(), urep=.6)


def horn(node, p, d, up, L, rad, n=6):
    """彎角：根部粗，往上勾，越尖越亮"""
    d, up = np.asarray(d, float), np.asarray(up, float)
    P = [np.asarray(p, float) + d * L * np.sin(t * 1.5) * .62 + up * L * (1 - np.cos(t * 1.75)) * .62 for t in (0, .3, .6, .85, 1)]
    tube(k, node, P, [rad, rad * .88, rad * .62, rad * .32, 0], n, "bone", [W(.55, .5, .5), W(.75, .7, .66), W(.95, .9, .82), W(1, 1, .92), W(1, 1, 1)])


def ropewrap(node, p, rad, h=.16, n=7):
    p = np.asarray(p, float)
    tube(k, node, [p - V(0, 0, h / 2), p - V(0, 0, h * .2), p + V(0, 0, h * .2), p + V(0, 0, h / 2)], [rad * 1.0, rad * 1.16, rad * 1.16, rad * 1.0], n, "rope", (.95, .88, .8))


def band(node, p, rad, h=.12, n=8):
    p = np.asarray(p, float)
    tube(k, node, [p - V(0, 0, h / 2), p + V(0, 0, h / 2)], [rad, rad], n, "iron", (1, 1, 1))


def vine(node, pts, rad=.05, leaves=6):
    """纏在牆上的藤，兩側長葉"""
    pts = [np.asarray(p, float) for p in pts]
    tube(k, node, pts, [rad * (1 - .7 * i / (len(pts) - 1)) for i in range(len(pts))], 4, "vine", (.9, .95, .8))
    for i in range(leaves):
        q = (i + .5) / leaves * (len(pts) - 1)
        j = int(q)
        p = pts[j] + (pts[j + 1] - pts[j]) * (q - j)
        a, L = r.uniform(0, 6.28), r.uniform(.13, .22)
        d = V(np.cos(a), np.sin(a), .25)
        w = V(-np.sin(a), np.cos(a), 0) * L * .38
        k.poly(node, [p, p + d * L * .45 - w, p + d * L, p + d * L * .45 + w], [(.2, .2), (.4, .3), (.5, .6), (.3, .5)], "leaf", [W(.7, .75, .6), W(1, 1, .9), W(1, 1, .8), W(1, 1, .9)], face=V(0, -.2, 1))


def canopy(node, c, rad, layers=3, n=10, tint=1.0, droop=.55):
    """一球樹冠：由下往上幾層往外垂的尖葉裙，邊緣自然參差"""
    c = np.asarray(c, float)
    for L in range(layers):
        f = 1 - L / layers * .62
        z0 = c + V(0, 0, rad * (.10 + .52 * L))
        ph = r.random()
        m = max(n - L * 2, 6)
        for j in range(m):
            a = 2 * np.pi * (j + ph + r.uniform(-.18, .18)) / m
            d = V(np.cos(a), np.sin(a), 0)
            t = V(-np.sin(a), np.cos(a), 0)
            L1 = rad * f * r.uniform(.82, 1.18)
            hw = L1 * np.pi / m * 1.45
            b = z0 + V(0, 0, rad * .34)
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


def tree(p, z=1.0):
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
    for dx, dy, dz, q in ((0, 0, 2.5, 1.35), (1.05, -.3, 1.9, 1.0), (-1.0, .15, 2.0, 1.05), (.1, -1.05, 1.75, .95), (-.2, .9, 2.0, .9)):
        canopy("Props", p + V(dx, dy, dz) * z, q * z, 3, 9, r.uniform(.85, 1.08))


def bush(p, z=1.0):
    for i in range(2):
        a = i * 2.9 + r.random()
        canopy("Props", np.asarray(p, float) + V(np.cos(a) * .32 * z, np.sin(a) * .28 * z, .05), .62 * z * r.uniform(.8, 1.1), 3, 8, r.uniform(.85, 1.05), .35)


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


def brazier(p, z=1.0, legs=True, h=.75, node="Props"):
    """三隻彎爪撐著的火盆"""
    p = np.asarray(p, float)
    c = p + V(0, 0, h)
    if legs:
        for i in range(3):
            a = i * 2.094 + .5
            d = V(np.cos(a), np.sin(a), 0)
            tube(k, node, [c + d * .16 * z, c + d * .34 * z - V(0, 0, h * .35), p + d * .20 * z + V(0, 0, h * .15), p + d * .42 * z], [.05 * z, .06 * z, .05 * z, 0], 4, "iron", (.8, .78, .85))
    tube(k, node, [c - V(0, 0, .16) * z, c, c + V(0, 0, .20) * z, c + V(0, 0, .26) * z], [.10 * z, .27 * z, .34 * z, .29 * z], 9, "iron", [W(.6, .6, .7), W(.8, .8, .9), W(1, 1, 1), W(1, .95, .9)], cap="iron")
    for i in range(5):
        a = i * 1.2566
        d = V(np.cos(a), np.sin(a), 0)
        tube(k, node, [c + d * .31 * z + V(0, 0, .16) * z, c + d * .42 * z + V(0, 0, .34) * z], [.055 * z, 0], 4, "bone", (.95, .9, .85))
    s.fire(c + V(0, 0, .16) * z, 1.75 * z)


def banner(a, rr, h, w, ln, tile, yaw):
    """旗桿：下粗上細、彎角橫桿、尖矛頭"""
    b = polar(rr, a)
    y = np.radians(yaw)
    ax = V(np.cos(y), np.sin(y), 0)
    tube(k, "Props", [b, b + V(0, 0, h * .5), b + V(0, 0, h + .25)], [.12, .09, .07], 6, "log", (.85, .78, .78))
    tube(k, "Props", [b + V(0, 0, h + .22), b + V(0, 0, h + .36), b + V(0, 0, h + .85)], [.06, .13, 0], 5, "iron", (1, 1, 1))
    ropewrap("Props", b + V(0, 0, h), .10, .24)
    for sg in (-1, 1):
        horn("Props", b + V(0, 0, h - .02) + ax * sg * .05, ax * sg, V(0, 0, 1), w * .92, .075, 5)
    for hh in (.3, h * .5):
        band("Props", b + V(0, 0, hh), .125 - .03 * hh / h, .10, 6)
    s.flag(b, h - .06, w, ln, tile, yaw, pole=False, tatter=.42, belly=.22)


# ================= 圍牆 =================
for row in range(2):
    d = row * 3.1
    end = d + 360
    while d < end - 2:
        w = r.uniform(5.6, 9.8)
        if end - d - w < 4:
            w = end - d
        m = d + w / 2
        f = np.cos(np.radians(m - 180))                # 1＝遠側
        d += w
        if abs((m % 360) - 180) < 10.5 or (row and (f < -.15 or r.random() < .16)):
            continue
        h = r.uniform(.40, .62) if row == 0 else r.uniform(.30, .52)
        if row == 0 and f < -.3:
            h = r.uniform(.34, .50)
        boulder("Wall", m, row * .42, np.radians(w) * (R + .3) * 1.10, r.uniform(.60, .84) - .12 * row, h, 1.0)
# 牆腳掉出來的碎石（場外）
for _ in range(26):
    a = r.uniform(0, 360)
    if abs(a - 180) > 13:
        s.rock(polar(R + r.uniform(.85, 1.5), a, -.05), r.uniform(.16, .34))
# 後半圈木樁：粗細、高矮、彎度都不同，每隔一段一根大的
d, i = 78, 0
while d < 283:
    if not 166.5 < d < 193.5:
        big = i % 7 == 3
        stake("Wall", d, R + 1.02 + r.uniform(-.06, .06), r.uniform(1.95, 2.35) if big else r.uniform(1.15, 1.75), r.uniform(.24, .28) if big else r.uniform(.15, .20), r.uniform(.25, .5), side=r.uniform(-.14, .14))
        if big:
            band("Wall", polar(R + 1.07, d, .95), .285, .14, 7)
            for sg in (-1, 1):
                horn("Wall", polar(R + 1.05, d, 1.32), polar(1, d + 90) * sg * .8 - polar(1, d) * .5, V(0, 0, 1), .62, .085, 5)
        d += 3.5 if big else 2.65
    else:
        d += 2.6
    i += 1
for zz, rr in ((.62, .84), (1.06, .90)):                 # 兩道粗麻繩，在樁子之間往下垂
    for a0, a1 in ((79, 166), (194, 282)):
        A = np.arange(a0, a1, 3.5)
        P = [polar(R + rr + .02 * (q % 2), a, zz + .05 * np.sin(q * 1.1)) for q, a in enumerate(A)]
        tube(k, "Wall", P, [.065] * len(P), 5, "rope", (.95, .88, .80), vr=[(q * .5) % 1 for q in range(len(P))])
# 前半圈：矮胖的木樁加彎的橫木
for a in np.arange(-76, 77, 13.8):
    q = polar(R + 1.02, a)
    tube(k, "Wall", [q, q + V(0, 0, .5), q + V(0, 0, .82)], [.19, .16, .18], 7, "log", (.95, .88, .85), cap="logend")
    ropewrap("Wall", q + V(0, 0, .56), .17, .18)
    if a < 74:
        P = [polar(R + 1.0, a + 13.8 * t, .58 - .10 * np.sin(np.pi * t) + r.uniform(-.02, .02)) for t in (0, .33, .66, 1)]
        tube(k, "Wall", P, [.075, .085, .08, .07], 5, "log", (.9, .82, .8), urep=.5)
# 藤蔓爬過石頭
for a0, ln in ((92, 12), (118, 14), (149, 10), (205, 12), (236, 13), (263, 11), (40, 11), (-48, 12), (70, 8), (-75, 9), (4, 9)):
    P = [polar(R + .28 + .30 * np.sin(q * 1.3 + a0), a0 + ln * q / 7, .62 + .16 * np.sin(q * 1.9 + a0) + (.30 if 90 < a0 % 360 < 270 else 0)) for q in range(8)]
    P[0][2] = P[-1][2] = .1
    vine("Wall", P, .06, 11)

# ================= 大門 =================
for sg in (-1, 1):
    q = polar(R + .85, 180 + 12.2 * sg)
    tx = V(sg if q[0] * sg > 0 else -sg, 0, 0)            # 往外側
    P = [q + V(0, 0, 0), q + V(0, 0, 1.0) + tx * .16, q + V(0, 0, 2.1) + tx * .10, q + V(0, 0, 3.05) - tx * .16]
    tube(k, "Gate", P, [.40, .31, .29, .25], 8, "log", (.92, .84, .84), cap="logend")
    for i in range(5):                                      # 樹根抓住地面
        a = i * 1.2566
        e = V(np.cos(a), np.sin(a), 0)
        tube(k, "Gate", [q + e * .25 + V(0, 0, .62), q + e * .48 + V(0, 0, .22), q + e * .80], [.13, .11, 0], 5, "log", (.8, .72, .75))
    band("Gate", P[1] + V(0, 0, .1), .345, .20)
    band("Gate", P[2] + V(0, 0, .2), .315, .20)
    vine("Gate", [q + V(np.cos(t * 1.5) * .40, np.sin(t * 1.5) * .40, .25 + t * .30) + tx * .1 for t in range(9)], .07, 9)
    horn("Gate", P[3] - V(0, 0, .28), tx, V(0, 0, 1), 1.35, .17, 7)
    horn("Gate", P[2] + V(0, -.1, .15), tx * .5 + V(0, -.8, 0), V(0, 0, 1), .75, .11, 6)
    brazier(polar(R + 1.35, 180 + 20.5 * sg), 1.05, h=1.75)
    for z_ in (.9,):
        tube(k, "Props", [polar(R + 1.35, 180 + 20.5 * sg), polar(R + 1.35, 180 + 20.5 * sg, 1.65)], [.15, .11], 6, "log", (.85, .78, .78))
bx = polar(R + .85, 167.8)[0]
yy = polar(R + .85, 180)[1]
tube(k, "Gate", [V(-abs(bx) - .75, yy, 2.62), V(-abs(bx) * .5, yy, 2.42), V(0, yy, 2.36), V(abs(bx) * .5, yy, 2.42), V(abs(bx) + .75, yy, 2.62)], [.12, .23, .27, .23, .12], 7, "log", (1, .9, .86))
for x in (-abs(bx) * .98, 0, abs(bx) * .98):
    ropewrap("Gate", V(x, yy, 2.45), .10, .1)
for x in np.linspace(-1.05, 1.05, 5):                       # 橫樑下掛一排尖牙
    tube(k, "Gate", [V(x, yy - .12, 2.24), V(x, yy - .16, 1.98), V(x + .03, yy - .10, 1.72 + .10 * abs(x))], [.09, .07, 0], 5, "bone", (1, .95, .88))
c0 = V(0, yy - .27, 2.42)                                    # 門楣中央的圓盾：鐵框、銅心、尖刺
for rad, y1, tl, tn in ((.42, 0, "iron", (1, 1, 1)), (.31, -.05, "gold", (1, .95, .9)), (.14, -.11, "iron", (1, 1, 1))):
    ring = [c0 + V(np.cos(t) * rad, y1, np.sin(t) * rad) for t in np.linspace(0, 2 * np.pi, 13)[:-1]]
    k.poly("Gate", ring, [(.5 + .48 * np.cos(t), .5 - .48 * np.sin(t)) for t in np.linspace(0, 2 * np.pi, 13)[:-1]], tl, tn, face=V(0, -1, .3))
tube(k, "Gate", [c0 + V(0, -.10, 0), c0 + V(0, -.42, .06)], [.09, 0], 5, "iron")
for i in range(9):
    x = -abs(bx) * .84 + abs(bx) * 1.68 * i / 8
    stake("Gate", 0, 0, 1.0, .01) if False else None
    h = 1.62 + .16 * np.sin(i * 2.3) + .12 * r.random()
    b = V(x, yy + .02, 0)
    tube(k, "Gate", [b, b + V(0, 0, h * .85), b + V(r.uniform(-.03, .03), 0, h + .16)], [.165, .155, 0], 6, "log", np.clip(W(1, .9, .84) * r.uniform(.8, 1.1), 0, 1), phase=r.random(), urep=.6)
for z_ in (.45, 1.22):
    beam(k, "Gate", V(-abs(bx) * .92, yy - .19, z_), V(abs(bx) * .92, yy - .19, z_), .07, .20, "iron", (1, 1, 1))
    for i in range(9):
        x = -abs(bx) * .84 + abs(bx) * 1.68 * i / 8
        tube(k, "Gate", [V(x, yy - .22, z_), V(x, yy - .32, z_)], [.055, 0], 4, "gold")

# ================= 旗、火、板凳、觀眾 =================
for a, h, w, ln, t, y in ((152, 3.3, 1.35, 2.0, "flag0", 4), (208, 3.3, 1.35, 2.0, "flag0", -4), (111, 3.0, 1.15, 1.75, "flag1", 24), (249, 3.0, 1.15, 1.75, "flag1", -24), (79, 2.7, 1.0, 1.45, "flag0", 30), (281, 2.7, 1.0, 1.45, "flag0", -30)):
    banner(a, R + 1.65, h, w, ln, t, y)
for a in (131, 229, 93, 267):
    brazier(polar(R + 1.55, a), .95, h=1.25)
for a in (62, -62, 24, -24):
    brazier(polar(R + 1.42, a), .85, h=.42)
for a0, a1, rr in ((134, 148, 2.2), (212, 226, 2.2), (98, 109, 2.3), (251, 262, 2.3), (118, 128, 3.5), (232, 242, 3.5), (66, 76, 2.15), (-76, -66, 2.15), (-46, -34, 2.2), (33, 45, 2.2)):
    P = [polar(R + rr, a0 + (a1 - a0) * t, .40 - .03 * np.sin(np.pi * t)) for t in (-.06, .5, 1.06)]
    for u, v_ in zip(P, P[1:]):
        beam(k, "Stands", u, v_, .46, .13, "plank%d" % r.integers(5))
    for a in (a0 + 1.5, a1 - 1.5):
        q = polar(R + rr, a)
        tube(k, "Stands", [q, q + V(0, 0, .36)], [.24, .20], 7, "log", (.9, .82, .82))
PAL = [(.72, .42, .22), (.40, .46, .26), (.80, .62, .36), (.52, .28, .24), (.34, .42, .56), (.66, .34, .22), (.62, .56, .50)]
P = lambda a, rr, b, pose, sit, c, c2=None, hat=None, t=0.0: person(k, s.chunk(a), polar(R + rr + .2, a, 0), a, b, pose, sit, 0, PAL[c], PAL[c2] if c2 is not None else None, hat, t, scale=1.14)
for b in mk.BODY.values():                                   # 觀眾也胖一號
    for q in ("ch", "wa", "hi"):
        b[q] = tuple(1.18 * x for x in b[q])
    b["sh"] *= 1.14
P(136, 1.98, "farmer", "clap", True, 0, None, "straw"); P(140.5, 2.0, "woman", "cheer", True, 5, 2, "scarf"); P(145.5, 1.96, "stout", "fist", True, 1, 3)
P(157, 1.85, "farmer", "fist", False, 4, None, "cap"); P(214, 2.0, "elder", "cheer", True, 6, 3); P(219, 1.98, "youth", "cheer", True, 2)
P(224, 2.0, "farmer", "point", True, 3, None, "straw"); P(203, 1.9, "woman", "cup", False, 1, 6)
P(101, 2.02, "stout", "cheer", True, 2, 5, "straw"); P(106.5, 2.05, "woman", "clap", True, 4, None, "scarf", .3); P(253, 2.05, "farmer", "cheer", True, 5)
P(259, 2.03, "elder", "clap", True, 0, 6, "scarf"); P(121, 3.2, "farmer", "rest", True, 6, None, "straw", .2); P(125.5, 3.15, "woman", "rest", True, 2, 0, None, -.3)
P(234, 3.2, "stout", "fist", True, 3, 1); P(239.5, 3.2, "youth", "rest", True, 5, None, "cap")
P(117, 1.9, "youth", "cheer", False, 3); P(243.5, 1.85, "farmer", "cup", False, 0, None, "straw"); P(88, 1.9, "elder", "point", False, 6, 1, None, -.1)
P(272, 1.85, "stout", "clap", False, 1, 2, "cap"); P(68.5, 1.95, "farmer", "clap", True, 2, None, "straw"); P(74, 1.93, "youth", "point", True, 4)
P(-68.5, 1.93, "woman", "rest", True, 0, 5, "scarf"); P(-74, 1.95, "farmer", "fist", True, 6)
P(-37, 2.0, "stout", "rest", True, 5, 2, "straw"); P(-43, 2.0, "youth", "cheer", True, 1, None, "cap"); P(36, 2.0, "elder", "clap", True, 3, 6); P(42, 2.0, "woman", "fist", True, 6, 4, "scarf")
P(12, 1.75, "farmer", "clap", False, 0, None, "straw", .2); P(-9, 1.8, "youth", "point", False, 2, None, None, .2); P(-14.5, 1.85, "woman", "rest", False, 4, 0, "scarf", -.2)

# ================= 雜物、樹、草 =================
for a, rr, z in ((84, 2.7, 1.15), (87.5, 3.4, 1.15), (81.5, 3.5, 1.0), (163, 3.2, 1.1), (17, 2.8, 1.0)):
    s.barrel(polar(R + rr, a), z)
for a, rr, y, z in ((276, 3.1, 20, 0), (272, 4.0, -10, 0), (274.5, 3.5, 35, .60), (57, 3.4, 50, 0), (-57, 3.3, -30, 0), (55, 4.6, 10, 0)):
    block(k, "Props", frame(polar(R + rr, a, z), y), (1.3, .86, .72), "hay", "hay", (1, .96, .9), .08, .14)
for a, rr, z in ((-83, 2.4, 1.2), (-79.5, 2.8, .95), (95, 3.4, 1.1), (19, 2.2, .8)):
    s.pot(polar(R + rr, a), z)
for a, rr, y, z in ((-28, 2.9, 12, 1.0), (25, 3.2, -20, .85), (196, 3.4, 15, 1.0)):
    s.crate(polar(R + rr, a), y, z)
for a, rr, z in ((53, 6.2, 1.2), (-58, 5.4, 1.3), (95, 7, 1.4), (265, 6.4, 1.1), (141, 5.6, 1.0), (222, 6.4, 1.4), (70, 8.5, 1.6), (-68, 9, 1.5), (10, 4.8, .9), (-21, 5.2, 1.0), (172, 6.0, 1.2), (188, 4.8, .8)):
    s.rock(polar(R + rr, a, -.1), z)
for a, rr, z in ((62, 5.2, 1.3), (-64, 5.6, 1.4), (105, 5.4, 1.3), (253, 5.2, 1.4), (150, 4.8, 1.2), (207, 5.0, 1.3), (82, 8.0, 1.6), (277, 7.8, 1.6), (45, 5.4, 1.2), (-45, 5.4, 1.2), (30, 4.6, 1.1), (-34, 5.0, 1.1), (166, 5.2, 1.1), (195, 6.0, 1.2), (0, 4.2, 1.1)):
    bush(polar(R + rr, a), z)
for a, rr, z in ((121, 6.2, 1.0), (239, 6.4, 1.05), (157, 6.9, 1.0), (203, 7.3, 1.05), (99, 8.4, 1.1), (261, 8.6, 1.1), (136, 9.6, 1.15), (224, 10, 1.15), (180, 8.8, 1.0)):
    tree(polar(R + rr, a), z)
for _ in range(300):                                         # 牆腳的草：外側一圈、內側只貼著石頭
    a = r.uniform(0, 360)
    if abs(a - 180) < 11:
        continue
    tuft(polar(R + r.uniform(.80, 1.25), a), r.uniform(.22, .42), dry=r.random() * .5, n=4)
for _ in range(170):
    a = r.uniform(0, 360)
    if abs(a - 180) > 12 and np.sin(a * .21 + 1) + np.sin(a * .083) > -.3:
        tuft(polar(R - r.uniform(-.02, .10), a), r.uniform(.12, .22), "Wall", r.random() * .4, 3)
for _ in range(620):
    a, rr = r.uniform(0, 360), R + 2.0 + 9 * r.random() ** 1.3
    if abs(a - 180) > 9:
        tuft(polar(rr, a), r.uniform(.22, .48), dry=r.random() * .4, n=4)

for _ in range(150):                                         # 落葉：平貼在地上，牆邊和樹下多、場中央沒有
    a, rr = r.uniform(0, 360), (R - 2.6 * r.random() ** 1.8 - .15) if r.random() < .5 else R + r.uniform(1.0, 7)
    p, q, L = polar(rr, a, .012), r.uniform(0, 6.28), r.uniform(.09, .16)
    d, w = V(np.cos(q), np.sin(q), 0) * L, V(-np.sin(q), np.cos(q), 0) * L * .42
    c = np.array([(.86, .42, .10), (.66, .26, .10), (.80, .62, .16), (.46, .50, .14)][r.integers(4)]) * r.uniform(.7, 1.1)
    k.poly("Props", [p - d, p + w, p + d], [(0, 0), (1, 0), (1, 1)], "white", [c * .6, c, c * 1.1], np.repeat(V(0, 0, 1)[None], 3, 0), face=V(0, 0, 1))
    k.poly("Props", [p - d, p + d, p - w], [(0, 0), (1, 0), (1, 1)], "white", [c * .45, c * .7, c * .6], np.repeat(V(0, 0, 1)[None], 3, 0), face=V(0, 0, 1))

ppl = {n: k.tris(n) for n in k.nodes if n != "_pivot"}
out, piv = B.bake(s)
save = {}
for n, (P_, U, C, I) in out.items():
    for t, a in zip("PUCI", (P_, U, C, I)):
        save[n + "|" + t] = a
    save[n + "|O"] = np.array(piv.get(n, (0, 0, 0)))
np.savez(s2.WORK + "/arena_16.npz", **save)
g = {}
for n, c in ppl.items():
    g[n.split("_")[0]] = g.get(n.split("_")[0], 0) + c
print("ARENA tris", sum(ppl.values()), g)
