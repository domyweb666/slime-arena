# 像素素材共用工具：調色盤、畫布、形狀、立體感、描邊、輸出。
# 只准用 NES_PALETTE 裡的 54 色（多米 2026-12-17 給的紅白機色票圖），輸出前逐點檢查。
import math
import os
from PIL import Image

NES_PALETTE = """
747474 24188C 0000A8 44009C 8C0074 A80010 A40000 7C0800 402C00 004400 005000 003C14 183C5C 000000
BCBCBC 0070EC 2038EC 8000F0 BC00BC E40058 D82800 C84C0C 887000 009400 00A800 009038 008088
FCFCFC 3CBCFC 5C94FC CC88FC F478FC FC74B4 FC7460 FC9838 F0BC3C 80D010 4CDC48 58F898 00E8D8 787878
A8E4FC C4D4FC D4C8FC FCC4FC FCC4D8 FCBCB0 FCD8A8 FCE4A0 E0FCA0 A8F0BC B0FCCC 9CFCF0 C4C4C4
""".split()
NES = set(NES_PALETTE)
assert len(NES) == 54, len(NES)

K = "000000"
W = "FCFCFC"


def rgba(h):
    assert h in NES, f"{h} 不在色票裡"
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


class Canvas:
    def __init__(self, w, h, fill=None):
        self.w, self.h = w, h
        self.px = [[fill] * w for _ in range(h)]

    def inside(self, x, y):
        return 0 <= x < self.w and 0 <= y < self.h

    def get(self, x, y):
        return self.px[y][x] if self.inside(x, y) else None

    def set(self, x, y, c):
        if self.inside(x, y):
            assert c is None or c in NES, f"{c} 不在色票裡"
            self.px[y][x] = c

    def mask(self):
        return {(x, y) for y in range(self.h) for x in range(self.w) if self.px[y][x]}

    def paint(self, pts, c):
        for x, y in pts:
            self.set(x, y, c)

    def grid(self, text, colors, ox=0, oy=0):
        """字元圖：'.' 透明，其他字元查 colors。"""
        rows = text.split()
        width = len(rows[0])
        assert all(len(r) == width for r in rows), [(r, len(r)) for r in rows]
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                if ch != ".":
                    self.set(ox + x, oy + y, colors[ch])

    def blit(self, other, ox, oy):
        for y in range(other.h):
            for x in range(other.w):
                if other.px[y][x]:
                    self.set(ox + x, oy + y, other.px[y][x])

    def to_image(self, scale=1):
        im = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        for y in range(self.h):
            for x in range(self.w):
                c = self.px[y][x]
                if c:
                    im.putpixel((x, y), rgba(c))
        if scale != 1:
            im = im.resize((self.w * scale, self.h * scale), Image.NEAREST)
        return im


# ── 形狀（回傳點集合）────────────────────────────────
def ellipse(cx, cy, rx, ry):
    pts = set()
    if rx <= 0 or ry <= 0:
        return pts
    for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
        for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                pts.add((x, y))
    return pts


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def ring(cx, cy, r_out, r_in):
    return circle(cx, cy, r_out) - circle(cx, cy, r_in)


def polygon(points):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    pts = set()
    for y in range(int(min(ys)) - 1, int(max(ys)) + 2):
        for x in range(int(min(xs)) - 1, int(max(xs)) + 2):
            px, py = x + 0.5, y + 0.5
            inside = False
            j = len(points) - 1
            for i in range(len(points)):
                xi, yi = points[i]
                xj, yj = points[j]
                if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
                    inside = not inside
                j = i
            if inside:
                pts.add((x, y))
    return pts


def line(x0, y0, x1, y1, width=1):
    pts = set()
    steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    for i in range(steps + 1):
        t = i / steps
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        if width <= 1:
            pts.add((int(math.floor(x)), int(math.floor(y))))
        else:
            pts |= circle(x, y, width / 2)
    return pts


def rect(x, y, w, h):
    return {(i, j) for j in range(y, y + h) for i in range(x, x + w)}


def outline_of(pts, diagonal=False):
    nb = [(1, 0), (-1, 0), (0, 1), (0, -1)]
    if diagonal:
        nb += [(1, 1), (1, -1), (-1, 1), (-1, -1)]
    out = set()
    for x, y in pts:
        for dx, dy in nb:
            q = (x + dx, y + dy)
            if q not in pts:
                out.add(q)
    return out


# ── 上色 ────────────────────────────────────────
def bevel(cv, pts, base, light, dark, light_w=1, dark_w=1):
    """光從左上：靠左上邊緣的一圈亮、靠右下邊緣的一圈暗，其他是本色。"""
    for x, y in pts:
        c = base
        if any((x + k, y + k) not in pts for k in range(1, dark_w + 1)) or (x + 1, y) not in pts and (x, y + 1) not in pts:
            c = dark
        if any((x - k, y - k) not in pts for k in range(1, light_w + 1)):
            c = light
        cv.set(x, y, c)


def outline(cv, color=K, diagonal=False):
    pts = cv.mask()
    for x, y in outline_of(pts, diagonal):
        cv.set(x, y, color)


def shadowed_symbol(cv, text, ox, oy, color=W, shadow=K, outline_color=None):
    """'#' 畫成 color；右下各偏一格的影子用 shadow；可選整圈描邊。"""
    rows = text.split()
    width = len(rows[0])
    assert all(len(r) == width for r in rows), [(r, len(r)) for r in rows]
    pts = {(ox + x, oy + y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch == "#"}
    if outline_color:
        for p in outline_of(pts, diagonal=True):
            cv.set(*p, outline_color)
    if shadow:
        for x, y in pts:
            if (x + 1, y + 1) not in pts:
                cv.set(x + 1, y + 1, shadow)
    cv.paint(pts, color)
    return pts


# ── 輸出 ────────────────────────────────────────
def save(cv, path, scale, opaque=False):
    for y in range(cv.h):
        for x in range(cv.w):
            c = cv.px[y][x]
            assert c is None or c in NES, f"{path}: {c} 不在色票裡"
            if opaque:
                assert c is not None, f"{path}: ({x},{y}) 透明，但這張不能透明"
    im = cv.to_image(scale)
    if opaque:
        im = im.convert("RGB")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)
    return im
