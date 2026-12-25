"""第八步：介面的大板子、按鈕、橫幅與全部圖示。形狀沿用 league/make_ui.py，換成風格二的上色：
先由形狀算出高低，再用左上來的光上色階（暗處冷紫、亮處暖黃），外圈一律鐵框加亮銅。尺寸跟舊圖一樣。
用法：python 8_icons.py [只重畫哪幾組]（預設寫進 payload/，STYLE2_OUT 可改）"""
import math
import sys
from s2 import *
sys.path.insert(0, os.path.join(HERE, "..", "league"))
import make_ui as mu
from scipy import ndimage as nd

N = Noise(88)
SS = mu.SS
GRAIN = N.fbm(1024, 1024, 14, 14, 5)
FINE = N.fbm(1024, 1024, 60, 60, 2)
KNOWN = {mu.BRONZE: "gold", mu.GOLD: "gold", mu.STEEL: "iron", mu.PARCH: "bone", mu.LEATHER: "leather", mu.SAND: "straw", mu.STONE: "stone"}
RED = [(26, 4, 16), (74, 10, 20), (128, 18, 22), (178, 34, 26), (222, 66, 40), (248, 132, 84), (255, 214, 170)]


def own_ramp(c):
    """任何顏色 → 一條暗處偏冷紫、亮處偏暖黃的色階"""
    c = np.array(c, float)
    if c[0] > 110 and c[1] < c[0] * .42 and c[2] < c[0] * .4:
        return RED
    return [tuple(c * .10 + (12, 6, 22)), tuple(c * .30 + (8, 4, 16)), tuple(c * .58 + (4, 0, 8)), tuple(c * .88), tuple(np.minimum(c * 1.15 + (10, 6, 0), 255)), tuple(np.minimum(c * 1.35 + (40, 32, 12), 255)), (255, 246, 214)]


def grain(h, w, big=1.0):
    t = lambda a: np.tile(a, (h // 1024 + 1, w // 1024 + 1))[:h, :w]
    return t(GRAIN) * 5 * big + t(FINE) * 2.2


class Pen(mu.Pen):
    def shape(s, draw, color, bevel=5.0, outline=3.0, gloss=0.0, mottle=0.08):
        m = s.mask(draw)
        inside = nd.distance_transform_edt(m > .5) / SS
        if outline > 0:
            out = nd.distance_transform_edt(m <= .5) / SS
            mu.put(s.img, (9, 5, 13), np.clip(outline + .6 - out, 0, 1))
        H, W = m.shape
        t = np.clip(inside / bevel, 0, 1)
        h = np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1)) * bevel * SS * 1.15 + grain(H, W, .8)
        name = KNOWN.get(tuple(color)) or own_ramp(color)
        rows = np.linspace(.10, -.12, H)[:, None]
        metal = name in ("gold", "iron")
        v = .50 + (1.10 if metal else .85) * (shade(h, .55, False) - .5) + .25 * cavity(h, 9, False) + rows + gloss * .15
        v = v + .30 * np.exp(-((inside - 1.8) / 1.1) ** 2) * (np.gradient(nd.gaussian_filter(m, 3))[0] + np.gradient(nd.gaussian_filter(m, 3))[1] > 0)
        mu.put(s.img, ramp(v, name) * 255, nd.gaussian_filter(m, .6))
        return m


def medallion(pen, color, s=192):
    """鐵框、一圈亮銅、深色寶石底"""
    k = s / 192.
    pen.ell(5 * k, 5 * k, s - 5 * k, s - 5 * k, mu.STEEL, bevel=11 * k, outline=3)
    pen.ell(18 * k, 18 * k, s - 18 * k, s - 18 * k, mu.GOLD, bevel=3 * k, outline=2)
    c = np.array(color, float)
    pen.ell(23 * k, 23 * k, s - 23 * k, s - 23 * k, tuple(c * .62 + (2, 0, 8)), bevel=9 * k, outline=1.5)
    y, x = np.mgrid[0:pen.h * SS, 0:pen.w * SS] / (s * SS) - .5                  # 寶石底：下緣透光、外圈暗
    q = np.hypot(x, y) / .38
    a = np.clip(1.02 - q, 0, 1)
    mu.put(pen.img, c * .9 + (30, 20, 10), .42 * st(.0, .9, y * 2.2 + .2) * st(0, .25, a))
    mu.put(pen.img, (6, 3, 12), .55 * st(.62, 1.0, q) * (q < 1))


