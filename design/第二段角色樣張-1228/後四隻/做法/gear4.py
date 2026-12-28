"""四隻的臉與裝備。身上、頭上的東西用「靜止姿勢」的座標（腿拉長之前的高度：肩 1.38、下巴約 1.64、眼睛約 1.81，頭已含 1.25 倍）；
手上的武器用掛點座標（+Y 是尖端）。每隻回傳 {網格名: (跟哪根骨頭, 零件[, 硬邊角度])}；"hold"＝右手、"hold_l"＝左手、"cape"＝披風。
顏色的 code：1 一般、.5 金屬、.85 不打光（白色、發光的東西用這個，才不會偏灰）。"""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from shape import *
GOLD, DGOLD, STEEL, IRON, DARK = rgb("ffc044", .5), rgb("e48a2c", .5), rgb("eef3fa", .5), rgb("8d97a8", .5), rgb("3a3d46", .5)
flat = lambda h: rgb(h, .85)
WHITE = flat("fdfbf4"); BLACK = flat("15100f")
yaw = lambda a: spin([0, 1, 0], a)
def round_(a, r, y=0, z=1.0): a = np.radians(a); return np.array([np.sin(a) * r, y, np.cos(a) * r * z])
AT, TRI, EYES, SKIN = {}, None, {}, None

def start(P, tri, at, C):
    """P 是整個身體的靜止姿勢，tri 是頭的三角形。量好眼窩在哪，之後五官都貼著臉放。"""
    global TRI, SKIN; AT.clear(); AT.update(at); SKIN = C["skin"]; TRI = P[tri]
    use, t = np.unique(tri, return_inverse=True); t = t.reshape(-1, 3); Q = P[use]; _, k = np.unique(Q.round(4), axis=0, return_inverse=True); k = k.reshape(-1); E = k[np.r_[t[:, :2], t[:, 1:]]]
    many, lab = connected_components(coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (k.max() + 1,) * 2)); lab = lab[k]; EYES.clear()
    for c in range(many):
        q = Q[lab == c]
        if 40 < len(q) < 80: mid = (q.min(0) + q.max(0)) / 2; EYES[1 if mid[0] > 0 else -1] = (mid, (q.max(0) - q.min(0)) / 2)
    print("眼睛", {s: (m.round(3).tolist(), h.round(3).tolist()) for s, (m, h) in EYES.items()}, "頭", Q.min(0).round(3), Q.max(0).round(3))
def surf(x, y):
    """臉的正面在 (x, y) 這裡的 z。"""
    a, b, c = TRI[:, 0], TRI[:, 1], TRI[:, 2]; d = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0]); d = np.where(np.abs(d) < 1e-10, 1e-10, d)
    u = ((x - a[:, 0]) * (c[:, 1] - a[:, 1]) - (y - a[:, 1]) * (c[:, 0] - a[:, 0])) / d; v = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (b[:, 1] - a[:, 1]) * (x - a[:, 0])) / d; ok = (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6)
    return (a[:, 2] + u * (b[:, 2] - a[:, 2]) + v * (c[:, 2] - a[:, 2]))[ok].max() if ok.any() else .15
MIDZ = np.array([0, 0, -.02])
def girth(a, y):
    """頭在高度 y、方向 a 的半徑。"""
    Q = TRI.reshape(-1, 3); u, v = np.linspace(0, 1, 5), None; Q = np.concatenate([Q] + [TRI[:, i] * (1 - t) + TRI[:, j] * t for i, j in ((0, 1), (1, 2), (2, 0)) for t in (.25, .5, .75)]); Q = Q[np.abs(Q[:, 1] - y) < .035] - MIDZ; w = np.degrees(np.arctan2(Q[:, 0], Q[:, 2])); d = np.abs((w - a + 180) % 360 - 180) < 16; return np.hypot(Q[d, 0], Q[d, 2]).max()
def smooth(x, y, r=.02): return max(surf(x, y), np.mean([surf(x + a, y + b) for a in (-r, 0, r) for b in (-r, 0, r)]))
def patch(points, color, off=.008, rings=2, r=.02):
    """貼在臉上的一片（輪廓逆時針）：嘴、牙齒、疤。"""
    o = np.asarray(points, float); n = len(o); mid = o.mean(0); P = [(*mid, smooth(*mid, r) + off)]; F = []
    for i in range(1, rings + 1): P += [(*q, smooth(*q, r) + off) for q in mid + (o - mid) * i / rings]
    F += [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)]
    for i in range(rings - 1): F += [(1 + i * n + k, 1 + (i + 1) * n + k, 1 + (i + 1) * n + (k + 1) % n, 1 + i * n + (k + 1) % n) for k in range(n)]
    return Bag().add(P, F, color)
def eye(s, r, look, iris, up=0.0, out=0.0, push=0.0, pupil=.30, ring=.62, flatz=.62):
    """一顆眼睛：白球、虹膜、瞳孔、亮點、上緣一條黑線。蓋住原本的眼球。r＝（半寬, 半高）。"""
    mid, half = EYES[s]; c = np.array([mid[0] + s * out, mid[1] + up, 0]); rx, ry = r; rz = max(rx, ry) * flatz; c[2] = max(mid[2] + half[2] - rz * .70, smooth(c[0], c[1]) - rz * .55) + push; k = np.array([rx, ry, rz]); b = ball(1, color=WHITE, seg=14, rings=8)
    d = unit(np.array([look[0], look[1], 1.0])); a = lambda t: (np.sin(t), np.cos(t)); cap = lathe([(*a(ring + .10), flat("1b1512")), (*a(ring), flat(iris)), (*a(pupil), BLACK), (1e-3, 1)], BLACK, 14)
    b.join(cap.move(swing([0, 1, 0], d), k=1.03)); e = unit(d + [-.22, .30, 0]); b.join(lathe([(*a(.15), WHITE), (1e-3, 1)], WHITE, 7).move(swing([0, 1, 0], e), k=1.055))
    b.warp(lambda p: p * k + c); t = np.radians(np.linspace(12, 168, 9)); rim = np.c_[np.cos(t) * rx * 1.02, np.sin(t) * ry * 1.02, np.full(9, rz * .30)] + c; return b.join(tube(rim, np.r_[.006, np.full(7, .012), .006], BLACK, 5)), c, rz
