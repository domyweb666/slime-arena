"""第六步：特效序列圖。格子大小、格數、每格時間、錨點全部照 assets/flat/vfx 的 manifest，只換圖。
圖存「預乘」顏色：光的 alpha 接近 0（相加），煙塵 alpha 高（蓋上去）。用法：python 6_vfx.py"""
import json
import shutil
from s2 import *

SRC = os.path.join(REPO, "assets/flat/vfx")
FIRE = [(0, 0, 0), (60, 8, 4), (170, 34, 6), (246, 104, 16), (255, 190, 70), (255, 240, 180), (255, 255, 246)]
RED = [(0, 0, 0), (60, 2, 10), (160, 8, 18), (240, 40, 26), (255, 120, 60), (255, 220, 170), (255, 255, 246)]
HOLY = [(0, 0, 0), (6, 34, 30), (10, 96, 84), (40, 190, 150), (130, 240, 190), (220, 255, 226), (255, 255, 250)]
WHITE = [(0, 0, 0), (30, 26, 34), (92, 80, 74), (176, 152, 118), (240, 214, 164), (255, 244, 214), (255, 255, 255)]
N = Noise(77)
SOFT = [N.fbm(512, 512, 6, 6, 4) for _ in range(3)]
r = np.random.default_rng(3)


def tex(i, u, v):
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
    return map_coordinates(SOFT[i % 3], [(v * 512) % 512, (u * 512) % 512], order=1, mode="grid-wrap")


