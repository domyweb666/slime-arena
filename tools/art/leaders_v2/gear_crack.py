"""裂地的裝備：尖石頭盔、石頭肩甲與護頸（縫裡發橘光）、比人高的石劍。收到的 t 是 tripo.Skin，座標是靜止姿勢（頭已放大）。寫法看 gear.py。"""
import numpy as np
from shape import *
from gear import around as round_, yaw
flat = lambda h: rgb(h, .85)
ROCK, ROCK2, ROCK3 = rgb("6f655f"), rgb("544b47"), rgb("8b8078"); HOT, HOT2 = flat("ff6a14"), flat("ffd04a")
def rock(r, seed, seg=8, rings=5, jag=.16):
    """不規則石頭（硬邊）。"""
    g = np.random.default_rng(seed); t = np.linspace(-np.pi / 2, np.pi / 2, rings + 1); b = ball(1, color=ROCK, seg=seg, rings=rings); P = b.P[0]; k = 1 + g.uniform(-jag, jag, len(P)); k[:seg] = k[0]; k[-seg:] = k[-1]; b.P[0] = P * k[:, None] * np.asarray(r); return b
def shards(r, seed, cells=7, seg=16, rings=9, gap=.09, lift=.07, keep=None, colors=None, dim=False):
    """裂開的石殼：球面切成幾塊，塊跟塊中間露出裡面發亮的岩漿。keep(單位球上的點) 是 False 的地方不做。"""
    g = np.random.default_rng(seed); r = np.asarray(r, float) * np.ones(3); colors = colors or [ROCK, ROCK2, ROCK3]; b = Bag(); base = ball(1, color=HOT, seg=seg, rings=rings); P, F = base.P[0], [f for f, _ in base.F]
    s = g.normal(size=(cells * 5, 3)); s /= np.linalg.norm(s, axis=1)[:, None]
    if keep: s = s[[bool(keep(x)) for x in s]]
    pick = [s[0]];
    while len(pick) < min(cells, len(s)): pick.append(s[np.argmin(np.max(s @ np.array(pick).T, 1))])
    pick = np.array(pick); mids = np.array([P[f].mean(0) for f in F]); own = np.argmax(mids @ pick.T, 1); ok = np.array([keep is None or bool(keep(m)) for m in mids])
    core = [f for f, o in zip(F, ok) if o]; b.add(P * r * .985, core, [ROCK2 if mids[F.index(f)][2] > .15 and mids[F.index(f)][1] < .45 and dim else HOT for f in core])
    b.add(P * r * .95, [f[::-1] for f in core], ROCK2)                                       # 裡襯：掉在地上看到裡面時不要整片橘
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
def slab(o, t):
    """石板：正反兩面往內縮一圈當倒角。"""
    n = len(o); mid = np.c_[np.zeros(n), o[:, 1]]; i_ = mid + (o - mid) * .74; i_[:, 1] = np.clip(i_[:, 1], o[:, 1].min() + .03, o[:, 1].max() - .10); P = np.r_[np.c_[o, np.full(n, t * .22)], np.c_[o, np.full(n, -t * .22)], np.c_[i_, np.full(n, t / 2)], np.c_[i_, np.full(n, -t / 2)]]; F, C = [], []
    for k in range(n): j = (k + 1) % n; F += [(k + n, j + n, j, k), (k, j, 2 * n + j, 2 * n + k), (j + n, k + n, 3 * n + k, 3 * n + j)]; C += [ROCK2, (ROCK, ROCK3)[k % 2], (ROCK, ROCK3)[k % 2]]
    c = len(P); m = i_.mean(0); P = np.r_[P, [[*m, t / 2], [*m, -t / 2]]]
    for k in range(n): j = (k + 1) % n; F += [(2 * n + k, 2 * n + j, c), (3 * n + j, 3 * n + k, c + 1)]; C += [ROCK, ROCK]
    return Bag().add(P, F, C)

def back(b): return Bag().join(b).join(Bag().join(b).move(yaw(180)))
def horn(w, h, k): return lathe([(w, -.08, ROCK2), (w * .95, h * .5, (ROCK, ROCK3)[k % 2]), (w * .28, h, ROCK3)], ROCK, 5, close=True)
def hard(b): b.hard = 12; return b