def brow(s, c, rz, pts, w, color):
    """粗眉毛：pts 是離眼睛中心多遠（往外, 往上），w 是每一點多粗。"""
    q = curve([(c[0] + s * x, c[1] + y, 0) for x, y in pts], 7); q[:, 2] = [max(smooth(x, y), c[2] + rz * .55) + .012 for x, y, _ in q]; return tube(q, np.interp(np.linspace(0, 1, 7), np.linspace(0, 1, len(w)), w), color, 6)
def mouth(cx, y, w, h, bend, teeth, inside="5a1420", tilt=0.0, gap=None, big=1.0, off=.010):
    """張開的嘴：半寬 w、開口高 h、兩端往上彎 bend（負的是撇嘴）；teeth＝上排幾顆。"""
    xs = np.linspace(-1, 1, 13); arc = lambda t: bend * t * t + tilt * t; up = [(cx + t * w, y + arc(t) + h * .22 * (1 - t ** 4)) for t in xs]; lo = [(cx + t * w, y + arc(t) - h * .78 * (1 - t * t) ** .55) for t in xs[1:-1]]
    rim = lo + up[::-1]; m = np.mean(rim, 0); b = patch(m + (np.array(rim) - m) * [1.07, 1.16], flat("2a1210"), off, 2, .03).join(patch(rim, flat(inside), off + .005, 2, .03))
    if teeth:
        e = np.linspace(-.92, .92, teeth + 1)
        for k in range(teeth):
            if gap == k: continue
            a, c_ = e[k] + .012, e[k + 1] - .012; f = lambda t, d: (cx + t * w, y + arc(t) + h * .20 * (1 - t ** 4) - d); deep = lambda t: min(h * .52 * big, h * .85 * (1 - t * t) ** .55 + h * .1); b.join(patch([f(a, deep(a)), f(c_, deep(c_)), f(c_, 0), f(a, 0)], WHITE, off + .011, 1, .03))
    return b

# ---- 裝備共用 ----
def along(b, side, a, e, t=0.0, k=1.0, name="lowerarm"):
    """把沿 +Y 長的筒子套在手臂或小腿上：從骨頭 a（t 是離 a 多遠）往 e。"""
    A, E = AT[a + side], AT[e + side]; return ("%s%s" % (name, side), b.move(swing([0, 1, 0], E - A), A + (E - A) * t, k))
def facet(b): return b
def rock(r, seed, seg=8, rings=5, jag=.16):
    """不規則石頭（硬邊）。"""
    g = np.random.default_rng(seed); t = np.linspace(-np.pi / 2, np.pi / 2, rings + 1); b = ball(1, color=ROCK, seg=seg, rings=rings); P = b.P[0]; k = 1 + g.uniform(-jag, jag, len(P)); k[:seg] = k[0]; k[-seg:] = k[-1]; b.P[0] = P * k[:, None] * np.asarray(r); return b
ROCK, ROCK2, ROCK3 = rgb("a2968c"), rgb("857a72"), rgb("bdb0a3"); HOT, HOT2 = flat("ff6a14"), flat("ffd04a")
def shards(r, seed, cells=7, seg=16, rings=9, gap=.09, lift=.07, keep=None, colors=None):
    """裂開的石殼：球面切成幾塊，塊跟塊中間露出裡面發亮的岩漿。keep(單位球上的點) 是 False 的地方不做。"""
    g = np.random.default_rng(seed); r = np.asarray(r, float) * np.ones(3); colors = colors or [ROCK, ROCK2, ROCK3]; b = Bag(); base = ball(1, color=HOT, seg=seg, rings=rings); P, F = base.P[0], [f for f, _ in base.F]
    s = g.normal(size=(cells * 5, 3)); s /= np.linalg.norm(s, axis=1)[:, None]
    if keep: s = s[[bool(keep(x)) for x in s]]
    pick = [s[0]];
    while len(pick) < min(cells, len(s)): pick.append(s[np.argmin(np.max(s @ np.array(pick).T, 1))])
    pick = np.array(pick); mids = np.array([P[f].mean(0) for f in F]); own = np.argmax(mids @ pick.T, 1); ok = np.array([keep is None or bool(keep(m)) for m in mids])
    core = [f for f, o in zip(F, ok) if o]; b.add(P * r * .985, core, HOT)
    for c in range(len(pick)):
        fs = [f for f, o, k in zip(F, own, ok) if o == c and k]
        if not fs: continue
        ids = sorted({i for f in fs for i in f}); m = {i: k for k, i in enumerate(ids)}; Q = P[ids]; mid = Q.mean(0); hi = 1 + lift + g.uniform(-.03, .05); Q = (mid + (Q - mid) * (1 - gap)) * hi * (1 + g.uniform(-.018, .018, len(Q)))[:, None]; col = colors[c % len(colors)]; b.add(Q * r, [tuple(m[i] for i in f) for f in fs], col)
        key = {tuple(x) for x in ()}; count = {}
        rnd = lambda i: tuple(P[i].round(5))
        for f in fs:
            for u, v in zip(f, f[1:] + f[:1]): count.setdefault(frozenset((rnd(u), rnd(v))), []).append((u, v))
        for e, l in count.items():
            if len(l) == 1 and len(e) == 2: u, v = l[0]; n = Q[m[u]], Q[m[v]]; b.add(np.array([n[0], n[1], n[1] * .93, n[0] * .93]) * r, [(1, 0, 3, 2)], ROCK2)
    return b
def seam(points, w, z, color=HOT, core=HOT2):
    """平面上一條鋸齒裂縫：外橘內黃，兩端收尖。"""
    p = np.asarray(points, float); n = len(p); b = Bag()
    for k, c, dz in ((1, color, 0), (.42, core, .006)):
        d = np.gradient(p, axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; s = np.c_[-d[:, 1], d[:, 0]]; t = w * k * np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) * .7 + .12)[:, None]; L, R = p + s * t, p - s * t; P = np.r_[np.c_[L, np.full(n, z + dz)], np.c_[R, np.full(n, z + dz)]]; b.add(P, [(n + i, n + i + 1, i + 1, i) for i in range(n - 1)], c)
    return b
def back(b): return Bag().join(b).join(Bag().join(b).move(spin([0, 1, 0], 180)))
def link(r=.055, w=.016, color=IRON, long=1.5):
    a = np.linspace(0, 2 * np.pi, 9); return tube(np.c_[np.cos(a) * r, np.sin(a) * r * long, a * 0], w, color, 4, up=(0, 0, 1), cap=False)
