"""羅馬大競技場第二版（橢圓、淺金沙地）的貼圖。用法：python rome_tex.py [輸出根目錄]
atlas.png 2048：沿用四個場地共用的貼圖集，用不到的格子換成羅馬專用的（大拱門、地門、碎石、斷劍、簷口、刻字）
sand.png 1024：淺金沙，可接續，alpha＝高度　marble.png 512：石面，可接續　medal.png 1024：場中央的馬賽克
沒有用外部素材，全部程式畫。格子表在 rome_tilemap.py。"""
import re
from PIL import ImageDraw
from a2_tilemap import TILE
from s2 import *
import rome_tilemap                                                  # 把新格子加進 TILE

DIR = "assets/arena/rome/"
SAND = [(84, 56, 48), (134, 98, 68), (176, 138, 94), (206, 172, 122), (224, 194, 146), (238, 214, 172), (250, 236, 206)]

# 借 a2_atlas.py 的畫法（只要它的函式，不要它動工）
code = open(os.path.join(HERE, "a2_atlas.py"), encoding="utf8").read()
code = code[:code.rindex("\n\n\n")] if not code.rstrip().endswith("def") else code
ns = {"__file__": os.path.join(HERE, "a2_atlas.py"), "__name__": "a2_atlas_defs"}
exec("\n".join(l for l in code.split("\n") if not re.match(r"^[a-z_0-9]+\(.*\)\s*$", l) and not l.startswith("for ")), ns)
A, N, INK, put, courses, r = ns["A"], ns["N"], ns["INK"], ns["put"], ns["courses"], ns["r"]
A[:] = np.asarray(Image.open(os.path.join(REPO, "assets/arena/style2/atlas.png")).convert("RGB"), np.float32) / 255


def grid(h, w):
    return np.mgrid[0:h, 0:w].astype(np.float32)


def rubble():
    """碎石：白石劈裂面，沒有苔"""
    for i in range(4):
        n = 256
        h = 9 * N.fbm(n, n, 3, 3, 4) + 4 * N.fbm(n, n, 12, 12, 3) + 1.5 * N.fbm(n, n, 60, 60, 2)
        d1, d2, k = N.cells(n, n, 3)
        lev = r.random(9)[k]
        h += 7 * lev - 5 * st(.07, 0, d2 - d1)
        e = edge(n, n, 24)
        h += 14 * np.minimum(e, 1) ** .6
        im = paint(h, "bone", .9, .56, 1.0, .45, 5, .16 * (lev - .5), False)
        put("rub%d" % i, mix(im, INK, st(.10, .0, e) * .7))


