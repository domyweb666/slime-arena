# 第三版畫風（向量平塗）的打擊特效：火花、爆擊、死亡煙、塵土、震波圈、復活光柱、撿東西的星星，
# 加上戰鬥表現力新增的兩種：命中落地的尖刺爆開（slam-burst，貼地）、擊殺的放射線（kill-burst，面向鏡頭）。
# 格數、每格大小、排法、每格停留時間、pivot、manifest 格式都跟卡通版（assets/vfx/）與 HD-2D 版一樣，
# 遊戲讀 manifest 的方式不用改，只是換一個資料夾。
# 畫法照 docs/畫風規格-第三版.md：平塗色塊、三階明暗（光從左上）、INK 描邊、圓角幾何；不抖色、不漸層、不加雜訊。
# 顏色只用 tools/art/flat_palette.py。淡出用「整格一起降透明度」，同一格裡沒有漸層。
#
# 描邊粗細：特效在畫面上很小，描邊要在畫面上約 3 像素。3D 畫面中間約 48 螢幕像素 = 1 公尺，
# 用 impact_feedback.gd 給的寬度換算每種特效「一個貼圖像素 = 幾個螢幕像素」，再反推描邊（見 STROKES）。
# 震波圈平貼地面、遊戲裡縱向拉長 3.4 倍、鏡頭俯角 55 度：先在「跟螢幕一樣比例」的高畫布上畫，
# 描邊才會到處一樣粗，最後再縱向壓回 52 像素高。
#
# 輸出：assets/flat/vfx/<特效名>/sprite-sheet.png＋manifest.json（manifest 從卡通版複製，每格範圍與雜湊重算）
#       素材原圖/平塗素材_特效.png（預覽：每種一列、每格放大、底是陶土地板色）
# 用法：python tools/art/draw_flat_vfx.py
import copy
import hashlib
import json
import math
import os
import random
import sys

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
import flat_palette as P  # noqa: E402
from flat_lib import SS, Canvas, Mask, cel, label, poly, rrect  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "vfx")
OUT = os.path.join(ROOT, "assets", "flat", "vfx")
PREVIEW = os.path.join(ROOT, "素材原圖", "平塗素材_特效.png")

# 一個貼圖像素在畫面上約幾個螢幕像素（48 螢幕像素/公尺 × 遊戲給的寬度 ÷ 格寬），描邊 = 3 ÷ 這個數。
#   hit-spark   2.6 m / 64  → 1.95   crit-hit 3.8 m / 96 → 1.90   death-poof 3.2 m / 48 → 3.20
#   dust-puff   3.4 m / 72  → 2.27（起跳 2.2 m 時 1.47）          respawn  2.3 m / 64 → 1.73
#   star-burst  1.6 m / 40  → 1.92   shockwave 落地 2.3×2.7 m / 120 → 2.48（震盪 4.5×2.6 m 時 4.68）
STROKES = {
    "hit-spark": 1.5,
    "crit-hit": 1.6,
    "death-poof": 0.95,
    "dust-puff": 1.3,
    "shockwave-ring": 1.2,
    "respawn-shimmer": 1.6,
    "star-burst-pickup": 1.5,
    # 戰鬥表現力新增（2026-12-17）：
    #   slam-burst  命中落地 2.3 m × 2.9 / 120 → 2.67   kill-burst 6.0 m / 128 → 2.25（旁觀 0.6 倍時 1.35）
    "slam-burst": 1.15,
    "kill-burst": 1.35,
}
# 震波圈：貼圖縱向 1 像素在畫面上是橫向的幾倍（遊戲拉長 3.4 倍 × 俯角 55 度的 sin）。
RING_STRETCH = 3.4
PITCH = math.radians(55)
RING_K = RING_STRETCH * math.sin(PITCH)
# 淡出時整格透明度最低到這裡：遊戲現在用 alpha 剪裁（門檻 0.5），低於 0.5 會整格不見，
# 留在 0.55 以上的話，就算程式沒改成半透明混合，最後幾格也還看得到（只是不會變淡）。
MIN_FADE = 0.55


# ── 小工具 ──────────────────────────────────────
def ease_out(u, p=2.0):
    u = min(max(u, 0.0), 1.0)
    return 1 - (1 - u) ** p


def fade_after(u, start, floor=MIN_FADE):
    """u 過了 start 才開始淡，到 1 時剩 floor。"""
    if u <= start:
        return 1.0
    return max(floor, 1 - (1 - floor) * (u - start) / (1 - start))


def fade(cv, a):
    """整格一起降透明度（同一格裡沒有漸層）。"""
    if not 0 < a <= 1:
        raise ValueError(f"透明度要在 0～1 之間：{a}")
    cv.alpha *= a


