# 聯賽介面的圖：木板、石框、紅布、青銅按鈕、卡片圖示、四個場地的小圖。全部用程式畫，沒有外來素材。
# 用法（在專案根目錄）：python tools/art/league/make_ui.py
# 輸出到 assets/league/，尺寸是畫布的兩倍（LeagueStyle 會縮回來，手機上才清楚）。
import math
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

OUT = pathlib.Path(__file__).resolve().parents[3] / "assets/league"
SS = 3  # 先畫大三倍再縮
RNG = np.random.default_rng(24)

INK = (38, 22, 14)
WALNUT = (104, 66, 38)
BRONZE = (190, 134, 62)
GOLD = (232, 184, 92)
STEEL = (186, 192, 198)
STONE = (206, 188, 154)
PARCH = (238, 220, 178)
RED = (166, 38, 28)
LEATHER = (134, 78, 40)
SAND = (222, 184, 118)
GREEN = (104, 132, 56)
BLUE = (70, 116, 158)


def noise(h, w, sx, sy):
    """頭尾接得起來的雜訊，-1～1。"""
    n = nd.gaussian_filter(RNG.standard_normal((h, w)), (sy, sx), mode="wrap")
    return n / (np.abs(n).max() + 1e-6)


def rgb(c):
    return np.array(c, float)


def blank(h, w):
    return np.zeros((h, w, 4), float)


def put(img, color, alpha):
    """把一層 color（單色或整張）用 alpha 疊上去。"""
    color = np.broadcast_to(np.asarray(color, float), img.shape[:2] + (3,))
    a = np.clip(alpha, 0, 1)[..., None]
    base = img[..., 3:4] / 255
    out = a + base * (1 - a)
    img[..., :3] = np.where(out > 0, (color * a + img[..., :3] * base * (1 - a)) / np.maximum(out, 1e-6), 0)
    img[..., 3:4] = out * 255


def save(img, name):
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)


class Pen:
    """在 size×size（畫布兩倍）的格子裡疊有厚度的形狀，光從左上來。"""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = blank(h * SS, w * SS)

    def mask(self, draw):
        m = Image.new("L", (self.w * SS, self.h * SS), 0)
        draw(ImageDraw.Draw(m), lambda pts: [(x * SS, y * SS) for x, y in pts])
        return np.asarray(m, float) / 255

    def shape(self, draw, color, bevel=5.0, outline=3.0, gloss=0.0, mottle=0.08):
        m = self.mask(draw)
        inside = nd.distance_transform_edt(m > 0.5) / SS
        if outline > 0:
            outside = nd.distance_transform_edt(m <= 0.5) / SS
            put(self.img, INK, np.clip(outline - outside + 0.5, 0, 1))
        height = np.sqrt(np.clip(1 - (1 - np.clip(inside / bevel, 0, 1)) ** 2, 0, 1)) * bevel
        height = nd.gaussian_filter(height, SS * 0.8)
        gy, gx = np.gradient(height * SS)
        light = np.clip((-gx * 0.62 - gy * 0.78) * 0.42, -0.62, 0.62)
        rows = np.linspace(0.1, -0.14, self.h * SS)[:, None]
        value = 1 + light + rows + noise(self.h * SS, self.w * SS, 9 * SS / 2, 6 * SS / 2) * mottle
        col = rgb(color)[None, None] * value[..., None]
        col += np.clip(light, 0, 1)[..., None] ** 1.5 * 255 * (0.35 + gloss)
        put(self.img, np.clip(col, 0, 255), nd.gaussian_filter(m, 0.6))
        return m

    def poly(self, pts, color, **kw):
        return self.shape(lambda d, s: d.polygon(s(pts), fill=255), color, **kw)

    def ell(self, x0, y0, x1, y1, color, **kw):
        return self.shape(lambda d, s: d.ellipse(s([(x0, y0), (x1, y1)]), fill=255), color, **kw)

    def box(self, x0, y0, x1, y1, color, r=0, **kw):
        return self.shape(lambda d, s: d.rounded_rectangle(s([(x0, y0), (x1, y1)]), r * SS, fill=255), color, **kw)

    def line(self, pts, width, color, **kw):
        def draw(d, s):
            p = s(pts)
            d.line(p, fill=255, width=int(width * SS), joint="curve")
            for x, y in p:
                r = width * SS / 2
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        return self.shape(draw, color, **kw)

    def arc(self, cx, cy, r, a0, a1, width, color, **kw):
        n = 40
        pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
        return self.line(pts, width, color, **kw)

    def result(self):
        a = self.img[..., 3:4] / 255
        return self._down(a)

    def _down(self, a):
        x = np.concatenate([self.img[..., :3] * a, self.img[..., 3:4]], 2)
        x = x.reshape(self.h, SS, self.w, SS, 4).mean((1, 3))
        x[..., :3] /= np.maximum(x[..., 3:4] / 255, 1e-6)
        return x