def chain(path, r=.055, w=.016, color=IRON, step=1.9):
    path = np.asarray(path, float); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]; many = max(int(L[-1] / (r * step)), 2); q = np.stack([np.interp(np.linspace(0, L[-1], many), L, path[:, i]) for i in range(3)], 1); b = Bag()
    for i in range(many): d = q[min(i + 1, many - 1)] - q[max(i - 1, 0)]; b.join(link(r, w, color).move(swing([0, 1, 1e-4], d) @ yaw(90 * (i % 2) + 20), q[i]))
    return b
def blade2(outline, thick, color, edge=None):
    """有稜線的刀片：中間厚、邊緣薄。outline 逆時針 (x, y)。"""
    o = np.asarray(outline, float); n = len(o); lo, hi = o[:, 1].min(), o[:, 1].max(); r = np.c_[o[:, 0] * .30, lo + (o[:, 1] - lo) * .90 + (hi - lo) * .03]; P = np.r_[np.c_[o, np.zeros(n)], np.c_[r, np.full(n, thick / 2)], np.c_[r, np.full(n, -thick / 2)]]; F, C = [], []; e = edge if edge is not None else color
    for k in range(n): j = (k + 1) % n; F += [(k, j, n + j, n + k), (j, k, 2 * n + k, 2 * n + j)]; C += [e, e]
    F += [tuple(range(n, 2 * n)), tuple(range(2 * n, 3 * n))[::-1]]; C += [color, color]; return Bag().add(P, F, C)