def bigarch():
    """牆上的大拱門：楔形石、門心石、鐵柵、裡面有火光"""
    n = 512
    y, x = grid(n, n)
    im = courses(n, n, 6, 170, "bone", .52)
    cx, cy, R, T = n / 2, 232.0, 158.0, 58
    q, an = np.hypot(x - cx, y - cy), np.arctan2(cy - y, x - cx)
    up = y < cy
    d = np.where(up, q - R, np.abs(x - cx) - R)
    seg = (an / np.pi * 11) % 1
    f = np.where(up, np.minimum(seg, 1 - seg) * 46, np.minimum(((y - cy) / 62) % 1, 1 - ((y - cy) / 62) % 1) * 56)
    t = np.where(up, np.floor(an / np.pi * 11), 20 + np.floor((y - cy) / 62) + 9 * (x > cx)).astype(int)
    tone = r.normal(0, .05, 64)[t % 64]
    e = np.minimum(np.minimum(d, T - d), f)
    H = 16 * st(0, 9, e) + 6 * N.fbm(n, n, 16, 16, 4)
    band = paint(H, "bone", .9, .68, .95, .4, 5, tone, False)
    im = mix(im, im * .45, st(16, 0, d - T) * (d > T))
    im = mix(im, mix(band, INK, st(3.2, .4, e) * .85), ((d >= 0) & (d < T)).astype(float))
    ins = d < 0
    glow = st(170, 512, y) * (.7 + .6 * N.fbm(n, n, 6, 6, 3)) * st(R, R * .2, np.abs(x - cx))
    im = mix(im, ramp(.04 + .55 * glow, [(8, 6, 16), (34, 15, 24), (104, 42, 24), (196, 92, 34), (250, 170, 70)]), ins.astype(float))
    bx, by = np.abs(((x - cx + 26) / 52) % 1 - .5) * 52, np.abs(((y + 20) / 96) % 1 - .5) * 96
    for b, wd in ((by, 9.5), (bx, 9.0)):
        im = mix(im, ramp(.66 - b / 22 + .12 * (N.fbm(n, n, 30, 30, 2) - .5), "iron"), (ins & (b < wd)).astype(float))
        im = mix(im, INK, (ins & (b >= wd) & (b < wd + 3)).astype(float) * .85)
    im = mix(im, ramp(.8 - np.hypot(bx, by) / 26, "gold"), st(14, 12, np.hypot(bx, by)) * ins)
    im = mix(im, im * .25, st(44, 0, -d) * ins * .85)
    k = (np.abs(x - cx) < 26 + (cy - R - y) * .16) & (y > cy - R - T - 14) & (y < cy - R + 16)          # 門心石：金色
    ke = gaussian_filter(k.astype(np.float32), 5)
    im = mix(im, paint(20 * ke + 3 * N.fbm(n, n, 30, 30, 3), "gold", 1.0, .62, .9, .4, 4), k.astype(float))
    im = mix(im, INK, ((gaussian_filter(k.astype(np.float32), 1.6) > .08) & ~k).astype(float) * .85)
    put("bigarch", im)


def hatch():
    """地上的鐵柵門：石框、粗鐵條、底下暗紅的火光"""
    n = 512
    y, x = grid(n, n)
    e = np.minimum(np.minimum(x, n - 1 - x), np.minimum(y, n - 1 - y))
    u = np.where(np.minimum(x, n - 1 - x) < np.minimum(y, n - 1 - y), y, x)
    F = 78
    jt = np.minimum((u / 102.4) % 1, 1 - (u / 102.4) % 1) * 102
    ee = np.minimum(np.minimum(e, F - e), jt)
    H = 15 * st(0, 9, ee) + 7 * N.fbm(n, n, 12, 12, 4) + 2 * N.fbm(n, n, 60, 60, 2)
    im = mix(paint(H, "bone", .85, .58, .95, .42, 5, 0, False), INK, st(4, .5, ee) * .85)
    ins = e >= F
    d = np.hypot(x - n / 2, y - n / 2) / 180
    im = mix(im, ramp(.05 + .42 * st(1.1, 0, d) * (.5 + N.fbm(n, n, 5, 5, 3)), [(7, 6, 15), (30, 14, 24), (92, 36, 22), (176, 78, 30)]), ins.astype(float))
    bx, by = np.abs(((x - 256 + 29.7) / 59.4) % 1 - .5) * 59.4, np.abs(((y - 256 + 29.7) / 59.4) % 1 - .5) * 59.4
    for b in (by, bx):
        im = mix(im, INK, (ins & (b < 14)).astype(float) * .9)
        im = mix(im, ramp(.60 - b / 26 + .22 * (N.fbm(n, n, 30, 30, 2) - .5), "iron"), (ins & (b < 9.5)).astype(float))
    q = np.hypot(bx, by)
    im = mix(im, ramp(.8 - q / 22, "iron"), st(13, 11, q) * ins)
    im = mix(im, INK, st(9, 0, e - F) * ins * .8)
    put("hatch", im)


