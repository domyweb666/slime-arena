"""組網格用的小工具：多邊形收集、方塊、管子、繞圓心的掃描、觀眾。純 numpy。"""
import numpy as np
from arena_common import *

rng = np.random.default_rng(20261224)


def seed(n):
    global rng
    rng = np.random.default_rng(n)


def V(*a):
    return np.array(a, dtype=np.float64)


def uvt(tile, uv, inset=3.0):
    """格子內 0..1（v 由上往下）換成整張圖的 0..1，往內縮幾個像素避免縮圖時染到隔壁"""
    x, y, w, h = TILE[tile]
    uv = np.clip(np.asarray(uv, dtype=np.float64), 0, 1)
    return np.stack([(x + inset + uv[:, 0] * (w - 2 * inset)) / ATLAS, (y + inset + uv[:, 1] * (h - 2 * inset)) / ATLAS], 1)


class Kit:
    def __init__(self):
        self.nodes = {}

    def poly(self, node, pts, uv, tile, tint=(1, 1, 1), nrm=None, alpha=0.0, face=None):
        """一個凸多邊形。tint 是 sRGB 的乘色，可以每個角不同；alpha 給程式做動態用；face＝大概要朝哪邊，反了就翻面"""
        pts = np.asarray(pts, dtype=np.float64)
        n = len(pts)
        if face is not None and np.cross(pts[1] - pts[0], pts[2] - pts[0]).dot(face) < 0:
            pts, uv = pts[::-1], list(uv)[::-1]
            tint = np.asarray(tint)[::-1] if np.ndim(tint) == 2 else tint
            alpha = alpha if np.isscalar(alpha) else np.asarray(alpha)[::-1]
        if nrm is None:
            f = np.zeros(3)
            for i in range(n):
                f += np.cross(pts[i] - pts[0], pts[(i + 1) % n] - pts[0])
            L = np.linalg.norm(f)
            if L < 1e-10:
                return
            nrm = np.repeat((f / L)[None], n, 0)
        t = np.asarray(tint, dtype=np.float64)
        if t.ndim == 1:
            t = np.repeat(t[None], n, 0)
        a = np.full(n, alpha, dtype=np.float64) if np.isscalar(alpha) else np.asarray(alpha, dtype=np.float64)
        self.nodes.setdefault(node, []).append((pts, uvt(tile, uv), t, np.asarray(nrm), a))

    def tris(self, node=None):
        return sum(len(p[0]) - 2 for k, ps in self.nodes.items() if node is None or k == node for p in ps)


Q = [(0, 1), (1, 1), (1, 0), (0, 0)]


def frame(pos, deg, tilt=0.0):
    """站在圓周上的座標：x 沿圓周、y 朝外、z 朝上"""
    a = np.radians(deg)
    r = V(np.sin(a), -np.cos(a), 0)
    t = V(-np.cos(a), -np.sin(a), 0)  # 面朝外時的右手邊
    M = np.stack([t, r, V(0, 0, 1)], 1)
    if tilt:
        c, s = np.cos(tilt), np.sin(tilt)
        M = M @ np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return M, np.asarray(pos, dtype=np.float64)


def block(k, node, F, size, tile="stone0", top=None, tint=(1, 1, 1), jit=0.0, cham=0.0, base=0.0, bottom=False, inner_flat=False, ends=True):
    """方塊，底面中心在 F 的原點。cham＝上緣斜角；inner_flat＝朝場內那面不往內凸"""
    M, o = F
    sx, sy, sz = np.asarray(size) / V(2, 2, 1)
    top = top or tile
    c = []
    for z, s in ((base, 1.0),) + (((sz - cham, 1.0), (sz, 0)) if cham else ((sz, 1.0),)):
        ring = []
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            ex, ey = (sx - (cham if s == 0 else 0)), (sy - (cham if s == 0 else 0))
            j = rng.uniform(-jit, jit, 3) * V(sx * 2, sy * 2, sz) if jit else 0
            p = V(x * ex, y * ey, z) + j
            if inner_flat and y < 0:
                p[1] = max(p[1], -sy)
            if z == base:
                p[2] = base
            ring.append(o + M @ p)
        c.append(ring)
    rows = len(c)
    for r in range(rows - 1):
        v0, v1 = 1 - r / max(rows - 1, 1) * (.8 if rows > 2 else 1), (0 if r == rows - 2 and rows == 2 else 1 - .8 if r == 0 else 0)
        for i in range(4):
            if not ends and i in (1, 3):
                continue
            j = (i + 1) % 4
            k.poly(node, [c[r][i], c[r][j], c[r + 1][j], c[r + 1][i]], [(0, v0), (1, v0), (1, v1), (0, v1)], tile, tint)
    k.poly(node, c[-1], Q, top, tint)
    if bottom:
        k.poly(node, c[0][::-1], Q, tile, tint)