# ---------- 九宮格的板子 ----------

def wood(h, w, plank=68, color=WALNUT):
    """橫的木板，上下左右都接得起來。"""
    grain = noise(h, w, 60, 1.1) * 0.12 + noise(h, w, 24, 2.6) * 0.1
    n = max(round(h / plank), 1)
    ys = np.arange(h) / h * n
    tint = np.array([[0.0, 0.07, -0.05, 0.04, -0.02][int(y) % 5] for y in ys])[:, None]
    t = (ys % 1.0)[:, None]
    p = h / n
    edge = np.minimum(t, 1 - t) * p
    shade = np.where(t < 0.5, np.clip(1 - edge / 7, 0, 1) * 0.22, -np.clip(1 - edge / 9, 0, 1) * 0.3)
    shade = np.where(edge < 2.2, -0.62, shade)
    return rgb(color)[None, None] * (1 + grain + tint + shade)[..., None]


def ring(h, w, inset, r):
    """離圓角方框邊緣多遠（裡面是正的）。"""
    y, x = np.mgrid[0:h, 0:w] + 0.5
    qx = np.abs(x - w / 2) - (w / 2 - inset - r)
    qy = np.abs(y - h / 2) - (h / 2 - inset - r)
    return -(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r)


def band(img, d, width, color, amount=0.55):
    """沿著邊緣一圈有厚度的框：d 是離框外緣多遠。"""
    h, w = d.shape
    gy, gx = np.gradient(d)
    t = np.clip(d / width, 0, 1)
    side = (gx * 0.6 + gy * 0.8)
    light = np.where(t < 0.5, side, -side) * (np.abs(t - 0.5) * 2) ** 1.4 * amount
    light += np.clip(1 - np.abs(t - 0.42) * 6, 0, 1) * 0.22
    col = rgb(color)[None, None] * (1 + light + noise(h, w, 7, 7) * 0.12)[..., None]
    col += np.clip(light, 0, 1)[..., None] ** 2 * 170
    put(img, np.clip(col, 0, 255), np.clip(d + 0.5, 0, 1) * np.clip(width - d + 0.5, 0, 1))


def rivets(img, spots, r=9, color=GOLD):
    h, w = img.shape[:2]
    y, x = np.mgrid[0:h, 0:w] + 0.5
    for cx, cy in spots:
        d = np.hypot(x - cx, y - cy)
        put(img, INK, np.clip(r + 2.5 - d, 0, 1))
        light = np.clip(1.25 - np.hypot(x - cx + r * 0.35, y - cy + r * 0.4) / r * 0.75, 0.35, 1.5)
        put(img, np.clip(rgb(color)[None, None] * light[..., None], 0, 255), np.clip(r - d, 0, 1))


def corners(w, h, at):
    return [(at, at), (w - at, at), (at, h - at), (w - at, h - at)]


def panel_wood():
    s, m = 416, 72
    img = blank(s, s)
    d = ring(s, s, 2, 18)
    put(img, INK, np.clip(d + 0.5, 0, 1))
    body = np.zeros((s, s, 3))
    tile = wood(s - 2 * m, s - 2 * m)
    body[:] = np.pad(tile, ((m, m), (m, m), (0, 0)), mode="wrap")
    dark = np.clip(1 - (d - 26) / 34, 0, 1) * 0.5
    put(img, body * (1 - dark)[..., None], np.clip(d - 24, 0, 1))
    band(img, d - 5, 20, BRONZE)
    put(img, INK, np.clip(1.6 - np.abs(d - 26), 0, 1) * 0.9)
    rivets(img, corners(s, s, 25), 12)
    save(img, "panel_wood")


