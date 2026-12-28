"""做零件的小工具（numpy）。每個零件是一串 (P, N, C, I)；C 的透明度跟 gear.glb 同一套：1 一般、.5 金屬、0 隊伍色、.85 不打光。"""
import numpy as np
from rig import between as swing, turn as spin
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)
def rgb(h, code=1.0): c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]; return np.array([*[x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c], code])

class Bag:
    """一堆面。add 進來的多邊形各自記顏色，最後 done() 依夾角決定軟硬邊。"""
    def __init__(s): s.P, s.F, s.C, s.n = [], [], [], 0
    def add(s, P, F, color):
        P = np.asarray(P, float); s.P.append(P); s.F += [([i + s.n for i in f], color[k] if isinstance(color, list) else color) for k, f in enumerate(F)]; s.n += len(P); return s
    def move(s, R=np.eye(3), t=(0, 0, 0), k=1.0): s.P = [p * k @ np.asarray(R).T + t for p in s.P]; return s
    def join(s, o): return s.add(np.concatenate(o.P), [f for f, _ in o.F], [c for _, c in o.F]) if o.P else s
    def warp(s, f): s.P = [f(p) for p in s.P]; return s
    def done(s, angle=38):
        P = np.concatenate(s.P); T, C = [], []
        for f, c in s.F:
            for k in range(1, len(f) - 1): T.append((f[0], f[k], f[k + 1])); C.append(c)
        T = np.array(T); C = np.array(C); fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); area = np.linalg.norm(fn, axis=1); ok = area > 1e-12; T, C, fn, area = T[ok], C[ok], fn[ok], area[ok]; un = fn / area[:, None]
        _, key = np.unique(np.round(P, 5), axis=0, return_inverse=True); key = key.reshape(-1); near = {}
        for i, t in enumerate(T):
            for v in t: near.setdefault(key[v], []).append(i)
        Q, N = np.empty((len(T) * 3, 3)), np.empty((len(T) * 3, 3)); lim = np.cos(np.radians(angle))
        for i, t in enumerate(T):
            for k, v in enumerate(t):
                fs = np.array(near[key[v]]); fs = fs[un[fs] @ un[i] > lim]; n = fn[fs].sum(0); Q[i * 3 + k] = P[v]; N[i * 3 + k] = n / np.linalg.norm(n)
        _, first, same = np.unique(np.round(np.c_[Q, N, np.repeat(C, 3, 0)], 4), axis=0, return_index=True, return_inverse=True)       # 一樣的點併起來
        return dict(P=Q[first], N=N[first], C=np.repeat(C, 3, 0)[first], U=np.full((len(first), 2), -1.0), I=same.reshape(-1, 3))

def lathe(rows, color, seg=20, a0=0, a1=360, close=False, sx=1, sz=1):
    """rows：[(半徑, 高)] 由下往上，或 [(半徑, 高, 顏色)]（顏色是這一列到下一列）。角度 0＝正前方(+z)，90＝左手邊(+x)。"""
    full = abs(a1 - a0) >= 360; n = seg if full else seg + 1; a = np.radians(a0 + (a1 - a0) * np.arange(n) / seg); P, F, C = [], [], []
    for r in rows: P += [(np.sin(t) * r[0] * sx, r[1], np.cos(t) * r[0] * sz) for t in a]
    for i in range(len(rows) - 1):
        for k in range(seg if full else n - 1): j = (k + 1) % n; F.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k)); c = rows[i][2] if len(rows[i]) > 2 else color; C.append(c(k) if callable(c) else c)
    if close: F += [tuple(range(n))[::-1], tuple(range((len(rows) - 1) * n, len(rows) * n))]; C += [rows[0][2] if len(rows[0]) > 2 and not callable(rows[0][2]) else color, rows[-1][2] if len(rows[-1]) > 2 else color]
    return Bag().add(P, F, C)
def shell(rows, thick, color, a0, a1, seg=16, sx=1, sz=1):
    """有厚度的一片弧（頭盔、護頸）。"""
    out = [(r[0], r[1]) for r in rows]; inn = [(r[0] - thick, r[1]) for r in rows]; b = Bag(); n = seg + 1; m = len(rows)
    A, B = lathe(out, color, seg, a0, a1, sx=sx, sz=sz), lathe(inn, color, seg, a0, a1, sx=sx, sz=sz); P = np.concatenate([A.P[0], B.P[0]]); F = [f for f, _ in A.F] + [tuple(i + n * m for i in f[::-1]) for f, _ in B.F]
    for k in range(seg): F += [(k, k + n * m, k + 1 + n * m, k + 1), ((m - 1) * n + k, (m - 1) * n + k + 1, (m - 1) * n + k + 1 + n * m, (m - 1) * n + k + n * m)]
    for i in range(m - 1): F += [(i * n, (i + 1) * n, (i + 1) * n + n * m, i * n + n * m), (i * n + seg, i * n + seg + n * m, (i + 1) * n + seg + n * m, (i + 1) * n + seg)]
    return b.add(P, F, color)
