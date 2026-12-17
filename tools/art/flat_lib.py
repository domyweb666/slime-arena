# 第三版畫風（向量平塗）共用工具：形狀遮罩、平塗、固定粗細描邊、三階明暗、文字。
# 全部先在 SS 倍大的畫布上畫，最後用面積平均縮小，邊緣才平順。不抖色、不漸層。
# 座標一律用「最終畫面像素」，放大倍數在這裡處理。
import math
import os

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

SS = 4          # 超取樣倍數
STROKE = 3      # 外描邊（最終像素）
STROKE_THIN = 2  # 內部細線、小東西的描邊


def rgb(h):
    h = h.lstrip("#")
    assert len(h) == 6, f"顏色要寫 6 碼 hex：{h}"
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)


class Mask:
    """一塊形狀：x0, y0 是左上角（放大後的像素），a 是 0/255 的陣列。"""
    __slots__ = ("x0", "y0", "a")

    def __init__(self, x0, y0, a):
        self.x0, self.y0, self.a = int(x0), int(y0), a

    @property
    def x1(self):
        return self.x0 + self.a.shape[1]

    @property
    def y1(self):
        return self.y0 + self.a.shape[0]

    @staticmethod
    def empty():
        return Mask(0, 0, np.zeros((1, 1), np.uint8))

    def crop_to(self, X0, Y0, X1, Y1):
        out = np.zeros((Y1 - Y0, X1 - X0), np.uint8)
        ix0, iy0 = max(X0, self.x0), max(Y0, self.y0)
        ix1, iy1 = min(X1, self.x1), min(Y1, self.y1)
        if ix0 < ix1 and iy0 < iy1:
            out[iy0 - Y0:iy1 - Y0, ix0 - X0:ix1 - X0] = self.a[iy0 - self.y0:iy1 - self.y0, ix0 - self.x0:ix1 - self.x0]
        return out

    def __or__(self, o):
        X0, Y0 = min(self.x0, o.x0), min(self.y0, o.y0)
        X1, Y1 = max(self.x1, o.x1), max(self.y1, o.y1)
        return Mask(X0, Y0, np.maximum(self.crop_to(X0, Y0, X1, Y1), o.crop_to(X0, Y0, X1, Y1)))

    def __and__(self, o):
        return Mask(self.x0, self.y0, np.minimum(self.a, o.crop_to(self.x0, self.y0, self.x1, self.y1)))

    def __sub__(self, o):
        other = o.crop_to(self.x0, self.y0, self.x1, self.y1)
        return Mask(self.x0, self.y0, np.where(other > 0, 0, self.a).astype(np.uint8))

    def shift(self, dx, dy):
        return Mask(self.x0 + round(dx * SS), self.y0 + round(dy * SS), self.a)

    def grow(self, r):
        r = max(1, round(r * SS))
        a = np.pad(self.a, r)
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
        return Mask(self.x0 - r, self.y0 - r, cv2.dilate(a, k))

    def shrink(self, r):
        r = max(1, round(r * SS))
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
        return Mask(self.x0, self.y0, cv2.erode(self.a, k, borderType=cv2.BORDER_CONSTANT, borderValue=0))

    def rounded(self, r):
        """把凸出的角磨圓（半徑 r）。"""
        return self.shrink(r).grow(r)


# ── 形狀 ─────────────────────────────────────────
def poly(pts):
    pts = np.array(pts, np.float64) * SS
    assert len(pts) >= 3, "多邊形至少三個點"
    x0, y0 = np.floor(pts.min(0)).astype(int) - 2
    x1, y1 = np.ceil(pts.max(0)).astype(int) + 2
    a = np.zeros((y1 - y0, x1 - x0), np.uint8)
    local = np.round((pts - [x0, y0]) * 4).astype(np.int32)
    cv2.fillPoly(a, [local], 255, lineType=cv2.LINE_8, shift=2)
    return Mask(x0, y0, a)


def ellipse_pts(cx, cy, rx, ry, angle=0.0, n=96):
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x, y = rx * math.cos(t), ry * math.sin(t)
        out.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return out


def ellipse(cx, cy, rx, ry, angle=0.0):
    return poly(ellipse_pts(cx, cy, rx, ry, angle))


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def rrect_pts(cx, cy, w, h, r, angle=0.0):
    r = min(r, w / 2, h / 2)
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    corners = [(w / 2 - r, -h / 2 + r, -90), (w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180)]
    out = []
    for ox, oy, a0 in corners:
        for i in range(13):
            t = math.radians(a0 + 90 * i / 12)
            x, y = ox + r * math.cos(t), oy + r * math.sin(t)
            out.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return out


def rrect(x, y, w, h, r, angle=0.0):
    """左上角 x, y 的圓角矩形（angle 繞中心轉）。"""
    return poly(rrect_pts(x + w / 2, y + h / 2, w, h, r, angle))


def rotate_pts(pts, cx, cy, angle):
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in pts]


def line(pts, width):
    """粗細固定、兩端圓頭的折線。"""
    p = np.array(pts, np.float64) * SS
    pad = int(width * SS) + 4
    x0, y0 = np.floor(p.min(0)).astype(int) - pad
    x1, y1 = np.ceil(p.max(0)).astype(int) + pad
    a = np.zeros((y1 - y0, x1 - x0), np.uint8)
    local = np.round((p - [x0, y0]) * 4).astype(np.int32)
    cv2.polylines(a, [local], False, 255, thickness=max(1, round(width * SS)), lineType=cv2.LINE_8, shift=2)
    return Mask(x0, y0, a)