def beam(k, node, a, b, w, h, tile="plank0", tint=(1, 1, 1), jit=.06):
    """a 到 b 的木條，貼圖順著長邊"""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    L = np.linalg.norm(d)
    x = d / L
    up = V(0, 0, 1) if abs(x[2]) < .9 else V(0, 1, 0)
    y = np.cross(up, x)
    y /= np.linalg.norm(y)
    z = np.cross(x, y)
    R = []
    for p in (a, b):
        R.append([p + y * (sy * w / 2 * (1 + rng.uniform(-jit, jit))) + z * (sz * h / 2 * (1 + rng.uniform(-jit, jit))) for sy, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for i in range(4):
        j = (i + 1) % 4
        k.poly(node, [R[0][i], R[0][j], R[1][j], R[1][i]], [(0, 1), (0, 0), (1, 0), (1, 1)], tile, tint)
    k.poly(node, R[0][::-1], Q, "logend", tint)
    k.poly(node, R[1], Q, "logend", tint)


def tube(k, node, pts, rad, n=6, tile="log", tint=(1, 1, 1), smooth=True, cap=None, phase=0.0, urep=1.0, alpha=0.0, flat=(1, 1), side=None, vr=None):
    """沿著 pts 的管子；rad 可以是 0（收尖）。cap＝頂面用哪一格。flat＝截面兩軸的比例"""
    pts = [np.asarray(p, float) for p in pts]
    tints = np.asarray(tint, float)
    if tints.ndim == 1:
        tints = np.repeat(tints[None], len(pts), 0)
    rows = []
    x = side
    L = np.concatenate([[0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(pts, pts[1:])])])
    vv = 1 - L / max(L[-1], 1e-6) if vr is None else np.asarray(vr, float)
    for i, p in enumerate(pts):
        d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        d = d / max(np.linalg.norm(d), 1e-9)
        if x is None:
            x = np.cross(V(0, 1, 0) if abs(d[1]) < .9 else V(1, 0, 0), d)
        x = x - d * x.dot(d)
        x = x / np.linalg.norm(x)
        y = np.cross(d, x)
        ring, nr = [], []
        for j in range(n):
            a = 2 * np.pi * (j + phase) / n
            e = x * np.cos(a) * flat[0] + y * np.sin(a) * flat[1]
            ring.append(p + e * rad[i])
            nr.append(x * np.cos(a) / flat[0] + y * np.sin(a) / flat[1])
        rows.append((ring, nr))
    al = np.full(len(pts), alpha) if np.isscalar(alpha) else np.asarray(alpha)
    for i in range(len(pts) - 1):
        (a, na), (b, nb) = rows[i], rows[i + 1]
        sl = (rad[i] - rad[i + 1]) / max(L[i + 1] - L[i], 1e-6)
        d = (pts[i + 1] - pts[i]) / max(L[i + 1] - L[i], 1e-9)
        for j in range(n):
            q = (j + 1) % n
            u0, u1 = (j / n * urep) % 1.0001, ((j + 1) / n * urep) % 1.0001
            if u1 < u0:
                u1 = u0 + urep / n
            P, U, N, T = [a[j], a[q], b[q], b[j]], [(u0, vv[i]), (u1, vv[i]), (u1, vv[i + 1]), (u0, vv[i + 1])], [na[j], na[q], nb[q], nb[j]], [tints[i], tints[i], tints[i + 1], tints[i + 1]]
            A = [al[i], al[i], al[i + 1], al[i + 1]]
            if rad[i + 1] <= 1e-6:
                P, U, N, T, A = P[:3], U[:2] + [((u0 + u1) / 2, vv[i + 1])], N[:2] + [N[2] + N[3]], T[:3], A[:3]
            elif rad[i] <= 1e-6:
                P, U, N, T, A = [P[0], P[2], P[3]], [((u0 + u1) / 2, vv[i])] + U[2:], [N[0] + N[1]] + N[2:], [T[0], T[2], T[3]], [A[0], A[2], A[3]]
            NN = None
            if smooth:
                NN = np.array([m + d * sl for m in N])
                NN = NN / np.linalg.norm(NN, axis=1)[:, None]
            k.poly(node, P, U, tile, T, NN, A)
    if cap:
        ring = rows[-1][0]
        k.poly(node, ring, [(.5 + .48 * np.cos(2 * np.pi * j / n), .5 + .48 * np.sin(2 * np.pi * j / n)) for j in range(n)], cap, tints[-1], None, al[-1])


def sweep(k, node, a0, a1, segs, prof, caps=True, capt="mason"):
    """把剖面繞圓心掃一段。prof 每段：(r0,z0, r1,z1, 貼圖格, 一格橫跨幾段, 乘色)，由內往外、由下往上寫"""
    A = np.linspace(a0, a1, segs + 1)
    for r0, z0, r1, z1, tile, span, tint in prof:
        for i in range(segs):
            q = (segs - 1 - i) % span
            c = polar(1, (A[i] + A[i + 1]) / 2)
            out = (V(0, 0, 1) - c * .2) if r1 - r0 > abs(z1 - z0) else (-c if z1 > z0 else c)
            k.poly(node, [polar(r0, A[i], z0), polar(r0, A[i + 1], z0), polar(r1, A[i + 1], z1), polar(r1, A[i], z1)],
                   [((q + 1) / span, 1), (q / span, 1), (q / span, 0), ((q + 1) / span, 0)], tile, tint, face=out)
    if caps:
        for a, sg in ((a0, 1), (a1, -1)):
            for r0, z0, r1, z1, tile, span, tint in prof:
                if r1 - r0 > .05:
                    p = [polar(r0, a, 0), polar(r1, a, 0), polar(r1, a, z1), polar(r0, a, z0)]
                    w = min((r1 - r0) / 2.4, 1)
                    h = min(max(z0, z1) / 1.2, 1)
                    out = polar(1, a + 90) * -sg
                    k.poly(node, p, [(0, 1), (w, 1), (w, 1 - h), (0, 1 - h)], capt, tint, face=out)


# ================= 觀眾：一般人的身材 =================
# 體型：肩寬、胸、腰、臀（寬、厚）、下擺長度、駝背、身高倍率
BODY = {
    "farmer": dict(sh=.195, ch=(.175, .12), wa=(.155, .115), hi=(.17, .125), hem=.52, hem_r=.225, bend=.02, k=1.0),
    "stout": dict(sh=.215, ch=(.215, .175), wa=(.265, .245), hi=(.245, .215), hem=.42, hem_r=.29, bend=-.03, k=.97),
    "woman": dict(sh=.155, ch=(.145, .125), wa=(.115, .095), hi=(.175, .14), hem=.05, hem_r=.27, bend=.0, k=.94),
    "elder": dict(sh=.165, ch=(.155, .13), wa=(.15, .13), hi=(.165, .13), hem=.10, hem_r=.23, bend=.13, k=.90),
    "youth": dict(sh=.15, ch=(.13, .10), wa=(.12, .095), hi=(.13, .10), hem=.55, hem_r=.18, bend=.0, k=.70),
    "noble": dict(sh=.19, ch=(.185, .14), wa=(.18, .15), hi=(.19, .15), hem=.06, hem_r=.27, bend=.0, k=1.02),
}
SKINS = [(1.0, 1.0, 1.0), (.94, .88, .84), (.80, .68, .62), (1.0, .96, .94)]
HEADS = {"farmer": (0, 1, 5, 7), "stout": (1, 7, 5), "woman": (2, 6), "elder": (3, 3, 7), "youth": (4, 0, 2), "noble": (0, 3, 7, 1)}


def person(k, node, pos, deg, body, pose, sit, lod, cloth, cloth2, hat=None, turn=0.0, skin=None, headtile=None, scale=1.0):
    """deg＝站在圓周哪個角度（臉朝圓心）。lod 0 近看、1 前排、2 後排"""
    B = BODY[body]
    s = B["k"] * scale * rng.uniform(.96, 1.05)
    M, o = frame(pos, deg)
    M = np.stack([-M[:, 0], -M[:, 1], M[:, 2]], 1)  # y 朝場內
    c, sn = np.cos(turn), np.sin(turn)
    M = M @ np.array([[c, -sn, 0], [sn, c, 0], [0, 0, 1]])
    ph = float(rng.random())
    W = lambda p: o + M @ (np.asarray(p, float) * s)
    side = M @ V(1, 0, 0)
    n = (8, 6, 4, 4, 4)[lod]
    sk = SKINS[rng.integers(len(SKINS))] if skin is None else skin
    dark = lambda c, f: tuple(np.asarray(c) * f)
    hz = .46 if sit else .90      # 臀的高度
    lean = B["bend"] + (.05 if sit else 0) + rng.uniform(-.02, .04)
    sway = rng.uniform(-.03, .03)
    top = hz + .50                # 肩
    neck = V(sway, lean, top + .05)
    # 身體
    rings = [(V(0, 0, hz - .04), B["hi"], .62), (V(sway * .4, lean * .3, hz + .17), B["wa"], .82), (V(sway * .8, lean * .7, hz + .36), B["ch"], .95),
             (V(sway, lean, top - .015), (B["sh"], B["ch"][1] * .82), 1.05), (neck, (.055, .055), 1.0)]
    if lod >= 1:
        rings = [rings[0], rings[2], rings[3], rings[4]] if lod < 3 else [rings[0], rings[3], rings[4]] if lod == 3 else [rings[0], rings[3]]
    if not sit and lod < 4:
        hr = B["hem_r"]
        rings = [(V(0, .0, B["hem"]), (hr, hr * .82), .50)] + rings
    _loft(k, node, W, M, rings, n, "cloth", cloth, ph)
    # 腿
    if sit:
        # 大腿上的布：從臀往前到膝蓋，再垂下來
        w = B["hi"][0] * 1.02
        drop = (.30 if lod == 0 else .14) if B["hem"] > .3 else .06
        P = [(V(0, .02, hz + .10), .52), (V(0, .44, hz + .06), .90), (V(0, .50, drop), .55)]
        L = [[p + V(-w * (1 + .1 * i), 0, 0), p + V(w * (1 + .1 * i), 0, 0)] for i, (p, _) in enumerate(P)]
        for i in range(2):
            k.poly(node, [W(L[i][1]), W(L[i][0]), W(L[i + 1][0]), W(L[i + 1][1])], [(1, i * .5), (0, i * .5), (0, i * .5 + .5), (1, i * .5 + .5)], "cloth",
                   [dark(cloth, P[i][1])] * 2 + [dark(cloth, P[i + 1][1])] * 2, None, ph, face=M @ V(0, .3, 1))
        if lod < 2:
            for x, z in ((-1, 0), (1, 1)):
                q = [W(L[0][z]), W(L[1][z]), W(L[2][z]), W(V(x * w, .05, drop))]
                k.poly(node, q if x < 0 else q[::-1], [(0, 0), (.5, 0), (.5, 1), (0, 1)], "cloth", dark(cloth, .5), None, ph)
        if lod == 0:
            for x in (-.09, .09):
                tube(k, node, [W((x, .46, .32)), W((x, .44, .05)), W((x, .56, .02))], [.05 * s, .036 * s, .03 * s], 4, "skin", [dark(sk, .75), dark(sk, .6), (.45, .34, .3)], alpha=ph)
    elif B["hem"] > .3 and lod < 2:
        for x in (-.085, .085):
            tube(k, node, [W((x, 0, B["hem"] + .06)), W((x, 0, .07)), W((x, .12, .03))], [.062 * s, .042 * s, .035 * s], 4, "skin", [dark(sk, .6), dark(sk, .75), (.45, .34, .3)], alpha=ph)
    # 斜披的布或圍裙
    if cloth2 is not None and lod < 2:
        m = -1 if rng.random() < .5 else 1
        ax, ay = B["ch"][0], B["ch"][1]
        P = [(m * B["sh"] * .75, lean - ay * .7, top + .02), (m * B["sh"] * .62, lean + ay * .75, top + .015), (m * .02, lean * .8 + ay + .012, hz + .30), (-m * B["wa"][0] * .85, .75 * B["wa"][1] + .035, hz + .06)]
        ww = V(m * .065, 0, .05)
        for i in range(3):
            a, b = V(*P[i]), V(*P[i + 1])
            q = [W(a - ww * .6), W(b - ww), W(b + ww), W(a + ww * .6)]
            k.poly(node, q, [(0, i / 3), (0, (i + 1) / 3), (1, (i + 1) / 3), (1, i / 3)], "cloth", np.asarray(cloth2) * .84, None, ph, face=M @ (V(0, .5, 1) if i == 0 else V(0, 1, .2)))
    # 手臂
    sx = B["sh"]
    zs = top - .05
    f = rng.uniform(-.05, .05)
    up = lambda m: ((m * (sx + .10), lean + .02, zs + .20 + f), (m * (sx + .07), lean + .10, zs + .47 + f))
    arms = {
        "cheer": (up(-1), up(1)),
        "fist": (up(-1), ((sx + .15, lean - .03, zs - .20), (sx * .8, lean + .12, zs - .30))),
        "clap": (((-sx - .06, lean + .10, zs - .20), (-.03, lean + .33, zs - .06 + f)), ((sx + .06, lean + .10, zs - .20), (.03, lean + .33, zs - .04 + f))),
        "point": (((-sx - .05, lean + .20, zs - .02), (-sx - .02, lean + .46, zs + .06)), ((sx + .08, lean, zs - .24), (sx * .7, lean + .22, zs - .36))),
        "cup": (((-sx - .08, lean + .14, zs - .08), (-.07, lean + .24, zs + .17)), ((sx + .08, lean + .14, zs - .08), (.07, lean + .24, zs + .17))),
        "rest": (((-sx - .05, lean + .04, zs - .24), (-.12, .34 if sit else lean + .16, hz + (.16 if sit else .12))), ((sx + .05, lean + .04, zs - .24), (.12, .34 if sit else lean + .16, hz + (.16 if sit else .12)))),
    }[pose]
    if rng.random() < .5:
        arms = tuple(tuple((-p[0], p[1], p[2]) for p in a) for a in arms[::-1])
    for m, (el, hd) in zip((-1, 1), arms):
        S = V(m * sx * .92, lean, zs)
        el, hd = V(*el), V(*hd)
        d = (hd - el) / np.linalg.norm(hd - el)
        fat = 1.25 if body == "stout" else 1.0
        if lod == 4:
            if hd[2] > zs:
                q = [W(S - V(0, 0, .05)), W(hd + d * .08), W(S + V(-m * .02, 0, .06))]
                k.poly(node, q, [(0, 1), (.5, 0), (1, 1)], "skin", dark(sk, .85), None, ph, face=M @ V(0, 1, .4))
        elif lod == 3:
            tube(k, node, [W(S), W(el), W(hd + d * .10)], [.055 * s * fat, .05 * s, 0], 3, "paint", [dark(cloth, .9), np.asarray(sk) * (.90, .69, .55), np.asarray(sk) * (.95, .72, .57)], alpha=ph)
        elif lod == 2:
            tube(k, node, [W(S), W(el), W(hd + d * .07)], [.052 * s * fat, .044 * s, .036 * s], 3, "paint", [dark(cloth, .9), np.asarray(sk) * (.90, .69, .55), np.asarray(sk) * (.95, .72, .57)], alpha=ph)
        else:
            tube(k, node, [W(S), W(S * .3 + el * .7)], [.060 * s * fat, .062 * s * fat], 3 if lod else 5, "cloth", [cloth, dark(cloth, .8)], alpha=ph)
            if lod:
                tube(k, node, [W(S * .3 + el * .7), W(el), W(hd + d * .09)], [.044 * s * fat, .046 * s, .038 * s], 3, "skin", [dark(sk, .8), dark(sk, .9), sk], alpha=ph)
            else:
                tube(k, node, [W(S * .3 + el * .7), W(el), W(hd), W(hd + d * .10)], [.040 * s * fat, .042 * s, .030 * s, .036 * s], 5, "skin", [dark(sk, .8), dark(sk, .9), sk, sk], cap="skin", alpha=ph)
    # 頭
    hc = V(sway * 1.2, lean + (.05 if B["bend"] > .1 else .015), top + .215)
    big = 1.18 if body == "youth" else 1.0
    ht = HEADS[body][rng.integers(len(HEADS[body]))] if headtile is None else headtile
    nod = rng.uniform(-.35, .35)
    _head(k, node, W, M, hc, big, (9, 7, 6, 5, 4)[lod], lod, "head%d" % ht, sk, ph, nod)
    if hat == "straw":
        _cone(k, node, W, M, hc + V(0, -.01, .085), [(.31 * big, -.045), (.155 * big, .0), (.105, .10), (0, .13)] if lod < 2 else [(.30 * big, -.04), (.13, .02), (0, .12)], (10, 8, 6, 5, 5)[lod], "paint", (.93, .74, .40), ph)
    elif hat == "scarf":
        _cone(k, node, W, M, hc + V(0, -.035, .0), [(.17, -.17), (.172, .02), (.12, .15), (0, .185)], (9, 7, 6, 5, 4)[lod], "cloth", cloth2 if cloth2 is not None else (.8, .7, .6), ph, cut=True)
    elif hat == "cap":
        _cone(k, node, W, M, hc + V(0, -.012, .035), [(.158, .0), (.145, .09), (0, .165)], (9, 7, 6, 5, 4)[lod], "cloth", dark(cloth, .7), ph)
    elif hat == "laurel":
        _cone(k, node, W, M, hc + V(0, -.005, .045), [(.165, .0), (.17, .05)], 9, "gold", (1, 1, 1), ph)


def _loft(k, node, W, M, rings, n, tile, tint, ph):
    A = [2 * np.pi * (j + .5) / n for j in range(n)]
    P = [[W(c + V(rx * np.cos(a), ry * np.sin(a), 0)) for a in A] for c, (rx, ry), _ in rings]
    for i in range(len(rings) - 1):
        z = rings[i + 1][0][2] - rings[i][0][2]
        for j in range(n):
            q = (j + 1) % n
            sl = (rings[i][1][0] - rings[i + 1][1][0]) / max(z, .02)
            N = np.array([M @ V(np.cos(A[x]) * rings[y][1][1], np.sin(A[x]) * rings[y][1][0], .5 * np.clip(sl, -.6, 1.6) * .15) for x, y in ((j, i), (q, i), (q, i + 1), (j, i + 1))])
            N /= np.linalg.norm(N, axis=1)[:, None]
            t0, t1 = np.asarray(tint) * rings[i][2], np.asarray(tint) * rings[i + 1][2]
            v0, v1 = 1 - i / (len(rings) - 1), 1 - (i + 1) / (len(rings) - 1)
            k.poly(node, [P[i][j], P[i][q], P[i + 1][q], P[i + 1][j]], [(j / n, v0), ((j + 1) / n, v0), ((j + 1) / n, v1), (j / n, v1)], tile, np.clip([t0, t0, t1, t1], 0, 1), N, ph)


def _head(k, node, W, M, c, big, n, lod, tile, sk, ph, yaw):
    rows = [(-.165, .055, 1.0), (-.10, .118, .84), (.02, .142, .48), (.11, .118, .22), (.165, 0, 0)] if lod < 1 else [(-.12, .10, .92), (.05, .150, .36), (.15, 0, 0)] if lod == 4 else [(-.15, .07, 1.0), (-.02, .140, .60), (.09, .125, .26), (.155, 0, 0)]
    tint = np.asarray(sk) * .5 + .5
    # 圖中間（u=.5）是臉，轉到 y 正向
    ang = [2 * np.pi * (j / n) - np.pi / 2 + yaw for j in range(n + 1)]
    R = [[c + big * V(-r * np.cos(a) * .94, r * np.sin(a) * 1.05, z) for a in ang] for z, r, _ in rows]
    for i in range(len(rows) - 1):
        for j in range(n):
            ps = [R[i][j + 1], R[i][j], R[i + 1][j], R[i + 1][j + 1]]
            us = [((j + 1) / n, rows[i][2]), (j / n, rows[i][2]), (j / n, rows[i + 1][2]), ((j + 1) / n, rows[i + 1][2])]
            if rows[i + 1][1] == 0:
                ps, us = ps[:3], us[:2] + [((j + .5) / n, 0)]
            N = np.array([M @ ((p - c) / np.linalg.norm(p - c)) for p in ps])
            k.poly(node, [W(p) for p in ps], us, tile, tint, N, ph)


def _cone(k, node, W, M, c, prof, n, tile, tint, ph, cut=False):
    """帽子、頭巾：由外圈往上收。cut＝臉那面往後退，露出臉"""
    A = [2 * np.pi * (j + .5) / n for j in range(n)]
    P = []
    for r, z in prof:
        ring = []
        for a in A:
            y = r * np.sin(a)
            if cut and z < .1:
                y = min(y, .045)
            ring.append(c + V(r * np.cos(a), y, z))
        P.append(ring)
    for i in range(len(prof) - 1):
        for j in range(n):
            q = (j + 1) % n
            v0, v1 = 1 - i / (len(prof) - 1), 1 - (i + 1) / (len(prof) - 1)
            ps = [P[i][j], P[i][q], P[i + 1][q], P[i + 1][j]]
            us = [(j / n, v0), ((j + 1) / n, v0), ((j + 1) / n, v1), (j / n, v1)]
            if prof[i + 1][0] == 0:
                ps, us = ps[:3], us[:3]
            t = np.asarray(tint)
            k.poly(node, [W(p) for p in ps], us, tile, np.clip(t * (.82 if i == 0 else 1.0), 0, 1), None, ph)
