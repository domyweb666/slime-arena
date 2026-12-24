"""做零件的小工具：鋪格點、掃管子、旋轉體、肩甲片、羽毛、毛簇、刀刃。"""
import math
from elite_common import *
from bl_parts import *

Part.rev = ()
sin, cos, pi, rad = math.sin, math.cos, math.pi, math.radians
HC = v((0, 0.006, 1.862))
RX, RY, RZ = 0.130, 0.152, 0.148


def G(P, rows, mat, par=None, out=(0, 0, 0), direction=None):
    """鋪一片格點，面朝外：out＝裡面的一點，或直接給 direction"""
    A = [[v(p) for p in r] for r in rows]
    s = 0.0
    for r in range(len(A) - 1):
        for c in range(len(A[0]) - 1):
            a, b, d, e = A[r][c], A[r][c + 1], A[r + 1][c + 1], A[r + 1][c]
            o = v(direction) if direction is not None else (a + b + d + e) / 4 - v(out)
            s += np.cross(d - a, e - b) @ o
    P.grid(A, mat, par, flip=s < 0)


def tube(P, pts, radii, mat, n=6, flat=1.0, side=None, ph=0.0):
    """沿著一串點掃出管子。radii 每點半徑，flat 壓扁倍率；mat 可以一段一種"""
    pts = [v(p) for p in pts]
    T = [unit(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]) for i in range(len(pts))]
    x = v(side) if side is not None else np.cross(T[0], (0, 0, 1) if abs(T[0][2]) < 0.9 else (1, 0, 0))
    rows, acc, L = [], [0.0], 0.0
    for i in range(1, len(pts)):
        acc.append(acc[-1] + np.linalg.norm(pts[i] - pts[i - 1]))
    rm = max(radii)
    for p, t, r in zip(pts, T, radii):
        x = unit(x - t * (x @ t))
        y = np.cross(t, x)
        rows.append([p + (x * cos(a) + y * sin(a) * flat) * r for a in (ph + 2 * pi * k / n for k in range(n + 1))])
    s = 0.0
    for i in range(len(rows) - 1):  # 朝外判斷：每段用自己的中心
        c = (pts[i] + pts[i + 1]) / 2
        a, b, d, e = rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]
        s += np.cross(d - a, e - b) @ ((a + b + d + e) / 4 - c)
    P.grid(rows, mat, lambda r, c: (c / n * 2 * pi * rm, acc[r], pi * rm, acc[-1]), flip=s < 0)
    return rows


def lathe(P, c, axis, prof, mat, n=8, ref=(0, 0, 1), sq=1.0):
    """prof＝(沿軸高度, 半徑)"""
    ax = unit(axis)
    x = v(ref) if abs(ax @ v(ref)) < 0.9 else v((1, 0, 0))
    x = unit(x - ax * (x @ ax))
    y = np.cross(ax, x)
    rows = [[v(c) + ax * h + (x * cos(a) + y * sin(a) * sq) * r for a in (2 * pi * (k + 0.5) / n for k in range(n + 1))] for h, r in prof]
    acc = [0]
    for i in range(len(prof) - 1):
        acc.append(acc[-1] + math.dist(prof[i], prof[i + 1]))
    rm = max(r for _, r in prof)
    mid = v(c) + ax * (sum(h for h, _ in prof) / len(prof))
    G(P, rows, mat, lambda r, k: (k / n * 2 * pi * rm, acc[r], pi * rm, acc[-1]), mid)


def box(P, c, ex, ey, ez, mat, jitter=0.0, seed=1, taper=1.0, mats=None):
    """方塊：三個半軸向量。每面自己的參數，邊緣畫得出描亮"""
    rng = np.random.default_rng(seed)
    c, E = v(c), [v(ex), v(ey), v(ez)]
    q = {}
    for i in (-1, 1):
        for j in (-1, 1):
            for k in (-1, 1):
                q[i, j, k] = c + E[0] * i * (taper if k > 0 else 1) + E[1] * j * (taper if k > 0 else 1) + E[2] * k + rng.uniform(-1, 1, 3) * jitter
    ln = [np.linalg.norm(e) for e in E]
    for a, (b, d) in ((0, (1, 2)), (1, (0, 2)), (2, (0, 1))):
        for s in (-1, 1):
            def p(x, y):
                k = [0, 0, 0]
                k[a], k[b], k[d] = s, x, y
                return q[tuple(k)]
            G(P, [[p(-1, -1), p(1, -1)], [p(-1, 1), p(1, 1)]], (mats or {}).get((a, s), mat),
              lambda r, cc, b=b, d=d: ((cc * 2 - 1) * ln[b], r * 2 * ln[d], ln[b], 2 * ln[d]), direction=E[a] * s)


def arc(deg, n, sh=0.0):
    return [rad(sh - deg + 2 * deg * i / (n - 1)) for i in range(n)]


SH = v(UPPERARM) + v((-0.012, 0.0, 0.006))