# ================= 獵人：狼頭皮披在頭上，背一排矛，手上一支帶倒鉤、纏鐵鍊的大魚叉 =================
def hunter():
    FUR, FUR2, CREAM, LEATHER, RED = rgb("bccbe0"), rgb("7788a6"), rgb("f3e6cc"), rgb("9a6238"), rgb("e8432c"); face = Bag()
    for s, r, look, w in ((1, (.108, .112), (-.16, -.02), .034), (-1, (.082, .084), (.30, -.02), .036)):                     # 左眼睜大瞄準、右眼瞇著，有一道疤
        b, c, rz = eye(s, r, look, "f0a81e", pupil=.26); face.join(b); face.join(brow(s, c, rz, [(-.075, .048), (.02, .088), (.12, .125 if s > 0 else .085)], [.022, w, .012], rgb("5b4a44")))
    x = EYES[-1][0]; face.join(patch([(x[0] - .012, x[1] - .185), (x[0] - .004, x[1] - .185), (x[0] + .020, x[1] - .085), (x[0] + .006, x[1] - .085)], flat("c26a4c"), .006, 1)); y = EYES[1][0][1] - .222
    face.join(mouth(.012, y, .088, .058, .016, 5, tilt=.014))
    beard = Bag()                                                                                                             # 兩側尖尖的鬢鬍，嘴巴露出來
    for s in (-1, 1):
        for k, (a, yy, l) in enumerate(((58, 1.70, .14), (72, 1.76, .15), (44, 1.655, .13))): p = np.array([np.sin(np.radians(a)) * .27 * s, yy, 0]); p[2] = smooth(p[0], p[1]) - .015; beard.join(cone(.048, l, rgb("6a5a55"), 5).move(swing([0, 1, 0], [s * .35, -1, .30]), p))
    # 狼頭
    hood = Bag(); C0 = np.array([0, 1.93, -.045]); shell_ = ball(1, color=FUR, seg=18, rings=10); keep = lambda m: not (m[2] > .18 and m[1] < .42 and abs(m[0]) < .86) and m[1] > -.72
    F = [(f, FUR2 if shell_.P[0][list(f)].mean(0)[1] > .5 and abs(shell_.P[0][list(f)].mean(0)[0]) < .3 else FUR) for f, _ in shell_.F if keep(shell_.P[0][list(f)].mean(0))]; hood.add(shell_.P[0] * [.375, .375, .385] + C0, [f for f, _ in F], [c for _, c in F]); hood.add(shell_.P[0] * [.350, .350, .360] + C0, [f[::-1] for f, _ in F], rgb("4a3b38"))
    rows = [(.20, .13, 2.185, .20), (.165, .110, 2.215, .33), (.125, .085, 2.235, .45), (.098, .066, 2.245, .53)]; P, Fm, Cm = [], [], []; n = 10    # 吻部
    for rx, ry, cy, z in rows: P += [(np.cos(t) * rx, cy + np.sin(t) * ry, z) for t in np.arange(n) * 2 * np.pi / n + np.pi / n]
    for i in range(3): Fm += [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for k in range(n)]; Cm += [CREAM if 5 <= k <= 8 else FUR2 if k in (1, 2, 3) else FUR for k in range(n)]
    Fm.append(tuple(range(3 * n, 4 * n))); Cm.append(FUR); hood.add(P, Fm, Cm); hood.join(ball(.058, .046, .045, rgb("2a2426", .5), 8, 5).move(t=(0, 2.285, .545)))
    for s in (-1, 1):
        for z, x, h in ((.50, .066, .095), (.41, .110, .062), (.33, .140, .056), (.25, .165, .050)): hood.join(cone(.024, h, WHITE, 5).move(spin([1, 0, 0], 180), (s * x, 2.200 - .10 * (.53 - z), z)))
        hood.join(ball(.052, .040, .030, flat("ffd21e"), 8, 5).move(spin([0, 0, 1], s * 24), (s * .150, 2.300, .265))); hood.join(ball(.016, .034, .014, BLACK, 6, 4).move(t=(s * .148, 2.300, .294)))
        hood.join(tube([(s * .06, 2.315, .315), (s * .15, 2.350, .275), (s * .24, 2.395, .19)], [.018, .032, .010], FUR2, 6))
        ear = blade2([(-.115, 0), (.115, 0), (.075, .19), (.0, .40), (-.075, .19)], .10, FUR, FUR2); ear.join(patch_flat([(-.066, .03), (.066, .03), (.042, .17), (0, .30), (-.042, .17)], .056, rgb("f0b49c"))); hood.join(ear.move(k=1.32).move(spin([0, 0, 1], -s * 32) @ spin([0, 1, 0], s * 22) @ spin([1, 0, 0], -8), (s * .205, 2.215, -.03)))
        for k, (a, y_, l) in enumerate(((66, 2.02, .15), (72, 1.90, .17), (80, 1.79, .17), (92, 1.70, .16))): hood.join(cone(.066, l, (FUR, CREAM)[k % 2], 5).move(swing([0, 1, 0], [s * .75, -.9, .45]), C0 + round_(s * a, .355, y_ - C0[1])))
    # 狼皮披風（下緣一撮一撮）、脖子一圈毛、狼尾巴
    cape = Bag(); nx, ny = 10, 7
    for lay, (dz, c) in enumerate(((0, None), (.030, rgb("5a4a48")))):
        P, F, C = [], [], []
        for i in range(ny):
            u = i / (ny - 1)
            for k in range(nx + 1): v = k / nx * 2 - 1; half = .27 + .25 * u ** .8; low = (.10 if k % 2 else -.04) * (u > .99); P.append((v * half, 1.50 - .92 * u - low - .06 * v * v * u, -.30 - .17 * u + .13 * v * v * (1 - .3 * u) + dz + .02 * np.sin(v * 9) * u))
        for i in range(ny - 1):
            for k in range(nx): q = (i * (nx + 1) + k, (i + 1) * (nx + 1) + k, (i + 1) * (nx + 1) + k + 1, i * (nx + 1) + k + 1); F.append(q[::-1] if lay == 0 else q); C.append(c if c is not None else FUR2 if k in (4, 5) else CREAM if i == ny - 2 else FUR)
        cape.add(P, F, C)
    tail = curve([(0, .86, -.47), (0, .64, -.56), (0, .44, -.62), (0, .28, -.58)], 7); cape.join(tube(tail, [.05, .085, .105, .11, .09, .06, .012], [FUR2, FUR, FUR2, FUR, CREAM, CREAM], 8))
    ruff = Bag()
    for k in range(13): a = k * 360 / 13 + 14; r = .26 if abs((a + 180) % 360 - 180) < 60 else .30; ruff.join(cone(.085, .22, (FUR, FUR2)[k % 2], 5).move(swing([0, 1, 0], round_(a, 1, -.55)), round_(a, r, 1.515, .85) + [0, 0, -.04]))
    for s in (-1, 1): ruff.join(tube(curve([(s * .33, 1.48, .06), (s * .27, 1.34, .24), (s * .10, 1.22, .295)], 6), [.075, .066, .056, .050, .050, .058], FUR, 7)); ruff.join(ball(.068, .052, .056, CREAM, 8, 5).move(t=(s * .085, 1.205, .305)))
    ruff.join(ball(.045, color=RED, seg=8, rings=5).move(t=(0, 1.235, .335)))
    # 背後一排矛
    quiver = Bag(); quiver.join(box(.34, .30, .15, LEATHER, .03).move(t=(0, 1.13, -.385))); quiver.join(box(.37, .06, .18, RED, .02).move(t=(0, 1.22, -.385)))
    for k, a in enumerate((-50, -25, 25, 50)):
        R = spin([0, 0, 1], -a) @ spin([1, 0, 0], -5); L = 1.46 if abs(a) > 30 else 1.72; s = Bag().join(tube([(0, -.42, 0), (0, L - .28, 0)], .026, LEATHER, 5)).join(tube([(0, L - .36, 0), (0, L - .27, 0)], .040, RED, 6))
        s.join(blade2([(0, -.02), (.085, .10), (.0, .36), (-.085, .10)], .055, STEEL, IRON).move(t=(0, L - .28, 0))); quiver.join(s.move(R, (a * .0016, 1.08, -.40 - .02 * (k % 2))))
    # 手上的魚叉
    p = Bag().join(tube([(0, -.88, 0), (0, 1.62, 0)], .040, LEATHER, 7)); p.join(tube([(0, -.16, 0), (0, .16, 0)], .050, RED, 7)).join(tube([(0, 1.30, 0), (0, 1.60, 0)], .058, IRON, 7))
    p.join(blade2([(0, -.06), (.10, .10), (.155, .22), (.075, .40), (0, .80), (-.075, .40), (-.155, .22), (-.10, .10)], .11, STEEL, rgb("c9d3e2", .5)).move(t=(0, 1.58, 0)))
    for s in (-1, 1):
        for y_, w in ((1.70, .31), (1.46, .24)): p.join(tube(curve([(s * .03, y_, 0), (s * w * .72, y_ - .02, 0), (s * w, y_ - .22, 0)], 5), [.042, .040, .034, .022, .003], STEEL, 5))
    t = np.linspace(0, 1, 30); p.join(chain(np.c_[np.cos(t * 19) * .075, 1.26 - t * .92, np.sin(t * 19) * .075], .048, .015, IRON, 2.5)); p.join(tube([(0, -.96, 0), (0, -.86, 0)], [.03, .062], IRON, 7))
    coil = Bag()                                                                                                              # 腰上掛一捆鐵鍊
    for off in (0, 1): a = np.linspace(0, 2 * np.pi, 20); coil.join(chain(np.c_[np.cos(a) * (.12 + off * .02), np.sin(a) * .15, a * 0 + off * .045], .046, .016, IRON, 2.35).move(yaw(68), (.325, .80, .06)))
    out = {"Face": ("head", face), "Beard": ("head", beard), "Helmet": ("head", hood, 46), "Cape": ("cape", cape, 60), "Ruff": ("chest", ruff), "Quiver": ("chest", quiver), "Chain": ("hips", coil), "Sword": ("hold", p)}
    for s, S in ((".l", "L"), (".r", "R")): on, b = along(lathe([(.080, .0, LEATHER), (.092, .05, RED), (.094, .09, LEATHER), (.108, .19, CREAM), (.128, .235, CREAM), (.10, .25, CREAM)], LEATHER, 10), s, "wrist", "lowerarm", .06); out["Cuff_" + S] = ("lowerarm" + s, b)
    return out
def patch_flat(points, z, color):
    o = np.asarray(points, float); return Bag().add(np.c_[o, np.full(len(o), z)], [tuple(range(len(o)))], color)

