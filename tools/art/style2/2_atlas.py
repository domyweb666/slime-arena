"""第二步：場地貼圖集（2048）。格子位置沿用 tools/art/arena/arena_common.py 的 TILE，沙坑用到的格子重畫，
其餘先套一層色調（做其他場地時再重畫）。新格子：rope、bone、vine 借用沙坑用不到的位置。用法：python 2_atlas.py"""
sys_path = __import__("sys").path
sys_path.insert(0, __import__("os").path.join(__import__("os").path.dirname(__import__("os").path.abspath(__file__)), "..", "arena"))
from PIL import ImageDraw
from arena_common import TILE
from s2 import *

TILE = dict(TILE, rope=TILE["mosaic"], bone=TILE["carpet"], vine=TILE["earth"])
src = np.asarray(Image.open(os.path.join(REPO, "tools/art/style2/arena_atlas_v1.png")).convert("RGB"), np.float32) / 255
lum = src @ np.array((.3, .59, .11), np.float32)
A = np.clip(lum[..., None] + (src - lum[..., None]) * 1.25, 0, 1)
A = A ** 1.18 * (.96, .95, 1.0)                    # 沒重畫的格子：加飽和、壓暗
N = Noise(21)
r = N.r


def put(name, im):
    x, y, w, h = TILE[name]
    assert im.shape[:2] == (h, w), (name, im.shape)
    A[y:y + h, x:x + w] = np.clip(im, 0, 1)


def stone(i):
    n = 256
    h = 9 * N.fbm(n, n, 3, 3, 4) + 4 * N.fbm(n, n, 12, 12, 3) + 1.5 * N.fbm(n, n, 60, 60, 2)
    d1, d2, k = N.cells(n, n, 3)                    # 大塊的劈裂面，每面高低不同
    lev = r.random(9)[k]
    h += 6 * lev - 5 * st(.07, 0, d2 - d1)
    e = edge(n, n, 26)
    h += 16 * np.minimum(e, 1) ** .6
    im = paint(h, "stone", .85, .44, .95, .45, 5, .16 * (lev - .5) + .20 * (N.fbm(n, n, 20, 20, 3) - .5), False)
    im = mix(im, ramp(.8 + .2 * lev, "stone"), st(.10, .02, np.abs(e - .30)) * .30)   # 倒角的亮稜
    im = mix(im, np.array((16, 14, 26)) / 255, st(.12, .0, e) * .85)
    m = st(.50, .68, N.fbm(n, n, 5, 5, 4) + .12 * (np.mgrid[0:n, 0:n][0] / n < .4)) * (.75 if i % 2 else .45)
    moss = ramp(.30 + .55 * N.fbm(n, n, 44, 44, 3), "leaf")
    put("stone%d" % i, mix(im, moss, m))