def out(img, rel):
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGBA").save(p, optimize=True)


def frame(h, w, cut, face, selected=False, thick=26):
    """大板子：切角的鐵框、亮銅內線、角上鐵尖與銅釘。face(d) 給中間的顏色"""
    y, x = np.mgrid[0:h, 0:w] + .5
    u, v = np.abs(x - w / 2), np.abs(y - h / 2)
    d = np.minimum(np.minimum(w / 2 - 3 - u, h / 2 - 3 - v), (w / 2 + h / 2 - 6 - cut - u - v) / 1.414)
    g = grain(h, w)
    im = face(d, g) * (1 - .60 * st(thick + 34, thick + 2, d))[..., None]
    bev = 13 * np.clip(d / 9, 0, 1) - 13 * np.clip((d - thick + 8) / 8, 0, 1)
    iron = paint(bev + .4 * g, "iron", .8, .40, .95, .25, 4, .06 * (1 - 2 * y / h), False) * (1.0, .95, .90)
    im = mix(im, iron, st(thick + .5, thick - .5, d))
    wide = 5.0 if selected else 2.8
    gold = ramp(.66 + .8 * (shade(8 * np.exp(-((d - thick - 1) / wide) ** 2), 1.0, False) - .5), "gold")
    im = mix(im, gold, st(wide * 1.5, wide, np.abs(d - thick - 1)))
    im = mix(im, np.array((8, 6, 12)) / 255, st(2.6, .6, np.abs(d - thick - wide * 1.5 - 2)) * .8)
    if selected:
        im = im + ramp(.6, "gold") * (.30 * np.exp(-np.maximum(d - thick - 8, 0) / 13) * st(thick + 4, thick + 9, d))[..., None]
    for cx, cy in mu.corners(w, h, cut * .62 + 16):
        q = np.hypot(x - cx, y - cy)
        im = mix(im, np.array((10, 6, 12)) / 255, st(12, 10, q))
        im = mix(im, ramp(.56 - .035 * ((x - cx) + (y - cy) * 1.3), "gold"), st(9.4, 8, q))
    im = mix(im, np.array((8, 6, 12)) / 255, st(3, 0, d))
    return np.dstack([np.clip(im, 0, 1), st(-.8, .8, d)]) * 255


def boards():
    dark = lambda d, g: paint(gaussian_filter(g, 1.6), "stone", 1.0, .17, .34, .10, 9, 0, False) * (1.04, .94, .94)
    # 卡片：打亮的石板，深色的字看得清楚
    light = lambda d, g: paint(g * .8, "bone", .9, .74, .42, .10, 6, 0, False) * (.97, .93, .86)
    out(frame(416, 416, 30, dark), "assets/league/panel_wood.png")
    out(frame(416, 416, 30, light, thick=34), "assets/league/panel_stone.png")
    out(frame(416, 416, 30, light, True, 34), "assets/league/panel_stone_on.png")
    for name, face in (("red", RED), ("wood", "leather")):
        h, w, low = 144, 320, 12
        body = lambda d, g: paint(g, face, 1.0, .42, .5, .2, 6, .16 * (1 - 2 * np.arange(d.shape[0]) / d.shape[0])[:, None], False)
        top = frame(h - low, w, 14, body, thick=13)
        img = np.zeros((h, w, 4))
        base = frame(h - low, w, 14, body, thick=13)
        img[low:] = base
        img[low:, :, :3] = img[low:, :, :3] * .22
        a = top[..., 3:4] / 255
        img[:h - low] = np.concatenate([top[..., :3] * a + img[:h - low, :, :3] * (1 - a), np.maximum(top[..., 3:4], img[:h - low, :, 3:4])], 2)
        out(img, "assets/league/button_%s.png" % name)


ICON = (250, 240, 214)


def sword(p, *a, **k):
    mu.sword(p, *a, **k)


def fighter(p, x, y, k, lean=0.0, color=mu.PARCH, crest=mu.RED):
    """大劍客的頭盔側影：盔頂、面罩縫、羽冠。lean 是往後仰幾度"""
    c, s = math.cos(math.radians(lean)), math.sin(math.radians(lean))
    at = lambda pts: [(x + (u * c - v * s) * k, y + (u * s + v * c) * k) for u, v in pts]
    p.poly(at([(-30, -20), (-24, -42), (-2, -54), (22, -46), (34, -22), (24, -28), (0, -36), (-18, -26)]), crest, bevel=5 * k)
    p.poly(at([(-24, 4), (-20, -20), (0, -32), (20, -20), (25, 4), (22, 30), (8, 38), (6, 8), (-6, 8), (-8, 38), (-21, 30)]), color, bevel=7 * k)
    p.poly(at([(-20, -4), (20, -4), (20, 5), (-20, 5)]), (30, 20, 34), bevel=1.5, outline=0)