# ================= 冠軍：全套金甲、桂冠、左右展開的紅羽冠、紅披風、雙手大劍 =================
def champion():
    RED, RED2, WINE = rgb("f0283a"), rgb("b01226"), rgb("8a1420"); BLOND, BLOND2 = rgb("ffd05a"), rgb("d99a2e"); face = Bag()
    for s in (-1, 1): b, c, rz = eye(s, (.080, .076), (-s * .10, .02), "2f8fe0", up=.006, pupil=.30); face.join(b); face.join(brow(s, c, rz, [(-.085, .030), (.0, .076), (.095, .118)], [.026, .038, .014], BLOND2))
    y = EYES[1][0][1] - .205; face.join(mouth(.006, y, .118, .088, .030, 6, tilt=.012, off=.014))
    face.join(patch([(-.008, y - .135), (.008, y - .135), (.007, y - .095), (-.007, y - .095)], flat("a85c3c"), .004, 1, .012))          # 下巴的凹痕
    hair = Bag()                                                                                                              # 盔底下露出的金色捲髮與鬢角
    for s in (-1, 1):
        for a, y_, r in ((62, 1.985, .062), (76, 1.93, .070), (92, 1.88, .078), (112, 1.80, .082), (136, 1.74, .092), (70, 1.80, .050)): hair.join(ball(r, r * .9, r, BLOND if int(a) % 4 else BLOND2, 6, 4).move(t=round_(s * a, .315, y_, .98) + [0, 0, -.03]))
    h = Bag(); h.join(shell([(.350, 1.965), (.362, 2.02), (.340, 2.12), (.265, 2.225), (.13, 2.29), (.012, 2.305)], .022, DGOLD, 0, 360, 14, sz=1.03)); h.join(lathe([(.366, 1.955, GOLD), (.385, 1.975, GOLD), (.385, 2.035, GOLD), (.366, 2.055, GOLD)], GOLD, 20, sz=1.03))
    leaf = lambda L, c: Bag().add([(0, 0, 0), (L * .33, L * .45, 0), (0, L, 0), (-L * .33, L * .45, 0), (0, L * .45, .022), (0, L * .45, -.012)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)], [c, DGOLD, c, DGOLD] + [DGOLD] * 4)
    for s in (-1, 1):
        for k in range(8):                                                                                                    # 桂冠：葉子從額頭正中往兩邊、往後翹
            a = s * (13 + k * 19); 
            for row, (dy, tilt, L) in enumerate(((.035, 54, .20), (-.015, 84, .18))): R = yaw(a) @ spin([0, 0, 1], -s * tilt) @ spin([1, 0, 0], 26); h.join(leaf(L, GOLD if row == 0 else rgb("ffe27a", .5)).move(R, round_(a, .385, 2.02 + dy, 1.03)))
    h.join(lathe([(.085, 0, GOLD), (.075, .035, GOLD), (.05, .05, RED), (.004, .066, RED)], GOLD, 12).move(spin([1, 0, 0], 80), (0, 2.045, .385)))
    n = 15; P, F, C = [], [], []; r0, r1 = .25, .66; ang = np.radians(np.linspace(-86, 86, n)); prof = ((r0, .055), (.46, .085), (r1, .050))      # 羽冠：左右展開的半圓刷子
    for a in ang:
        for j, (r, w) in enumerate(prof): rr = r * (1 + (.05 if j == 2 else 0) * (-1) ** len(P)); P += [(np.sin(a) * rr, 2.13 + np.cos(a) * rr * .98, w - .02), (np.sin(a) * rr, 2.13 + np.cos(a) * rr * .98, -w - .02)]
    m = 6
    for i in range(n - 1):
        c = RED if i % 2 else RED2
        for j in (0, 2): F += [(i * m + j, i * m + j + 2, (i + 1) * m + j + 2, (i + 1) * m + j)[::-1], (i * m + j + 1, i * m + j + 3, (i + 1) * m + j + 3, (i + 1) * m + j + 1)]; C += [c, c]
        F.append((i * m + 4, i * m + 5, (i + 1) * m + 5, (i + 1) * m + 4)[::-1]); C.append(rgb("ff6a5a"))
    for i, fl in ((0, 1), (n - 1, -1)): F.append((i * m, i * m + 1, i * m + 3, i * m + 5, i * m + 4, i * m + 2)[::fl]); C.append(RED2)
    h.add(P, F, C); a = np.radians(np.linspace(-90, 90, 13)); h.join(tube(np.c_[np.sin(a) * .262, 2.13 + np.cos(a) * .255, a * 0 - .02], .048, GOLD, 6))
    h.warp(lambda p: np.array([0, 1.87, 0]) + (p - [0, 1.87, 0]) @ spin([1, 0, 0], -9).T + [0, .025, -.03])
    # 胸甲
    ch = lathe([(.300, .985, GOLD), (.315, 1.02, DGOLD), (.335, 1.10, GOLD), (.395, 1.26, GOLD), (.415, 1.36, GOLD), (.35, 1.46, DGOLD), (.25, 1.52, GOLD), (.225, 1.53, GOLD)], GOLD, 20, sx=1.10, sz=.93).move(t=(0, 0, -.045))
    for s in (-1, 1): ch.join(ball(.175, .125, .085, GOLD, 8, 5).move(spin([0, 1, 0], s * 20), (s * .165, 1.325, .275))); ch.join(box(.115, .075, .05, rgb("ffd968", .5), .02).move(t=(s * .070, 1.165, .285))); ch.join(box(.105, .070, .05, rgb("ffd968", .5), .02).move(t=(s * .064, 1.075, .262)))
    ch.join(sun(.115, RED).move(spin([1, 0, 0], 82), (0, 1.335, .345)))
    belt = lathe([(.315, .925, RED), (.330, .94, RED), (.330, 1.005, RED), (.315, 1.02, RED)], RED, 18, sz=.92).join(sun(.155, RED, 12).move(spin([1, 0, 0], 90), (0, .965, .30)))   # 冠軍腰帶
    out = {"Face": ("head", face), "Hair": ("head", hair, 60), "Helmet": ("head", h), "Chest": ("chest", ch), "Belt": ("hips", belt)}
    for s, S, k in ((".l", "L", 1), (".r", "R", -1)):
        p = Bag()
        for i, (r, y_) in enumerate(((.250, -.13), (.235, -.045), (.205, .035))): p.join(lathe([(r + .018, y_, DGOLD), (r + .022, y_ + .022, GOLD), (r * .97, y_ + .075, GOLD), (r * .80, y_ + .135, GOLD)], GOLD, 12))
        p.join(ball(.165, .11, .165, GOLD, 10, 5).move(t=(0, .13, 0))); p.join(sun(.090, RED, 8).move(spin([1, 0, 0], 40), (0, .20, .12)))
        out["Pauldron_" + S] = ("pauldron" + s, p.move(spin([0, 0, 1], -k * 26), AT["upperarm" + s] + [k * .075, .055, .02], 1.0))
        on, b = along(lathe([(.098, 0, GOLD), (.108, .03, RED), (.112, .06, GOLD), (.142, .22, GOLD), (.160, .26, GOLD), (.135, .275, DGOLD)], GOLD, 12), s, "wrist", "lowerarm", .03); out["Cuff_" + S] = (on, b)
        a, e = AT["foot" + s], AT["lowerleg" + s]; g = lathe([(.140, .02, GOLD), (.142, .05, RED), (.146, .08, GOLD), (.168, .24, GOLD), (.160, .33, GOLD), (.150, .35, DGOLD)], GOLD, 12).join(ball(.085, .095, .06, GOLD, 8, 5).move(t=(0, .36, .125))); out["Greave_" + S] = ("lowerleg" + s, g.move(t=(a[0], a[1], a[2] + .015)))
    out["Cape"] = ("cape", cloak(RED, WINE, GOLD), 60)
    # 大劍
    w = Bag().join(tube([(0, -.42, 0), (0, .12, 0)], .042, RED2, 8)).join(ball(.075, color=RED, seg=8, rings=5).move(t=(0, -.48, 0)))
    for y_ in (-.30, -.15, 0): w.join(tube([(0, y_, 0), (0, y_ + .03, 0)], .052, GOLD, 8))
    for s in (-1, 1): w.join(tube(curve([(0, .17, 0), (s * .22, .16, 0), (s * .40, .24, 0), (s * .46, .37, 0)], 7), [.075, .072, .064, .056, .050, .040, .008], GOLD, 7))
    for a in (90, -90): w.join(sun(.135, RED, 10).move(spin([1, 0, 0], a), (0, .20, .035 * np.sign(a))))
    o = [(.135, .22), (.150, .60), (.185, 1.55), (.205, 1.80), (0, 2.28), (-.205, 1.80), (-.185, 1.55), (-.150, .60), (-.135, .22)]; w.join(blade2(o, .085, rgb("dfe8f4", .5), rgb("ffffff", .5)))
    for s in (1, -1): w.join(patch_flat([(-.026, .36), (.026, .36), (.030, 1.50), (0, 1.66), (-.030, 1.50)], .046, GOLD).move(yaw(0 if s > 0 else 180)))
    out["Sword"] = ("hold", w); return out