def lame(P, center, tilt, prof, phis, mat, tip=0.0, lip=0.0, thick=0.10, rim="goldR", saw=0.0):
    """繞著上臂的一片肩甲。prof＝(沿軸, 半徑)，phis 0 是正上方，負往前。
    tip：最外緣中間往外尖出多少；lip：外緣往上翹；saw：外緣一凹一凸"""
    t = rad(tilt)
    A, U, F = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t))), v((0, -1, 0))
    acc = [0]
    for i in range(len(prof) - 1):
        acc.append(acc[-1] + math.dist(prof[i], prof[i + 1]))
    L, rm = acc[-1], max(r for _, r in prof)
    hw = max(abs(p) for p in phis) * rm
    rows = [[v(center) + A * a + (U * cos(f) - F * sin(f)) * r for f in phis] for a, r in prof]
    n = len(phis)
    for j in range(n):
        u = 1 - abs(j / (n - 1) * 2 - 1)
        f = phis[j]
        rows[-1][j] = rows[-1][j] + A * (tip * u ** 1.5 + (saw if j % 2 else 0)) + (U * cos(f) - F * sin(f)) * lip * (0.3 + 0.7 * u)
    cen = v(center) + A * (prof[0][0] + prof[-1][0]) / 2
    G(P, rows, mat, lambda r, c: (phis[c] * rm, acc[r], hw, L), cen)
    inn = [[cen + (q - cen) * (1 - thick) for q in r] for r in rows]
    G(P, [rows[-1], inn[-1]], rim, None, direction=A)
    G(P, [[r[-1] for r in rows], [r[-1] for r in inn]], rim, None, direction=-U)
    G(P, [[r[0] for r in rows], [r[0] for r in inn]], rim, None, direction=-U)
    return rows, A, U


def spike(P, base, d, r, h, mat="goldP", n=5, bend=(0, 0, 0)):
    base, d = v(base), unit(d)
    tube(P, [base - d * 0.015, base + d * h * 0.45 + v(bend) * 0.25, base + d * h + v(bend)], [r, r * 0.62, 0.0], mat, n)


def feather(P, root, d, up, ln, w, mat, curve=(0, 0, 0), sh=((0, .30), (.35, .9), (.75, 1.0), (1, 0)), ridge=0.012):
    root, d, cv = v(root), unit(d), v(curve)
    side = unit(np.cross(d, v(up)))
    rows = []
    for t, k in sh:
        c = root + d * ln * t + cv * t * t
        tg = unit(d * ln + cv * 2 * t)
        n_ = unit(np.cross(side, tg))
        rows.append([c - side * w * k, c + n_ * ridge * (1 - t), c + side * w * k])
    G(P, rows, mat, lambda r, c: ((-1, 0, 1)[c], sh[r][0], 1, ln), direction=np.cross(side, d))


def tuft(P, root, d, nrm, ln, w, mat="fur", bend=0.0):
    root, d = v(root), unit(d)
    n_ = unit(nrm)
    s = unit(np.cross(d, n_))
    tip = root + d * ln + n_ * bend
    a, b, c = root - s * w - n_ * w * 0.2, root + n_ * w * 0.75 - d * ln * 0.05, root + s * w - n_ * w * 0.2
    G(P, [[a, b, c], [tip, tip, tip]], mat, lambda r, k: ((k - 1) * w, r * ln, w, ln), direction=n_)


def blade(P, mat, rows, inner=0.62):
    """rows = (左刃 (x, y), 右刃 (x, y), 半厚)；只做正面，背面靠鏡射"""
    out = []
    for (xl, yl), (xr, yr), th in rows:
        l, r = v((xl, yl, 0)), v((xr, yr, 0))
        m = (l + r) / 2
        f = lambda k, z: m + (r - m) * k + v((0, 0, z))
        out.append([l, f(-inner, th * 0.94), f(0, th), f(inner, th * 0.94), r])
    ys = [q[1][1] for q in rows]
    y0, ln = min(ys), max(ys) - min(ys)
    G(P, out, mat, lambda r, c: ((-1, -inner, 0, inner, 1)[c], out[r][c][1] - y0, 1, ln), direction=(0, 0, 1))


def hpt(az, k, zz, front=1.0):
    a = rad(az)
    y = -RY * k * cos(a)
    return HC + v((RX * k * sin(a), y * (front if y < 0 else 1.0), zz))


def dome(P, mat, rim, k=1.12, top=1.12, sections=(0, .34, .64, .86, 1), AZ=(0, 22, 44, 66, 90, 114, 138, 160, 180), par_w=0.44):
    """半邊的頭盔殼。rim(az)＝下緣高度"""
    rows = []
    for f in sections:
        r_ = []
        for a in AZ:
            zr = rim(a)
            e = math.acos(max(-0.2, min(1, zr / (top * RZ)))) if zr > 0 else pi / 2
            z_ = top * RZ * cos(f * e) + (zr * f ** 3 if zr < 0 else 0)
            r_.append(hpt(a, k * sin(f * e), z_))
        rows.append(r_)
    G(P, rows, mat, lambda r, c: (AZ[c] / 180 * par_w, sections[r] * 0.22, par_w, 0.22), HC)
    return rows


def band(P, row, mat, h=0.03, out=1.10, lift=0.0, par_w=0.5):
    """沿著頭盔下緣包一圈"""
    n = len(row)
    e1 = [HC + (q - HC) * v((out, out, 1)) + v((0, 0, lift + h * 0.5)) for q in row]
    e2 = [q - v((0, 0, h)) for q in e1]
    e0 = [q + v((0, 0, lift + h * 0.5)) for q in row]
    e3 = [HC + (q - HC) * v((0.86, 0.86, 1)) for q in e2]
    G(P, [e0, e1, e2, e3], mat, lambda r, c: ((c / (n - 1) - 0.5) * par_w, r * h * 0.5, par_w, h * 1.5), HC)