def strips():
    w, h = 512, 64
    y, x = grid(h, w)
    # 斷劍的刃：中間一條血槽、鏽斑、缺口
    c = np.abs(y - 32) / 32
    H = 12 * (1 - c) - 5 * st(.16, .06, c) + 2 * N.fbm(h, w, 40, 8, 3)
    im = paint(H, "iron", .9, .70, 1.0, .4, 4, .10 * (N.fbm(h, w, 12, 3, 3) - .5), False)
    im = mix(im, im * (1.15, .72, .45), st(.56, .70, N.fbm(h, w, 14, 4, 4)) * .75)
    put("blade", mix(im, ramp(np.full((h, w), .95), "iron"), st(.80, .92, c) * .6))
    # 簷口：一排小方齒
    k = np.abs((x / 32) % 1 - .5) * 32
    tooth = (y > 26) & (y < 50) & (k < 10)
    H = 9 * st(0, 5, np.minimum(y, 22 - y)) * (y < 22) + 10 * gaussian_filter(tooth.astype(np.float32), 1) + 2 * N.fbm(h, w, 40, 6, 3)
    im = paint(H, "bone", .9, .66, .9, .4, 4, 0, False)
    put("cornice", mix(im, im * .32, ((y >= 23) & (y < 52) & ~tooth).astype(float)))
    # 門楣：刻字描金
    from PIL import ImageFont
    big = Image.new("L", (w * 2, h * 2), 0)
    f = next((p for p in ("C:/Windows/Fonts/timesbd.ttf", "C:/Windows/Fonts/georgiab.ttf") if os.path.exists(p)), None)
    ImageDraw.Draw(big).text((w, h), "VICTORIA  \u00b7  GLORIA", 255, ImageFont.truetype(f, 88), anchor="mm")
    s = np.asarray(big.resize((w, h), Image.LANCZOS), np.float32) / 255
    e = np.minimum(np.minimum(y, h - 1 - y), np.minimum(x, w - 1 - x))
    H = 10 * st(0, 7, e) - 6 * st(2, 0, np.abs(e - 8)) + 3 * N.fbm(h, w, 40, 6, 3) - 6 * s
    im = mix(paint(H, "bone", .9, .64, .9, .4, 4, 0, False), ramp(.52 + .3 * (N.fbm(h, w, 40, 6, 3) - .5), "gold") * .8, s)
    put("inscr", mix(im, INK, st(2, .2, e) * .8))


def sand():
    S = 1024
    M = Noise(77)
    q = M.r
    big, mid, fine = M.fbm(S, S, 5, 5, 4), M.fbm(S, S, 20, 20, 4), M.fbm(S, S, 110, 110, 3)
    y, x = np.mgrid[0:S, 0:S].astype(np.float32) / S
    rip = np.sin(2 * np.pi * (9 * y + 2 * x + 1.5 * (big - .5) * 2))                    # 風吹的細波紋
    h = 3 * big + 4.5 * mid + 2.4 * fine + 1.5 * rip * st(.42, .62, M.fbm(S, S, 4, 4, 3))
    im = paint(h, SAND, 1.05, .52, .75, .22, 5, .10 * (mid - .5) + .20 * (fine - .5))
    hue = M.fbm(S, S, 9, 9, 3)
    im = mix(im, im * (1.02, .97, .92), st(.52, .72, hue) * .6)
    H = h.copy()
    for _ in range(420):
        cx, cy, rad = q.integers(S), q.integers(S), q.uniform(1.8, 4.2)
        g = int(rad * 2.4) + 2
        yy, xx = np.mgrid[-g:g + 1, -g:g + 1].astype(float)
        iy, ix = np.ix_((np.arange(cy - g, cy + g + 1)) % S, (np.arange(cx - g, cx + g + 1)) % S)
        im[iy, ix] = mix(im[iy, ix], im[iy, ix] * (.58, .52, .56), st(1.45, .7, np.hypot(xx - rad * .55, yy - rad * .5) / rad) * .7)
        im[iy, ix] = mix(im[iy, ix], ramp(.55 + .30 * (-xx * .7 - yy * .75) / rad + .08 * q.normal(), "bone"), st(1.0, .8, np.hypot(xx, yy * 1.2) / rad))
        H[iy, ix] += st(1, .6, np.hypot(xx, yy) / rad) * rad * .5
    H = (H - H.min()) / np.ptp(H)
    save(DIR + "sand.png", np.dstack([im, H]))
    print("sand", (im.mean((0, 1)) * 255).astype(int))