def round_icon(rel, size, back, draw):
    pen = Pen(size, size)
    medallion(pen, back, size)
    draw(pen)
    out(pen.result(), rel)


def items():
    k = 256 / 192.
    z = lambda f: (lambda p: f(p))
    def grow(p):
        fighter(p, 100, 176, .62)
        fighter(p, 146, 128, 1.35)
        for x, y, a, b in ((60, 118, 60, 62), (206, 196, 206, 140)):
            mu.arrow(p, x, y, a, b, 12, mu.GOLD)
    def mine(p):                                         # 捕獸夾
        p.arc(128, 142, 62, 180, 360, 15, mu.STEEL, bevel=7)
        p.arc(128, 142, 62, 0, 180, 15, mu.STEEL, bevel=7)
        for i in range(7):
            a = math.radians(200 + i * 23.3)
            for sgn in (1, -1):
                cx, cy = 128 + 55 * math.cos(a), 142 + sgn * 55 * math.sin(a)
                tx, ty = 128 + 26 * math.cos(a), 142 + sgn * 26 * math.sin(a)
                nx, ny = -math.sin(a) * 9, sgn * math.cos(a) * 9
                p.poly([(cx - nx, cy - ny), (cx + nx, cy + ny), (tx, ty)], mu.PARCH, bevel=4, outline=2)
        p.ell(110, 124, 146, 160, mu.GOLD, bevel=8)
        p.box(56, 134, 78, 152, mu.LEATHER, 4)
        p.box(178, 134, 200, 152, mu.LEATHER, 4)
    def quake(p):
        p.poly([(44, 160), (84, 142), (128, 152), (176, 138), (212, 162), (188, 196), (124, 206), (66, 194)], (138, 110, 82), bevel=9)
        p.line([(128, 150), (112, 170), (134, 182), (120, 204)], 7, (30, 14, 20), bevel=1, outline=0)
        mu.star(p, 128, 148, 34, 9, .5, (250, 176, 60), bevel=7)
        sword(p, 128, 40, 128, 152, 14)
    def shield(p):
        p.poly([(128, 52), (190, 70), (186, 134), (164, 176), (128, 206), (92, 176), (70, 134), (66, 70)], mu.STEEL, bevel=13)
        p.poly([(128, 72), (172, 86), (168, 132), (152, 164), (128, 184), (104, 164), (88, 132), (84, 86)], (40, 110, 180), bevel=8)
        p.ell(108, 106, 148, 146, mu.GOLD, bevel=12)
    def spring(p):                                       # 冷卻歸零：靴子加往上的箭頭
        p.poly([(86, 92), (134, 92), (134, 152), (184, 172), (188, 196), (78, 196), (80, 152)], mu.LEATHER, bevel=11)
        for y in (108, 130):
            p.line([(86, y), (134, y + 2)], 8, mu.GOLD, bevel=4, outline=2)
        mu.arrow(p, 166, 142, 166, 62, 17, mu.GOLD)
    for name, back, f in (("grow", (150, 70, 40), grow), ("mine", (92, 82, 66), mine), ("quake", (120, 80, 40), quake), ("shield", (34, 88, 150), shield), ("spring", (74, 110, 50), spring)):
        for d in ("assets/flat/ui", "assets/ui"):
            round_icon("%s/item_%s.png" % (d, name), 256, back, f)


def small():
    for d in ("assets/flat/ui", "assets/ui"):
        p = Pen(128, 128)
        mu.heart(p, 64, 66, 48)
        out(p.result(), d + "/icon_heart.png")
        p = Pen(128, 128)
        sword(p, 26, 108, 108, 18, 10)
        sword(p, 102, 108, 20, 18, 10)
        out(p.result(), d + "/icon_kill.png")


BOOKS = {"chain": (126, 60, 120), "double": (176, 108, 30), "instant": (30, 120, 150), "lethal": (112, 24, 26), "shock": (84, 54, 128)}


