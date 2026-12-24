"""四個場地共用的貼圖集（2048，assets/arena/style2/atlas.png）。每一格都先畫高低再上色，色階全部用 s2.RAMP。
用法：python a2_atlas.py"""
from PIL import ImageDraw
from a2_tilemap import TILE
from s2 import *

src = np.asarray(Image.open(os.path.join(REPO, "tools/art/style2/arena_atlas_v1.png")).convert("RGB"), np.float32) / 255
A = np.zeros((2048, 2048, 3), np.float32) + np.array((20, 16, 26)) / 255
N = Noise(21)
r = N.r
INK = np.array((14, 11, 22)) / 255
RED = [(34, 6, 24), (84, 10, 24), (142, 18, 22), (196, 40, 26), (240, 96, 50), (255, 170, 110)]
OCHRE = [(44, 18, 26), (104, 46, 20), (164, 84, 18), (216, 130, 26), (248, 184, 62), (255, 232, 150)]
NAVY = [(10, 10, 30), (20, 28, 62), (30, 52, 98), (46, 82, 134), (92, 134, 174), (176, 206, 220)]
CRIMSON = [(30, 4, 28), (78, 8, 32), (132, 14, 34), (184, 26, 34), (232, 74, 50), (255, 160, 104)]


def put(name, im):
    x, y, w, h = TILE[name]
    assert im.shape[:2] == (h, w), (name, im.shape)
    A[y:y + h, x:x + w] = np.clip(im, 0, 1)


def grid(h, w):
    return np.mgrid[0:h, 0:w].astype(np.float32)


# ---------------- 石 ----------------
def rock(i):
    """一塊粗石：大劈裂面、裂縫、顆粒，苔只長一小片"""
    n = 256
    h = 9 * N.fbm(n, n, 3, 3, 4) + 4 * N.fbm(n, n, 12, 12, 3) + 1.5 * N.fbm(n, n, 60, 60, 2)
    d1, d2, k = N.cells(n, n, 3)
    lev = r.random(9)[k]
    h += 7 * lev - 5 * st(.07, 0, d2 - d1)
    e = edge(n, n, 24)
    h += 14 * np.minimum(e, 1) ** .6
    im = paint(h, "stone", .9, .50, 1.0, .45, 5, .20 * (lev - .5) + .20 * (N.fbm(n, n, 20, 20, 3) - .5), False)
    im = mix(im, im * (1.10, .98, .84), st(.45, .65, N.fbm(n, n, 4, 4, 3)) * .8)          # 有些面偏暖
    im = mix(im, ramp(.8 + .2 * lev, "stone"), st(.10, .02, np.abs(e - .30)) * .30)
    im = mix(im, INK, st(.10, .0, e) * .8)
    m = st(.60, .74, N.fbm(n, n, 5, 5, 4) + .16 * (grid(n, n)[0] / n < .35)) * (.7 if i % 2 else .35)
    put("stone%d" % i, mix(im, ramp(.30 + .55 * N.fbm(n, n, 44, 44, 3), "leaf"), m))