def panel_stone(name, middle, selected=False):
    """石塊砌的框，中間是羊皮紙（卡片）。"""
    s, m, depth = 416, 80, 46
    img = blank(s, s)
    d = ring(s, s, 2, 16)
    put(img, INK, np.clip(d + 0.5, 0, 1))
    y, x = np.mgrid[0:s, 0:s] + 0.5
    tone = noise(s, s, 5, 5) * 0.09 + noise(s, s, 26, 26) * 0.09
    n = 2
    span = (s - 2 * m) / n
    along = np.where((y < depth + 4) | (y > s - depth - 4), x, y)
    seam = np.abs(((along - m) / span + 0.5) % 1.0 - 0.5) * span
    in_mid = (along > m - span * 0.3) & (along < s - m + span * 0.3)
    groove = np.where(in_mid, np.clip(1 - seam / 3.0, 0, 1), 0)
    lit = np.where(in_mid, np.clip(1 - np.abs(seam - 6) / 4, 0, 1), 0) * 0.12
    col = rgb(STONE)[None, None] * (0.94 + tone + lit - groove * 0.55)[..., None]
    gy, gx = np.gradient(d)
    rim = np.clip(1 - (d - 4) / 9, 0, 1) * (gx * 0.6 + gy * 0.8) * 0.34 - np.clip(1 - np.abs(d - depth) / 10, 0, 1) * (gx * 0.6 + gy * 0.8) * 0.3
    put(img, np.clip(col * (1 + rim)[..., None], 0, 255), np.clip(d - 3.5, 0, 1))
    inner = d - depth
    put(img, INK, np.clip(inner + 3, 0, 1))
    fade = np.clip(1 - inner / 30, 0, 1)
    paper = rgb(middle)[None, None] * (1 + noise(s, s, 9, 7) * 0.05 + noise(s, s, 40, 40) * 0.06 - fade * 0.26)[..., None]
    put(img, np.clip(paper, 0, 255), np.clip(inner, 0, 1))
    if selected:
        band(img, d - 4, 22, GOLD, 0.7)
        put(img, INK, np.clip(1.6 - np.abs(d - 27), 0, 1))
    rivets(img, corners(s, s, 27), 13, GOLD if selected else BRONZE)
    save(img, name)


def button(name, color, rim, pressed=0.0, cloth=False):
    w, h, r = 320, 144, 22
    img = blank(h, w)
    y = np.arange(h)[:, None] + 0.5
    low = ring(h, w, 2, r)
    put(img, INK, np.clip(low + 0.5, 0, 1))
    # 上面那塊往上抬，底下露出一條厚度。
    d = np.full((h, w), -1.0)
    face = ring(h - 12, w, 2, r)
    d[: h - 12] = face
    put(img, rgb(rim) * 0.42, np.clip(low - 3, 0, 1))
    put(img, INK, np.clip(d + 0.5, 0, 1))
    if cloth:
        body = rgb(color)[None, None] * (1.0 + noise(h, w, 30, 5) * 0.12 + noise(h, w, 2, 2) * 0.05)[..., None]
    else:
        body = wood(h, w, 72, color)
    inner = d - 17
    tone = 0.2 - 0.42 * y / h
    glow = np.clip(1 - inner / 12, 0, 1) * 0.34
    put(img, np.clip(body * (1 + tone - glow)[..., None], 0, 255), np.clip(inner + 2, 0, 1))
    band(img, d - 3, 14, rim, 0.6)
    put(img, INK, np.clip(1.4 - np.abs(d - 18), 0, 1) * 0.85)
    save(img, name)