def union(masks):
    masks = [m for m in masks if m is not None]
    if not masks:
        raise ValueError("union 至少要一個形狀")
    out = masks[0]
    for m in masks[1:]:
        out = out | m
    return out


def ell(cx, cy, rx, ry, angle=0.0, n=None):
    """flat_lib.ellipse 固定 96 點；小橢圓夠用，大圈多給點數比較圓。"""
    if n is None:
        n = max(48, int(max(rx, ry) * 4))
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x, y = rx * math.cos(t), ry * math.sin(t)
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return poly(pts)


def star_mask(cx, cy, radii, rot_deg, round_r):
    """尖星：radii 依序是尖、凹、尖、凹……的半徑，從 rot_deg 開始繞一圈；尖端磨圓 round_r。"""
    n = len(radii)
    pts = []
    for k, r in enumerate(radii):
        t = math.radians(rot_deg) + 2 * math.pi * k / n
        pts.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    m = poly(pts)
    return m.rounded(round_r) if round_r > 0 else m


def spark_star(cx, cy, main, minor, valley, rot_deg, round_r=0.7):
    """四長芒＋四短芒的火花星。磨圓會吃掉尖端一點，所以尖的半徑先多給一點補回來。"""
    pad = round_r * 1.6
    return star_mask(cx, cy, [main + pad, valley, minor + pad * 0.8, valley] * 4, rot_deg, round_r)


def four_point(cx, cy, r, valley_ratio=0.32, rot_deg=-90, round_r=0.5):
    """小閃光：圓角四芒星。"""
    v = max(r * valley_ratio, 0.8)
    return star_mask(cx, cy, [r + round_r * 1.4, v] * 4, rot_deg, round_r)


def five_point(cx, cy, r, rot_deg=-90, round_r=None):
    """圓角五角星。"""
    if round_r is None:
        round_r = max(0.45, r * 0.13)
    return star_mask(cx, cy, [r + round_r * 1.2, r * 0.48] * 5, rot_deg, round_r)


def lens(cx, cy, half_len, half_w, angle_deg):
    """兩頭尖、中間胖的斬痕（尖端磨圓）。"""
    pts = []
    n = 40
    for i in range(n + 1):
        s = -1 + 2 * i / n
        pts.append((s * half_len, half_w * (1 - s * s)))
    for i in range(n, -1, -1):
        s = -1 + 2 * i / n
        pts.append((s * half_len, -half_w * (1 - s * s) * 0.55))
    ca, sa = math.cos(math.radians(angle_deg)), math.sin(math.radians(angle_deg))
    pts = [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts]
    return poly(pts).rounded(0.6)


def ring_mask(cx, cy, rx, ry, thick_x, thick_y):
    outer = ell(cx, cy, rx, ry)
    if rx - thick_x <= 0.3 or ry - thick_y <= 0.3:
        return outer
    return outer - ell(cx, cy, rx - thick_x, ry - thick_y)


def solid(cv, sil, tones, stroke, d_dark=None, d_light=None):
    """站得住的一塊：INK 外描邊＋三階平塗。tones 是 (本色, 暗面, 亮面)。"""
    cv.paint(sil.grow(stroke), P.INK)
    cel(cv, sil, tones[0], tones[1], tones[2], d_dark, d_light)


def flat(cv, sil, color, stroke):
    """只有一個顏色的小東西（碎屑、小閃光）＋INK 描邊。"""
    cv.paint(sil.grow(stroke), P.INK)
    cv.paint(sil, color)


class Particle:
    def __init__(self, angle_deg, speed, size=1.0):
        self.dx = math.cos(math.radians(angle_deg))
        self.dy = math.sin(math.radians(angle_deg))
        self.speed = speed
        self.size = size


def chip(cx, cy, s, angle=45.0):
    """圓角菱形碎屑。"""
    return rrect(cx - s, cy - s, 2 * s, 2 * s, s * 0.35, angle)