UNDER_champion = lambda P: (P[:, 1] > 1.04) & (P[:, 1] < 1.45) & (np.hypot(P[:, 0] / 1.10, (P[:, 2] + .045) / .93) < np.interp(P[:, 1], [1.02, 1.10, 1.26, 1.36, 1.46], [.315, .335, .395, .415, .35]) - .012)
def sun(r, center, rays=10):
    """太陽徽章：朝 +Y 的圓牌，一圈尖角。"""
    b = lathe([(r * .62, -.01, DGOLD), (r * .62, r * .20, GOLD), (r * .44, r * .30, GOLD), (r * .40, r * .30, center), (r * .004, r * .46, center)], GOLD, 8)
    P, F, C = [], [], []
    for k in range(rays): a = 2 * np.pi * k / rays; d = np.pi / rays; i = len(P); P += [(np.sin(a - d) * r * .62, r * .10, np.cos(a - d) * r * .62), (np.sin(a) * r, r * .04, np.cos(a) * r), (np.sin(a + d) * r * .62, r * .10, np.cos(a + d) * r * .62), (np.sin(a) * r * .6, r * .20, np.cos(a) * r * .6)]; F += [(i, i + 1, i + 3), (i + 1, i + 2, i + 3)]; C += [GOLD, DGOLD]
    return b.add(P, F, C)
def cloak(c1, c2, trim):
    b = Bag(); nx, ny = 10, 7
    for lay, dz in ((0, 0), (1, .028)):
        P, F, C = [], [], []
        for i in range(ny):
            u = i / (ny - 1)
            for k in range(nx + 1): v = k / nx * 2 - 1; half = .33 + .33 * u ** .7; P.append((v * half, 1.535 - 1.16 * u + .05 * v * v * (1 - u), -.315 - .20 * u + .11 * v * v + dz + .035 * np.cos(v * 9.4) * u))
        for i in range(ny - 1):
            for k in range(nx): q = (i * (nx + 1) + k, (i + 1) * (nx + 1) + k, (i + 1) * (nx + 1) + k + 1, i * (nx + 1) + k + 1); F.append(q[::-1] if lay == 0 else q); C.append(trim if i == ny - 2 or k in (0, nx - 1) else c1 if lay == 0 else c2)
        b.add(P, F, C)
    for s in (-1, 1): b.join(tube(curve([(s * .10, 1.55, -.29), (s * .28, 1.55, -.24), (s * .40, 1.50, -.08)], 5), [.05, .062, .066, .06, .04], c1, 6))
    return b