def banner():
    """標題的紅布：兩頭燕尾，上下金邊。"""
    w, h, tail = 560, 176, 84
    pen = Pen(w, h)
    pen.poly([(6, 34), (tail + 34, 34), (tail + 34, h - 8), (6, h - 8), (44, (h + 26) / 2)], (112, 24, 20), bevel=3, outline=4)
    pen.poly([(w - 6, 34), (w - tail - 34, 34), (w - tail - 34, h - 8), (w - 6, h - 8), (w - 44, (h + 26) / 2)], (112, 24, 20), bevel=3, outline=4)
    pen.box(tail, 8, w - tail, h - 30, RED, bevel=6, outline=4, mottle=0.1)
    for y in (16, h - 48):
        pen.box(tail, y, w - tail, y + 9, GOLD, bevel=4, outline=1.5)
    save(pen.result(), "banner")


def banner_big():
    """對戰中大字（突然死亡！）用的紅布：跟 banner 同一個樣子，放大 2.4 倍重畫，大字底下的邊才不會糊。"""
    k = 2.4
    w, h, tail = 1200, 422, 84 * k
    pen = Pen(w, h)
    for flip in (False, True):
        pts = [(8, 34 * k), (tail + 34 * k, 34 * k), (tail + 34 * k, h - 10), (8, h - 10), (44 * k, (h + 26 * k) / 2)]
        pen.poly([(w - x, y) for x, y in pts] if flip else pts, (112, 24, 20), bevel=6, outline=7)
    pen.box(tail, 8 * k, w - tail, h - 30 * k, RED, bevel=12, outline=7, mottle=0.1)
    for y in (16 * k, h - 48 * k):
        pen.box(tail, y, w - tail, y + 9 * k, GOLD, bevel=8, outline=3)
    save(pen.result(), "banner_big")


# ---------- 圖示 ----------

def medallion(pen, color, s=192):
    pen.ell(6, 6, s - 6, s - 6, BRONZE, bevel=12, outline=4, gloss=0.2)
    pen.ell(20, 20, s - 20, s - 20, color, bevel=5, outline=3, mottle=0.14)


def sword(pen, x0, y0, x1, y1, width, blade=STEEL):
    """從劍柄 (x0,y0) 到劍尖 (x1,y1)。"""
    length = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / length, (y1 - y0) / length
    at = lambda t, side: (x0 + ux * length * t - uy * side, y0 + uy * length * t + ux * side)
    pen.poly([at(0.26, -width), at(0.86, -width * 1.1), at(1, 0), at(0.86, width * 1.1), at(0.26, width)], blade, bevel=width, outline=3, gloss=0.25)
    pen.line([at(0.02, 0), at(0.24, 0)], width * 0.9, LEATHER, bevel=4)
    pen.line([at(0.26, -width * 2.1), at(0.26, width * 2.1)], width * 0.85, GOLD, bevel=4)
    p = at(0.0, 0)
    pen.ell(p[0] - width * 0.75, p[1] - width * 0.75, p[0] + width * 0.75, p[1] + width * 0.75, GOLD, bevel=5)


def heart(pen, cx, cy, r, color=(204, 46, 38)):
    pts = []
    for i in range(80):
        t = 2 * math.pi * i / 80
        pts.append((cx + r * math.sin(t) ** 3, cy - r * (0.8125 * math.cos(t) - 0.3125 * math.cos(2 * t) - 0.125 * math.cos(3 * t) - 0.0625 * math.cos(4 * t))))
    pen.poly(pts, color, bevel=r * 0.42, gloss=0.25)


def star(pen, cx, cy, r, points, inner, color, turn=0.0, **kw):
    pts = []
    for i in range(points * 2):
        a = math.pi * i / points - math.pi / 2 + turn
        q = r if i % 2 == 0 else r * inner
        pts.append((cx + q * math.cos(a), cy + q * math.sin(a)))
    pen.poly(pts, color, **kw)


def arrow(pen, x0, y0, x1, y1, width, color):
    length = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / length, (y1 - y0) / length
    at = lambda t, side: (x0 + ux * t - uy * side, y0 + uy * t + ux * side)
    k = length - width * 1.6
    pen.poly([at(0, -width / 2), at(k, -width / 2), at(k, -width * 1.25), at(length, 0), at(k, width * 1.25), at(k, width / 2), at(0, width / 2)], color, bevel=5, gloss=0.15)