def courses(w, h, rows, wid, ramp_name, base, chip=1.0, moss=0.0, seam=3.2, warm=.6):
    """砌石：一列一列錯開的大石塊，每塊的高低、斜度、深淺都不同，缺角、裂縫、接縫近黑。左右可接續"""
    y, x = grid(h, w)
    wob = (N.fbm(h, w, 8, 4, 3) - .5) * 9 * chip
    H, tone, E, hot = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32), np.zeros((h, w), np.float32), np.zeros((h, w), np.float32)
    ys = np.linspace(0, h, rows + 1) + np.r_[0, r.uniform(-.10, .10, rows - 1) * h / rows, 0]
    for i in range(rows):
        c = max(round(w / wid), 1)
        cuts = (np.arange(c) + r.uniform(-.18, .18, c) + (i % 2) * .5) * w / c
        for j in range(c):
            x0, x1 = cuts[j], cuts[(j + 1) % c] + (w if j == c - 1 else 0)
            for off in (-w, 0, w):
                u, v = x - x0 - off, y - ys[i]
                W, G = x1 - x0, ys[i + 1] - ys[i]
                m = (u >= 0) & (u < W) & (v >= 0) & (v < G)
                if not m.any():
                    continue
                e = np.minimum(np.minimum(u, W - u), np.minimum(v, G - v)) + wob
                cx = np.minimum(np.minimum(np.hypot(u, v), np.hypot(W - u, v)), np.minimum(np.hypot(u, G - v), np.hypot(W - u, G - v)))
                e = np.minimum(e, (cx - 9 * chip) * .9)                    # 四角磨掉
                E[m] = e[m]
                a, b = r.uniform(-1, 1, 2)
                s_ = np.random.default_rng(int(r.integers(1 << 30)))
                H[m] = (a * (u / W - .5) * 9 + b * (v / G - .5) * 9)[m]
                tone[m] = s_.normal(0, .075)
                hot[m] = s_.random()
    H += 15 * st(0, 13, E) ** .7 + 6 * N.fbm(h, w, 10, 5, 4) + 2.4 * N.fbm(h, w, 56, 28, 2)
    d1, d2, _ = N.cells(h, w, 5)
    H -= 4 * st(.05, 0, d2 - d1) * st(.55, .66, N.fbm(h, w, 6, 3, 3)) * chip
    im = paint(H, ramp_name, .8, base, .95, .42, 5, tone + .16 * (N.fbm(h, w, 28, 14, 3) - .5))
    im = mix(im, im * (1.13, .98, .82), st(.55, .8, hot) * warm)
    im = mix(im, im * (.90, .97, 1.10), st(.35, .1, hot) * warm)
    im = mix(im, ramp(np.full((h, w), min(base + .42, .97)), ramp_name), st(3, .6, np.abs(E - 5.5)) * .32 * (shade(H, .8) > .5))
    if moss:
        im = mix(im, ramp(.25 + .5 * N.fbm(h, w, 60, 30, 3), "leaf"), st(.58, .72, N.fbm(h, w, 7, 4, 4)) * moss)
    return mix(im, INK, st(seam, .4, E) * .92)


def slabs():
    n = 256
    for nm, rn, b in (("slab", "stone", .60), ("mslab", "bone", .62)):          # 看台踏面：一塊大石板，前緣踩亮
        y, x = grid(n, n)
        e = edge(n, n, 16)
        H = 12 * np.minimum(e, 1) ** .6 + 7 * N.fbm(n, n, 4, 4, 4) + 2 * N.fbm(n, n, 40, 40, 2)
        d1, d2, _ = N.cells(n, n, 3)
        H -= 4 * st(.045, 0, d2 - d1) * st(.45, .6, N.fbm(n, n, 4, 4, 2))
        im = paint(H, rn, .85, b, .9, .4, 5, .14 * (N.fbm(n, n, 18, 18, 3) - .5) + .12 * st(n * .55, n, y), False)
        put(nm, mix(im, INK, st(.32, 0, e) * .85))
    H = 5 * N.fbm(n, n, 4, 4, 4) + 1.6 * N.fbm(n, n, 50, 50, 2)
    d1, d2, _ = N.cells(n, n, 3)
    vein = st(.05, 0, d2 - d1) * st(.4, .6, N.fbm(n, n, 5, 5, 3))
    im = paint(H - 3 * vein, "bone", .9, .70, .7, .35, 5, -.10 * vein + .10 * (N.fbm(n, n, 7, 7, 3) - .5))
    put("marble", im)


def column():
    n = 256
    y, x = grid(n, n)
    p = (x / n * 8) % 1
    H = 11 * np.sin(p * np.pi) ** .55 + 4 * N.fbm(n, n, 10, 4, 3) + 1.5 * N.fbm(n, n, 50, 50, 2)
    H -= 7 * st(.62, .72, N.fbm(n, n, 8, 5, 3))                                    # 崩掉的稜
    im = paint(H, "bone", .8, .60, .95, .4, 5, .10 * (N.fbm(n, n, 4, 3, 3) - .5))
    put("column", mix(im, INK, st(.10, .0, np.minimum(p, 1 - p)) * .7))