def rune(p, name, x, y, k):
    P = lambda pts: [(x + u * k, y + v * k) for u, v in pts]
    if name == "chain":
        for u, v in ((-20, 18), (0, 0), (20, -18)):
            p.arc(x + u * k, y + v * k, 14 * k, 0, 360, 7 * k, mu.STEEL if u else mu.GOLD, bevel=3 * k)
    elif name == "double":
        for v in (-12, 14):
            p.arc(x, y + (v + 26) * k, 38 * k, 210, 330, 9 * k, mu.PARCH, bevel=4 * k)
            p.poly(P([(24, v - 10), (42, v + 4), (24, v + 18)]), mu.PARCH, bevel=4 * k)
    elif name == "instant":
        p.poly(P([(8, -40), (-22, 6), (-3, 6), (-10, 40), (22, -8), (3, -8)]), mu.GOLD, bevel=6 * k)
    elif name == "lethal":
        crack = [(9, -46), (-3, -20), (7, -4), (-7, 14), (2, 28), (-8, 46)]       # 一劍劈開的圓盾（跟場上那本書同一個圖樣，不放骷髏）
        for side in (-1, 1):
            for r, color, bevel in ((35, mu.STEEL, 6), (22, (74, 40, 44), 5), (11, mu.GOLD, 5)):
                line = [(u, v) for u, v in crack if math.hypot(u, v) < r]
                top, low = (math.atan2(-math.sqrt(max(r * r - u * u, 0)), u) for u in (crack[0][0] * r / 46, crack[-1][0] * r / 46))
                low = -low
                if side > 0:
                    arc = [low + (top - low) * t / 24 for t in range(25)]
                else:
                    arc = [low + (top + 2 * math.pi - low) * t / 24 for t in range(25)]
                rim = [(r * math.cos(a), r * math.sin(a)) for a in arc]
                p.poly(P([(u + side * 5, v - side * 3) for u, v in rim + line]), color, bevel=bevel * k, outline=2.5 if r == 35 else 1.2)
    else:
        p.arc(x, y + 14 * k, 34 * k, 0, 360, 8 * k, mu.GOLD, bevel=4 * k)
        mu.star(p, x, y - 2 * k, 24 * k, 8, .45, (250, 190, 70), bevel=5 * k)


def books():
    for name, c in BOOKS.items():
        p = Pen(256, 384)                                # 書在場上很小，畫一半再放大
        p.box(0, 0, 256, 384, c, 0, bevel=13, outline=0)
        for a, w, m in ((11, 7, mu.STEEL), (23, 4, mu.GOLD)):
            for pts in ([(a, a), (256 - a, a)], [(a, 384 - a), (256 - a, 384 - a)], [(a, a), (a, 384 - a)], [(256 - a, a), (256 - a, 384 - a)]):
                p.line(pts, w, m, bevel=3, outline=1.5)
        p.ell(48, 112, 208, 272, tuple(np.array(c) * .45), bevel=7)
        rune(p, name, 128, 192, 1.5)
        big = Image.fromarray(np.clip(p.result(), 0, 255).astype(np.uint8), "RGBA").resize((512, 768), Image.LANCZOS)
        out(np.asarray(big, float), "assets/flat/props/book_%s.png" % name)
        for d in ("assets/flat/ui", "assets/ui"):
            q = Pen(128, 128)
            q.box(26, 8, 110, 122, mu.PARCH, 6, bevel=5)
            q.box(18, 6, 102, 118, c, 6, bevel=8)
            q.box(18, 6, 30, 118, tuple(np.array(c) * .6), 4, bevel=4, outline=1)
            rune(q, name, 66, 62, .92)
            out(q.result(), "%s/icon_book_%s.png" % (d, name))