def plus(pen, cx, cy, r, w, color):
    pen.poly([(cx - w, cy - r), (cx + w, cy - r), (cx + w, cy - w), (cx + r, cy - w), (cx + r, cy + w), (cx + w, cy + w), (cx + w, cy + r), (cx - w, cy + r), (cx - w, cy + w), (cx - r, cy + w), (cx - r, cy - w), (cx - w, cy - w)], color, bevel=5, gloss=0.2)


def icon(name, back, draw):
    pen = Pen(192, 192)
    medallion(pen, back)
    draw(pen)
    save(pen.result(), "icon_" + name)


def leap(pen, y=150):
    pen.arc(96, 128, 52, 200, 330, 9, PARCH, bevel=4)


def icons():
    icon("hp", (112, 44, 36), lambda p: heart(p, 96, 96, 50))

    def slash_damage(p):
        star(p, 96, 142, 44, 9, 0.5, (240, 140, 44), bevel=6)
        sword(p, 96, 28, 96, 146, 14)
    icon("slash_damage", (74, 62, 92), slash_damage)

    # 跟對戰時跳斬鈕上面的紅點一樣：從兩顆變三顆，多的那顆是金色。
    def slash_charge(p):
        sword(p, 96, 26, 96, 124, 12)
        for x, c in ((56, (206, 60, 40)), (96, (206, 60, 40)), (136, GOLD)):
            p.ell(x - 17, 122, x + 17, 156, c, bevel=8, gloss=0.25)
    icon("slash_charge", (56, 82, 88), slash_charge)

    def slash_range(p):
        p.ell(38, 126, 66, 140, PARCH, bevel=3)
        p.arc(98, 126, 50, 190, 322, 11, GOLD, bevel=5)
        p.poly([(124, 84), (158, 94), (140, 128)], GOLD, bevel=6)
        p.ell(112, 124, 160, 146, (206, 60, 40), bevel=4)
    icon("slash_range", (60, 88, 104), slash_range)

    def slash_radius(p):
        p.ell(34, 66, 158, 142, (206, 60, 40), bevel=6)
        p.ell(50, 78, 142, 130, (120, 80, 44), bevel=4)
        p.ell(76, 92, 116, 116, GOLD, bevel=5)
        for a in (0, 90, 180, 270):
            c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
            arrow(p, 96 + c * 30, 104 + s * 18, 96 + c * 70, 104 + s * 46, 9, PARCH)
    icon("slash_radius", (88, 70, 46), slash_radius)

    def wait(p):
        p.poly([(62, 52), (130, 52), (102, 96), (130, 140), (62, 140), (90, 96)], (214, 226, 226), bevel=7, gloss=0.2)
        p.poly([(76, 128), (96, 108), (116, 128), (122, 136), (70, 136)], SAND, bevel=4, outline=0)
        p.poly([(76, 66), (116, 66), (98, 90), (94, 90)], SAND, bevel=4, outline=0)
        for y in (44, 148):
            p.box(52, y - 9, 140, y + 9, GOLD, 6, bevel=6)
    icon("slash_wait", (56, 82, 88), wait)

    def speed(p):
        p.poly([(76, 44), (112, 44), (112, 104), (152, 122), (156, 144), (70, 144), (72, 104)], LEATHER, bevel=9)
        p.box(64, 142, 160, 152, (70, 40, 24), 4, bevel=3)
        for y in (60, 80, 100):
            p.line([(76, y), (112, y + 2)], 6, GOLD, bevel=3, outline=1.5)
        for i, y in enumerate((74, 98, 122)):
            p.line([(32 + i * 4, y), (60, y)], 7, PARCH, bevel=3, outline=2)
    icon("speed", (84, 98, 52), speed)

    def heal(p):
        heart(p, 84, 104, 44)
        plus(p, 130, 66, 25, 9, (150, 206, 92))
    icon("heal", (72, 60, 44), heal)

    def shock(p):
        p.poly([(34, 118), (60, 104), (96, 112), (134, 102), (160, 120), (140, 146), (92, 152), (50, 144)], (128, 100, 70), bevel=6)
        p.line([(96, 108), (84, 124), (100, 132), (90, 150)], 5, INK, bevel=1, outline=0)
        p.line([(96, 108), (118, 122), (134, 124)], 4, INK, bevel=1, outline=0)
        star(p, 96, 104, 26, 8, 0.45, (246, 190, 70), bevel=5)
        for x, y, r in ((56, 62, 15), (98, 46, 18), (138, 66, 14)):
            star(p, x, y, r, 5, 0.45, GOLD, bevel=4)
    icon("shock", (94, 66, 118), shock)

    def double(p):
        for dx, dy, c in ((-24, 12, (196, 150, 82)), (20, -6, GOLD)):
            p.arc(88 + dx, 116 + dy, 34, 190, 318, 11, c, bevel=5)
            p.poly([(104 + dx, 86 + dy), (134 + dx, 98 + dy), (112 + dx, 122 + dy)], c, bevel=5)
        for x in (74, 120):
            p.ell(x - 18, 134, x + 18, 150, (206, 60, 40), bevel=3)
    icon("double", (54, 84, 124), double)

    def chain(p):
        for cx, cy in ((66, 122), (96, 96), (126, 70)):
            for a0, a1 in ((0, 360),):
                p.arc(cx, cy, 20, a0, a1, 10, STEEL if cx != 96 else GOLD, bevel=5, gloss=0.2)
        star(p, 144, 128, 20, 8, 0.45, (240, 140, 44), bevel=5)
    icon("chain", (124, 58, 44), chain)

    # 裝備格的圖（還沒拿到、或裝備圖還沒畫好時用）。
    icon("sword", (92, 74, 54), lambda p: sword(p, 58, 146, 140, 42, 13))

    def helmet(p):
        p.poly([(58, 40), (96, 22), (136, 40), (146, 66), (96, 48), (48, 66)], RED, bevel=8)
        p.poly([(52, 92), (62, 60), (96, 48), (130, 60), (140, 92), (136, 146), (110, 154), (108, 112), (84, 112), (82, 154), (56, 146)], BRONZE, bevel=9, gloss=0.2)
        p.box(58, 88, 134, 100, GOLD, 4, bevel=4)
    icon("helmet", (92, 74, 54), helmet)

    def armor(p):
        p.poly([(48, 52), (78, 44), (96, 60), (114, 44), (144, 52), (148, 86), (136, 146), (96, 156), (56, 146), (44, 86)], BRONZE, bevel=12, gloss=0.2)
        p.line([(96, 72), (96, 146)], 4, (110, 70, 30), bevel=2, outline=0)
        p.arc(76, 78, 22, 20, 160, 5, (120, 78, 34), bevel=2, outline=0)
        p.arc(116, 78, 22, 20, 160, 5, (120, 78, 34), bevel=2, outline=0)
        for y in (112, 130):
            p.line([(70, y), (122, y)], 4, (120, 78, 34), bevel=2, outline=0)
    icon("armor", (92, 74, 54), armor)