# ================= 裂地：上半身是一座裂開的岩山，抱一把比人高的石劍 =================
def crack():
    face = Bag()
    for s in (-1, 1): b, c, rz = eye(s, (.074, .070), (-s * .16, -.02), "ff7a10", up=-.004, pupil=.26); face.join(b); face.join(rock((.112, .046, .060), 20 + s, 7, 4, .10).move(spin([0, 0, 1], s * 21), (c[0] - s * .002, c[1] + .070, c[2] + rz * .62)))
    y = EYES[1][0][1] - .205; m = mouth(0, y, .135, .070, -.030, 0, inside="7a1c10"); face.join(m)                             # 地包天，兩顆往上翹的大牙
    for s in (-1, 1):
        for x, h_, r in ((.092, .105, .028), (.040, .052, .021)): face.join(cone(r, h_, WHITE, 6).move(spin([0, 0, 1], -s * 6), (s * x, y - .050, smooth(s * x, y - .04, .03) + .012)))
    head = shards((.375, .335, .375), 3, cells=9, seg=18, rings=10, gap=.10, lift=.05, keep=lambda p: p[1] > .10 and not (p[2] > .5 and p[1] < .34)).move(t=(0, 1.905, -.045))
    for k, (a, r, hgt, w, lean) in enumerate(((0, .13, .22, .105, 12), (62, .20, .33, .115, 30), (120, .19, .27, .11, 28), (180, .16, .34, .12, 22), (240, .19, .29, .11, 28), (298, .20, .35, .115, 30))):  # 頭頂像火山口：一圈石柱，中間發亮
        d = round_(a, np.sin(np.radians(lean)), np.cos(np.radians(lean))); head.join(lathe([(w, -.10, ROCK2), (w * .92, hgt * .45, (ROCK, ROCK3)[k % 2]), (w * .30, hgt, ROCK3)], ROCK, 5, close=True).move(swing([0, 1, 0], d) @ yaw(k * 31), round_(a, r, 2.18) + [0, 0, -.045]))
    head.join(ball(.135, .06, .135, HOT2, 8, 4).move(t=(0, 2.255, -.045)))
    for s in (-1, 1): head.join(rock((.075, .165, .125), 40 + s, 7, 5, .12).move(t=(s * .350, 1.80, -.05)))                    # 護頰
    ch = shards(CHEST[0], 11, cells=12, seg=16, rings=9, gap=.07, lift=.07).move(t=CHEST[1])
    belt = Bag()
    for k in range(9): a = k * 40; belt.join(rock((.105, .072, .062), 60 + k, 6, 4, .14).move(yaw(a), round_(a, .315, .965, .92)))
    out = {"Face": ("head", face), "Helmet": ("head", head, 12), "Chest": ("chest", ch, 12), "Belt": ("hips", belt, 12)}
    for s, S, k in ((".l", "L", 1), (".r", "R", -1)):
        p = shards((.300, .270, .290), 7 + k, cells=7, seg=12, rings=7, gap=.09, lift=.08)
        for a, hgt, w in ((0, .26, .095), (125, .20, .085), (235, .22, .085)): p.join(lathe([(w, 0, ROCK2), (w * .9, hgt * .5, ROCK), (w * .25, hgt, ROCK3)], ROCK, 5, close=True).move(swing([0, 1, 0], round_(a + 30, .55, 1)), round_(a + 30, .12, .22)))
        out["Pauldron_" + S] = ("pauldron" + s, p.move(spin([0, 0, 1], -k * 30), AT["upperarm" + s] + [k * .070, .085, 0]), 12)
        c = shards((.172, .160, .172), 17 + k, cells=5, seg=10, rings=6, gap=.08, lift=.17, keep=lambda p_: abs(p_[1]) < .92); on, b = along(c, s, "wrist", "lowerarm", .52); out["Cuff_" + S] = (on, b, 12)
    # 石劍
    o = np.array([(.17, .26), (.225, .52), (.20, .80), (.255, 1.10), (.225, 1.42), (.275, 1.74), (.235, 2.02), (.06, 2.42), (-.10, 2.34), (-.265, 1.98), (-.225, 1.66), (-.27, 1.34), (-.21, 1.02), (-.245, .70), (-.18, .26)]); w = Bag().join(slab(o, .17))
    z = [(.02, .30), (-.06, .56), (.07, .80), (-.05, 1.06), (.08, 1.30), (-.04, 1.56), (.07, 1.80), (-.02, 2.06), (.0, 2.26)]; w.join(back(seam(z, .040, .090).join(seam([(.07, .80), (.14, .90), (.19, .88)], .024, .090)).join(seam([(-.05, 1.06), (-.13, 1.18), (-.20, 1.16)], .024, .090)).join(seam([(.08, 1.30), (.15, 1.44), (.19, 1.42)], .024, .090)).join(seam([(-.04, 1.56), (-.13, 1.68), (-.18, 1.66)], .024, .090))))
    w.join(rock((.36, .105, .135), 81, 9, 5, .13).move(t=(0, .20, 0))); w.join(tube([(0, -.46, 0), (0, .14, 0)], .050, rgb("7a4c30"), 7)); w.join(rock((.105, .10, .105), 82, 7, 5, .14).move(t=(0, -.54, 0)))
    for y_ in (-.32, -.16, 0): w.join(tube([(0, y_, 0), (0, y_ + .045, 0)], .060, rgb("c98a55"), 7))
    out["Sword"] = ("hold", w, 12); return out
CHEST = (.465, .315, .425), (0, 1.285, -.060)
UNDER_crack = lambda P: np.linalg.norm((P - CHEST[1]) / CHEST[0], axis=1) < .95
def slab(o, t):
    """石板：正反兩面往內縮一圈當倒角。"""
    n = len(o); mid = np.c_[np.zeros(n), o[:, 1]]; i_ = mid + (o - mid) * .74; i_[:, 1] = np.clip(i_[:, 1], o[:, 1].min() + .03, o[:, 1].max() - .10); P = np.r_[np.c_[o, np.full(n, t * .22)], np.c_[o, np.full(n, -t * .22)], np.c_[i_, np.full(n, t / 2)], np.c_[i_, np.full(n, -t / 2)]]; F, C = [], []
    for k in range(n): j = (k + 1) % n; F += [(k + n, j + n, j, k), (k, j, 2 * n + j, 2 * n + k), (j + n, k + n, 3 * n + k, 3 * n + j)]; C += [ROCK2, (ROCK, ROCK3)[k % 2], (ROCK, ROCK3)[k % 2]]
    c = len(P); m = i_.mean(0); P = np.r_[P, [[*m, t / 2], [*m, -t / 2]]]
    for k in range(n): j = (k + 1) % n; F += [(2 * n + k, 2 * n + j, c), (3 * n + j, 3 * n + k, c + 1)]; C += [ROCK, ROCK]
    return Bag().add(P, F, C)