def arch():
    """牆上的拱門：外圈楔形石、裡面黑、鐵柵，下緣一點火光"""
    n = 256
    y, x = grid(n, n)
    im = courses(n, n, 4, 128, "bone", .52)
    cx, cy, R = n / 2, 118.0, 74.0
    q, an = np.hypot(x - cx, y - cy), np.arctan2(cy - y, x - cx)
    inside = np.where(y < cy, q < R, np.abs(x - cx) < R)
    d = np.where(y < cy, q - R, np.abs(x - cx) - R)
    seg = (an / np.pi * 9) % 1
    f = np.where(y < cy, np.minimum(seg, 1 - seg) * 22, np.minimum((y / 34) % 1, 1 - (y / 34) % 1) * 30)
    H = 12 * st(0, 6, np.minimum(np.minimum(d, 32 - d), f)) + 4 * N.fbm(n, n, 14, 14, 3)
    band = paint(H, "bone", .9, .64, .95, .4, 4, 0, False)
    band = mix(band, INK, st(2.4, .3, np.minimum(np.minimum(d, 32 - d), f)) * .85)
    im = mix(im, band, ((d >= 0) & (d < 32)).astype(float))
    hole = ramp(.05 + .16 * st(110, 250, y) * (1 + .4 * N.fbm(n, n, 6, 6, 3)), [(8, 6, 16), (30, 14, 24), (92, 38, 24), (170, 84, 36)])
    bx, by = np.abs(((x + 8) / 25) % 1 - .5) * 25, np.abs((y / 50) % 1 - .5) * 50
    im = mix(im, hole, inside.astype(float))
    for b in (by, bx):
        bar = ramp(.62 - b / 12 + .1 * (N.fbm(n, n, 20, 20, 2) - .5), "iron")
        im = mix(im, bar, (inside & (b < 4.6)).astype(float))
        im = mix(im, INK, (inside & (b >= 4.6) & (b < 6.4)).astype(float) * .8)
    im = mix(im, im * .35, st(26, 0, np.where(y < cy, R - q, R - np.abs(x - cx))) * inside * .8)
    put("arch", im)