def crack(t):
    M = np.array([0, 1.500, .165]); head = shards((.375, .345, .400), 3, cells=9, seg=16, rings=9, gap=.16, lift=.05, dim=True, keep=lambda p: p[1] > (.50 if p[2] > .35 else -.05 if p[2] < .1 else .20)).move(t=M)
    for k, (a, r, h, w, lean) in enumerate(((0, .14, .26, .10, 6), (62, .21, .42, .12, 30), (120, .20, .30, .11, 30), (180, .17, .36, .12, 24), (240, .20, .30, .11, 30), (298, .21, .42, .12, 30))):
        d = round_(a, np.sin(np.radians(lean)), np.cos(np.radians(lean))); head.join(horn(w, h, k).move(swing([0, 1, 0], d) @ yaw(k * 31), M + round_(a, r, .29)))
    for k, a in enumerate((-66, -40, -13, 13, 40, 66)):                                     # 額頭上那一圈石塊，壓在眉毛上面，中間留發光的縫
        r = max(t.radius((0, 0, .165), Y, a, 1.68, ["head"]), .30) + .035; head.join(rock((.088, .060, .050), 50 + k, 6, 4, .10).move(yaw(a), round_(a, r, 1.690) + [0, 0, .165]))
    for s in (-1, 1): head.join(rock((.070, .185, .120), 40 + s, 7, 5, .10).move(t=(s * .425, 1.40, .10)))
    neck = Bag()
    for k in range(12):                                                                      # 護頸：一圈石塊
        a = k * 30 + 15; y = 1.05 - .09 * np.cos(np.radians(a)); r = np.clip(t.radius((0, 0, -.03), Y, a, y, ["chest", "spine", "shoulder.l", "shoulder.r", "upperarm.l", "upperarm.r"]), .36, .50); neck.join(rock((.150, .095, .085), 60 + k, 6, 4, .10).move(yaw(a), round_(a, r + .01, y) + [0, 0, -.03]))
    out = {"Helmet": [("head", hard(head))], "Outfit": [("chest", hard(neck))], "Sword": [("hold", hard(sword()))]}
    for side, s in (("l", 1), ("r", -1)):
        p = shards((.300, .255, .300), 7 + s, cells=7, seg=12, rings=7, gap=.17, lift=.08, keep=lambda q: q[1] > -.55)
        for k, (a, h, w) in enumerate(((20, .24, .095), (140, .20, .085), (255, .22, .085))): p.join(horn(w, h, k).move(swing([0, 1, 0], round_(a, .5, 1)), round_(a, .13, .21)))
        out["Pauldron_" + side.upper()] = [("pauldron." + side, hard(p.move(spin([0, 0, 1], -s * 28), t.rest["upperarm." + side][1] + [s * .035, .10, .0])))]
    return out


def sword():
    """石劍：握把上方 .15 是護手、2.15 是尖端；單手握。"""
    o = np.array([(.17, .26), (.225, .52), (.20, .80), (.255, 1.10), (.225, 1.42), (.275, 1.74), (.235, 2.02), (.06, 2.42), (-.10, 2.34), (-.265, 1.98), (-.225, 1.66), (-.27, 1.34), (-.21, 1.02), (-.245, .70), (-.18, .26)]) * [1.05, 1]
    z = .092; w = slab(o, .17); w.join(back(seam([(.02, .30), (-.06, .56), (.07, .80), (-.05, 1.06), (.08, 1.30), (-.04, 1.56), (.07, 1.80), (-.02, 2.06), (0, 2.26)], .050, z).join(seam([(.07, .80), (.14, .90), (.19, .88)], .030, z)).join(seam([(-.05, 1.06), (-.13, 1.18), (-.20, 1.16)], .030, z)).join(seam([(.08, 1.30), (.15, 1.44), (.19, 1.42)], .030, z)).join(seam([(-.04, 1.56), (-.13, 1.68), (-.18, 1.66)], .030, z))))
    w.warp(lambda p: p * [1, .88, 1] + [0, -.02, 0]); w.join(rock((.36, .085, .135), 81, 9, 5, .10).move(t=(0, .165, 0))); w.join(tube([(0, -.26, 0), (0, .12, 0)], .046, rgb("6b4429"), 7)); w.join(rock((.105, .10, .105), 82, 7, 5, .12).move(t=(0, -.31, 0)))
    for y in (-.20,): w.join(tube([(0, y, 0), (0, y + .045, 0)], .056, rgb("a8703f"), 7))
    return w


def paint(tex, t):
    """身上的裂紋畫亮：打光會把橘色壓暗。"""
    r, g, b = np.moveaxis(tex, -1, 0); hot = np.clip((r - b - .42) / .15, 0, 1) * np.clip((r - .62) / .15, 0, 1) * np.clip((g - .22) / .1, 0, 1); hot[g > .88] = 0; k = hot[..., None]; return tex + (np.stack([np.ones_like(g), np.clip(g * 1.25 + .06, .42, .85), np.clip(b * .4, 0, .25)], -1) - tex) * k
Y = np.array([0, 1., 0])