def wood(w, h, n_line, knots=2, base=.42, name="wood", tail=0):
    """木紋沿 x 方向"""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    warp = 10 * (N.fbm(h, w, 5, 2, 3) - .5)
    hgt = np.zeros((h, w), np.float32)
    v = (y + warp) / h
    for _ in range(knots):
        kx, ky, s = r.uniform(.1, .9) * w, r.uniform(.25, .75), r.uniform(.05, .11)
        d = np.hypot((x - kx) / (h * 1.4), v - ky)
        v = v + s * np.exp(-(d / .16) ** 2) * np.sign(v - ky)
        hgt -= 5 * np.exp(-(d / .07) ** 2)
    g = np.abs(((v * n_line + .3 * np.sin(x / w * 7)) % 1) - .5) * 2
    hgt += 3.2 * st(.0, .55, g) + 2.0 * N.fbm(h, w, 8, max(h // 5, 4), 3) * 2 + 1.1 * N.fbm(h, w, 14, max(h // 3, 6), 2)
    hgt -= 6 * st(.72, .80, N.fbm(h, w, 5, max(h // 8, 3), 3))
    return hgt


def plank(i):
    w, h = 512, 64
    g = wood(w, h, 4, 2)
    e = edge(h, w, 7)
    g += 7 * np.minimum(e, 1)
    im = paint(g, "wood", .8, .38 + .05 * (i % 3), .85, .40, 4, .16 * (N.fbm(h, w, 6, 2, 3) - .5), False)
    im = mix(im, ramp(np.full((h, w), .84), "wood"), st(.5, .1, np.abs(e - 1.1)) * (np.mgrid[0:h, 0:w][0] < h / 2) * .55)
    put("plank%d" % i, mix(im, np.array((14, 8, 16)) / 255, st(.55, 0, e) * .9))


def log():
    """樹皮：直的深溝，一塊一塊翹起來"""
    w, h = 256, 512
    g = wood(h, w, 7, 3).T
    g += 7 * st(.30, .55, N.fbm(h, w, 12, 9, 3)) + 5 * N.fbm(h, w, 5, 14, 3)
    put("log", paint(g, "wood", .8, .37, 1.0, .5, 5, .20 * (N.fbm(h, w, 4, 6, 3) - .5)))


def rope():
    n = 256
    y, x = np.mgrid[0:n, 0:n] / n
    p = (y * 6 + x * 2) % 1
    s = np.sin(p * np.pi)
    f = .5 + .5 * np.sin((x * 26 - y * 10 + p * 1.5) * 2 * np.pi)
    t = .08 + .62 * s ** .8 + .14 * f + .16 * (p < .5) * s - .5 * st(.12, 0, np.minimum(p, 1 - p)) + .14 * (N.fbm(n, n, 40, 40, 2) - .5)
    put("rope", ramp(t, "straw") * (.92, .84, .78))


def bone():
    n = 256
    y = np.mgrid[0:n, 0:n][0] / n
    g = 5 * N.fbm(n, n, 22, 3, 3) + 2 * N.fbm(n, n, 60, 6, 2)
    put("bone", paint(g, "bone", 1.0, .30 + .55 * y, .8, .4, 4))


def hay():
    n = 512
    im = Image.fromarray((ramp(np.full((n, n), .10), "straw") * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for t in np.sort(r.random(2600)):
        x, y, L, a = r.random() * n, r.random() * n, r.uniform(40, 120), r.normal(0, .30)
        c = tuple(int(q * 255) for q in ramp(np.array(.14 + .66 * t + r.normal(0, .06)), "straw"))
        d.line([(x, y), (x + np.cos(a) * L, y + np.sin(a) * L)], fill=c, width=int(r.integers(2, 6)))
    im = np.asarray(im.resize((256, 256), Image.LANCZOS), np.float32) / 255
    y, x = np.mgrid[0:256, 0:256]
    for x0 in (66, 190):                             # 兩道麻繩勒進去
        k = np.abs(x - x0)
        im = mix(im, im * .3, st(20, 8, k))
        im = mix(im, ramp(.75 - k / 14 + .2 * np.sin(y * .55 + x * .4), "leather"), st(9, 7.5, k))
    put("hay", mix(im, np.array((30, 16, 18)) / 255, st(.9, 0, edge(256, 256, 16)) * .8))


def leaf():
    """一片片的葉子疊出來的樹冠面"""
    n = 512
    im = Image.fromarray((ramp(np.full((n, n), .08), "leaf") * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for t in np.sort(r.random(1500) ** .85):
        x, y, L, a = r.random() * n, r.random() * n, r.uniform(26, 52), 1.57 + r.normal(0, .75)
        c, s, w = np.cos(a), np.sin(a), r.uniform(.20, .30)
        P = lambda u, q: (x + c * u * L - s * q * L, y + s * u * L + c * q * L)
        v = .10 + .62 * t + r.normal(0, .05)
        C = lambda o: tuple(int(q * 255) for q in ramp(np.array(v + o), "leaf"))
        d.polygon([P(0, 0), P(.35, w), P(1, 0), P(.35, -w)], fill=C(-.12))
        d.polygon([P(0, 0), P(.35, w), P(1, 0)] if c < 0 else [P(0, 0), P(.35, -w), P(1, 0)], fill=C(.10))
        d.line([P(0, 0), P(.95, 0)], fill=C(.26), width=2)
    put("leaf", np.asarray(im.resize((256, 256), Image.LANCZOS), np.float32) / 255)


def cloth():
    n = 256
    g = 5 * N.fbm(n, n, 7, 2, 3) + 1.2 * N.fbm(n, n, 64, 64, 2)
    t = .62 + 1.0 * (shade(g, 1.6) - .5) + .25 * cavity(g, 5)
    put("cloth", ramp(t, [(40, 32, 58), (96, 84, 104), (160, 150, 152), (214, 208, 200), (255, 252, 240)]))


def flag(i, col):
    """直掛的戰旗：布紋、磨破的下緣、金邊、原創的紋樣（雙劍夾一輪缺口的太陽／三道爪弧）"""
    w, h = 256, 512
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    g = 10 * N.fbm(h, w, 6, 2, 3) + 1.2 * N.fbm(h, w, 60, 90, 2) + 5 * np.sin(x / w * 13 + 2 * np.sin(y / h * 5))
    t = .50 + 1.0 * (shade(g, .7, False) - .5) + .2 * cavity(g, 5, False) - .22 * (y / h) + .10 * (N.fbm(h, w, 6, 9, 3) - .5)
    im = ramp(t, col)
    b = ramp(t + .16, "gold")
    ex = np.minimum(x, w - 1 - x)
    im = mix(im, b, np.maximum(st(24, 21, np.abs(ex - 12) + 10), st(12, 10, np.abs(y - 36))))
    im = mix(im, im * .35, np.maximum(st(5, 1, np.abs(ex - 28)), st(5, 1, np.abs(y - 52))) * .8)
    u, v = (x - w / 2) / 100, (y - 235) / 100
    q, an = np.hypot(u, v), np.arctan2(u, -v)
    if i == 0:
        disc = st(.03, 0, np.abs(q - .46) - .10) * st(.30, .36, np.abs(np.abs(an) - 1.57))
        core = st(.24, .20, q)
        rays = st(.12, .05, np.abs(((an / (2 * np.pi) * 8) % 1) - .5) * q * 1.2) * st(.62, .68, q) * st(1.02, .9, q + .3 * np.abs(((an / (2 * np.pi) * 8) % 1) - .5))
        s = np.clip(disc + core + rays, 0, 1)
    else:
        s = 0
        for k in (-1, 0, 1):
            c = u - k * .40 - .30 * (v * .8) ** 2 + .1
            s = np.maximum(s, st(.02, -.02, np.abs(c) - .13 * np.clip(1 - np.abs(v / 1.05) ** 2, 0, 1)))
    im = mix(im, im * .3, np.clip(gaussian_filter(s.astype(np.float32), 5) * 1.5, 0, 1) * .7)
    im = mix(im, b * (1.05 if i == 0 else 1), s)
    put("flag%d" % i, im)


def small():
    n = 128
    y, x = np.mgrid[0:n, 0:n] / n
    g = 5 * N.fbm(n, n, 6, 6, 3) + 2 * N.fbm(n, n, 30, 30, 2)
    put("iron", paint(g, "iron", 1.0, .30 + .35 * (1 - y), 1.0, .5, 3) * (1, .98, .96))
    put("gold", paint(g, "gold", 1.0, .32 + .4 * (1 - y), 1.0, .5, 3))
    put("clay", paint(g + 3 * np.sin(y * 40), "leather", 1.0, .55, .9, .4, 3) * (1.12, .92, .82))
    q = np.hypot(x - .5, y - .5) * 2
    ring = .5 + .5 * np.sin(q * 34 + 3 * N.fbm(n, n, 4, 4, 2))
    t = .52 + .20 * ring - .35 * st(.8, .97, q) + .25 * (N.fbm(n, n, 20, 20, 2) - .5) - .3 * st(.05, .0, np.abs(np.sin(np.arctan2(y - .5, x - .5) * 1.5 + 1))) * q
    put("logend", ramp(t, "wood"))
    for nm in ("skin", "paint"):
        A[TILE[nm][1]:TILE[nm][1] + n, TILE[nm][0]:TILE[nm][0] + n] *= (1.04, .98, .96)
    n = 256
    v = .30 + .55 * N.fbm(n, n, 30, 5, 3)
    put("vine", paint(6 * N.fbm(n, n, 4, 30, 3), "leaf", 1.0, .34, .9, .4, 4) * (1.05, .92, .9))


def door():
    n = 256
    im = np.zeros((n, n, 3), np.float32)
    for i in range(4):
        g = wood(n, 64, 4, 1).T + 7 * np.minimum(edge(n, 64, 6), 1)
        im[:, i * 64:(i + 1) * 64] = mix(paint(g, "wood", .8, .40, .9, .4, 4, 0, False), np.array((12, 8, 16)) / 255, st(.6, 0, edge(n, 64, 6)))
    y, x = np.mgrid[0:n, 0:n]
    e = np.minimum(np.minimum(x, n - 1 - x), np.minimum(y, n - 1 - y))
    g = 3 * N.fbm(n, n, 14, 14, 3)
    fr = paint(g, "iron", 1.2, .42, .9, .4, 3) * (1.0, .93, .88)
    im = mix(im, fr, st(23, 21, e))
    im = mix(im, np.array((12, 10, 18)) / 255, np.maximum(st(5, 1, np.abs(e - 23)), st(4, 0, e)) * .9)
    im = mix(im, ramp(np.full((n, n), .85), "iron"), st(2, .8, np.abs(e - 5)) * .5)
    put("door", im)


for i in range(4):
    stone(i)
for i in range(8):
    plank(i)
log(); rope(); bone(); hay(); leaf(); cloth(); small(); door()
flag(0, [(34, 6, 24), (84, 10, 24), (142, 18, 22), (196, 40, 26), (240, 96, 50), (255, 170, 110)])
flag(1, [(44, 18, 26), (104, 46, 20), (164, 84, 18), (216, 130, 26), (248, 184, 62), (255, 232, 150)])
print(save("assets/arena/style2/atlas.png", A))