# 「打上去」試玩版：戰利品頭盔（沒有圓牌，跟裝備格的圖分得開）與三招的圖。單獨重畫：make_ui.py career
def career_icons():
    pen = Pen(192, 192)
    # 紅色馬鬃從頭頂往後彎。
    pen.poly([(40, 70), (48, 34), (84, 12), (128, 12), (164, 40), (176, 86), (168, 118), (150, 112), (152, 80), (134, 52), (100, 42), (70, 52), (60, 76)], RED, bevel=10)
    # 盔體、護頰、臉的開口、眉邊與帽簷。
    pen.poly([(44, 104), (50, 68), (74, 46), (104, 42), (134, 56), (150, 90), (152, 132), (166, 152), (144, 160), (120, 148), (112, 176), (84, 182), (62, 170), (52, 140)], STEEL, bevel=12, gloss=0.25)
    pen.poly([(48, 112), (98, 112), (98, 126), (82, 136), (80, 172), (64, 168), (54, 140)], (44, 30, 24), bevel=2, outline=2, mottle=0.02)
    pen.poly([(70, 112), (80, 112), (80, 142), (72, 146)], STEEL, bevel=4, outline=2)
    pen.box(36, 96, 150, 112, GOLD, 6, bevel=6, gloss=0.2)
    pen.ell(118, 122, 134, 138, GOLD, bevel=5)
    save(pen.result(), "helmet_loot")

    def whirl(p):
        for start in (200, 20):
            p.arc(96, 96, 54, start, start + 118, 12, PARCH, bevel=5)
            a = math.radians(start + 126)
            x, y = 96 + 54 * math.cos(a), 96 + 54 * math.sin(a)
            tx, ty = -math.sin(a), math.cos(a)
            nx, ny = math.cos(a), math.sin(a)
            p.poly([(x + tx * 20, y + ty * 20), (x + nx * 17, y + ny * 17), (x - nx * 17, y - ny * 17)], PARCH, bevel=5)
        sword(p, 64, 128, 132, 60, 12)
    icon("whirl", (150, 52, 34), whirl)

    def spear(p):
        for x, y in ((34, 98), (52, 134), (66, 152)):
            p.line([(x, y), (x + 26, y - 26)], 6, PARCH, bevel=3, outline=2)
        p.line([(48, 144), (124, 68)], 9, LEATHER, bevel=4)
        p.poly([(150, 42), (142, 84), (126, 80), (112, 66), (108, 50)], STEEL, bevel=8, gloss=0.25)
        p.line([(108, 70), (122, 84)], 9, GOLD, bevel=4)
    icon("spear", (52, 92, 112), spear)

    def shield(p):
        p.ell(42, 42, 150, 150, RED, bevel=12)
        p.arc(96, 96, 49, 0, 360, 9, GOLD, bevel=5, gloss=0.2)
        for a in (45, 135, 225, 315):
            c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
            p.line([(96 + c * 18, 96 + s * 18), (96 + c * 42, 96 + s * 42)], 8, GOLD, bevel=4, outline=2)
        p.ell(74, 74, 118, 118, GOLD, bevel=11, gloss=0.3)
    icon("shield", (74, 82, 50), shield)


