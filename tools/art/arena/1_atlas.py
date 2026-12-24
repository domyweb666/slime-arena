"""第一步：畫四個場地共用的手繪貼圖集。用法：python 1_atlas.py -> assets/arena/arena_atlas.png"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import map_coordinates, gaussian_filter
from arena_common import *

rng = np.random.default_rng(7)
LAT = rng.random((256, 256)).astype(np.float32)
IMG = np.zeros((ATLAS, ATLAS, 3), np.float32)


def noise(u, w):
    return map_coordinates(LAT, [(w % 256).ravel(), (u % 256).ravel()], order=1, mode="grid-wrap").reshape(u.shape)


def fbm(u, w, o=4):
    s, a, t = 0, 1.0, 0
    for i in range(o):
        s = s + a * noise(u * 2 ** i + 17.3 * i, w * 2 ** i + 5.1 * i)
        t += a
        a *= 0.5
    return s / t


def st(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(t, cols):
    t = np.clip(t, 0, 1)
    c = np.array(cols, np.float32) / 255
    p = np.linspace(0, 1, len(cols))
    return np.stack([np.interp(t, p, c[:, i]).astype(np.float32) for i in range(3)], -1)


def grid(w, h):
    u, v = np.meshgrid((np.arange(w) + .5), (np.arange(h) + .5))
    return u.astype(np.float32), v.astype(np.float32)


def put(name, im):
    x, y, w, h = TILE[name]
    assert im.shape[:2] == (h, w), (name, im.shape)
    IMG[y:y + h, x:x + w] = np.clip(im, 0, 1)


STONE = [(58, 48, 54), (98, 88, 88), (138, 127, 118), (172, 161, 144), (204, 193, 170), (236, 228, 204)]
WARM = [(70, 48, 44), (118, 90, 74), (160, 130, 104), (194, 165, 132), (222, 196, 160), (246, 228, 196)]
MARB = [(128, 112, 112), (178, 164, 156), (212, 200, 186), (232, 224, 210), (246, 240, 228), (255, 252, 244)]
WOOD = [(42, 24, 22), (86, 52, 36), (128, 82, 50), (164, 112, 68), (198, 146, 92), (234, 188, 130)]
DWOOD = [(34, 20, 20), (66, 41, 32), (98, 64, 45), (128, 88, 60), (160, 116, 80), (200, 154, 112)]
GOLD = [(76, 40, 20), (138, 84, 30), (192, 132, 44), (226, 172, 66), (246, 208, 110), (255, 240, 180)]
IRON = [(26, 24, 34), (52, 50, 62), (80, 80, 94), (112, 114, 128), (152, 156, 168), (206, 212, 218)]


def bevel(u, v, w, h, e, wob=0.0, s=0.0):
    """離邊多遠：回傳（亮邊、暗邊）。左上受光、右下背光"""
    j = wob * (fbm(u / 22 + s, v / 22, 3) - .5)
    tl = np.minimum(u, v) + j
    br = np.minimum(w - u, h - v) + j
    return st(e, e * .35, tl) * st(0, e * .3, tl), st(e, 0, br), st(e * .45, 0, np.minimum(tl, br))


# ---- 單顆石塊 ----
def stone(w, h, pal, seed, e=22):
    u, v = grid(w, h)
    t = .52 + .55 * (fbm(u / 60 + seed * 9, v / 60 + seed, 4) - .5) + .34 * (fbm(u / 17 + seed, v / 15 + 3, 3) - .5)
    hi, lo, rim = bevel(u, v, w, h, e, 16, seed * 7)
    t = t + .30 * hi - .20 * lo - .34 * rim + .10 * (1 - v / h)
    # 敲打的凹痕、裂縫
    p = fbm(u / 13 + seed * 5, v / 13 + 40, 2)
    t -= .16 * st(.70, .80, p)
    t += .10 * st(.70, .80, np.roll(p, (3, 3), (0, 1)))
    c = np.abs(fbm(u / 70 + seed * 3, v / 70 + 11, 4) - .5)
    t -= .20 * st(.012, .004, c)
    return ramp(t, pal)


for i in range(4):
    im = stone(256, 256, STONE, i + 1)
    if i % 2:
        u, v = grid(256, 256)
        m = st(.56, .72, fbm(u / 40 + i, v / 40, 4))[..., None] * .35  # 青苔
        im = im * (1 - m) + im * np.array((.72, .80, .42)) * m
    put("stone%d" % i, im)


def masonry(w, h, rows, lens, pal, seed, tone=.12, e=9):
    """一排一排的砌石，左右接得起來"""
    out = np.zeros((h, w, 3), np.float32)
    r = np.random.default_rng(seed)
    rh = h // rows
    for k in range(rows):
        n = max(int(round(w / (rh * lens))), 2)
        cuts = np.sort((np.arange(n) / n + r.uniform(-.12, .12, n) / n + (k % 2) * .5 / n) % 1) * w
        cuts = cuts.astype(int)
        for a, b in zip(cuts, list(cuts[1:]) + [cuts[0] + w]):
            bw = int(b - a)
            y1 = h if k == rows - 1 else (k + 1) * rh
            tl = stone(bw, y1 - k * rh, pal, r.random() * 40, e)
            tl = tl * (1 + r.uniform(-tone, tone)) * (1 + r.uniform(-.03, .03, 3))
            idx = np.arange(a, b) % w
            out[k * rh:y1, idx] = tl
    return out


put("mason", masonry(512, 256, 3, 1.9, WARM, 3))
put("marblewall", masonry(512, 256, 2, 2.0, MARB, 5, .05, 7))
put("mason2", masonry(1024, 512, 4, 1.8, WARM, 9))
put("slab", stone(256, 256, WARM, 17, 16))
put("mslab", stone(256, 256, MARB, 23, 14))
put("cobble", masonry(512, 512, 7, 1.15, STONE, 12, .14, 10))

u, v = grid(256, 256)
t = .74 + .30 * (fbm(u / 80, v / 80, 4) - .5)
vein = np.abs(fbm(u / 90 + 3, v / 60 + u / 120, 4) - .5)
t -= .22 * st(.022, .004, vein)
hi, lo, rim = bevel(u, v, 256, 256, 14, 4)
put("marble", ramp(t + .16 * hi - .14 * lo - .18 * rim, MARB))
# 柱身：直的凹槽
fl = np.cos(u / 256 * 2 * np.pi * 10)
t = .62 + .26 * fl + .18 * (fbm(u / 40, v / 90, 3) - .5) - .30 * st(.75, 1.0, v / 256) * .5
put("column", ramp(t, MARB))


# ---- 木板 ----
def plank(w, h, pal, seed, nails=True):
    u, v = grid(w, h)
    g = fbm(u / 95 + seed * 3, v / 5.5 + seed * 11 + 1.5 * fbm(u / 70, v / 40 + seed, 2), 4)
    t = .50 + .85 * (g - .5) + .30 * (fbm(u / 120 + seed, v / 60, 2) - .5)
    # 節疤
    for _ in range(rng.integers(0, 3)):
        kx, ky = rng.uniform(.15, .85) * w, rng.uniform(.3, .7) * h
        d = np.hypot((u - kx) / 2.0, v - ky)
        t += -.34 * st(6, 2.5, d) + .10 * np.sin(d * 1.3) * st(18, 6, d)
    j = 5 * (fbm(u / 26 + seed, v * 0 + seed, 3) - .5)
    t += .34 * st(9, 4, v + j) * st(1.0, 4, v + j) - .30 * st(8, 0, h - v + j) - .45 * st(2.6, 0, v + j) - .25 * st(5, 0, np.minimum(u, w - u))
    im = ramp(t, pal)
    if nails:
        for x in (18, w - 18):
            d = np.hypot(u - x, v - h * .5)
            im = im * (1 - .7 * st(4.6, 3.2, d)[..., None]) + .10 * st(3, 1, np.hypot(u - x + 1, v - h * .5 + 1))[..., None]
    return im


for i in range(8):
    put("plank%d" % i, plank(512, 64, WOOD if i < 5 else DWOOD, i + 1))


def boards(w, h, n, pal, seed):
    """直的木板牆，左右接得起來"""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w, 3), np.float32)
    xs = np.linspace(0, w, n + 1).astype(int)
    for k in range(n):
        bw = xs[k + 1] - xs[k]
        p = plank(h, bw, pal, seed * 5 + k, False) * r.uniform(.80, 1.12)
        out[:, xs[k]:xs[k + 1]] = p.transpose(1, 0, 2)
    return out


b1 = boards(512, 256, 9, WOOD, 2)
u, v = grid(512, 256)
for y in (46, 206):  # 兩道橫木的影子與釘子
    b1 *= (1 - .38 * st(9, 2, np.abs(v - y - 13)))[..., None]
    b1[y - 11:y + 11] = plank(512, 22, DWOOD, y, False)
    for x in range(28, 512, 57):
        b1 *= (1 - .6 * st(3.6, 2.4, np.hypot(u - x, v - y)))[..., None]
put("boards", b1)
put("boards2", boards(512, 256, 11, DWOOD, 6))
u, v = grid(256, 512)
bk = fbm(u / 256 * 16, v / 130, 4)
t = .47 + .8 * (bk - .5) + .3 * (fbm(u / 256 * 32, v / 34, 3) - .5) + .22 * st(60, 0, v)
put("log", ramp(t, WOOD))
u, v = grid(128, 128)
d = np.hypot(u - 64, v - 64) + 5 * (fbm(u / 30, v / 30, 2) - .5)
put("logend", ramp(.62 + .16 * np.sin(d * .75) - .4 * st(50, 62, d), WOOD))

# ---- 布、草料、樹葉 ----
u, v = grid(256, 256)
t = .5 + .9 * (fbm(u / 60, v / 5 + 2 * fbm(u / 50, v / 40, 2), 4) - .5) + .5 * (fbm(u / 26 + 9, v / 3.2, 2) - .5)
hi, lo, rim = bevel(u, v, 256, 256, 18, 14)
hay = ramp(t + .25 * hi - .22 * lo - .3 * rim, [(92, 56, 26), (146, 98, 40), (190, 138, 60), (220, 174, 86), (240, 204, 120), (255, 234, 164)])
for x in (66, 190):
    hay *= (1 - .55 * st(13, 4, np.abs(u - x - 2)))[..., None]
    hay = np.where((np.abs(u - x) < 5)[..., None], ramp(.4 + .3 * np.sin(v / 3), DWOOD), hay)
put("hay", hay)
f = .5 + .5 * np.sin(u / 256 * 2 * np.pi * 5 + 2.2 * fbm(u / 80, v / 110, 3) * 3)
t = .58 + .22 * (f - .5) + .24 * (fbm(u / 30, v / 90, 3) - .5) + .10 * (fbm(u / 6, v / 6, 2) - .5)
CLO = [(96, 84, 96), (150, 140, 144), (196, 188, 184), (224, 218, 210), (244, 240, 230), (255, 254, 248)]
put("cloth", ramp(t, CLO))
t = .70 + .16 * (fbm(u / 50, v / 50, 3) - .5) + .10 * (fbm(u / 3.0, v / 40, 2) - .5) + .08 * (fbm(u / 40, v / 3.0, 2) - .5)
t -= .25 * st(3, 0, np.abs(v - 128)) + .3 * st(8, 0, np.minimum(np.minimum(u, 256 - u), np.minimum(v, 256 - v)))
put("canvas", ramp(t, CLO))
lf = fbm(u / 26, v / 26, 4)
t = .45 + 1.0 * (lf - .5) + .5 * (fbm(u / 9 + 7, v / 9, 2) - .5) + .22 * (1 - v / 256)
put("leaf", ramp(t, [(34, 44, 26), (58, 76, 34), (88, 106, 42), (120, 136, 54), (156, 166, 72), (206, 204, 112)]))

# ---- 小格 ----
u, v = grid(128, 128)
n1, n2 = fbm(u / 24, v / 24, 3) - .5, fbm(u / 30, v / 6, 3) - .5
hi, lo, rim = bevel(u, v, 128, 128, 10, 5)
put("iron", ramp(.46 + .4 * n1 + .3 * n2 + .3 * hi - .25 * rim, IRON))
put("gold", ramp(.58 + .4 * n1 + .3 * n2 + .3 * hi - .3 * rim, GOLD))
put("skin", ramp(.62 + .35 * n1 - .25 * st(60, 128, v), [(150, 96, 74), (196, 138, 104), (226, 172, 134), (244, 200, 162), (255, 224, 192)]))
put("paint", ramp(.66 + .5 * n1 + .35 * n2 + .10 * (1 - v / 128), CLO))
put("clay", ramp(.5 + .5 * n2 + .2 * n1, [(84, 38, 30), (140, 70, 46), (180, 98, 62), (212, 130, 88), (240, 170, 126)]))
put("white", np.ones((128, 128, 3)))
fy = 1 - v / 128 + .10 * n1
put("flame", ramp(fy, [(255, 250, 206), (255, 236, 130), (255, 196, 56), (255, 142, 26), (244, 88, 18), (206, 48, 20)]))
u, v = grid(256, 256)
hi, lo, rim = bevel(u, v, 256, 256, 12, 10)
put("earth", ramp(.45 + .8 * (fbm(u / 50, v / 50, 4) - .5) + .3 * (fbm(u / 40, v / 8, 3) - .5), [(48, 32, 30), (80, 56, 44), (110, 80, 60), (138, 104, 78), (170, 134, 102)]))


# ---- 用 PIL 畫的圖樣（放大四倍再縮） ----
def draw(w, h, fn, base):
    S = 4
    a = Image.fromarray((np.clip(base, 0, 1) * 255).astype(np.uint8)).resize((w * S, h * S), Image.BICUBIC)
    fn(ImageDraw.Draw(a), S)
    return np.asarray(a.resize((w, h), Image.LANCZOS), np.float32) / 255


def shade(im, k=.5, seed=0):
    """平塗的圖樣蓋上筆觸明暗"""
    h, w = im.shape[:2]
    u, v = grid(w, h)
    t = 1 + k * (fbm(u / 34 + seed, v / 34, 4) - .5) + k * .7 * (fbm(u / 26, v / 6 + seed, 3) - .5)
    return im * t[..., None]


def solid(w, h, c):
    return np.ones((h, w, 3), np.float32) * np.array(c, np.float32) / 255


def laurel(d, S, cx, cy, r, col, dark):
    """原創標誌：月桂圈，中間兩把交叉的劍"""
    for sgn in (-1, 1):
        for k in range(9):
            a = np.radians(90 + sgn * (22 + k * 16))
            x, y = cx + r * np.cos(a), cy + r * np.sin(a)
            for off, L in ((.55, .30), (-.55, .24)):
                b = a - sgn * (np.pi / 2) + sgn * off
                p = [(x, y), (x + r * L * .55 * np.cos(b) - r * .09 * np.sin(b), y + r * L * .55 * np.sin(b) + r * .09 * np.cos(b)),
                     (x + r * L * 1.3 * np.cos(b), y + r * L * 1.3 * np.sin(b)),
                     (x + r * L * .55 * np.cos(b) + r * .09 * np.sin(b), y + r * L * .55 * np.sin(b) - r * .09 * np.cos(b))]
                d.polygon([(q[0] * S, q[1] * S) for q in p], fill=col)
    for sgn in (-1, 1):
        dx, dy = sgn * .62, -.78
        nx, ny = -dy, dx
        def q(t, w_):
            return ((cx + dx * r * t + nx * r * w_) * S, (cy + dy * r * t + ny * r * w_) * S)
        d.polygon([q(-.30, .055), q(.62, .055), q(.78, 0), q(.62, -.055), q(-.30, -.055)], fill=col)
        d.line([q(-.28, 0), q(.66, 0)], fill=dark, width=int(S * r * .025))
        d.polygon([q(-.30, .20), q(-.22, .20), q(-.22, -.20), q(-.30, -.20)], fill=col)
        d.polygon([q(-.62, .035), q(-.30, .035), q(-.30, -.035), q(-.62, -.035)], fill=dark)


def flag(kind):
    red = [(170, 26, 24), (206, 130, 40), (176, 24, 26), (150, 16, 34)][kind]
    cream, gold = (232, 206, 150), (238, 186, 74)

    def fn(d, S):
        if kind < 2:
            d.rectangle((0, 118 * S, 256 * S, 172 * S), fill=cream)
            for k in range(9):  # 手工補丁
                d.line([((10 + k * 30) * S, 118 * S), ((18 + k * 30) * S, 126 * S)], fill=(120, 80, 50), width=2 * S)
            d.polygon([(150 * S, 300 * S), (206 * S, 292 * S), (212 * S, 352 * S), (156 * S, 360 * S)], fill=tuple(int(c * .78) for c in red))
        else:
            d.rectangle((14 * S, 10 * S, 24 * S, 512 * S), fill=gold)
            d.rectangle((232 * S, 10 * S, 242 * S, 512 * S), fill=gold)
            laurel(d, S, 128, 190, 74, gold, (120, 60, 24))
            for y in ((330, 344), (356, 362)):
                d.rectangle((24 * S, y[0] * S, 232 * S, y[1] * S), fill=gold)
            if kind == 3:
                for k in range(5):
                    x = 24 + 208 * (k + .5) / 5
                    d.polygon([((x - 14) * S, 400 * S), (x * S, 376 * S), ((x + 14) * S, 400 * S), (x * S, 424 * S)], fill=gold)
                d.rectangle((0, 470 * S, 256 * S, 512 * S), fill=gold)
    im = draw(256, 512, fn, solid(256, 512, red))
    u, v = grid(256, 512)
    f = np.sin(u / 256 * 2 * np.pi * 3 + 1.4 * np.sin(v / 90)) * (.3 + .7 * v / 512)
    im = shade(im, .5, kind * 3) * (1.02 + .20 * f)[..., None]
    if kind < 2:
        im *= (1 - .45 * st(.62, .75, fbm(u / 30 + kind, v / 30, 4)))[..., None]
    return im


for i in range(4):
    put("flag%d" % i, flag(i))


def frieze(d, S):
    d.rectangle((0, 0, 512 * S, 64 * S), fill=(150, 34, 32))
    for y0, y1 in ((0, 9), (55, 64)):
        d.rectangle((0, y0 * S, 512 * S, y1 * S), fill=(236, 184, 78))
    for k in range(8):
        x = 64 * k
        p = [(x + 8, 46), (x + 8, 18), (x + 48, 18), (x + 48, 38), (x + 28, 38), (x + 28, 29)]
        d.line([(a * S, b * S) for a, b in p], fill=(246, 206, 112), width=6 * S)
        d.line([((x + 8) * S, 46 * S), ((x + 72) * S, 46 * S)], fill=(246, 206, 112), width=6 * S)


put("frieze", shade(draw(512, 64, frieze, solid(512, 64, (0, 0, 0))), .5))
for nm, pal, n in (("coping", MARB, 4), ("seatstone", WARM, 5)):
    row = np.concatenate([stone(512 // n + (512 % n if k == n - 1 else 0), 64, pal, k * 3.1 + n, 9) for k in range(n)], 1)
    put(nm, row)
put("seatwood", plank(512, 64, WOOD, 31))


def arch_mask(w, h, x0, x1, top, bottom):
    u, v = grid(w, h)
    r = (x1 - x0) / 2
    cx, cy = (x0 + x1) / 2, top + r
    d = np.where(v < cy, np.hypot(u - cx, v - cy) - r, np.abs(u - cx) - r)
    return np.where(v > bottom, 99, d), cx, cy


def arch(bars, crowd=False):
    base = masonry(256, 256, 5, 1.6, WARM if bars else MARB, 21 + bars, .08, 6)
    u, v = grid(256, 256)
    d, cx, cy = arch_mask(256, 256, 58, 198, 44, 256)
    # 拱石
    ang = np.arctan2(v - cy, u - cx)
    seg = np.where(v < cy, np.abs(((ang / np.pi * 9) % 1) - .5) * 2, np.abs(((v / 30) % 1) - .5) * 2)
    vs = ramp(.70 - .5 * st(.80, .98, seg) + .3 * (fbm(u / 20, v / 20, 3) - .5) + .2 * st(8, 2, np.abs(d - 24)), MARB)
    m = (st(29, 27, d))[..., None]
    base = base * (1 - .45 * st(38, 28, d) * st(26, 28, d))[..., None]
    base = base * (1 - m) + vs * m
    inner = ramp(.10 + .25 * st(256, 120, v) * 0 + .35 * st(-34, -4, d) * (u < cx) * .5 + .25 * st(150, 256, v) + .10 * (fbm(u / 30, v / 30, 3) - .5), [(22, 14, 22), (44, 28, 32), (80, 54, 48), (120, 86, 66)])
    k = st(1.5, -1.5, d)[..., None]
    base = base * (1 - k) + inner * k
    if bars:
        for x in np.arange(72, 198, 18):
            b = st(4.4, 3.0, np.abs(u - x)) * (d < -1)
            sh = ramp(.55 - (u - x) * .10 + .2 * (fbm(u / 9, v / 12, 2) - .5), IRON)
            base = np.where(b[..., None] > .5, sh, base)
        for y in (110, 168, 226):
            b = (np.abs(v - y) < 5) * (d < -1)
            base = np.where(b[..., None], ramp(.6 - (v - y) * .08, IRON), base)
    return base


put("arch", arch(1))
put("gallery", arch(0))
u, v = grid(256, 256)
bg = ramp(.2 + .3 * (fbm(u / 40, v / 40, 3) - .5) + .3 * v / 256, [(20, 13, 20), (40, 26, 30), (72, 48, 42), (100, 70, 54)])
for x in np.arange(16, 256, 32):
    bg = np.where((np.abs(u - x) < 7)[..., None], ramp(.55 - (u - x) * .07 + .2 * (fbm(u / 9, v / 14, 2) - .5), IRON), bg)
for y in (40, 128, 216):
    bg = np.where((np.abs(v - y) < 9)[..., None], ramp(.6 - (v - y) * .05 + .2 * (fbm(u / 9, v / 9, 2) - .5), IRON), bg)
    for x in np.arange(16, 256, 32):
        bg = np.where((np.hypot(u - x, v - y) < 5)[..., None], ramp(.85 - np.hypot(u - x + 2, v - y + 2) * .1, IRON), bg)
put("bars", bg)
dr = boards(256, 256, 5, WOOD, 14)
for y in (44, 206):
    dr = np.where((np.abs(v - y) < 13)[..., None], ramp(.55 - (v - y) * .03 + .3 * (fbm(u / 20, v / 20, 2) - .5), IRON), dr)
    for x in range(24, 256, 52):
        dr = np.where((np.hypot(u - x, v - y) < 6)[..., None], ramp(.9 - np.hypot(u - x + 2, v - y + 2) * .09, IRON), dr)
put("door", dr)


# ---- 頭：橫向繞一圈，正中間是臉 ----
def head(i):
    skin, hair, beard, kind = [
        ((226, 172, 132), (62, 38, 30), None, "short"), ((206, 148, 108), (40, 28, 28), (48, 32, 30), "short"),
        ((236, 188, 152), (96, 52, 32), None, "long"), ((214, 160, 124), (188, 182, 176), (200, 194, 186), "bald"),
        ((238, 190, 150), (196, 142, 74), None, "short"), ((170, 112, 80), (30, 22, 24), (34, 24, 26), "short"),
        ((232, 180, 142), (52, 32, 30), None, "long"), ((222, 166, 126), (128, 76, 42), (140, 84, 46), "short")][i]

    def fn(d, S):
        e = lambda x, y, rx, ry, c: d.ellipse(((x - rx) * S, (y - ry) * S, (x + rx) * S, (y + ry) * S), fill=c)
        dark = tuple(int(c * .72) for c in skin)
        rosy = tuple(int(min(c * k, 255)) for c, k in zip(skin, (1.02, .84, .80)))
        # 頭髮：兩側加後腦
        lo = 128 if kind == "long" else 84
        top = 24 if kind == "bald" else 40
        if kind != "bald":
            d.rectangle((0, 0, 128 * S, top * S), fill=hair)
        d.rectangle((0, 24 * S, 27 * S, lo * S), fill=hair)
        d.rectangle((101 * S, 24 * S, 128 * S, lo * S), fill=hair)
        if kind != "bald":
            for k in range(6):
                e(34 + k * 12, 39, 8, 5 + 3 * (k % 2), hair)
        e(33, 66, 5, 8, dark), e(95, 66, 5, 8, dark)
        if beard:
            d.polygon([(34 * S, 74 * S), (94 * S, 74 * S), (90 * S, 112 * S), (64 * S, 124 * S), (38 * S, 112 * S)], fill=beard)
            e(64, 78, 17, 9, skin)
        e(46, 78, 7, 5, rosy), e(82, 78, 7, 5, rosy)
        for x in (46, 82):
            e(x, 66, 7.5, 6, (252, 248, 240)), e(x, 66, 3.2, 4.6, (44, 30, 32))
            d.line([((x - 6) * S, 56 * S), ((x + 6) * S, 56 * S)], fill=tuple(int(a * .5 + b * .5) for a, b in zip(hair, skin)), width=3 * S)
        d.polygon([(64 * S, 60 * S), (58 * S, 77 * S), (70 * S, 77 * S)], fill=dark)
        e(64, 90, 10, 6.5 if i % 3 else 3, (110, 34, 34))
        if i % 3:
            e(64, 87, 7, 2.4, (250, 240, 226))
    im = draw(128, 128, fn, solid(128, 128, skin))
    u, v = grid(128, 128)
    return shade(im, .35, i) * (1.08 - .30 * st(40, 128, v))[..., None]


for i in range(8):
    put("head%d" % i, head(i))


# ---- 最上層迴廊裡的人影（遠看用） ----
def crowdstrip(d, S):
    r = np.random.default_rng(4)
    cols = [(150, 128, 100), (120, 84, 66), (170, 150, 128), (108, 100, 92), (142, 74, 56), (96, 86, 74)]
    for row in range(3):
        k = .55 + .22 * row
        for x in np.arange(-10, 1040, 46):
            x += r.uniform(-9, 9) + row * 15
            y = 96 + row * 62 + r.uniform(-9, 9)
            c = tuple(int(q * k) for q in cols[r.integers(6)])
            s = tuple(int(q * k) for q in (206, 150, 112))
            if r.random() < .4:
                for sg in (-1, 1):
                    d.line([((x + sg * 16) * S, (y + 30) * S), ((x + sg * 24) * S, (y - 24) * S)], fill=s, width=8 * S)
            d.ellipse(((x - 24) * S, (y + 14) * S, (x + 24) * S, (y + 110) * S), fill=c)
            d.ellipse(((x - 12) * S, (y - 14) * S, (x + 12) * S, (y + 16) * S), fill=s)
            d.pieslice(((x - 13) * S, (y - 17) * S, (x + 13) * S, (y + 13) * S), 180, 360, fill=tuple(int(q * k) for q in (60, 40, 34)))


put("people", shade(draw(1024, 256, crowdstrip, solid(1024, 256, (40, 27, 30))), .3))


def mosaic(d, S):
    d.rectangle((0, 0, 256 * S, 256 * S), fill=(226, 212, 186))
    d.rectangle((10 * S, 10 * S, 246 * S, 246 * S), outline=(150, 40, 34), width=9 * S)
    d.ellipse((38 * S, 38 * S, 218 * S, 218 * S), fill=(150, 40, 34))
    d.ellipse((50 * S, 50 * S, 206 * S, 206 * S), fill=(236, 214, 170))
    laurel(d, S, 128, 132, 56, (196, 138, 46), (110, 56, 26))


m = draw(256, 256, mosaic, solid(256, 256, (0, 0, 0)))
cell = np.random.default_rng(2).uniform(.86, 1.10, (43, 43))
gx, gy = (u / 6).astype(int), (v / 6).astype(int)
m = m * cell[gy, gx][..., None] * (1 - .25 * ((u % 6 < 1) | (v % 6 < 1)))[..., None]
put("mosaic", m)


def carpet(d, S):
    d.rectangle((0, 0, 256 * S, 256 * S), fill=(150, 22, 34))
    d.rectangle((0, 0, 20 * S, 256 * S), fill=(232, 178, 70))
    d.rectangle((236 * S, 0, 256 * S, 256 * S), fill=(232, 178, 70))
    for k in range(4):
        y = 32 + 64 * k
        d.polygon([(128 * S, (y - 24) * S), (152 * S, y * S), (128 * S, (y + 24) * S), (104 * S, y * S)], fill=(214, 150, 60))


put("carpet", shade(draw(256, 256, carpet, solid(256, 256, (0, 0, 0))), .45))


def shield(d, S):
    d.rectangle((0, 0, 256 * S, 256 * S), fill=(150, 104, 40))
    d.ellipse((6 * S, 6 * S, 250 * S, 250 * S), fill=(238, 190, 86))
    d.ellipse((24 * S, 24 * S, 232 * S, 232 * S), fill=(156, 30, 30))
    laurel(d, S, 128, 134, 66, (246, 206, 112), (110, 56, 26))


put("shield", shade(draw(256, 256, shield, solid(256, 256, (0, 0, 0))), .5))
Image.fromarray((np.clip(IMG, 0, 1) * 255 + .5).astype(np.uint8)).save(OUT + "/arena_atlas.png", optimize=True)
print("ATLAS", os.path.getsize(OUT + "/arena_atlas.png") // 1024, "KB")