# ================= 三連跳：長腿、腳下兩支大彈簧、頭上三根長羽毛、胸口三顆金牌 =================
def triple():
    ORANGE, ORANGE2, NAVY, CREAMY = rgb("ff8420"), rgb("d95a10"), rgb("3c62d8"), flat("fff6e6"); face = Bag()
    for s in (-1, 1): b, c, rz = eye(s, (.097, .112), (-s * .04, .02), "35b4c8", pupil=.24, ring=.50); face.join(b); face.join(brow(s, c, rz, [(-.070, .085), (.02, .135), (.115, .165)], [.022, .030, .010], rgb("3a2420")))
    y = EYES[1][0][1] - .225; face.join(mouth(0, y, .125, .110, .050, 6, gap=2, inside="8a1c2c", off=.012))                      # 咧嘴笑，缺一顆牙
    h = Bag(); P, F, C = [], [], []; n = 20
    for i, (y_, out_) in enumerate(((1.975, .000), (1.985, .028), (2.075, .030), (2.09, -.02))):                             # 頭帶：量頭的周長貼著繞一圈
        for k in range(n): a = 360 * k / n; P.append(round_(a, girth(a, min(max(y_, 1.99), 2.05)) + out_, y_) + MIDZ)
        if i: F += [((i - 1) * n + k, (i - 1) * n + (k + 1) % n, i * n + (k + 1) % n, i * n + k) for k in range(n)]; C += [ORANGE2 if i != 2 else ORANGE] * n
    h.add(P, F, C)
    for s, l in ((-1, .24), (1, .30)): h.join(tube(curve([(s * .02, 2.04, -.345), (s * .10, 2.00, -.46), (s * .16, 2.04 - l, -.52)], 5), [.03, .05, .055, .05, .012], ORANGE, 6))   # 頭帶的兩條尾巴
    for a, L, k in ((-36, .92, 0), (0, 1.06, 1), (36, .92, 2)):
        h.join(feather(L, ORANGE, NAVY, CREAMY).move(yaw(a * .35) @ spin([0, 0, 1], -a) @ spin([1, 0, 0], -8), round_(a * 1.0, .16, 2.09) + [0, 0, .02])); h.join(lathe([(.050, 0, GOLD), (.056, .04, GOLD), (.04, .09, GOLD)], GOLD, 8).move(spin([0, 0, 1], -a), round_(a, .165, 2.075) + [0, 0, .02]))
    ch = Bag(); strap = Bag()
    for s in (-1, 1): ch.join(tube(curve([(s * .235, 1.500, -.02), (s * .17, 1.385, .185), (0, 1.20, .235), (-s * .20, 1.06, .150)], 9), .034, ORANGE2, 5, flat=1.0)); ch.join(tube(curve([(s * .235, 1.500, -.02), (s * .15, 1.40, -.275), (0, 1.24, -.285), (-s * .20, 1.06, -.17)], 8), .034, ORANGE2, 5))
    for k, (x, y_) in enumerate(((-.155, 1.345), (0, 1.225), (.155, 1.345))): ch.join(lathe([(.082, 0, GOLD), (.082, .03, GOLD), (.062, .046, GOLD), (.056, .046, CREAMY), (.002, .058, CREAMY)], GOLD, 12).move(spin([1, 0, 0], 86), (x, y_, .225 if k != 1 else .245)))   # 三顆金牌：數三下
    belt = lathe([(.262, .925, ORANGE2), (.278, .94, ORANGE), (.278, 1.0, ORANGE), (.262, 1.015, ORANGE2)], ORANGE, 16, sz=.92).join(lathe([(.07, 0, GOLD), (.055, .03, GOLD), (.004, .045, GOLD)], GOLD, 10).move(spin([1, 0, 0], 90), (0, .97, .25)))
    out = {"Face": ("head", face), "Helmet": ("head", h, 40), "Chest": ("chest", ch), "Belt": ("hips", belt)}
    for s, S, k in ((".l", "L", 1), (".r", "R", -1)):
        on, b = along(lathe([(.066, 0, ORANGE2), (.078, .03, ORANGE), (.092, .18, ORANGE), (.104, .21, CREAMY), (.09, .225, CREAMY)], ORANGE, 10), s, "wrist", "lowerarm", .04); out["Cuff_" + S] = (on, b)
        a = AT["foot" + s]; f = np.array([a[0], 0, a[2]]); R = yaw(k * 16); boot = Bag()
        foot = ball(1, color=ORANGE, seg=12, rings=7).warp(lambda p: np.c_[p[:, 0] * .182, np.maximum(p[:, 1], -.50) * .200 + .100, p[:, 2] * .298 + .100]); boot.join(foot)                      # 大頭靴
        boot.join(lathe([(.158, -.015, CREAMY), (.165, 0, CREAMY), (.165, .035, CREAMY), (.155, .045, CREAMY)], CREAMY, 14, sz=1.62).move(t=(0, 0, .105), k=1.05))
        boot.join(lathe([(.115, .10, ORANGE), (.120, .24, ORANGE), (.142, .27, CREAMY), (.142, .325, CREAMY), (.12, .34, CREAMY)], ORANGE, 12).move(t=(0, 0, -.01)))
        boot.join(lathe([(.02, -.015), (.150, -.015), (.150, -.05), (.02, -.05)], DARK, 12).move(t=(0, 0, .05)))
        t = np.linspace(0, 3, 31); r = .165 - .012 * np.cos(t / 3 * 2 * np.pi); boot.join(tube(np.c_[np.cos(t * 2 * np.pi) * r, -.055 - t / 3 * .40, np.sin(t * 2 * np.pi) * r + .05], .034, STEEL, 5))    # 三圈彈簧
        boot.join(lathe([(.12, -.445, DARK), (.205, -.455, ORANGE), (.220, -.485, ORANGE), (.210, -.52, ORANGE2), (.01, -.52, ORANGE2)], ORANGE, 14).move(t=(0, 0, .05)))
        out["Boot_" + S] = ("foot" + s, boot.move(R, f), 46)
    for n, on in (("Sword", "hold"), ("Sword_L", "hold_l")):                                                                  # 兩把短彎刀，刀背三個孔似的金環
        w = Bag().join(tube([(0, -.15, 0), (0, .13, 0)], .036, NAVY, 7)).join(ball(.05, color=GOLD, seg=8, rings=5).move(t=(0, -.18, 0))).join(box(.24, .055, .085, GOLD, .02).move(t=(0, .15, 0)))
        w.join(blade2([(.055, .17), (.12, .42), (.15, .66), (.10, .88), (-.06, 1.06), (-.045, .80), (-.065, .55), (-.055, .17)], .055, STEEL, rgb("ffffff", .5)))
        for i in range(3): w.join(ball(.036, .036, .040, ORANGE, 6, 4).move(t=(.025 + .012 * i, .34 + i * .16, 0)))
        out[n] = (on, w)
    return out
def feather(L, c1, c2, tip):
    """長羽毛：往外彎、尖端白、中間一段深藍。"""
    n = 9; P, F, C = [], [], []; u = np.linspace(0, 1, n); w = np.interp(u, [0, .12, .45, .8, 1], [.022, .060, .098, .088, .012]); y = L * np.sin(u * 1.35) / np.sin(1.35); z = -.34 * L * u ** 2.2
    for i in range(n): P += [(-w[i], y[i], z[i] - .012), (0, y[i], z[i] + .030), (w[i], y[i], z[i] - .012), (0, y[i], z[i] - .034)]
    for i in range(n - 1):
        c = tip if i >= 6 else c2 if i in (4, 5) else c1
        for k in range(4): F.append((i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k)); C.append(c)
    b = Bag().add(P, F, C); return b.join(tube([(0, y[i], z[i] + .030) for i in range(0, n - 1, 2)], .012, GOLD, 4))