class Cell:
    """一格畫布，座標以錨點為原點、半寬為 1；畫 2 倍大再縮"""

    def __init__(s, w, h, px, py):
        s.w, s.h = w * 2, h * 2
        y, x = np.mgrid[0:s.h, 0:s.w] + .5
        s.x, s.y = (x - px * 2) / w, (y - py * 2) / w
        s.q, s.a = np.hypot(s.x, s.y), np.arctan2(s.y, s.x)
        s.rgb, s.al = np.zeros((s.h, s.w, 3), np.float32), np.zeros((s.h, s.w), np.float32)

    def light(s, t, name, alpha=.0):
        """發光：t 是強度 0..1"""
        c = ramp(np.clip(t, 0, 1), name)
        a = np.clip(t, 0, 1) * alpha
        s.rgb, s.al = s.rgb * (1 - a[..., None]) + c, s.al * (1 - a) + a

    def smoke(s, a, name, t):
        a = np.clip(a, 0, 1)
        s.rgb, s.al = s.rgb * (1 - a[..., None]) + ramp(t, name) * a[..., None], s.al * (1 - a) + a

    def ring(s, rad, wd, seed, wob=.10, sy=1.0):
        q = np.hypot(s.x, s.y / sy)
        u = s.a / (2 * np.pi)
        w = 1 + wob * (tex(seed, u * 2, seed * .37) - .5) * 2
        e = (q * w - rad) / wd
        return np.exp(-np.where(e > 0, e * 1.9, e * .75) ** 2)

    def rays(s, n, r0, r1, thin, seed, x=0., y=0., fan=None):
        g = np.random.default_rng(seed)
        o = np.zeros_like(s.x)
        dx, dy = s.x - x, s.y - y
        for i in range(n):
            a = 2 * np.pi * (i + g.uniform(-.35, .35)) / n if fan is None else fan[0] + g.uniform(-1, 1) * fan[1]
            u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
            b, L = r0 * g.uniform(.7, 1.2), r1 * g.uniform(.55, 1.1)
            t = (u - b) / max(L - b, 1e-3)
            w = thin * g.uniform(.6, 1.4) * np.clip(1 - t, 0, 1) ** .8 * st(-.02, .16, t) + 1e-4
            o = np.maximum(o, np.exp(-(v / w) ** 2) * st(-.02, .06, t) * st(1, .7, t))
        return o

    def puffs(s, items, name, bright, seed):
        """一團團有體積的塵：左上亮、右下暗。items：（x, y, 半徑, 濃度）"""
        for i, (x, y, rad, op) in enumerate(items):
            u, v = (s.x - x) / rad, (s.y - y) / rad
            q = np.hypot(u, v)
            n = tex(i + seed, s.x * .55 + i * .31, s.y * .55 + i * .17)
            m = tex(i + seed + 1, s.x * 1.3 + i * .11, s.y * 1.3 - i * .23)
            a = st(1.05, .25, q + (n - .5) * 1.5) * op
            s.smoke(a, name, bright + .26 * (-u * .5 - v * .7) + .35 * (m - .5))

    def out(s):
        im = np.dstack([s.rgb, s.al])
        e = np.minimum(np.minimum(np.arange(s.w), np.arange(s.w)[::-1])[None], np.minimum(np.arange(s.h), np.arange(s.h)[::-1])[:, None])
        im = im * st(0, 7, e)[..., None]                    # 碰到格子邊一定淡到 0
        im = np.clip(im, 0, 1).reshape(s.h // 2, 2, s.w // 2, 2, 4).mean((1, 3))
        return im


def shockwave(c, t, i):
    k = 1 - (1 - t) ** 2.2
    f = (1 - t) ** 1.1
    rad = .22 + .66 * k
    n = tex(1, c.a / 6.283 * 3, c.q * .9 - t)
    c.puffs([(np.cos(a) * rad * .98, np.sin(a) * rad * .98, .11 + .13 * k, .52 * f) for a in np.arange(16) * .3927 + .2], "dirt", .66, 1)
    c.light(c.ring(rad, .055 + .05 * f, 1) * f * (.55 + .7 * n), FIRE, .05)
    c.light(c.ring(rad * .72, .18, 2) * f ** 2 * .42, FIRE)


def slam(c, t, i):
    k = 1 - (1 - t) ** 3
    f = (1 - t) ** 1.4
    # 地面裂開的光：從中心往外的不規則裂縫
    cr = np.zeros_like(c.x)
    for j in range(9):
        a = j * .698 + r.random() * 0 + .35 * np.sin(j * 2.1)
        w = (c.a - a + np.pi) % (2 * np.pi) - np.pi + .22 * np.sin(c.q * 13 + j * 1.7) * c.q + .10 * np.sin(c.q * 31 + j)
        L = (.55 + .35 * np.sin(j * 1.3) ** 2) * (.45 + .55 * k)
        cr = np.maximum(cr, np.exp(-(w * c.q / (.017 * np.clip(1 - c.q / L, 0, 1) + 1e-4)) ** 2) * (c.q < L) * st(.03, .10, c.q))
    c.smoke(gaussian_filter(cr, 4) * .8 * min(1, 2.2 * (1 - t)), [(12, 6, 10), (26, 12, 12)], cr)
    c.light(cr * (.45 + .6 * f), FIRE)
    c.light(gaussian_filter(cr, 7) * 1.1 * f, FIRE)
    c.light(np.exp(-(c.q / (.10 + .30 * k)) ** 2) * f * .72, FIRE)
    c.light(c.rays(18, .16 + .4 * k, .5 + .45 * k, .012, 5) * f * .85, FIRE)


def thin_ring(pal, power):
    def go(c, t, i):
        k = 1 - (1 - t) ** 2.4
        f = (1 - t) ** 1.2
        rad = .25 + .62 * k
        n = tex(2, c.a / 6.283 * 4, t)
        c.light(c.ring(rad, .030 + .03 * f, 3, .05) * f * power * (.6 + .6 * n), pal)
        c.light(c.ring(rad * .92, .13, 4, .08) * f * power * .34, pal)
    return go


def halo(pal):
    def go(c, t, i):
        f = (1 - t) ** .9
        n = tex(0, c.a / 6.283 * 3, c.q * .5)
        c.light(np.exp(-(c.q / (.40 + .12 * t)) ** 2) * f * (.45 + .3 * n), pal)
        c.light(c.rays(14, .22, .86, .030, 8) * f * .45, pal)
    return go


def spark(pal, n, size, seed):
    def go(c, t, i):
        k = 1 - (1 - t) ** 2.6
        f = (1 - t) ** 1.25
        core = np.exp(-(c.q / (size * (.20 + .10 * k))) ** 2) * (1 - t) ** 2.4
        star = np.exp(-np.abs(c.x) * 26 / size) * np.exp(-(c.y / (size * .42)) ** 2) + np.exp(-np.abs(c.y) * 26 / size) * np.exp(-(c.x / (size * .62)) ** 2)
        c.light(np.exp(-(c.q / (size * .52)) ** 2) * f * .42, pal)
        c.light(c.rays(n, size * (.10 + .55 * k), size * (.42 + .62 * k), .024 * size, seed) * f, pal, .10)
        c.light(core * 1.1 + star * (1 - t) ** 3 * .9, pal, .15)
        g = np.random.default_rng(seed + 9)
        for j in range(n):                                 # 飛散的火星
            a, v = g.uniform(0, 6.28), g.uniform(.45, .98) * size
            x, y = np.cos(a) * v * k, np.sin(a) * v * k + .22 * t * t
            c.light(np.exp(-(((c.x - x) ** 2 + (c.y - y) ** 2) / (.017 * (1.2 - t)) ** 2)) * f, pal)
    return go


def dust(c, t, i):
    k = 1 - (1 - t) ** 2
    f = (1 - t) ** 1.15 * st(0, .06, t + .04)
    P = []
    for j in range(11):
        a = np.pi * (j + .5) / 11
        sx = np.cos(a)
        P.append((sx * (.20 + .56 * k), -.05 - .10 * np.sin(a) * k * (1 + (j % 3)) + .03 * (j % 2), .10 + .11 * k + .02 * (j % 3), .62 * f))
    c.puffs(P, "dirt", .76, 2)
    for j in range(9):
        a = np.pi * (j + .5) / 9
        x, y = np.cos(a) * (.3 + .5 * k), -np.sin(a) * (.20 + .15 * (j % 3)) * 4 * k * (1 - k * .9)
        c.smoke(np.exp(-((c.x - x) ** 2 + (c.y - y) ** 2) / .016 ** 2) * min(1, 3 * f), "dirt", np.full_like(c.x, .42))


def poof(c, t, i):
    k = 1 - (1 - t) ** 2
    f = (1 - t) ** 1.1
    P = [(np.cos(a) * .42 * k, np.sin(a) * .34 * k - .28 * t, .20 + .16 * k, .60 * f) for a in np.arange(9) * .698]
    c.puffs(P, [(24, 18, 40), (52, 42, 70), (96, 84, 108), (150, 138, 146), (206, 196, 184)], .52, 3)
    c.light(np.exp(-(c.q / .4) ** 2) * (1 - t) ** 3 * .55, WHITE)


def respawn(c, t, i):
    f = st(0, .10, t + .06) * st(1, .55, t)
    w = .20 * (1 - .55 * t)
    up = np.clip(-c.y, 0, 3)
    n = tex(0, c.x * .8, c.y * .45 + t * 1.4)
    beam = np.exp(-(c.x / (w * (.55 + .45 * np.minimum(up, 1)))) ** 2) * st(.0, .10, up) * st(1.72, .45, up + .4 * t)
    c.light(beam * f * (.32 + .55 * n), HOLY)
    c.light(np.exp(-(c.x / (w * .35)) ** 2) * st(0, .10, up) * st(1.5, .2, up + .5 * t) * f * .30, HOLY)
    for rad, p in ((.50 - .16 * t, .85), (.30 + .08 * t, .5)):   # 腳下斜看的光圈
        q = np.hypot(c.x, c.y / .46)
        c.light(np.exp(-((q - rad) / .045) ** 2) * f * p + np.exp(-((q - rad) / .13) ** 2) * f * .25, HOLY)
    g = np.random.default_rng(6)
    for j in range(16):
        x, v = g.uniform(-.42, .42), g.random()
        y = -((v + t * g.uniform(.5, 1.1)) % 1) * 1.35
        c.light(np.exp(-(((c.x - x) / .012) ** 2 + ((c.y - y) / .030) ** 2)) * f, HOLY)


def pickup(c, t, i):
    spark([(0, 0, 0), (40, 26, 4), (120, 86, 10), (230, 180, 30), (255, 226, 110), (255, 248, 200), (255, 255, 250)], 9, .85, 12)(c, t, i)


JOBS = {"shockwave-ring": shockwave, "slam-burst": slam, "ring-cream": thin_ring(WHITE, .85), "ring-amber": thin_ring(FIRE, 1.0), "ring-red": thin_ring(RED, 1.1),
        "halo-amber": halo(FIRE), "halo-red": halo(RED), "hit-spark": spark(FIRE, 13, .88, 1), "crit-hit": spark(RED, 17, .92, 2), "kill-burst": spark(RED, 24, .95, 4),
        "dust-puff": dust, "death-poof": poof, "respawn-shimmer": respawn, "star-burst-pickup": pickup}
for name, fn in JOBS.items():
    m = json.load(open("%s/%s/manifest.json" % (SRC, name), encoding="utf8"))
    W, H = Image.open("%s/%s/sprite-sheet.png" % (SRC, name)).size
    sheet = np.zeros((H, W, 4))
    n = len(m["frames"])
    for i, f in enumerate(m["frames"]):
        q = f["sheet"]
        c = Cell(q["width"], q["height"], *m["pivot"])
        fn(c, (i + .35) / n, i)
        sheet[q["y"]:q["y"] + q["height"], q["x"]:q["x"] + q["width"]] = c.out()
    m["program"], m["blend"] = "tools/art/style2/6_vfx.py:" + name, "premultiplied"
    save("assets/flat/vfx/%s/sprite-sheet.png" % name, sheet)
    json.dump(m, open(os.path.join(OUT, "assets/flat/vfx", name, "manifest.json"), "w", encoding="utf8"), ensure_ascii=False, indent=1)
# 碎片：四種發光的火星（2×2 格）
c = np.zeros((256, 256, 4))
y, x = (np.mgrid[0:128, 0:128] - 63.5) / 64
for i, (a, b) in enumerate(((.10, .75), (.16, .5), (.07, .9), (.22, .34))):
    v = np.exp(-(x / a) ** 2 - (y / b * 1.6) ** 2) * st(1, .7, np.hypot(x, y))
    c[(i // 2) * 128:(i // 2) * 128 + 128, (i % 2) * 128:(i % 2) * 128 + 128] = np.dstack([np.clip(v * 1.3, 0, 1)] * 3 + [v])
save("assets/flat/vfx/chips/chips.png", c)
print("VFX", len(JOBS))