def pips():
    for name, on in (("win_on", True), ("win_off", False)):
        pen = Pen(96, 96)
        pen.ell(6, 6, 90, 90, GOLD if on else (116, 88, 60), bevel=9, outline=4, gloss=0.2 if on else 0)
        pen.ell(18, 18, 78, 78, RED if on else (70, 48, 34), bevel=5, outline=2)
        if on:
            star(pen, 48, 49, 26, 5, 0.45, (250, 214, 120), bevel=5, outline=2)
        save(pen.result(), name)


# ---------- 四個場地的小圖 ----------

def sky(pen, top, bottom):
    m = pen.mask(lambda d, s: d.rounded_rectangle(s([(4, 4), (pen.w - 4, pen.h - 4)]), 16 * SS, fill=255))
    t = np.linspace(0, 1, pen.h * SS)[:, None, None]
    put(pen.img, rgb(top) * (1 - t) + rgb(bottom) * t, m)
    return m


def finish(pen, m, name):
    pen.img[..., 3] = np.minimum(pen.img[..., 3], m * 255)
    d = nd.distance_transform_edt(m > 0.5) / SS
    band(pen.img, d, 9, BRONZE)
    put(pen.img, INK, np.clip(1.5 - np.abs(d - 9.5), 0, 1))
    pen.img[..., 3] = np.minimum(pen.img[..., 3], m * 255)
    save(pen.result(), "venue_" + name)


def flag(pen, x, y, h=30, color=RED):
    pen.line([(x, y), (x, y - h)], 3, LEATHER, bevel=1.5, outline=1.5)
    pen.poly([(x, y - h), (x + 20, y - h + 6), (x, y - h + 13)], color, bevel=3, outline=1.5)


def arches(pen, x0, x1, top, bottom, n, color, dark=(66, 44, 34)):
    step = (x1 - x0) / n
    for i in range(n):
        cx = x0 + step * (i + 0.5)
        half = step * 0.29
        def draw(d, s, cx=cx, half=half):
            d.rectangle(s([(cx - half, top + half + 5), (cx + half, bottom)]), fill=255)
            d.ellipse(s([(cx - half, top + 5), (cx + half, top + 5 + half * 2)]), fill=255)
        pen.shape(draw, dark, bevel=2, outline=1.6)