def marble():
    """石面：斑、細裂、踩凹。接縫畫在 ground.png，因為石板要順著橢圓排"""
    S = 512
    M = Noise(78)
    H = 7 * M.fbm(S, S, 5, 5, 4) + 4 * M.fbm(S, S, 22, 22, 3) + 2 * M.fbm(S, S, 80, 80, 2)
    d1, d2, _ = M.cells(S, S, 3)
    H -= 2.4 * st(.035, 0, d2 - d1) * st(.56, .68, M.fbm(S, S, 5, 5, 3))
    pal = [(44, 34, 40), (98, 82, 76), (146, 128, 110), (182, 164, 138), (208, 192, 164), (228, 216, 190), (248, 240, 220)]
    im = paint(H, pal, .9, .60, .85, .38, 5, .12 * (M.fbm(S, S, 16, 16, 3) - .5))
    a = .62 + .9 * (M.fbm(S, S, 9, 9, 4) - .5) + .3 * (M.fbm(S, S, 50, 50, 2) - .5)
    save(DIR + "marble.png", np.dstack([im, np.clip(a, 0, 1)]))
    print("marble", (im.mean((0, 1)) * 255).astype(int))


def medal():
    """場中央的馬賽克：正面的角鬥士頭盔、背後兩把交叉的大劍、桂葉、外圈波浪。自己畫的紋樣。
    顏色避開警示紅：米白、炭灰、赭黃、一點磚色。"""
    S, Z = 1024, 2048
    CREAM, INKC, OCH, BRICK, SLATE, PALE = (216, 200, 164), (58, 50, 56), (186, 132, 58), (142, 76, 54), (106, 112, 118), (236, 224, 194)
    im = Image.new("RGB", (Z, Z), CREAM)
    d = ImageDraw.Draw(im)
    P = lambda x, y: (Z / 2 + x * Z / 2, Z / 2 + y * Z / 2)

    def circ(q, c):
        d.ellipse([*P(-q, -q), *P(q, q)], fill=c)

    def poly(pts, c, line=.012):
        p = [P(*q) for q in pts]
        d.polygon(p, fill=c)
        if line:
            d.line(p + [p[0], p[1]], fill=INKC, width=int(line * Z / 2 * 2), joint="curve")
    circ(1.0, INKC); circ(.975, PALE)
    for i in range(40):                                               # 外圈：一圈三角
        a = 2 * np.pi * i / 40
        w = np.pi / 40 * .92
        d.polygon([P(.965 * np.cos(a - w), .965 * np.sin(a - w)), P(.965 * np.cos(a + w), .965 * np.sin(a + w)), P(.865 * np.cos(a), .865 * np.sin(a))], fill=BRICK if i % 2 else INKC)
    circ(.850, INKC); circ(.835, OCH)
    for i in range(28):                                               # 波浪
        a0 = 2 * np.pi * i / 28
        pts = [(.835, 0), (.80, .10), (.745, .13), (.715, .11), (.72, .085), (.755, .08), (.745, .05), (.70, .04), (.69, .10), (.69, .2244), (.835, .2244)]
        d.polygon([P(q * np.cos(a0 + t), q * np.sin(a0 + t)) for q, t in pts], fill=INKC)
    circ(.690, INKC); circ(.672, CREAM)
    for sg in (-1, 1):                                                # 交叉的大劍，劍尖朝上
        a = sg * .74
        c_, s_ = np.cos(a), np.sin(a)
        T = lambda x, y: (x * c_ - y * s_, x * s_ + y * c_ + .02)
        poly([T(-.052, .22), T(-.052, -.52), T(0, -.655), T(.052, -.52), T(.052, .22)], SLATE)
        d.line([P(*T(0, .2)), P(*T(0, -.55))], fill=PALE, width=24)
        poly([T(-.15, .22), T(.15, .22), T(.13, .285), T(-.13, .285)], OCH)
        poly([T(-.03, .285), T(.03, .285), T(.03, .46), T(-.03, .46)], BRICK)
        poly([T(.055 * np.cos(t), .50 + .055 * np.sin(t)) for t in np.linspace(0, 6.28, 14)], OCH)
    for sg in (-1, 1):                                                # 桂葉
        for i in range(9):
            t = 1.95 - i * .22
            x, y = sg * .585 * np.sin(t), -.585 * np.cos(t)
            h = t - 1.57 + .35
            u, v = (sg * np.sin(h), -np.cos(h)), (sg * np.cos(h), np.sin(h))
            for m in (-1, 1):
                L = .13
                q = [(0, 0), (.45, .36 * m), (1, .30 * m), (.55, .02 * m)]
                poly([(x + u[0] * L * a_ + v[0] * L * b_, y + u[1] * L * a_ + v[1] * L * b_) for a_, b_ in q], OCH if m > 0 else (120, 110, 62), .006)
    fan = [(.40 * np.sin(t) * 1.02, -.06 - .46 * np.cos(t)) for t in np.linspace(-1.35, 1.35, 23)]          # 羽冠
    poly(fan + [(.20, -.10), (-.20, -.10)], BRICK)
    for t in np.linspace(-1.2, 1.2, 11):
        d.line([P(.16 * np.sin(t), -.10 - .12 * np.cos(t)), P(.37 * np.sin(t), -.07 - .42 * np.cos(t))], fill=INKC, width=16)
    dome = [(.25 * np.sin(t), -.02 - .27 * np.cos(t)) for t in np.linspace(-1.57, 1.57, 17)]
    poly(dome + [(.27, .20), (.17, .44), (0, .50), (-.17, .44), (-.27, .20)], OCH)
    poly([(-.38, .00), (-.27, -.08), (.27, -.08), (.38, .00), (.27, .05), (-.27, .05)], (214, 168, 88))      # 帽沿
    for sg in (-1, 1):
        poly([(sg * .05, .11), (sg * .21, .08), (sg * .20, .17), (sg * .07, .19)], INKC, 0)                   # 眼洞
        for j in range(3):
            d.line([P(sg * .06, .27 + j * .055), P(sg * (.19 - j * .028), .25 + j * .055)], fill=INKC, width=22)
    d.line([P(0, .06), P(0, .49)], fill=INKC, width=26)
    d.line([P(0, -.29), P(0, -.08)], fill=(214, 168, 88), width=44)
    src = np.asarray(im, np.float32) / 255
    # 一粒一粒的小石子
    M = Noise(79)
    n = 150
    gx = np.arange(n)
    J = (M.r.random((n, n, 2)) - .5) * .42 + .5
    y, x = np.mgrid[0:S, 0:S].astype(np.float32) / S * n
    iy, ix = np.floor(y).astype(int), np.floor(x).astype(int)
    d1, d2, idn = np.full((S, S), 9e9), np.full((S, S), 9e9), np.zeros((S, S), int)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            cy, cx = np.clip(iy + a, 0, n - 1), np.clip(ix + b, 0, n - 1)
            q = np.maximum(np.abs(cx + J[cy, cx, 0] - x), np.abs(cy + J[cy, cx, 1] - y))
            near = q < d1
            d2 = np.where(near, d1, np.minimum(d2, q))
            idn = np.where(near, cy * n + cx, idn)
            d1 = np.where(near, q, d1)
    cy, cx = idn // n, idn % n
    col = src[np.clip((cy + .5) / n * Z, 0, Z - 1).astype(int), np.clip((cx + .5) / n * Z, 0, Z - 1).astype(int)]
    col = mix(col, src[::2, ::2], np.full((S, S), .45))                # 線條要俐落，留一點原圖
    col = col * (1 + M.r.normal(0, .085, n * n)[idn])[..., None] * (1 + M.r.normal(0, .03, (n * n, 3))[idn])
    wear = M.fbm(S, S, 6, 6, 4)
    col = col * (.84 + .32 * wear)[..., None]
    col = mix(col, col * (.55, .48, .50), st(.16, .02, d2 - d1) * .8)
    a = np.clip(.72 + .8 * (M.fbm(S, S, 14, 14, 4) - .5) - .25 * st(.16, .02, d2 - d1), 0, 1)
    save(DIR + "medal.png", np.dstack([col, a]))


rubble(); bigarch(); hatch(); strips(); sand(); marble(); medal()
save(DIR + "atlas.png", A)