# ── 七種特效（每個函式回傳一格一格的 Canvas，原尺寸）────────────
def hit_spark(n):
    """命中：圓角尖星（外琥珀、裡奶油白）一下撐到最大再縮回去，幾顆琥珀碎屑往外飛。"""
    w = h = 64
    cx, cy = 32.0, 32.0
    rot = -18
    sw = STROKES["hit-spark"]
    rnd = random.Random(7)
    # 碎屑：角度、飛多遠、大小
    debris = [Particle(a + rnd.uniform(-10, 10), rnd.uniform(17, 23), rnd.uniform(2.3, 2.8))
              for a in (-60, 15, 80, 145, 205, 265)]
    # 每格：主芒、短芒、凹處
    stars = [(10, 5, 4), (26, 14, 8.5), (24, 12.5, 8), (19, 9.5, 6.5), (13, 6.5, 4.8), (8, 4.2, 3.2), (4.5, 2.6, 2)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        # 碎屑先畫，星蓋在上面：剛爆開時碎屑藏在星後面，飛出去才看得到
        if i >= 1:
            k = i - 1
            for p in debris:
                dist = 9 + p.speed * ease_out(k / 6, 1.8)
                x = cx + p.dx * dist
                y = cy + p.dy * dist + 0.15 * k * k
                s = p.size * (1 - 0.1 * k)
                if s < 1.0:
                    continue
                flat(cv, chip(x, y, s), P.AMBER[0], sw)
        if i < len(stars):
            main, minor, valley = stars[i]
            outer = spark_star(cx, cy, main, minor, valley, rot)
            if i == 0:
                flat(cv, outer, P.CREAM, sw)
            else:
                solid(cv, outer, P.AMBER, sw, d_dark=1.4, d_light=None)
                # 奶油白的芯撐大一點（戰鬥表現力：火花更亮；原本 0.52／0.5／0.55）
                inner = spark_star(cx - 0.6, cy - 0.6, main * 0.64, minor * 0.62, valley * 0.66, rot, 0.5)
                cv.paint(inner, P.CREAM)
        fade(cv, (1, 1, 1, 1, 1, 0.9, 0.75, MIN_FADE)[i] if i < 8 else MIN_FADE)
        frames.append(cv)
    return frames


def crit_hit(n):
    """擊殺一擊：三層大尖星（緋紅、琥珀、奶油白）＋一道斜斬＋往外擴的緋紅圈，緋紅碎塊飛散。"""
    w, h = 96, 80
    cx, cy = 48.0, 40.0
    rot = -22
    sw = STROKES["crit-hit"]
    rnd = random.Random(11)
    debris = [Particle(a + rnd.uniform(-12, 12), rnd.uniform(24, 31), rnd.uniform(2.6, 3.3))
              for a in range(0, 360, 36)]
    stars = [(13, 7, 5), (37, 19, 11), (35, 17.5, 10.5), (28, 13.5, 8.5), (20, 9.5, 6.3), (13, 6.5, 4.5), (7, 4, 2.8)]
    # 圈（從第 2 格開始）：半徑、粗細
    rings = {2: (15, 6.5), 3: (21, 5.6), 4: (26, 4.8), 5: (30, 4.0), 6: (33.5, 3.4), 7: (36, 2.9), 8: (38, 2.5),
             9: (39.5, 2.1), 10: (40.5, 1.8)}
    # 斜斬（第 1～3 格）：半長、半寬
    slashes = {1: (45, 6.5), 2: (40, 5.0), 3: (30, 3.2)}
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        # 由後往前：圈、碎塊、星、斬痕
        if i in rings:
            r, th = rings[i]
            # 面向鏡頭的圈，縱向壓 0.82，看起來像貼在地上斜看
            sil = ring_mask(cx, cy, r, r * 0.82, th, th * 0.82)
            solid(cv, sil, P.CRIMSON, sw, d_dark=1.2, d_light=1.0)
        if i >= 1:
            k = i - 1
            for p in debris:
                # 碎塊一開始比圈快、飛到圈外，之後邊落邊縮掉，不要跟圈黏在一起
                dist = 12 + p.speed * ease_out(k / 7, 3)
                x = cx + p.dx * dist
                y = cy + p.dy * dist * 0.8 + 0.12 * k * k
                s = p.size * (1 - 0.1 * k)
                if s < 1.0:
                    continue
                tone = P.AMBER[0] if k <= 2 else P.CRIMSON[0]
                flat(cv, chip(x, y, s, 45 + 25 * k), tone, sw)
        if i < len(stars):
            main, minor, valley = stars[i]
            outer = spark_star(cx, cy, main, minor, valley, rot)
            if i == 0:
                flat(cv, outer, P.CREAM, sw)
            else:
                solid(cv, outer, P.CRIMSON, sw, d_dark=1.6, d_light=None)
                mid = spark_star(cx - 0.6, cy - 0.6, main * 0.68, minor * 0.66, valley * 0.7, rot, 0.6)
                cel(cv, mid, P.AMBER[0], P.AMBER[1], P.AMBER[2], None, 1.2)
                core = spark_star(cx - 1.0, cy - 1.0, main * 0.38, minor * 0.38, valley * 0.42, rot, 0.5)
                cv.paint(core, P.CREAM)
        if i in slashes:
            hl, hw = slashes[i]
            flat(cv, lens(cx, cy, hl, hw, -28), P.CREAM, sw)
        fade(cv, fade_after(i / (n - 1), 0.65))
        frames.append(cv)
    return frames


def cloud(cv, items, tones, stroke, d_dark, highlight=True):
    """幾顆圓疊成的雲：整朵一圈描邊；後面的圓先畫、前面的蓋上去，每顆右下一彎暗面；最上面兩顆點一塊亮面。
    items：(cx, cy, r)，越下面的越前面。回傳整朵的形狀。"""
    items = [it for it in items if it[2] > 0.4]
    if not items:
        return None
    balls = [(by, ell(bx, by, r, r)) for bx, by, r in items]
    sil = union([m for _, m in balls])
    cv.paint(sil.grow(stroke), P.INK)
    for _, m in sorted(balls, key=lambda t: t[0]):
        cel(cv, m, tones[0], tones[1], tones[2], d_dark, None)
    if highlight:
        for bx, by, r in sorted(items, key=lambda t: t[1])[:2]:
            if r >= 2.5:
                cv.paint(ell(bx - r * 0.38, by - r * 0.42, r * 0.32, r * 0.22, -35), tones[2])
    return sil


def death_poof(n):
    """死亡：奶油白一閃，接著一團米石色的雲往外漲、往上飄、縮小淡掉，旁邊幾顆小閃光。"""
    w = h = 48
    cx, cy = 24.0, 26.0
    sw = STROKES["death-poof"]
    puffs = sorted([(0, -3, 10), (-12, 0, 7.5), (12, 0, 7.5), (-6, -11, 7), (7, -10, 6.5),
                    (-17, -6, 5), (17, -5, 5), (-5, 7, 6), (6, 7, 6)], key=lambda p: p[1])
    sparks = [(-18, -16, 3), (17, -18, 4), (-21, 4, 5), (20, 6, 6), (0, -22, 6), (-10, 14, 8), (12, 15, 7)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        u = max(0.0, (i - 1) / (n - 2))
        if i >= 1:
            g = ease_out(min(1.0, u * 1.6), 2.5)
            shrink = 1 - 0.55 * max(0.0, (u - 0.45) / 0.55)
            rise = -4 * u
            spread = (0.3 + 0.7 * g) * (0.4 + 0.6 * shrink)  # 縮小時位置也往中間收，才不會散成一顆顆泡泡
            items = [(cx + fx * spread, cy + fy * spread + rise, fr * (0.4 + 0.6 * g) * shrink)
                     for fx, fy, fr in puffs]
            cloud(cv, items, P.WALL, sw, d_dark=1.6)
        if i == 0:
            flat(cv, four_point(cx, cy, 9, 0.3, -45), P.CREAM, sw)
        elif i == 1:
            flat(cv, four_point(cx, cy, 15, 0.26, -45), P.CREAM, sw)
        for sx, sy, start in sparks:
            k = i - start
            if 0 <= k <= 3:
                r = (2.2, 3.4, 2.6, 1.6)[k]
                flat(cv, four_point(cx + sx, cy + sy - k, r, 0.34), P.CREAM, sw)
        fade(cv, fade_after(u, 0.5) if i >= 1 else 1.0)
        frames.append(cv)
    return frames


def dust_puff(n):
    """塵土：貼地冒出幾顆平底的米石色小雲往兩邊散開，順便彈出兩三顆小石子。"""
    w, h = 72, 40
    cx, ground = 36.0, 33.0
    sw = STROKES["dust-puff"]
    puffs = [(-26, -2, 7), (26, -2, 7), (-14, -4, 9.2), (14, -4, 9.2), (0, -6, 10.4)]
    pebbles = [Particle(-158, 3.6), Particle(-24, 4.0), Particle(-140, 2.8), Particle(-48, 2.6)]
    below = rrect(-10, ground, w + 20, 20, 0)
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        u = i / (n - 1)
        g = ease_out(u * 1.3, 3)
        shrink = 1 - 0.55 * u ** 1.4
        items = []
        for fx, fy, fr in puffs:
            r = fr * (0.3 + 0.7 * min(1.0, g * 1.3)) * shrink
            items.append((cx + fx * (0.3 + 0.7 * g) * (0.35 + 0.65 * shrink), ground + fy - 4 * u, r))  # 縮小時往中間收
        # 小石子先畫、雲蓋在上面：從雲後面彈出來
        if 1 <= i <= 7:
            k = i - 1
            for p in pebbles:
                x = cx + p.dx * p.speed * k * 2.0
                y = ground - 5 + p.dy * p.speed * k * 2.0 + 1.1 * k * k
                if y < ground - 1.5:
                    flat(cv, ell(x, y, 1.7, 1.5), P.WALL[1], sw)
        items = [it for it in items if it[2] > 0.8]
        if items:
            balls = [(by, ell(bx, by, r, r) - below) for bx, by, r in items]
            sil = union([m for _, m in balls])
            cv.paint(sil.grow(sw), P.INK)
            for _, m in sorted(balls, key=lambda t: t[0]):
                cel(cv, m, P.WALL[0], P.WALL[1], P.WALL[2], 1.5, None)
            for bx, by, r in sorted(items, key=lambda t: t[1])[:1]:
                if r >= 3:
                    cv.paint(ell(bx - r * 0.36, by - r * 0.4, r * 0.32, r * 0.22, -35), P.WALL[2])
        fade(cv, fade_after(u, 0.55))
        frames.append(cv)
    return frames


def squash(cv, out_h):
    """把高畫布（跟螢幕一樣比例）縱向壓回貼圖高度：先乘透明度再面積平均，邊緣不會發黑。"""
    pre = cv.a * cv.alpha[..., None]
    w = cv.w
    pre_s = cv2.resize(pre, (w, out_h), interpolation=cv2.INTER_AREA)
    al_s = cv2.resize(cv.alpha, (w, out_h), interpolation=cv2.INTER_AREA)
    col = pre_s / np.maximum(al_s[..., None], 1e-6)
    out = np.dstack([col, al_s[..., None] * 255.0])
    return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGBA")


class Squashed:
    """包一層：讓 build() 可以把壓扁過的圖跟一般 Canvas 一樣處理。"""

    def __init__(self, image):
        self.w, self.h = image.size
        self._image = image

    def rgba(self):
        return self._image


def shockwave_ring(n):
    """落地震波：平貼地面往外擴的一圈粗琥珀環，越擴越細、最後淡掉，幾顆小石子沿圈彈開。
    在跟螢幕一樣比例的高畫布上畫（地上的正圓在螢幕上是縱向 0.82 的橢圓），再縱向壓回 52 像素。"""
    w, h = 120, 52
    tall_h = round(h * RING_K)
    k = tall_h / h
    cx, cy = 60.0, 30.0 * k
    flat_y = math.sin(PITCH)  # 地上的圓在螢幕上縱向剩這麼多
    sw = STROKES["shockwave-ring"]
    chips = [Particle(a, 1.0) for a in range(15, 360, 45)]
    frames = []
    for i in range(n):
        cv = Canvas(w, tall_h)
        u = i / (n - 1)
        radius = 7 + 50 * ease_out(u, 2.4)
        thick = 7.5 * (1 - 0.68 * u) + 1.4
        if i == 0:
            disc = ell(cx, cy, 9, 9 * flat_y)
            solid(cv, disc, P.AMBER, sw, d_dark=1.2, d_light=None)
            cv.paint(ell(cx - 1, cy - 1, 5, 5 * flat_y), P.CREAM)
        else:
            sil = ring_mask(cx, cy, radius, radius * flat_y, thick, thick * flat_y)
            solid(cv, sil, P.AMBER, sw, d_dark=1.0, d_light=0.9)
        if 1 <= i <= 9:
            kk = i - 1
            hop = 5 * math.sin(math.pi * min(1.0, kk / 5))
            for p in chips:
                d = radius + 3.5
                x = cx + p.dx * d
                y = cy + p.dy * d * flat_y - hop
                s = 1.9 if kk < 6 else 1.4
                flat(cv, ell(x, y, s * 1.15, s), P.WALL[0] if kk < 4 else P.WALL[1], sw)
        fade(cv, fade_after(u, 0.55))
        frames.append(Squashed(squash(cv, h)))
    return frames


def respawn_shimmer(n):
    """復活：地上先亮一圈亮青綠，接著一根圓角光柱從地面往上衝再收細，一路有奶油白小閃光往上飄。"""
    w, h = 64, 64
    cx, ground = 32.0, 54.0
    sw = STROKES["respawn-shimmer"]
    rnd = random.Random(23)
    motes = [(rnd.uniform(-16, 16), rnd.randint(0, 10), rnd.uniform(2.0, 3.6)) for _ in range(11)]
    # 光柱（第 3～11 格）：高度、寬度
    beam = {3: (16, 7), 4: (34, 11), 5: (50, 15), 6: (52, 15), 7: (52, 12),
            8: (51, 9.5), 9: (49, 7.5), 10: (46, 6), 11: (42, 4.6)}
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        u = i / (n - 1)
        rx = 4 + 14 * ease_out(i / 4, 2) if i < 4 else 18 + 0.3 * (i - 4)
        ring = ring_mask(cx, ground, rx, rx / 3.2, 3.6, 1.5)
        solid(cv, ring, P.LEAF_BRIGHT, sw, d_dark=None, d_light=None)
        if i in beam:
            bh, bw = beam[i]
            pill = rrect(cx - bw / 2, ground - bh, bw, bh, bw / 2)
            solid(cv, pill, P.LEAF_BRIGHT, sw, d_dark=max(1.0, bw * 0.16), d_light=max(0.9, bw * 0.2))
            cw = bw * 0.36
            if cw >= 1.2:
                core_h = bh - bw * 0.9
                if core_h > cw:
                    cv.paint(rrect(cx - cw / 2 - bw * 0.06, ground - bh + bw * 0.45, cw, core_h, cw / 2), P.CREAM)
        for k, (mx, start, speed) in enumerate(motes):
            age = i - start
            if 0 <= age <= 4:
                y = ground - 6 - age * speed * 2.2
                r = (1.8, 3.2, 4.0, 3.0, 1.8)[age] if k % 2 == 0 else (1.6, 2.6, 2.6, 1.6, 0)[age]
                if r > 0:
                    flat(cv, four_point(cx + mx, y, r, 0.34), P.CREAM, sw)
        fade(cv, fade_after(u, 0.7))
        frames.append(cv)
    return frames


def star_burst_pickup(n):
    """撿到：先一顆奶油白閃光長大，啪一聲（琥珀尖星＋一圈），五顆圓角琥珀五角星往外噴，邊飛邊縮、最後一閃一閃。"""
    w = h = 40
    cx, cy = 20.0, 23.0
    sw = STROKES["star-burst-pickup"]
    stars = [Particle(270 + k * 72, 1.0) for k in range(5)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        if i == 0:
            flat(cv, four_point(cx, cy, 4.5, 0.34), P.CREAM, sw)
        elif i == 1:
            flat(cv, four_point(cx, cy - 1, 7.5, 0.3), P.CREAM, sw)
        elif i == 2:
            sil = spark_star(cx, cy - 1, 11, 6, 3.2, 0)
            solid(cv, sil, P.AMBER, sw, d_dark=1.1)
            cv.paint(spark_star(cx - 0.4, cy - 1.4, 5.5, 3, 1.8, 0, 0.4), P.CREAM)
        elif i == 3:
            solid(cv, ring_mask(cx, cy - 1, 16, 16, 2.2, 2.2), P.AMBER, sw, d_dark=0.8)
            sil = spark_star(cx, cy - 1, 12.5, 7, 3.6, 0)
            solid(cv, sil, P.AMBER, sw, d_dark=1.2)
            cv.paint(spark_star(cx - 0.5, cy - 1.5, 6.3, 3.6, 2.1, 0, 0.4), P.CREAM)
        if i >= 4:
            k = i - 4
            dist = 10 + 5 * ease_out(k / 8, 1.8)
            for j, p in enumerate(stars):
                x = cx + p.dx * dist
                y = cy - 1 + p.dy * dist + 0.02 * k * k
                if k <= 2:
                    r = 4.8
                elif k <= 5:
                    r = 4.2
                else:
                    if (k + j) % 2:
                        continue
                    r = 3.2
                sil = five_point(x, y, r)
                solid(cv, sil, P.AMBER, sw, d_dark=0.9)
                cv.paint(ell(x - r * 0.25, y - r * 0.2, r * 0.22, r * 0.18), P.CREAM)
        frames.append(cv)
    return frames


# ── 戰鬥表現力新增的兩種（沒有卡通版來源，manifest 自己寫；卡通畫風在遊戲裡改用現有素材頂替）──
def spike(cx, cy, angle_deg, r_in, r_out, half_deg, flat_y=1.0, round_r=0.8):
    """從圓心往外的一根尖刺（貼地時縱向乘 flat_y）：底在 r_in、尖在 r_out，底的半角 half_deg。"""
    a = math.radians(angle_deg)
    h = math.radians(half_deg)
    pts = [
        (cx + math.cos(a) * r_out, cy + math.sin(a) * r_out * flat_y),
        (cx + math.cos(a + h) * r_in, cy + math.sin(a + h) * r_in * flat_y),
        (cx + math.cos(a) * r_in * 0.82, cy + math.sin(a) * r_in * 0.82 * flat_y),
        (cx + math.cos(a - h) * r_in, cy + math.sin(a - h) * r_in * flat_y),
    ]
    m = poly(pts)
    return m.rounded(round_r) if round_r > 0 else m


def slam_burst(n):
    """命中落地：地上一下炸開八根琥珀尖刺（中間奶油白的芯），往外衝出去再縮短淡掉；第 0 格是一大片奶油白閃光。
    跟震波圈一樣在跟螢幕同比例的高畫布上畫，再縱向壓回去。落空不播這個（落空只有震波圈），所以看得出有沒有打中。"""
    w, h = 120, 52
    tall_h = round(h * RING_K)
    cx, cy = 60.0, 30.0 * (tall_h / h)
    flat_y = math.sin(PITCH)
    sw = STROKES["slam-burst"]
    angles = [a + (9 if k % 2 else -4) for k, a in enumerate(range(0, 360, 45))]
    longs = [1.0, 0.72, 0.95, 0.7, 1.0, 0.75, 0.92, 0.7]
    frames = []
    for i in range(n):
        cv = Canvas(w, tall_h)
        u = i / (n - 1)
        if i == 0:
            disc = ell(cx, cy, 20, 20 * flat_y)
            flat(cv, disc, P.CREAM, sw)
        else:
            reach = 18 + 40 * ease_out(min(1.0, u * 1.5), 2.2)
            base = 5 + 12 * ease_out(u, 1.6)
            thin = 1 - 0.55 * u
            for a, ln in zip(angles, longs):
                r_out = base + (reach - base) * ln
                sil = spike(cx, cy, a, base, r_out, 20 * thin + 6, flat_y)
                solid(cv, sil, P.AMBER, sw, d_dark=1.0, d_light=None)
                if u < 0.7:
                    core = spike(cx, cy, a, base + 1.5, base + (r_out - base) * 0.62, (20 * thin + 6) * 0.42, flat_y, 0.4)
                    cv.paint(core & sil, P.CREAM)
            if i <= 2:
                cv.paint(ell(cx, cy, 9 - 2.5 * i, (9 - 2.5 * i) * flat_y), P.CREAM)
        fade(cv, fade_after(u, 0.5))
        frames.append(Squashed(squash(cv, h)))
    return frames


def kill_burst(n):
    """擊殺：面向鏡頭的放射線一圈（紅、奶油白交錯的細長斬痕）從中間往外衝，加一圈紅環往外擴；第 0 格是一大顆奶油白閃光。
    疊在原本的爆擊星後面，讓擊殺比命中大一個等級。"""
    w = h = 128
    cx, cy = 64.0, 64.0
    sw = STROKES["kill-burst"]
    rnd = random.Random(31)
    lines = [(a + rnd.uniform(-6, 6), rnd.uniform(0.8, 1.0), P.FX_RED if k % 2 == 0 else P.CREAM)
             for k, a in enumerate(range(0, 360, 24))]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        u = i / (n - 1)
        if i == 0:
            flat(cv, four_point(cx, cy, 30, 0.3, -45), P.CREAM, sw)
            flat(cv, ell(cx, cy, 16, 16), P.CREAM, sw)
        else:
            k = i - 1
            if k <= 4:
                r = 18 + 34 * ease_out(k / 4, 2)
                th = 7 * (1 - k / 5) + 1.5
                solid(cv, ring_mask(cx, cy, r, r, th, th), P.FX_RED, sw, d_dark=1.0, d_light=0.9)
            mid = 24 + 30 * ease_out(u, 1.8)
            for a, ln, tone in lines:
                half_len = (22 - 12 * u) * ln
                half_w = 4.6 * (1 - 0.6 * u) + 0.8
                x = cx + math.cos(math.radians(a)) * mid * ln
                y = cy + math.sin(math.radians(a)) * mid * ln
                sil = lens(x, y, half_len, half_w, a)
                if tone is P.CREAM:
                    flat(cv, sil, P.CREAM, sw)
                else:
                    solid(cv, sil, tone, sw, d_dark=0.9, d_light=None)
        fade(cv, fade_after(u, 0.55))
        frames.append(cv)
    return frames


# 新特效自己的格子規格：(格寬, 格高, pivot, 格數, 每格毫秒)
NEW_EFFECTS = {
    "slam-burst": (120, 52, (60, 30), 9, 40),
    "kill-burst": (128, 128, (64, 64), 10, 40),
}


EFFECTS = {
    "hit-spark": hit_spark,
    "crit-hit": crit_hit,
    "death-poof": death_poof,
    "dust-puff": dust_puff,
    "shockwave-ring": shockwave_ring,
    "respawn-shimmer": respawn_shimmer,
    "star-burst-pickup": star_burst_pickup,
    "slam-burst": slam_burst,
    "kill-burst": kill_burst,
}


def new_manifest(name):
    """新特效（沒有卡通版來源）：照 NEW_EFFECTS 自己寫一份 manifest，格子橫排一列。回傳 (manifest, 整張大小)。"""
    cell_w, cell_h, pivot, count, ms = NEW_EFFECTS[name]
    frames = []
    for i in range(count):
        frames.append({
            "frame": i,
            "duration": {"numerator_ms": ms, "denominator": 1},
            "sheet": {"image": "sprite-sheet.png", "x": i * cell_w, "y": 0,
                      "width": cell_w, "height": cell_h, "scale": 1},
        })
    manifest = {
        "schema": "pvfx.fx.export-manifest/1",
        "tier": "strict",
        "loop_mode": "none",
        "source_size": [cell_w, cell_h],
        "pivot": list(pivot),
        "frames": frames,
    }
    return manifest, (cell_w * count, cell_h)


def build(name):
    """畫一種特效、拼成 sprite sheet、寫 manifest。回傳每格的圖（給預覽用）。"""
    draw = EFFECTS[name]
    if name in NEW_EFFECTS:
        manifest, sheet_size = new_manifest(name)
    else:
        src_dir = os.path.join(SRC, name)
        with open(os.path.join(src_dir, "manifest.json"), encoding="utf-8") as f:
            manifest = json.load(f)
        with Image.open(os.path.join(src_dir, "sprite-sheet.png")) as src_sheet:
            sheet_size = src_sheet.size
    cell_w, cell_h = manifest["source_size"]
    pivot = manifest["pivot"]
    entries = manifest["frames"]

    frames = draw(len(entries))
    if len(frames) != len(entries):
        raise RuntimeError(f"{name}：畫了 {len(frames)} 格，manifest 要 {len(entries)} 格")
    sheet = Image.new("RGBA", sheet_size, (0, 0, 0, 0))
    out_manifest = copy.deepcopy(manifest)
    # 原本是 PVFX Foundry 的產生資訊，這裡改成我們自己的畫法，避免看起來像那個工具產的。
    for key in ("profile", "renderer", "revision", "clip_hash", "seed", "options", "overrides"):
        out_manifest.pop(key, None)
    out_manifest["program"] = f"tools/art/draw_flat_vfx.py:{name}"
    cells = []
    for cv, entry in zip(frames, out_manifest["frames"]):
        if (cv.w, cv.h) != (cell_w, cell_h):
            raise RuntimeError(f"{name}：第 {entry['frame']} 格是 {cv.w}x{cv.h}，manifest 要 {cell_w}x{cell_h}")
        cell = cv.rgba()
        place = entry["sheet"]
        if place["width"] != cell_w or place["height"] != cell_h:
            raise RuntimeError(f"{name}：manifest 不是 grid 版")
        box = cell.getbbox()
        if box is None:
            raise RuntimeError(f"{name}：第 {entry['frame']} 格是空的")
        sheet.paste(cell, (place["x"], place["y"]))
        # 每格的可見範圍、雜湊跟著新圖重算（遊戲沒讀，但留著舊值會誤導）。
        entry["visible_bounds"] = list(box)
        entry["trim_bounds"] = list(box)
        entry["trimmed_pivot"] = [pivot[0] - box[0], pivot[1] - box[1]]
        entry["pixel_hash"] = "sha256:" + hashlib.sha256(cell.tobytes()).hexdigest()
        cells.append(cell)

    out_dir = os.path.join(OUT, name)
    os.makedirs(out_dir, exist_ok=True)
    sheet.save(os.path.join(out_dir, "sprite-sheet.png"))
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out_manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"{name}: {len(frames)} 格 {cell_w}x{cell_h}，整張 {sheet_size[0]}x{sheet_size[1]}")
    return cells


# 預覽每種特效的放大倍數（震波圈另外縱向拉成螢幕上的比例）
PREVIEW_SCALE = {
    "hit-spark": 2, "crit-hit": 2, "death-poof": 3, "dust-puff": 2,
    "shockwave-ring": 1.2, "respawn-shimmer": 2, "star-burst-pickup": 3,
    "slam-burst": 1.2, "kill-burst": 1.2,
}
LABEL_W = 210
GAP = 6


def preview(all_cells):
    rows = []
    for name, cells in all_cells.items():
        s = PREVIEW_SCALE[name]
        cw, ch = cells[0].size
        sx = round(cw * s)
        sy = round(ch * s * (RING_K if name in ("shockwave-ring", "slam-burst") else 1))
        rows.append((name, cells, sx, sy))
    width = LABEL_W + max(len(c) * (sx + GAP) for _, c, sx, _ in rows) + GAP
    height = sum(sy + 2 * GAP for *_, sy in rows) + GAP
    bg = Canvas(width, height, bg=P.FLOOR[0])
    y = GAP
    for name, cells, sx, sy in rows:
        label(bg, f"{name}（{len(cells)} 格）", 12, y + sy / 2, 17, P.CREAM, P.INK, anchor="lm")
        y += sy + 2 * GAP
    img = bg.image().convert("RGBA")
    y = GAP
    for name, cells, sx, sy in rows:
        x = LABEL_W
        for cell in cells:
            big = cell.resize((sx, sy), Image.NEAREST)
            # 每格畫一個淡框，看得出格子邊界
            frame = Image.new("RGBA", (sx + 2, sy + 2), (45, 31, 37, 60))
            frame.paste(Image.new("RGBA", (sx, sy), (0, 0, 0, 0)), (1, 1))
            img.alpha_composite(frame, (x - 1, y + GAP - 1))
            img.alpha_composite(big, (x, y + GAP))
            x += sx + GAP
        y += sy + 2 * GAP
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    img.convert("RGB").save(PREVIEW)
    print(f"預覽：{PREVIEW}（{width}x{height}）")


if __name__ == "__main__":
    all_cells = {}
    for effect in EFFECTS:
        all_cells[effect] = build(effect)
    preview(all_cells)