def box(x, y, z, color, bevel=.012, taper=1.0):
    """中心在原點、倒角的方塊；taper＝上面縮成幾倍。"""
    h = np.array([x, y, z]) / 2; e = min(bevel, h.min() * .8); P, F = [], []; id_ = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                for ax in range(3):
                    q = h.copy() - e; q[ax] = h[ax]; q = q * (sx, sy, sz); k = taper if sy > 0 else 1; id_[sx, sy, sz, ax] = len(P); P.append((q[0] * k, q[1], q[2] * k))
    for ax in range(3):
        u, v = [i for i in range(3) if i != ax]
        for s in (-1, 1):
            f = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)): k = [0, 0, 0]; k[ax] = s; k[u] = a; k[v] = b; f.append(id_[(*k, ax)])
            F.append(f)
        for a in (-1, 1):
            for b in (-1, 1):
                f = []
                for s, w in ((-1, u), (1, u), (1, v), (-1, v)): k = [0, 0, 0]; k[ax] = s; k[u] = a; k[v] = b; f.append(id_[(*k, w)])
                F.append(f)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1): F.append([id_[sx, sy, sz, a] for a in range(3)])
    P = np.array(P); F = [f if np.cross(P[f[1]] - P[f[0]], P[f[2]] - P[f[0]]) @ P[f].mean(0) > 0 else f[::-1] for f in F]; return Bag().add(P, F, color)
def block(x, y, z, color, bevel=.15, cap=None, back=False):
    """中心在 (0,0)、從 z=0 往 +z 長的方塊，只有前面那一圈倒角：18 面（back 連背面，20 面）。bevel 是倒角佔短邊的幾成；cap 是倒角與正面的顏色。"""
    e = min(x, y) * bevel; h = z - min(e, z * .5); a, b = x / 2, y / 2; ring = lambda a, b, z: [(-a, -b, z), (a, -b, z), (a, b, z), (-a, b, z)]
    P = ring(a, b, 0) + ring(a, b, h) + ring(a - e, b - e, z); c = color if cap is None else cap; F = [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)] + [(i + 4, (i + 1) % 4 + 4, (i + 1) % 4 + 8, i + 8) for i in range(4)] + [(8, 9, 10, 11)]; C = [color] * 4 + [c] * 5
    return Bag().add(P, F + ([(3, 2, 1, 0)] if back else []), C + ([color] if back else []))
def spike(r, h, color, seg=6):
    """沒有底的尖錐：seg 面。"""
    a = 2 * np.pi * np.arange(seg) / seg; return Bag().add(np.r_[np.c_[np.sin(a) * r, a * 0, np.cos(a) * r], [[0, h, 0]]], [(k, (k + 1) % seg, seg) for k in range(seg)], color)
def ball(rx, ry=None, rz=None, color=None, seg=14, rings=8):
    ry, rz = ry or rx, rz or rx; t = np.linspace(-np.pi / 2, np.pi / 2, rings + 1); b = lathe([(max(np.cos(a), 1e-4), np.sin(a)) for a in t], color, seg); return b.warp(lambda p: p * [rx, ry, rz])
def cone(r, h, color, seg=8): return lathe([(r, 0), (r * .02, h)], color, seg, close=True)
def tube(path, r, color, seg=8, flat=1.0, up=(0, 1, 0), cap=True):
    """沿著點走的管子；r 可以是一串；flat＜1 壓成帶子。color 可以是一串（每段一個）。"""
    path = np.asarray(path, float); n = len(path); r = np.broadcast_to(r, n); P, F, C = [], [], []
    for i in range(n):
        d = unit(path[min(i + 1, n - 1)] - path[max(i - 1, 0)]); s = np.cross(d, up); s = unit(s) if np.linalg.norm(s) > 1e-3 else np.array([1.0, 0, 0]); w = np.cross(s, d)
        for k in range(seg): a = 2 * np.pi * k / seg; P.append(path[i] + r[i] * (np.cos(a) * s * flat + np.sin(a) * w))
    for i in range(n - 1):
        for k in range(seg): j = (k + 1) % seg; F.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k)[::-1]); C.append(color[i % len(color)] if isinstance(color, list) else color)
    if cap: F += [tuple(range(seg)), tuple(range((n - 1) * seg, n * seg))[::-1]]; C += [color[0] if isinstance(color, list) else color] * 2
    P = np.array(P); return Bag().add(P, F, C)
def plate(outline, depth, color, side=None):
    """平面輪廓（x, y）往 z 擠出厚度，中心在 z=0。輪廓要逆時針、近似凸。"""
    o = np.asarray(outline, float); n = len(o); mid = o.mean(0); P = np.r_[np.c_[o, np.full(n, depth / 2)], np.c_[o, np.full(n, -depth / 2)], [[*mid, depth / 2], [*mid, -depth / 2]]]; F, C = [], []
    for k in range(n): j = (k + 1) % n; F += [(k, j, 2 * n), (j + n, k + n, 2 * n + 1), (k + n, j + n, j, k)]; C += [color, color, side if side is not None else color]
    return Bag().add(P, F, C)
def curve(points, n=24):
    """通過這些點的平滑曲線（Catmull-Rom）。"""
    p = np.asarray(points, float); p = np.r_[[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]]; out = []
    for t in np.linspace(0, len(p) - 3 - 1e-9, n): i = int(t); u = t - i; a, b, c, d = p[i:i + 4]; out.append(.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u ** 3))
    return np.array(out)