def heart_pts(cx, cy, size, n=80):
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        out.append((cx + x * size / 32, cy + (y + 2) * size / 32))
    return out


# ── 文字 ─────────────────────────────────────────
FONT_DIR = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "Windows", "Fonts")
_fonts = {}


def font(weight, size):
    path = os.path.join(FONT_DIR, f"GenJyuuGothic-{weight}.ttf")
    if not os.path.exists(path):
        raise FileNotFoundError(f"找不到字型 {path}（樣板用源柔ゴシック，只是示意）")
    key = (path, size)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(path, round(size * SS))
    return _fonts[key]


def text(s, x, y, size, weight="Heavy", anchor="mm"):
    f = font(weight, size)
    l, t, r, b = ImageDraw.Draw(Image.new("L", (1, 1))).textbbox((0, 0), s, font=f, anchor=anchor)
    pad = 8
    im = Image.new("L", (r - l + 2 * pad, b - t + 2 * pad), 0)
    ImageDraw.Draw(im).text((-l + pad, -t + pad), s, font=f, fill=255, anchor=anchor)
    a = (np.array(im) > 127).astype(np.uint8) * 255
    return Mask(round(x * SS) + l - pad, round(y * SS) + t - pad, a)


def text_width(s, size, weight="Heavy"):
    l, t, r, b = ImageDraw.Draw(Image.new("L", (1, 1))).textbbox((0, 0), s, font=font(weight, size))
    return (r - l) / SS


# ── 畫布 ─────────────────────────────────────────
class Canvas:
    """bg 給 None 就是透明底（貼圖用）。縮小時先乘上透明度再平均，邊緣不會有黑邊。"""

    def __init__(self, w, h, bg=None):
        self.w, self.h = w, h
        self.a = np.zeros((h * SS, w * SS, 3), np.float32)
        self.alpha = np.zeros((h * SS, w * SS), np.float32)
        if bg is not None:
            self.a[:] = rgb(bg)
            self.alpha[:] = 1.0

    def paint(self, m, color, alpha=1.0):
        X0, Y0 = max(0, m.x0), max(0, m.y0)
        X1, Y1 = min(self.a.shape[1], m.x1), min(self.a.shape[0], m.y1)
        if X0 >= X1 or Y0 >= Y1:
            return
        sel = m.a[Y0 - m.y0:Y1 - m.y0, X0 - m.x0:X1 - m.x0] > 0
        reg = self.a[Y0:Y1, X0:X1]
        ra = self.alpha[Y0:Y1, X0:X1]
        c = rgb(color)
        if alpha >= 1:
            reg[sel] = c
            ra[sel] = 1.0
            return
        old_a = ra[sel][:, None]
        out_a = alpha + old_a * (1 - alpha)
        reg[sel] = (c * alpha + reg[sel] * old_a * (1 - alpha)) / np.maximum(out_a, 1e-6)
        ra[sel] = out_a[:, 0]

    def erase(self, m):
        """把形狀範圍挖成透明。"""
        X0, Y0 = max(0, m.x0), max(0, m.y0)
        X1, Y1 = min(self.a.shape[1], m.x1), min(self.a.shape[0], m.y1)
        if X0 >= X1 or Y0 >= Y1:
            return
        sel = m.a[Y0 - m.y0:Y1 - m.y0, X0 - m.x0:X1 - m.x0] > 0
        self.alpha[Y0:Y1, X0:X1][sel] = 0.0

    def rgba(self):
        """縮回原尺寸的 RGBA 圖（每 SSxSS 格取面積平均）。"""
        h, w = self.h, self.w
        pre = self.a * self.alpha[..., None]
        pre = pre.reshape(h, SS, w, SS, 3).mean((1, 3))
        al = self.alpha.reshape(h, SS, w, SS).mean((1, 3))
        col = pre / np.maximum(al[..., None], 1e-6)
        out = np.dstack([col, al[..., None] * 255.0])
        return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGBA")

    def image(self):
        """不透明的 RGB 圖（整張畫面、不透明貼圖用）。"""
        return self.rgba().convert("RGB")


# ── 上色的固定做法 ────────────────────────────────
def outlined(cv, sil, ink, width=STROKE):
    """先畫外描邊（形狀往外長 width）。"""
    cv.paint(sil.grow(width), ink)


def cel(cv, sil, base, dark, light, d_dark, d_light=None):
    """三階：本色鋪滿；右下一彎暗面；左上一彎亮面（光從左上來）。d 是彎月的厚度。"""
    cv.paint(sil, base)
    if d_dark:
        cv.paint(sil - sil.shift(-d_dark, -d_dark * 0.9), dark)
    if d_light:
        cv.paint(sil - sil.shift(d_light, d_light * 0.9), light)


def label(cv, s, x, y, size, fill, ink, width=STROKE_THIN, weight="Heavy", anchor="mm"):
    m = text(s, x, y, size, weight, anchor)
    cv.paint(m.grow(width), ink)
    cv.paint(m, fill)
    return m