def props():
    p = Pen(256, 256)                                    # 地上的捕獸夾（從上往下看）
    p.arc(128, 128, 92, 0, 360, 17, mu.STEEL, bevel=8)
    for i in range(14):
        a = 2 * math.pi * i / 14
        c, s = math.cos(a), math.sin(a)
        p.poly([(128 + 86 * c - 11 * s, 128 + 86 * s + 11 * c), (128 + 86 * c + 11 * s, 128 + 86 * s - 11 * c), (128 + 46 * c, 128 + 46 * s)], mu.PARCH, bevel=5, outline=3)
    p.box(16, 116, 240, 140, mu.LEATHER, 6, bevel=7)
    p.ell(100, 100, 156, 156, mu.GOLD, bevel=12)
    p.ell(116, 116, 140, 140, (150, 30, 24), bevel=6)
    out(p.result(), "assets/flat/props/mine.png")
    b = frame(512, 512, 20, lambda d, g: paint(g + 6 * np.abs(np.sin(np.arange(512) / 512 * math.pi * 4))[None] ** .3, "wood", 1.0, .46, .6, .3, 6, 0, False), thick=54)
    p = Pen(512, 512)
    p.img[:] = np.asarray(Image.fromarray(np.clip(b, 0, 255).astype(np.uint8)).resize((512 * SS, 512 * SS), Image.LANCZOS), float)
    p.img[..., 3] = 255
    p.arc(256, 200, 84, 160, 395, 46, mu.GOLD, bevel=16, outline=9)
    p.line([(322, 254), (258, 304), (256, 338)], 46, mu.GOLD, bevel=16, outline=9)
    p.ell(226, 376, 286, 436, mu.GOLD, bevel=16, outline=9)
    out(p.result(), "assets/flat/props/itembox.png")
    wood = lambda d, g: paint(g + 7 * np.abs(np.sin(np.arange(256) / 256 * math.pi * 4))[:, None] ** .3, "wood", 1.0, .48, .6, .3, 5, 0, False)
    for n in ("crate_side", "crate_top"):
        im = frame(256, 256, 4, wood, thick=22)
        im[..., 3] = 255
        out(im, "assets/flat/props/%s.png" % n)


def badges():
    for name, on in (("base_classic_on", True), ("base_classic_off", False)):
        p = Pen(256, 256)
        medallion(p, (226, 140, 34) if on else (62, 66, 84), 256)
        out(p.result(), "assets/achievements/%s.png" % name)

    def glyph(name, draw):
        """徽章的圖樣是單色的，程式會上色：只留白色形狀，內部的分界用透明的縫"""
        im = Image.new("L", (640, 640), 0)
        from PIL import ImageDraw
        d = ImageDraw.Draw(im)
        draw(d)
        a = np.asarray(im.resize((160, 160), Image.LANCZOS), float)
        out(np.dstack([np.full((160, 160, 3), 255.), a]), "assets/achievements/%s.png" % name)

    def helm(d, x, y, k, tilt=0):
        c, s = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
        P = lambda pts: [(x + (u * c - v * s) * k, y + (u * s + v * c) * k) for u, v in pts]
        d.polygon(P([(-34, -14), (-28, -44), (0, -60), (28, -44), (34, -14), (24, -26), (0, -38), (-24, -26)]), fill=255)
        d.polygon(P([(-27, 40), (-27, -8), (-18, -20), (0, -28), (18, -20), (27, -8), (27, 40), (8, 48), (6, 12), (-6, 12), (-8, 48)]), fill=255)
        d.polygon(P([(-20, -2), (20, -2), (20, 6), (-20, 6)]), fill=0)

    def two(d):                                          # 一把大劍同時劈中兩個人
        d.polygon([(286, 40), (354, 40), (354, 330), (320, 392), (286, 330)], fill=255)
        d.rectangle([(220, 96), (420, 132)], fill=255)
        d.rectangle([(296, 0), (344, 60)], fill=255)
        helm(d, 150, 440, 3.0, -14)
        helm(d, 490, 440, 3.0, 14)
    glyph("icon_two", two)

    def crash(d):                                        # 兩頂頭盔撞在一起，中間迸出火星
        helm(d, 150, 400, 3.4, 20)
        helm(d, 490, 400, 3.4, -20)
        for a, r in ((-90, 190), (-125, 150), (-55, 150)):
            c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
            d.polygon([(320 + 60 * c - 16 * s, 250 + 60 * s + 16 * c), (320 + 60 * c + 16 * s, 250 + 60 * s - 16 * c), (320 + r * c, 250 + r * s)], fill=255)
    glyph("icon_crash", crash)

    def fly(d):                                          # 被打飛的頭盔與三道風
        helm(d, 440, 210, 3.7, 38)
        for y, x0 in ((330, 60), (430, 90), (530, 150)):
            d.line([(x0, y + 60), (x0 + 210, y - 40)], fill=255, width=38)
    glyph("icon_fly", fly)


if __name__ == "__main__":
    mu.Pen, mu.medallion = Pen, medallion
    mu.save = lambda img, name: out(img, "assets/league/%s.png" % name)
    steps = {f.__name__: f for f in (boards, mu.banner, mu.banner_big, mu.icons, mu.pips, mu.venues, items, small, books, props, badges)}
    for name in sys.argv[1:] or steps:                   # 只重畫幾組：python 8_icons.py props badges
        steps[name]()
    print("圖示與板子畫好了")