# ---------------- 木 ----------------
def wood(w, h, n_line, knots=2):
    """木紋沿 x 方向的高低"""
    y, x = grid(h, w)
    warp = 10 * (N.fbm(h, w, 5, 2, 3) - .5)
    hgt = np.zeros((h, w), np.float32)
    v = (y + warp) / h
    for _ in range(knots):
        kx, ky, s = r.uniform(.1, .9) * w, r.uniform(.25, .75), r.uniform(.05, .11)
        d = np.hypot((x - kx) / (h * 1.4), v - ky)
        v = v + s * np.exp(-(d / .16) ** 2) * np.sign(v - ky)
        hgt -= 5 * np.exp(-(d / .07) ** 2)
    g = np.abs(((v * n_line + .3 * np.sin(x / w * 7)) % 1) - .5) * 2
    hgt += 3.2 * st(.0, .55, g) + 4.0 * N.fbm(h, w, 8, max(h // 5, 4), 3) + 1.1 * N.fbm(h, w, 14, max(h // 3, 6), 2)
    return hgt - 6 * st(.72, .80, N.fbm(h, w, 5, max(h // 8, 3), 3))


def plank_im(w, h, base, knots=2, lines=4, nails=True):
    g = wood(w, h, lines, knots)
    e = edge(h, w, 7)
    g += 7 * np.minimum(e, 1)
    y, x = grid(h, w)
    im = paint(g, "wood", .8, base, .9, .40, 4, .18 * (N.fbm(h, w, 6, 2, 3) - .5), False)
    im = mix(im, ramp(np.full((h, w), .86), "wood"), st(.5, .1, np.abs(e - 1.1)) * (y < h / 2) * .55)
    im = mix(im, INK, st(.55, 0, e) * .9)
    if nails:
        for nx in (16, w - 16):
            for ny in (h * .28, h * .72):
                q = np.hypot(x - nx, y - ny)
                im = mix(im, INK, st(6.5, 4.5, q))
                im = mix(im, ramp(.72 - (x - nx + y - ny) / 14, "iron"), st(4.8, 3.8, q))
    return im


def woods():
    for i in range(8):
        put("plank%d" % i, plank_im(512, 64, (.40, .46, .36, .50, .43, .38, .48, .34)[i]))
    w, h = 256, 512
    g = wood(h, w, 7, 3).T
    g += 7 * st(.30, .55, N.fbm(h, w, 12, 9, 3)) + 5 * N.fbm(h, w, 5, 14, 3)
    put("log", paint(g, "wood", .8, .40, 1.0, .5, 5, .20 * (N.fbm(h, w, 4, 6, 3) - .5)))
    # boards：牆面，三條粗橫木；boards2：直板，寬窄不同
    im = np.concatenate([plank_im(512, t, b, 3, 5) for t, b in ((74, .50), (92, .42), (90, .36))])
    put("boards", im)
    cuts = [0, 70, 122, 200, 262, 330, 388, 456, 512]
    im = np.concatenate([plank_im(256, b - a, r.uniform(.34, .48), 1, 3).transpose(1, 0, 2) for a, b in zip(cuts, cuts[1:])], 1)
    put("boards2", im)
    put("seatwood", plank_im(512, 64, .60, 1, 3))
    n = 128
    y, x = grid(n, n) / n
    q = np.hypot(x - .5, y - .5) * 2
    ring = .5 + .5 * np.sin(q * 34 + 3 * N.fbm(n, n, 4, 4, 2))
    t = .56 + .20 * ring - .35 * st(.8, .97, q) + .25 * (N.fbm(n, n, 20, 20, 2) - .5) - .3 * st(.05, .0, np.abs(np.sin(np.arctan2(y - .5, x - .5) * 1.5 + 1))) * q
    put("logend", ramp(t, "wood"))


def door():
    n = 256
    im = np.concatenate([plank_im(n, 64, .40 + .04 * (i % 2), 1, 4, False).transpose(1, 0, 2) for i in range(4)], 1)
    y, x = grid(n, n)
    e = np.minimum(np.minimum(x, n - 1 - x), np.minimum(y, n - 1 - y))
    fr = paint(4 * N.fbm(n, n, 14, 14, 3) + 6 * st(0, 6, np.minimum(e, 26 - e)), "iron", 1.1, .50, .9, .4, 3, 0, False)
    im = mix(im, fr, st(26, 24.5, e))
    im = mix(im, INK, np.maximum(st(5, 1, np.abs(e - 27)), st(4, 0, e)) * .9)
    for a in np.linspace(14, n - 14, 5):
        for px, py in ((a, 13), (a, n - 13), (13, a), (n - 13, a)):
            q = np.hypot(x - px, y - py)
            im = mix(im, INK, st(8.5, 6, q))
            im = mix(im, ramp(.72 - (x - px + y - py) / 20, "gold"), st(6.2, 5, q))
    put("door", im)
    # 鐵柵：後面是黑的
    p, q = np.abs((x / 32) % 1 - .5) * 32, np.abs((y / 64) % 1 - .5) * 64
    im = np.zeros((n, n, 3), np.float32) + ramp(.03 + .10 * y / n, [(6, 6, 14), (36, 18, 28), (90, 40, 30)])
    for b, w_ in ((q, 6.0), (p, 7.0)):
        im = mix(im, ramp(.70 - b / 13 + .16 * (N.fbm(n, n, 24, 24, 2) - .5), "iron"), (b < w_).astype(float))
        im = mix(im, INK, ((b >= w_) & (b < w_ + 2)).astype(float) * .8)
    k = np.hypot(p, q)
    im = mix(im, ramp(.75 - k / 16, "gold"), st(9, 8, k))
    put("bars", im)


# ---------------- 布 ----------------
def cloths():
    n = 256
    g = 5 * N.fbm(n, n, 7, 2, 3) + 1.2 * N.fbm(n, n, 64, 64, 2)
    t = .70 + .9 * (shade(g, 1.6) - .5) + .25 * cavity(g, 5)
    gray = [(48, 38, 62), (112, 98, 114), (176, 166, 164), (226, 220, 208), (255, 253, 244)]
    put("cloth", ramp(t, gray))
    # 帆布：皺摺、縫線、補丁
    y, x = grid(n, n)
    g = 9 * N.fbm(n, n, 5, 2, 3) + 1.5 * N.fbm(n, n, 60, 60, 2) + 5 * np.sin(x / n * 2 * np.pi * 3)
    im = ramp(.68 + .8 * (shade(g, .8) - .5) + .25 * cavity(g, 6) - .22 * st(.6, 1, y / n), gray)
    for x0, y0, w, h in ((150, 60, 66, 54), (40, 160, 50, 60)):
        e = np.minimum(np.minimum(x - x0, x0 + w - x), np.minimum(y - y0, y0 + h - y))
        im = mix(im, im * (.82, .78, .74), st(0, 2, e))
        im = mix(im, INK, st(2.2, .6, np.abs(e - 1)) * .7)
        im = mix(im, ramp(np.full((n, n), .8), "straw"), st(1.6, .8, np.abs(e - 6)) * (((x + y) // 5) % 2) * .9)
    put("canvas", im)


def flag(i, col, emblem, trim="gold"):
    """直掛的戰旗：布紋、磨破的下緣、鑲邊、原創紋樣（缺口太陽／三道爪弧／盾與城垛／桂冠與雙劍）"""
    w, h = 256, 512
    y, x = grid(h, w)
    g = 10 * N.fbm(h, w, 6, 2, 3) + 1.2 * N.fbm(h, w, 60, 90, 2) + 5 * np.sin(x / w * 13 + 2 * np.sin(y / h * 5))
    t = .54 + 1.0 * (shade(g, .7, False) - .5) + .2 * cavity(g, 5, False) - .20 * (y / h) + .10 * (N.fbm(h, w, 6, 9, 3) - .5)
    im = ramp(t, col)
    b = ramp(t + .18, trim)
    ex = np.minimum(x, w - 1 - x)
    im = mix(im, b, np.maximum(st(13, 11, np.abs(ex - 13)), st(12, 10, np.abs(y - 36))))
    im = mix(im, im * .35, np.maximum(st(5, 1, np.abs(ex - 29)), st(5, 1, np.abs(y - 52))) * .8)
    u, v = (x - w / 2) / 100, (y - 225) / 100
    q, an = np.hypot(u, v), np.arctan2(u, -v)
    if emblem == "sun":
        disc = st(.03, 0, np.abs(q - .46) - .10) * st(.30, .36, np.abs(np.abs(an) - 1.57))
        s8 = np.abs(((an / (2 * np.pi) * 8) % 1) - .5)
        s = np.clip(disc + st(.24, .20, q) + st(.12, .05, s8 * q * 1.2) * st(.62, .68, q) * st(1.02, .9, q + .3 * s8), 0, 1)
    elif emblem == "claw":
        s = 0
        for k in (-1, 0, 1):
            c = u - k * .40 - .30 * (v * .8) ** 2 + .1
            s = np.maximum(s, st(.02, -.02, np.abs(c) - .13 * np.clip(1 - np.abs(v / 1.05) ** 2, 0, 1)) * (np.abs(v) < 1.0))
    elif emblem == "tower":
        body = (np.abs(u) < .42 - .06 * v) & (v > -.35) & (v < .62)
        top = (np.abs(u) < .60) & (v > -.72) & (v < -.35) & ~((v < -.54) & (np.abs((u / .24 + .5) % 1 - .5) > .30))
        gate = (np.hypot(u, np.minimum(v - .30, 0)) < .19) & (v < .64)
        s = gaussian_filter((((body | top) & ~gate) | ((v > .66) & (v < .80) & (np.abs(u) < .64))).astype(np.float32), 1.5)
        s = np.maximum(s, st(.05, .02, np.abs(np.abs(u) - .82 + .10 * v * v)) * st(1.0, .9, np.abs(v)))
    else:
        s = 0
        for sg in (-1, 1):
            for k in range(9):
                a = 2.75 - k * .27
                cx, cy = sg * np.sin(a) * .74, -np.cos(a) * .74
                aa = a + .55
                du, dv = u - cx, v - cy
                lu, lv = du * sg * np.cos(aa) + dv * np.sin(aa), -du * sg * np.sin(aa) + dv * np.cos(aa)
                s = np.maximum(s, st(.02, -.02, np.hypot(lu / 2.4, lv) - .068))
            c = np.abs(u * .72 + sg * v * .70)
            along = u * .70 * sg - v * .72 * 1.0
            s = np.maximum(s, st(.02, -.01, c - .045 * st(.62, .40, along)) * (np.abs(along) < .62))
            s = np.maximum(s, ((np.abs(along + .34) < .04) & (c < .15)).astype(np.float32))
    s = np.asarray(s, np.float32)
    im = mix(im, im * .3, np.clip(gaussian_filter(s, 5) * 1.5, 0, 1) * .7)
    im = mix(im, b * 1.05, s)
    if i >= 2:                                                                       # 高級場地：下緣一排流蘇
        k = np.abs((x / 16) % 1 - .5) * 2
        im = mix(im, ramp(.75 - .5 * k + .2 * (N.fbm(h, w, 30, 30, 2) - .5), trim), st(462, 466, y))
        im = mix(im, INK, st(6, 2, np.abs(y - 462)) * .8)
    put("flag%d" % i, im)


# ---------------- 小格 ----------------
def small():
    n = 128
    y, x = grid(n, n) / n
    g = 5 * N.fbm(n, n, 6, 6, 3) + 2 * N.fbm(n, n, 30, 30, 2)
    put("iron", paint(6 * N.fbm(n, n, 4, 4, 3) + .8 * N.fbm(n, n, 24, 24, 2), "iron", 1.0, .36 + .35 * (1 - y), .9, .35, 5) * (1, .98, .96))
    put("gold", paint(6 * N.fbm(n, n, 4, 4, 3) + .8 * N.fbm(n, n, 24, 24, 2), "gold", 1.0, .50 + .36 * (1 - y), .9, .5, 3))
    put("clay", paint(g + 3 * np.sin(y * 40), "leather", 1.0, .60, .9, .4, 3) * (1.12, .92, .82))
    put("white", np.ones((n, n, 3)))
    put("flame", ramp(1 - y, [(120, 20, 10), (240, 110, 20), (255, 220, 110), (255, 250, 220)]))
    for nm in ("skin", "paint"):
        X, Y = TILE[nm][:2]
        old = src[Y:Y + n, X:X + n]
        put(nm, np.clip(.5 + (old - old.mean((0, 1))) * 1.2 + (old.mean((0, 1)) - .5) * 1.06 + .03, 0, 1))
    for i in range(8):                                                                # 臉：沿用原圖，提亮、加對比
        X, Y = TILE["head%d" % i][:2]
        c = src[Y:Y + n, X:X + n]
        put("head%d" % i, np.clip((c - .42) * 1.12 + .50, 0, 1) * (1.04, 1.0, .94))


def big_cells():
    n = 256
    y, x = np.mgrid[0:n, 0:n] / n
    p = (y * 6 + x * 2) % 1                                                           # 麻繩
    s = np.sin(p * np.pi)
    f = .5 + .5 * np.sin((x * 26 - y * 10 + p * 1.5) * 2 * np.pi)
    t = .08 + .62 * s ** .8 + .14 * f + .16 * (p < .5) * s - .5 * st(.12, 0, np.minimum(p, 1 - p)) + .14 * (N.fbm(n, n, 40, 40, 2) - .5)
    put("rope", ramp(t, "straw") * (.92, .84, .78))
    g = 5 * N.fbm(n, n, 22, 3, 3) + 2 * N.fbm(n, n, 60, 6, 2)
    put("bone", paint(g, "bone", 1.0, .30 + .55 * y, .8, .4, 4))
    v = 6 * N.fbm(n, n, 4, 30, 3)
    put("vine", paint(v, "leaf", 1.0, .34, .9, .4, 4) * (1.05, .92, .9))
    d1, d2, k = N.cells(n, n, 9)                                                      # 炭火：塊是黑的、縫是亮的
    hot = st(.30, .0, d2 - d1) * st(1.0, .3, np.hypot(x - .5, y - .5) * 2 + .4 * (N.fbm(n, n, 4, 4, 2) - .5))
    put("ember", ramp(.22 + .22 * r.random(81)[k] + .8 * hot, [(18, 10, 14), (60, 22, 20), (170, 46, 16), (248, 130, 30), (255, 226, 130)]))
    hide = 6 * N.fbm(n, n, 5, 5, 4) + 3 * N.fbm(n, n, 60, 16, 3)
    put("hide", paint(hide, "leather", 1.0, .46, .9, .4, 4, .3 * (N.fbm(n, n, 3, 3, 3) - .5)))
    # 乾草捆、樹葉：跟沙坑樣張同一個畫法
    n2 = 512
    im = Image.fromarray((ramp(np.full((n2, n2), .10), "straw") * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for t in np.sort(r.random(2600)):
        px, py, L, a = r.random() * n2, r.random() * n2, r.uniform(40, 120), r.normal(0, .30)
        c = tuple(int(q * 255) for q in ramp(np.array(.14 + .62 * t + r.normal(0, .06)), "straw"))
        d.line([(px, py), (px + np.cos(a) * L, py + np.sin(a) * L)], fill=c, width=int(r.integers(2, 6)))
    im = np.asarray(im.resize((256, 256), Image.LANCZOS), np.float32) / 255
    Y, X = np.mgrid[0:256, 0:256]
    for x0 in (66, 190):
        k = np.abs(X - x0)
        im = mix(im, im * .3, st(20, 8, k))
        im = mix(im, ramp(.75 - k / 14 + .2 * np.sin(Y * .55 + X * .4), "leather"), st(9, 7.5, k))
    put("hay", mix(im, np.array((30, 16, 18)) / 255, st(.9, 0, edge(256, 256, 16)) * .8))
    im = Image.fromarray((ramp(np.full((n2, n2), .08), "leaf") * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for t in np.sort(r.random(1500) ** .85):
        px, py, L, a = r.random() * n2, r.random() * n2, r.uniform(26, 52), 1.57 + r.normal(0, .75)
        c, s, w = np.cos(a), np.sin(a), r.uniform(.20, .30)
        P = lambda u, q: (px + c * u * L - s * q * L, py + s * u * L + c * q * L)
        v = .10 + .62 * t + r.normal(0, .05)
        C = lambda o: tuple(int(q * 255) for q in ramp(np.array(v + o), "leaf"))
        d.polygon([P(0, 0), P(.35, w), P(1, 0), P(.35, -w)], fill=C(-.12))
        d.polygon([P(0, 0), P(.35, w), P(1, 0)] if c < 0 else [P(0, 0), P(.35, -w), P(1, 0)], fill=C(.10))
        d.line([P(0, 0), P(.95, 0)], fill=C(.26), width=2)
    put("leaf", np.asarray(im.resize((256, 256), Image.LANCZOS), np.float32) / 255)
    # 茅草屋頂：一層一層垂下來
    w, h = 512, 256
    im = Image.fromarray((ramp(np.full((h * 2, w * 2), .08), "straw") * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for layer in range(5):
        y0 = (layer - .3) * h * 2 / 4.6
        for t in np.sort(r.random(1100)):
            px, L = r.random() * w * 2, r.uniform(90, 150)
            top = y0 + r.uniform(-20, 30)
            c = tuple(int(q * 255) for q in ramp(np.array(.16 + .50 * t + r.normal(0, .06)), "straw") * np.array((.92, .84, .74)))
            for ox in (-w * 2, 0, w * 2):
                d.line([(px + ox, top), (px + ox + r.normal(0, 7), top + L)], fill=c, width=int(r.integers(2, 6)))
    im = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255
    yy = grid(h, w)[0]
    put("thatch", im * (.62 + .5 * (((yy / h * 4.6 + .3) % 1)))[..., None])


def roof():
    """陶瓦：一列一列的半圓瓦，下緣壓在下一列上"""
    w, h = 512, 256
    y, x = grid(h, w)
    row = np.floor(y / 51.2)
    u, v = (x / 32) % 1, (y / 51.2) % 1
    cid = (np.floor(x / 32) + row * 16).astype(int)
    t = r.random(200)[cid % 200]
    H = 13 * np.sin(u * np.pi) ** .6 + 5 * v + 3 * N.fbm(h, w, 30, 15, 3)
    pal = [(30, 12, 26), (76, 28, 30), (128, 48, 34), (176, 76, 44), (214, 118, 68), (244, 172, 112)]
    im = paint(H, pal, .85, .44, .95, .35, 5, .24 * (t - .5) + .12 * (v - .5))
    im = mix(im, im * (.86, .92, .92), (t > .8) * .8)
    put("roof", mix(im, INK, np.maximum(st(.10, .02, v), st(.10, .02, np.minimum(u, 1 - u)) * .8) * .85))


def trims():
    w, h = 512, 64
    y, x = grid(h, w)
    e = np.minimum(y, h - 1 - y)
    # 飾帶：深紅底、金色回紋
    base = ramp(.42 + .3 * (N.fbm(h, w, 40, 6, 3) - .5), CRIMSON)
    u = (x / 64) % 1 * 64
    k = np.zeros((h, w), bool)
    for x0, y0, x1, y1 in ((4, 14, 60, 21), (4, 14, 11, 50), (4, 43, 46, 50), (39, 27, 46, 50), (22, 27, 46, 34), (53, 14, 60, 50)):
        k |= (u >= x0) & (u < x1) & (y >= y0) & (y < y1)
    s = gaussian_filter(k.astype(np.float32), .8, mode="wrap")
    H = 5 * s + 1.5 * N.fbm(h, w, 60, 8, 2)
    im = mix(base, base * .4, np.clip(gaussian_filter(s, 3) * 1.4, 0, 1) * .7)
    im = mix(im, paint(H, "gold", 1.4, .56, .9, .3, 3), s)
    im = mix(im, paint(4 * st(0, 4, e) + N.fbm(h, w, 60, 8, 2), "gold", 1.2, .60, .9, .3, 3), st(9, 8, e))
    put("frieze", mix(im, INK, np.maximum(st(2, .4, e), st(2, .5, np.abs(e - 9.5))) * .85))
    # 牆頂壓石、石椅邊
    for nm, rn, b, wid in (("coping", "bone", .72, 128), ("seatstone", "stone", .66, 170)):
        put(nm, courses(w, h, 1, wid, rn, b, .5, 0, 2.6, .35))


def shield():
    n = 256
    y, x = grid(n, n)
    u, v = (x - 127.5) / 128, (y - 127.5) / 128
    q, an = np.hypot(u, v), np.arctan2(u, -v)
    H = 22 * st(1.0, .86, q) - 9 * st(.80, .76, q) + 10 * np.sqrt(np.clip(1 - (q / .8) ** 2, 0, 1)) + 14 * st(.26, .16, q) + 3 * N.fbm(n, n, 12, 12, 3)
    im = paint(H, CRIMSON, .8, .50, .95, .35, 5, 0, False)
    g = paint(H, "gold", .8, .52, 1.0, .4, 5, 0, False)
    rays = st(.10, .04, np.abs(((an / (2 * np.pi) * 12) % 1) - .5) * q * 1.6) * st(.30, .34, q) * st(.72, .64, q)
    im = mix(im, g, np.maximum(np.maximum(st(.77, .80, q), st(.28, .25, q)), rays))
    im = mix(im, INK, np.maximum(st(.02, .005, np.abs(q - .785)), st(.03, .01, np.abs(q - .29))) * .85)
    im = mix(im, INK, st(.97, 1.0, q) * .9)
    put("shield", im)


def relief():
    """石雕橫幅：一整排盾與交叉的矛，淺浮雕"""
    w, h = 512, 256
    y, x = grid(h, w)
    H = 5 * N.fbm(h, w, 12, 6, 4) + 1.5 * N.fbm(h, w, 60, 30, 2)
    e = np.minimum(y, h - 1 - y)
    H += 12 * st(20, 14, e)
    for c in (0, 128, 256, 384, 512):
        u, v = x - c, y - h / 2
        for sg in (-1, 1):
            d = np.abs(u * .86 + sg * v * .5)
            H += 9 * st(6, 3, d) * (np.abs(v) < 92) * (np.abs(u) < 64)
        q = np.hypot(u, v)
        H = np.maximum(H, (12 + 14 * np.sqrt(np.clip(1 - (q / 50) ** 2, 0, 1)) + 7 * st(18, 12, q) - 5 * st(4, 1, np.abs(q - 38))) * (q < 50))
    im = paint(H, "bone", .85, .54, 1.0, .5, 6, .12 * (N.fbm(h, w, 16, 8, 3) - .5))
    put("relief", mix(im, INK, st(3, .5, e) * .8))


def rome_floor():
    n = 256
    y, x = grid(n, n)
    u, v = np.abs(x - 127.5), np.abs(y - 127.5)
    d = u + v
    im = paint(4 * N.fbm(n, n, 6, 6, 3), "bone", .9, .66, .7, .3, 4)
    dark = paint(4 * N.fbm(n, n, 6, 6, 3), CRIMSON, .9, .46, .7, .3, 4)
    gold = paint(4 * N.fbm(n, n, 20, 20, 3), "gold", 1.0, .55, .8, .3, 4)
    im = mix(im, dark, ((d < 92) | (d > 214)).astype(float))
    im = mix(im, gold, ((np.abs(d - 92) < 7) | (np.abs(d - 214) < 6) | (d < 26)).astype(float))
    put("mosaic", mix(im, INK, st(3, 1, np.minimum(np.abs(np.abs(d - 92) - 7), np.abs(np.abs(d - 214) - 6))) * .7))
    e = edge(n, n, 1)
    im = ramp(.44 + .4 * (N.fbm(n, n, 60, 60, 2) - .5) + .2 * (N.fbm(n, n, 5, 5, 3) - .5), CRIMSON)
    s = st(9, 7, np.abs(e - 24))
    im = mix(im, ramp(.62 + .4 * (N.fbm(n, n, 60, 60, 2) - .5), "gold"), s)
    put("carpet", mix(im, im * .4, st(4, 1, np.abs(e - 34))))
    X, Y, w, h = TILE["people"]                                                       # 迴廊裡的人影：提亮、偏暖
    c = src[Y:Y + h, X:X + w]
    put("people", np.clip(c * 1.55 + .015, 0, 1) * (1.05, .95, .88))
    X, Y, w, h = TILE["gallery"]
    put("gallery", src[Y:Y + h, X:X + w])


for i in range(4):
    rock(i)
put("mason", courses(512, 256, 3, 150, "stone", .66, 1.0, .22))
put("blocks", courses(512, 256, 2, 190, "stone", .62, 1.5, .38))
put("marblewall", courses(512, 256, 2, 200, "bone", .62, .7))
slabs(); column(); arch(); woods(); door(); cloths(); small(); big_cells(); roof(); trims(); shield(); relief(); rome_floor()
flag(0, RED, "sun")
flag(1, OCHRE, "claw", "bone")
flag(2, NAVY, "tower", "bone")
flag(3, CRIMSON, "laurel")
print(save("assets/arena/style2/atlas.png", A))