def venues():
    w, h = 336, 208
    for i, name in enumerate(("pit", "wood", "stone", "rome")):
        pen = Pen(w, h)
        tops = [((126, 176, 196), (240, 220, 170)), ((116, 160, 190), (244, 212, 156)), ((104, 140, 184), (246, 200, 140)), ((96, 96, 160), (252, 182, 110))]
        m = sky(pen, *tops[i])
        pen.poly([(0, 118), (60, 96), (130, 112), (210, 90), (300, 108), (w, 98), (w, h), (0, h)], (132, 140, 84), bevel=4, outline=0)
        if i == 0:
            for x in range(40, 310, 30):
                pen.box(x - 6, 92 - abs(168 - x) * 0.02, x + 6, 136, LEATHER, 3, bevel=4, outline=2)
            pen.line([(36, 108), (304, 108)], 7, (160, 106, 58), bevel=3, outline=2)
            pen.ell(24, 112, 312, 220, SAND, bevel=8, outline=3)
            for x in range(26, 320, 34):
                y = 166 + math.sqrt(max(0, 1 - ((x - 168) / 150) ** 2)) * 26
                pen.box(x - 7, y - 26, x + 7, y + 14, LEATHER, 3, bevel=4, outline=2)
        elif i == 1:
            for x in range(34, 312, 17):
                up = 66 + abs(168 - x) * 0.1
                pen.poly([(x - 8, up + 10), (x, up), (x + 8, up + 10), (x + 8, 178), (x - 8, 178)], (150, 98, 54) if (x // 17) % 2 else (128, 80, 44), bevel=5, outline=2)
            pen.box(28, 100, 312, 112, (96, 60, 34), 3, bevel=3, outline=2)
            pen.box(136, 104, 200, 178, (62, 38, 26), 4, bevel=3, outline=3)
            pen.box(128, 94, 208, 108, GOLD, 3, bevel=4, outline=2)
            for x in (52, 284):
                flag(pen, x, 74)
            pen.poly([(0, 176), (w, 176), (w, h), (0, h)], SAND, bevel=4, outline=2)
        elif i == 2:
            pen.box(36, 84, 300, 180, STONE, 4, bevel=6, outline=3)
            pen.box(28, 74, 308, 92, (226, 208, 172), 3, bevel=5, outline=2)
            arches(pen, 44, 292, 96, 178, 7, STONE)
            for x in (60, 168, 276):
                flag(pen, x, 76, 34)
            pen.poly([(0, 178), (w, 178), (w, h), (0, h)], SAND, bevel=4, outline=2)
        else:
            tiers = [(24, 312, 134, 184), (34, 302, 88, 134), (46, 290, 44, 88)]
            for x0, x1, a, b in tiers:
                pen.box(x0, a, x1, b, (222, 196, 150), 3, bevel=5, outline=3)
                arches(pen, x0 + 6, x1 - 6, a + 4, b - 1, 9, STONE, (96, 48, 36))
                pen.box(x0 - 4, a - 4, x1 + 4, a + 5, (240, 220, 180), 2, bevel=3, outline=2)
            for x in (70, 119, 168, 217, 266):
                flag(pen, x, 42, 26, (196, 44, 32))
            for x in (104, 232):
                pen.poly([(x - 10, 92), (x + 10, 92), (x + 10, 134), (x, 124), (x - 10, 134)], RED, bevel=3, outline=2)
            pen.poly([(0, 182), (w, 182), (w, h), (0, h)], SAND, bevel=4, outline=2)
        finish(pen, m, name)


if __name__ == "__main__":
    if "career" in sys.argv[1:]:
        career_icons()
        sys.exit()
    panel_wood()
    panel_stone("panel_stone", PARCH)
    panel_stone("panel_stone_on", (250, 234, 192), True)
    button("button_red", (176, 44, 32), BRONZE, cloth=True)
    button("button_wood", (122, 80, 48), (150, 112, 66))
    banner()
    icons()
    pips()
    venues()
    banner_big()
    career_icons()
    print("畫好了：", len(list(OUT.glob("*.png"))), "張")
