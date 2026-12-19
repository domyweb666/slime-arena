# 平塗畫風的「手繪特效風」序列圖（2026-12-19 重寫）。
# 多米：「技能特效要改掉，我想要有手繪特效風來重做，包含那些環境特效」，做法選「用 Python 程式逐格畫」。
#
# 畫法規矩（每一條都對得到下面的程式）：
#   1. 逐格重畫：每一格用自己的亂數重抽輪廓、缺口、碎片位置，不是同一張圖放大／淡出／平移。
#      序列圖一格停 45～65 毫秒（60fps 的 3～4 格，on threes），細的點綴跟著每格換。
#   2. 硬邊色塊：只有實心平塗色塊；沒有漸層、沒有羽化、沒有整格降透明度。
#      消失靠「破洞變大、撕開、碎成小片、變細」。
#   3. 輪廓不對稱：尖刺的角度、長短都不等距；弧線是幾段長短不一的新月，中間留缺口。
#   4. 分層、錯開時間：外層深色顏料、主色、內層亮色、白芯、飛出去的碎片、貼地的新月／裂痕／塵土各有起訖格。
#   5. 衝擊：先 1 格很亮的白芯，接著偏移的第二下，再往外擴的壓力波；收尾是破洞、分離、漂移。
#   6. 不描邊（全套一致）：深色那一層是「外層顏料」，不是描邊線。
# 顏色只用 AAP-64（下面 AAP 那 64 色），paint() 會檢查，不在色票裡直接報錯。
#
# 輸出：assets/flat/vfx/<特效名>/sprite-sheet.png＋manifest.json＋.import（沒有才寫）
#       assets/flat/vfx/chips/chips.png（碎片粒子用的 2×2 小圖，不是序列圖）
#       素材原圖/手繪特效對照_2026-12-19.png（每種一列新的；原本就有的九種上面多一列舊的，舊的從 git HEAD 取）
# 用法：python tools/art/draw_flat_vfx.py
import hashlib
import io
import json
import math
import os
import random
import subprocess

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "flat", "vfx")
PREVIEW = os.path.join(ROOT, "素材原圖", "手繪特效對照_2026-12-19.png")
# 先放大幾倍畫、再縮回來：邊緣只有一個像素的抗鋸齒，裡面全是純色。
SS = 3

AAP = set("""060608 141013 3b1725 73172d b4202a df3e23 fa6a0a f9a31b ffd541 fffc40 d6f264 9cdb43 59c135 14a02e
1a7a3e 24523b 122020 143464 285cc4 249fde 20d6c7 a6fcdb ffffff fef3c0 fad6b8 f5a097 e86a73 bc4a9b 793a80 403353
242234 221c1a 322b28 71413b bb7547 dba463 f4d29c dae0ea b3b9d1 8b93af 6d758d 4a5462 333941 422433 5b3138 8e5252
ba756a e9b5a3 e3e6ff b9bffb 849be4 588dbe 477d85 23674e 328464 5daf8d 92dcba cdf7e2 e4d2aa c7b08b a08662 796755
5a4e44 423934""".split())

WHITE, CREAM = "ffffff", "fef3c0"
YELLOW, LEMON, AMBER, ORANGE = "ffd541", "fffc40", "f9a31b", "fa6a0a"
RED, DEEP_RED, WINE = "df3e23", "b4202a", "73172d"
FLOOR = "bb7547"
# 塵土（地板 bb7547／亮格 dba463 上要看得到：主色用更亮的 f4d29c）
DUST, DUST_SHADE, DUST_LIGHT = "f4d29c", "dba463", "fef3c0"
# 死亡的煙
POOF, POOF_SHADE, POOF_LIGHT = "e4d2aa", "c7b08b", "ffffff"
# 爆炸、失火的黑煙
SMOKE, SMOKE_SHADE, SMOKE_LIGHT = "6d758d", "4a5462", "8b93af"
CRACK = "322b28"
# 四層顏料：外層深色、主色、內層亮色、芯
PAL_HIT = (ORANGE, AMBER, YELLOW, WHITE)
PAL_CRIT = (DEEP_RED, RED, YELLOW, WHITE)
PAL_KILL = (WINE, RED, ORANGE, CREAM)
PAL_FIRE = (RED, ORANGE, YELLOW, WHITE)


def rgb(hex_color):
    if hex_color not in AAP:
        raise ValueError(f"{hex_color} 不在 AAP-64 色票裡")
    return tuple(int(hex_color[i:i + 2], 16) for i in (0, 2, 4))


# ── 畫布 ──────────────────────────────────────
class Cel:
    """一格。座標用「單位」：原點在 (ox, oy) 像素，一單位 = scale 像素，y 往下。"""

    def __init__(self, w, h, scale, ox, oy):
        self.w, self.h, self.s, self.ox, self.oy = w, h, scale, ox, oy
        self.rgb = np.zeros((h * SS, w * SS, 3), np.uint8)
        self.a = np.zeros((h * SS, w * SS), bool)

    def poly(self, pts):
        m = np.zeros((self.h * SS, self.w * SS), np.uint8)
        if len(pts) >= 3:
            arr = np.array([((self.ox + x * self.s) * SS, (self.oy + y * self.s) * SS) for x, y in pts])
            cv2.fillPoly(m, [np.round(arr).astype(np.int32)], 1)
        return m.astype(bool)

    def polys(self, list_of_pts):
        m = np.zeros((self.h * SS, self.w * SS), bool)
        for pts in list_of_pts:
            m |= self.poly(pts)
        return m

    def paint(self, m, color):
        self.rgb[m] = rgb(color)
        self.a |= m

    def cut(self, m):
        """挖洞：把目前畫上去的全部挖掉（之後再畫的不受影響）。"""
        self.a &= ~m

    def shift(self, m, dx, dy):
        px, py = int(round(dx * self.s * SS)), int(round(dy * self.s * SS))
        out = np.zeros_like(m)
        hh, ww = m.shape
        out[max(0, py):min(hh, hh + py), max(0, px):min(ww, ww + px)] = \
            m[max(0, -py):min(hh, hh - py), max(0, -px):min(ww, ww - px)]
        return out

    def below(self, y):
        """單位座標 y 以下的全部（貼地的特效用來把地面以下切掉）。"""
        m = np.zeros((self.h * SS, self.w * SS), bool)
        row = int(round((self.oy + y * self.s) * SS))
        m[max(0, row):, :] = True
        return m

    def rgba(self):
        al = self.a.astype(np.float32)
        pre = self.rgb.astype(np.float32) * al[..., None]
        pre_s = cv2.resize(pre, (self.w, self.h), interpolation=cv2.INTER_AREA)
        al_s = cv2.resize(al, (self.w, self.h), interpolation=cv2.INTER_AREA)
        col = pre_s / np.maximum(al_s[..., None], 1e-6)
        out = np.dstack([col, al_s[..., None] * 255.0])
        return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGBA")


# ── 形狀（回傳單位座標的點；每次呼叫都用傳進來的亂數重抽，所以每格不一樣）────────
def P(cx, cy, r, deg, sy=1.0):
    t = math.radians(deg)
    return (cx + r * math.cos(t), cy + r * math.sin(t) * sy)


def ease(t, p=2.2):
    t = min(max(t, 0.0), 1.0)
    return 1 - (1 - t) ** p


def burst(cx, cy, tips, valley, rng, sy=1.0, sharp=1.8, vj=0.22, steps=6):
    """尖刺爆開：tips 是 [(角度, 長度)]，角度與長度都不等距；尖端收尖、兩刺之間往內凹到 valley 左右。"""
    tips = sorted((a % 360, length) for a, length in tips)
    n = len(tips)
    pts = []
    for i in range(n):
        a, length = tips[i]
        a2, length2 = tips[(i + 1) % n]
        if i == n - 1:
            a2 += 360
        v = valley * (1 + rng.uniform(-vj, vj))
        v = min(v, length * 0.8, length2 * 0.8)
        am = a + (a2 - a) * rng.uniform(0.35, 0.65)
        for k in range(steps):
            t = k / steps
            pts.append(P(cx, cy, v + (length - v) * (1 - t) ** sharp, a + (am - a) * t, sy))
        for k in range(steps):
            t = k / steps
            pts.append(P(cx, cy, v + (length2 - v) * t ** sharp, am + (a2 - am) * t, sy))
    return pts


def retip(tips, rng, k=1.0, rot=0.0, da=7.0, dl=0.16):
    """同一組尖刺重抽一次：整組轉 rot 度、長度乘 k，再各自抖一點。"""
    return [(a + rot + rng.uniform(-da, da), length * k * (1 + rng.uniform(-dl, dl))) for a, length in tips]


def blob(cx, cy, r, rng, wob=0.16, lobes=4, sy=1.0, n=40):
    """不規則的一團（幾個起伏疊起來）。"""
    ph = [rng.uniform(0, math.tau) for _ in range(3)]
    pts = []
    for i in range(n):
        t = math.tau * i / n
        k = 1 + wob * (0.6 * math.sin(lobes * t + ph[0]) + 0.3 * math.sin((lobes + 3) * t + ph[1])
                       + 0.3 * math.sin(2 * t + ph[2]))
        pts.append((cx + r * k * math.cos(t), cy + r * k * math.sin(t) * sy))
    return pts


def sliver(x, y, deg, length, width, bend=0.0, fat=0.35, n=12):
    """兩頭尖的一片（斬痕、火舌、煙絲）：從 (x, y) 往 deg 方向長 length，最胖在 fat 的位置，可以彎。"""
    t0 = math.radians(deg)
    dx, dy = math.cos(t0), math.sin(t0)
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        wp = (t / fat) ** 0.7 if t < fat else ((1 - t) / (1 - fat)) ** 1.2
        off = bend * length * math.sin(math.pi * t)
        cx = x + dx * length * t - dy * off
        cy = y + dy * length * t + dx * off
        left.append((cx - dy * width * 0.5 * wp, cy + dx * width * 0.5 * wp))
        right.append((cx + dy * width * 0.5 * wp, cy - dx * width * 0.5 * wp))
    return left + right[::-1]


def arc(cx, cy, r, a0, a1, thick, rng, sy=1.0, ends=0.6, rag=0.3):
    """一段新月：外緣在半徑 r（略抖），兩頭收尖，內緣參差。"""
    span = a1 - a0
    n = max(6, int(abs(span) / 7))
    outer, inner = [], []
    for i in range(n + 1):
        u = i / n
        a = a0 + span * u
        prof = math.sin(math.pi * u) ** ends
        ro = r * (1 + rng.uniform(-0.02, 0.02))
        th = thick * prof * (1 - rag * rng.random())
        outer.append(P(cx, cy, ro, a, sy))
        inner.append(P(cx, cy, ro - th, a, sy))
    return outer + inner[::-1]


def arcs(cx, cy, r, thick, spans, t, rng, sy=1.0, split_at=0.45, shrink=0.6):
    """一圈由幾段長短不一的新月組成（spans：[(起點角度, 張角)]）。t 越大每段越短、後段再從中間裂成兩截。"""
    out = []
    for a0, span in spans:
        sp = span * (1 - shrink * t) * rng.uniform(0.85, 1.1)
        mid = a0 + span / 2 + rng.uniform(-5, 5)
        if sp < 7:
            continue
        if t >= split_at and sp > 34:
            gap = sp * rng.uniform(0.16, 0.3)
            cut_at = mid + rng.uniform(-0.15, 0.15) * sp
            out.append(arc(cx, cy, r, mid - sp / 2, cut_at - gap / 2, thick, rng, sy))
            out.append(arc(cx, cy, r, cut_at + gap / 2, mid + sp / 2, thick * 0.8, rng, sy))
        else:
            out.append(arc(cx, cy, r, mid - sp / 2, mid + sp / 2, thick, rng, sy))
    return out


def shard(x, y, deg, length, width, rng):
    """飛出去的小碎片：不等邊的三角／四角，尖端朝飛的方向。"""
    t0 = math.radians(deg)
    dx, dy = math.cos(t0), math.sin(t0)
    a, b = rng.uniform(0.5, 1.0), rng.uniform(0.25, 0.7)
    pts = [(x + dx * length * 0.6, y + dy * length * 0.6),
           (x - dx * length * 0.3 - dy * width * a, y - dy * length * 0.3 + dx * width * a),
           (x - dx * length * 0.4 + dy * width * b, y - dy * length * 0.4 - dx * width * b)]
    if rng.random() < 0.5:
        pts.insert(2, (x - dx * length * 0.1, y - dy * length * 0.1))
    return pts


def crack(x, y, deg, length, width, rng, kinks=4):
    """地上的裂痕：折幾折的細長尖條。"""
    t0 = math.radians(deg)
    dx, dy = math.cos(t0), math.sin(t0)
    left, right = [], []
    for i in range(kinks + 1):
        t = i / kinks
        off = 0 if i in (0, kinks) else rng.uniform(-0.12, 0.12) * length
        cx = x + dx * length * t - dy * off
        cy = y + dy * length * t + dx * off
        w = width * (1 - t) ** 0.8 * rng.uniform(0.7, 1.1)
        left.append((cx - dy * w * 0.5, cy + dx * w * 0.5))
        right.append((cx + dy * w * 0.5, cy - dx * w * 0.5))
    return left + right[::-1]


def star4(cx, cy, arm, rng, rot=0.0, valley=0.2):
    """手繪小閃光：四根長短不一的芒。"""
    tips = [(rot - 90 + rng.uniform(-6, 6), arm), (rot + rng.uniform(-8, 8), arm * rng.uniform(0.45, 0.7)),
            (rot + 90 + rng.uniform(-6, 6), arm * rng.uniform(0.7, 0.95)),
            (rot + 180 + rng.uniform(-8, 8), arm * rng.uniform(0.4, 0.65))]
    return burst(cx, cy, tips, arm * valley, rng, sharp=2.4, vj=0.1)


def lump(c, x, y, r, rng, main, shade, light, lobes=5, wob=0.13):
    """一團煙：主色＋右下一彎暗面色塊＋左上一小塊亮面。回傳整團的範圍。"""
    m = c.poly(blob(x, y, r, rng, wob, lobes))
    d = max(1.0, r * 0.2)
    c.paint(m, shade)
    c.paint(m & c.shift(m, -d, -d), main)
    if r > 4.5:
        c.paint(c.poly(blob(x - r * 0.3, y - r * 0.36, r * 0.3, rng, 0.22, 3)) & m, light)
    return m


def grow_holes(c, holes, t, rng):
    """破洞變大：holes 是 [(x, y, 最後半徑, 開始時間)]，t 是 0～1。"""
    for x, y, r, start in holes:
        if t <= start:
            continue
        k = ease((t - start) / max(1 - start, 0.01), 1.6)
        c.cut(c.poly(blob(x, y, r * k, rng, 0.22, 3)))


# ── 命中類（火花、暴擊、擊殺、背光）共用的骨架 ─────────────────────
def impact_frame(c, f, n, pal, tips, R, seed, shards, second=(5, 3), slash=None, streaks=None, hole_from=2):
    """f 第幾格、n 共幾格、R 最大半徑（單位）。
    第 0 格白芯；第 1 格四層顏料撐到最大；第 2 格偏移的第二下、中間開始破洞；
    第 3 格起只剩往外擴的幾段新月（壓力波）和飛出去的碎片，越來越細、越來越碎。"""
    rng = random.Random(seed * 100 + f)
    out_c, main_c, in_c, core_c = pal
    if f == 0:
        c.paint(c.poly(burst(0, 0, retip(tips, rng, 0.62 * R, 10), R * 0.2, rng)), CREAM)
        c.paint(c.poly(burst(-1, -1, retip(tips, rng, 0.42 * R, -14), R * 0.13, rng)), WHITE)
        return
    if f == 1:
        c.paint(c.poly(burst(1.5, 1.5, retip(tips, rng, R, 0), R * 0.3, rng)), out_c)
        c.paint(c.poly(burst(-1, -1, retip(tips, rng, R * 0.8, 13), R * 0.24, rng)), main_c)
        c.paint(c.poly(burst(-2, -2, retip(tips, rng, R * 0.5, -9), R * 0.17, rng)), in_c)
        c.paint(c.poly(blob(-3, -3, R * 0.17, rng, 0.25, 3)), core_c)
    elif f == 2:
        sx, sy = second
        c.paint(c.poly(burst(sx, sy, retip(tips, rng, R * 1.04, 31), R * 0.38, rng)), out_c)
        c.paint(c.poly(burst(sx - 2, sy - 2, retip(tips, rng, R * 0.84, 47), R * 0.3, rng)), main_c)
        c.paint(c.poly(arc(sx, sy, R * 0.34, 150, 300, R * 0.14, rng)), in_c)
        c.cut(c.poly(blob(sx + 1, sy + 1, R * 0.2, rng, 0.3, 3)))
        c.paint(c.poly(arc(sx - 1, sy - 1, R * 0.27, 190, 290, R * 0.07, rng)), core_c)
    # 壓力波：第 2 格在裡面冒出來，之後往外擴
    if f >= hole_from:
        t = (f - hole_from) / max(n - 1 - hole_from, 1)
        r = R * (0.5 + 0.48 * ease(t, 2.6))
        thick = R * 0.3 * (1 - t) ** 1.1 + R * 0.045
        spans = [(-70, 118), (75, 64), (160, 92), (268, 38)]
        if f > 2:
            for pts in arcs(1, 1, r, thick, spans, t, rng, shrink=0.86):
                c.paint(c.poly(pts), out_c)
        if t < 0.75:
            for pts in arcs(0, 0, r - thick * 0.25, thick * 0.5, [(-55, 80), (170, 60)], t, rng, shrink=0.9):
                c.paint(c.poly(pts), main_c if f > 2 else in_c)
        # 第 3、4 格中間還留著撕開的主色殘片，裡面的洞越來越大
        if f in (3, 4):
            k = 0.62 if f == 3 else 0.4
            left = c.poly(burst(second[0], second[1], retip(tips, rng, R * k, 60 + 20 * f, 12, 0.3), R * 0.2, rng))
            left &= ~c.poly(blob(second[0], second[1], R * (0.2 if f == 3 else 0.26), rng, 0.3, 3))
            c.paint(left, main_c if f == 3 else out_c)
    # 飛出去的碎片：第 2 格從中間出來，邊飛邊變小，最後剩兩三片
    if f >= 2:
        t = (f - 2) / max(n - 3, 1)
        for i, (deg, far, size) in enumerate(shards):
            if t > 0.55 and i % 3 == (f % 3):
                continue
            if t > 0.85 and i % 2 == 0:
                continue
            d = R * (0.5 + far * ease(t, 2.0))
            s = size * (1 - 0.75 * t)
            x, y = P(0, 0, d, deg + rng.uniform(-3, 3))
            y += R * 0.1 * t * t
            col = in_c if (i + f) % 3 == 0 else (main_c if i % 2 else out_c)
            c.paint(c.poly(shard(x, y, deg + rng.uniform(-25, 25), s * 2.4, s, rng)), col)
    if slash is not None and 1 <= f <= 3:
        deg, length, width = slash
        k = (1.0, 0.92, 0.6)[f - 1]
        w = width * (1.0, 0.6, 0.25)[f - 1]
        x, y = P(0, 0, -length * 0.5 * k, deg)
        c.paint(c.poly(sliver(x + f, y + f, deg, length * k, w, 0.03, 0.4)), CREAM if f < 3 else in_c)
        if f == 1:
            c.paint(c.poly(sliver(x * 0.8, y * 0.8, deg, length * 0.75, w * 0.4, 0.03, 0.4)), WHITE)
    if streaks is not None and f >= 1:
        t = (f - 1) / max(n - 2, 1)
        for i, (deg, far, length, width) in enumerate(streaks):
            if t > 0.6 and (i + f) % 3 == 0:
                continue
            d = R * (0.35 + far * ease(t, 2.0))
            ln = length * (1 - 0.7 * t) * rng.uniform(0.85, 1.1)
            x, y = P(0, 0, d, deg + rng.uniform(-2, 2))
            col = (core_c, main_c, in_c)[(i + f) % 3] if t < 0.5 else (main_c, out_c)[i % 2]
            c.paint(c.poly(sliver(x, y, deg, ln, width * (1 - 0.6 * t), rng.uniform(-0.04, 0.04), 0.3)), col)


def hit_spark(n):
    """命中火花（面向鏡頭）。橘、琥珀、黃、白四層，六根不等長的尖刺。"""
    tips = [(-102, 1.0), (-38, 0.55), (18, 0.82), (93, 0.46), (158, 0.9), (214, 0.6)]
    shards = [(-70, 0.42, 3.4), (-8, 0.5, 2.6), (52, 0.36, 3.0), (128, 0.5, 2.4), (190, 0.4, 3.2), (250, 0.46, 2.2)]
    frames = []
    for f in range(n):
        c = Cel(128, 128, 1.28, 64, 64)
        impact_frame(c, f, n, PAL_HIT, tips, 44, 7, shards)
        frames.append(c)
    return frames


def crit_hit(n):
    """致命一擊（面向鏡頭）。深紅、紅、黃、白，加一道奶油白斜斬；尖刺更多更長。"""
    tips = [(-115, 1.0), (-62, 0.5), (-20, 0.86), (40, 0.58), (88, 0.95), (150, 0.52), (196, 0.88), (243, 0.44)]
    shards = [(-88, 0.5, 4.0), (-35, 0.42, 3.0), (10, 0.52, 3.6), (64, 0.4, 2.8), (118, 0.5, 3.8),
              (170, 0.44, 2.6), (222, 0.5, 3.4), (275, 0.38, 2.6)]
    frames = []
    for f in range(n):
        c = Cel(192, 160, 1.6, 96, 80)
        impact_frame(c, f, n, PAL_CRIT, tips, 44, 11, shards, second=(-5, 3), slash=(-28, 112, 9))
        frames.append(c)
    return frames


def kill_burst(n):
    """擊殺（面向鏡頭，墊在被打死的人後面）。暗紅、紅、橘、奶油白；九道長短不一的衝擊線往外飛。"""
    tips = [(-98, 1.0), (-50, 0.6), (-5, 0.92), (47, 0.5), (84, 0.8), (133, 0.62), (178, 1.0), (226, 0.5), (262, 0.74)]
    shards = [(-75, 0.5, 4.2), (-22, 0.42, 3.2), (30, 0.5, 3.8), (100, 0.44, 3.0), (152, 0.5, 4.0),
              (205, 0.4, 3.0), (248, 0.5, 3.6)]
    streaks = [(-110, 0.5, 30, 6.0), (-64, 0.6, 17, 4.2), (-28, 0.48, 34, 6.6), (22, 0.6, 20, 4.4), (66, 0.5, 28, 5.6),
               (118, 0.6, 16, 4.0), (160, 0.48, 33, 6.2), (212, 0.58, 20, 4.4), (254, 0.5, 27, 5.4)]
    frames = []
    for f in range(n):
        c = Cel(256, 256, 2.56, 128, 128)
        impact_frame(c, f, n, PAL_KILL, tips, 40, 31, shards, second=(4, -4), streaks=streaks)
        frames.append(c)
    return frames


def halo(pal, seed):
    """被打中的人身後的背光（面向鏡頭，只有 4 格）：白芯→顏色撐開→破洞→碎片。"""
    def draw(n):
        tips = [(-95, 1.0), (-30, 0.7), (35, 0.9), (110, 0.62), (170, 0.95), (235, 0.68)]
        frames = []
        for f in range(n):
            c = Cel(128, 128, 1.28, 64, 64)
            rng = random.Random(seed * 100 + f)
            if f == 0:
                c.paint(c.poly(burst(0, 0, retip(tips, rng, 34, 0), 20, rng)), CREAM)
                c.paint(c.poly(burst(0, 0, retip(tips, rng, 24, 20), 15, rng)), WHITE)
            elif f == 1:
                c.paint(c.poly(burst(1, 1, retip(tips, rng, 46, 18), 27, rng)), pal[0])
                c.paint(c.poly(burst(0, 0, retip(tips, rng, 37, 30), 22, rng)), pal[1])
                c.paint(c.poly(blob(-1, -1, 17, rng, 0.2, 4)), CREAM)
            elif f == 2:
                c.paint(c.poly(burst(0, 0, retip(tips, rng, 47, 44), 33, rng)), pal[0])
                c.paint(c.polys(arcs(0, 0, 36, 7, [(-60, 100), (120, 80), (230, 50)], 0.1, rng)), pal[1])
                c.cut(c.poly(blob(0, 0, 25, rng, 0.2, 4)))
            else:
                c.paint(c.polys(arcs(0, 0, 47, 6, [(-75, 70), (30, 50), (140, 62), (240, 34)], 0.3, rng)), pal[0])
            frames.append(c)
        return frames
    return draw


# ── 貼地的（從正上方看，圓就畫成圓；manifest 寫 ground_stretch 1，遊戲裡照正方形鋪在地上）────────
def ground_ring(pal, thick0, seed, with_flash):
    """往外擴的一圈（ImpactRing 平塗用）：幾段長短不一的新月，越擴越細、越裂越碎。最後一格外緣在 44 單位。"""
    def draw(n):
        spans = [(-80, 112), (48, 58), (122, 88), (226, 42)]
        frames = []
        for f in range(n):
            c = Cel(192, 192, 1.92, 96, 96)
            rng = random.Random(seed * 100 + f)
            t = f / (n - 1)
            r = 12 + 32 * ease(t, 2.6)
            thick = thick0 * (1 - t) ** 1.1 + 2.2
            if with_flash and f == 0:
                tips = [(-90, 1.0), (-20, 0.6), (50, 0.85), (130, 0.55), (200, 0.9)]
                c.paint(c.poly(burst(0, 0, retip(tips, rng, 17), 8, rng)), pal[1])
                c.paint(c.poly(blob(0, 0, 6, rng, 0.25, 3)), pal[2])
            else:
                rot = [(a + 9 * f, s) for a, s in spans]
                if pal[0] != pal[1] and thick > 3.4:
                    c.paint(c.polys(arcs(0.8, 0.8, r, thick, rot, t, rng, shrink=0.8)), pal[0])
                    c.paint(c.polys(arcs(0, 0, r - thick * 0.1, thick * 0.72, rot, t, rng, shrink=0.8)), pal[1])
                    if t < 0.6:
                        c.paint(c.polys(arcs(0, 0, r - thick * 0.45, thick * 0.3, [rot[0], rot[2]], t, rng)), pal[2])
                else:
                    c.paint(c.polys(arcs(0, 0, r, thick, rot, t, rng, shrink=0.8)), pal[1] if len(pal) > 1 else pal[0])
            frames.append(c)
        return frames
    return draw


def shockwave_ring(n):
    """落地震波（貼地）：最外面一圈斷斷續續的奶油白細邊，後面跟著幾彎塵土新月，再後面零星小石子；
    塵土新月擴到後面裂成小團、破洞。第 0 格是腳下一小片奶油白。"""
    edge = [(-75, 96), (40, 52), (118, 80), (222, 46), (290, 30)]
    dust = [(-50, 70), (60, 44), (150, 84), (255, 50)]
    pebbles = [(-62, 0.9, 2.2), (15, 1.0, 1.8), (95, 0.85, 2.4), (170, 1.0, 1.7), (236, 0.92, 2.0), (300, 1.0, 1.6)]
    frames = []
    for f in range(n):
        c = Cel(256, 256, 2.56, 128, 128)
        rng = random.Random(4100 + f)
        t = f / (n - 1)
        r = 10 + 34 * ease(t, 2.4)
        if f == 0:
            tips = [(-80, 1.0), (-10, 0.55), (70, 0.8), (150, 0.5), (215, 0.9)]
            c.paint(c.poly(burst(0, 0, retip(tips, rng, 14), 6, rng)), CREAM)
            c.paint(c.poly(blob(0, 0, 5, rng, 0.25, 3)), WHITE)
        else:
            # 塵土新月：比細邊慢半拍、厚，後段挖洞
            dr = r - 6 - 3 * t
            dth = 11.0 * (1 - t) ** 0.9 + 1.6
            for a0, span in dust:
                a0 += 7 * f
                pts = arc(0, 0, dr, a0, a0 + span * (1 - 0.35 * t), dth, rng, rag=0.45)
                m = c.poly(pts)
                c.paint(m, DUST_SHADE)
                c.paint(m & c.shift(m, -1.2, -1.2), DUST)
                if t > 0.4:
                    mx, my = P(0, 0, dr - dth * 0.5, a0 + span * rng.uniform(0.3, 0.7))
                    c.cut(c.poly(blob(mx, my, dth * 0.7 * t, rng, 0.25, 3)))
            thick = 5.5 * (1 - t) ** 1.1 + 1.6
            c.paint(c.polys(arcs(0, 0, r, thick, [(a + 11 * f, s) for a, s in edge], t, rng, shrink=0.8)), CREAM)
            if t < 0.5:
                c.paint(c.polys(arcs(0, 0, r - thick * 0.3, thick * 0.4, [(edge[0][0] + 11 * f, 60)], t, rng)), WHITE)
            for i, (deg, far, size) in enumerate(pebbles):
                if t > 0.7 and (i + f) % 2:
                    continue
                x, y = P(0, 0, (r + 3) * far, deg + 5 * f)
                c.paint(c.poly(shard(x, y, deg + rng.uniform(-40, 40), size * 2.0, size * (1 - 0.5 * t), rng)),
                        DUST_LIGHT if i % 2 else DUST_SHADE)
        frames.append(c)
    return frames


def slam_burst(n):
    """命中落地（貼地）：一大片白→七根不等長的黃橘尖刺從中間衝出去、中間開洞→尖刺離開中心變成飛片；
    地上留下幾道深色裂痕，尖刺沒了以後裂痕還在，一截一截斷掉、變細才消失。"""
    tips = [(-96, 1.0), (-48, 0.62), (4, 0.9), (58, 0.5), (112, 0.84), (171, 0.58), (228, 0.95)]
    cracks = [(-72, 30, 3.0), (-18, 22, 2.4), (36, 34, 3.2), (88, 20, 2.2), (142, 31, 3.0), (200, 24, 2.6), (258, 28, 2.8)]
    frames = []
    for f in range(n):
        c = Cel(256, 256, 2.56, 128, 128)
        rng = random.Random(5200 + f)
        t = f / (n - 1)
        # 裂痕（第 1 格起）：先畫，尖刺蓋在上面
        if f >= 1:
            grow = ease((f - 1) / 2.0, 2.0)
            for i, (deg, length, width) in enumerate(cracks):
                if f >= 6 and (i + f) % 3 == 0:
                    continue
                w = width * (1.0 if f < 5 else (1 - 0.22 * (f - 4)))
                crng = random.Random(5300 + i * 7 + (f // 2))
                m = c.poly(crack(*P(0, 0, 6, deg), deg, length * grow, max(w, 0.7), crng))
                if f >= 5:
                    # 斷成幾截：垂直裂痕方向挖掉幾小段
                    for k in range(f - 4):
                        gx, gy = P(0, 0, 6 + length * rng.uniform(0.2, 0.9), deg)
                        m &= ~c.poly(blob(gx, gy, 2.2 + 0.5 * k, rng, 0.2, 3))
                c.paint(m, CRACK)
        if f == 0:
            c.paint(c.poly(burst(0, 0, retip(tips, rng, 30, 8), 13, rng)), CREAM)
            c.paint(c.poly(burst(0, 0, retip(tips, rng, 21, -12), 9, rng)), WHITE)
        elif f == 1:
            c.paint(c.poly(burst(1, 1, retip(tips, rng, 40, 0), 12, rng, sharp=2.4)), ORANGE)
            c.paint(c.poly(burst(0, 0, retip(tips, rng, 34, 4), 9, rng, sharp=2.6)), YELLOW)
            c.paint(c.poly(blob(-1, -1, 8, rng, 0.25, 3)), WHITE)
        elif f == 2:
            c.paint(c.poly(burst(1, 1, retip(tips, rng, 46, 6), 14, rng, sharp=3.0)), ORANGE)
            c.paint(c.poly(burst(0, 0, retip(tips, rng, 40, 9), 11, rng, sharp=3.2)), YELLOW)
            c.cut(c.poly(blob(0, 0, 9, rng, 0.3, 3)))
        elif f <= 5:
            # 尖刺離開中心：每根變成一片往外飛的尖片，越飛越短越細
            k = (f - 3) / 2.0
            for i, (deg, ln) in enumerate(tips):
                if f == 5 and i % 2:
                    continue
                d = 20 + 16 * k + rng.uniform(-2, 2)
                length = 22 * ln * (1 - 0.45 * k)
                width = 6.0 * (1 - 0.5 * k)
                x, y = P(0, 0, d, deg + 6)
                c.paint(c.poly(sliver(x + 0.8, y + 0.8, deg + 6, length, width, 0.0, 0.25)), ORANGE)
                if f < 5:
                    c.paint(c.poly(sliver(x, y, deg + 6, length * 0.8, width * 0.55, 0.0, 0.25)), YELLOW)
        frames.append(c)
    return frames


# ── 煙、塵土 ──────────────────────────────────────
def death_poof(n):
    """死亡的煙（面向鏡頭）：白芯一閃→五團大小不一的煙撐開→團裡破洞變大、彼此分開、往上漂→剩幾條煙絲和小團。"""
    lumps = [(0, -2, 19), (-19, 5, 13.5), (18, 1, 15.5), (-8, -19, 11.5), (14, -17, 9), (4, 14, 11)]
    holes = [(-3, -4, 11.5, 0.25), (-19, 4, 8, 0.4), (17, 0, 9.5, 0.35), (-8, -20, 7, 0.5), (5, 14, 7.5, 0.3), (13, -17, 6.5, 0.55)]
    sparks = [(-27, -20, 2), (25, -24, 3), (-30, 8, 4), (29, 10, 2), (2, -33, 5)]
    frames = []
    for f in range(n):
        c = Cel(144, 144, 1.44, 72, 84)
        rng = random.Random(6100 + f)
        t = max(0.0, (f - 1) / (n - 2))
        if f == 0:
            c.paint(c.poly(star4(0, 0, 24, rng, 20)), CREAM)
            c.paint(c.poly(star4(0, 0, 15, rng, 35)), WHITE)
        else:
            g = ease(min(1.0, (t + 0.14) * 2.2), 2.4)
            spread = 0.35 + 0.65 * g + 0.35 * t
            rise = -11 * t * t - 3 * t
            shrink = 1 - 0.55 * max(0.0, (t - 0.45) / 0.55)
            order = sorted(range(len(lumps)), key=lambda i: lumps[i][1])
            for i in order:
                x, y, r = lumps[i]
                if t > 0.75 and i % 3 == f % 3:
                    continue
                lump(c, x * spread + rng.uniform(-1, 1), y * spread + rise * (1 + 0.1 * i),
                     r * (0.45 + 0.55 * g) * shrink, rng, POOF, POOF_SHADE, POOF_LIGHT)
            grow_holes(c, [(x * spread, y * spread + rise, r * 1.05, s) for x, y, r, s in holes], t, rng)
            if t > 0.5:
                # 煙絲：從團的上緣撕出去、往上漂
                for i in range(4):
                    if (i + f) % 4 == 0:
                        continue
                    x = (-18, -5, 9, 20)[i] * spread + rng.uniform(-2, 2)
                    y = (-16, -24, -20, -10)[i] * spread + rise * 1.3
                    c.paint(c.poly(sliver(x, y, -90 + (-25, 12, -8, 30)[i], 13 * (1.4 - t), 3.2 * (1.3 - t), 0.25)),
                            POOF if i % 2 else POOF_SHADE)
            if f == 1:
                c.paint(c.poly(star4(0, -2, 20, rng, 50)), WHITE)
        for x, y, start in sparks:
            k = f - start
            if 0 <= k <= 2:
                c.paint(c.poly(star4(x, y - 2 * k, (4.5, 6.5, 3.5)[k], rng, 30 * k)), WHITE if k < 2 else CREAM)
        frames.append(c)
    return frames


def dust_puff(n):
    """塵土（面向鏡頭，錨點在地面）：腳下一彎奶油白擦痕→左右兩組煙團貼地往外衝、中間空出來→團裡破洞、撕成煙絲。
    小石子從中間彈出去。地面以下一律切掉。"""
    lumps = [(-30, -5, 9.5, -1), (-17, -10, 7.5, -1), (-41, -3, 5.5, -1), (27, -6, 10.5, 1), (15, -11, 6.5, 1),
             (39, -4, 6, 1), (2, -7, 6, 0)]
    holes = [(-29, -6, 6.5, 0.3), (27, -7, 7.5, 0.25), (-17, -10, 5, 0.5), (15, -11, 4.5, 0.45), (2, -7, 5.5, 0.15)]
    pebbles = [(-150, 16, 2.0), (-35, 19, 1.7), (-112, 12, 1.5), (-62, 14, 2.2)]
    frames = []
    for f in range(n):
        c = Cel(216, 120, 2.16, 108, 100)
        rng = random.Random(7300 + f)
        t = f / (n - 1)
        g = ease(min(1.0, t * 2.0), 2.6)
        shrink = 1 - 0.5 * max(0.0, (t - 0.5) / 0.5)
        if f <= 1:
            c.paint(c.poly(arc(0, 0, 14 + 10 * f, 200, 340, 4.5 - f, rng, sy=0.4)), CREAM)
        for i in sorted(range(len(lumps)), key=lambda k: lumps[k][1]):
            x, y, r, side = lumps[i]
            if side == 0 and t > 0.35:
                continue
            if t > 0.8 and i % 2 == f % 2:
                continue
            lx = x * (0.3 + 0.7 * g) + side * 5 * t
            ly = y * (0.5 + 0.5 * g) - 5 * t * t
            lump(c, lx + rng.uniform(-0.8, 0.8), ly, r * (0.5 + 0.5 * g) * shrink, rng, DUST, DUST_SHADE, DUST_LIGHT, 4)
        grow_holes(c, [(x * (0.3 + 0.7 * g), y - 5 * t * t, r, s) for x, y, r, s in holes], t, rng)
        if t > 0.55:
            for i in range(4):
                if (i + f) % 3 == 0:
                    continue
                x = (-44, -24, 22, 42)[i] + rng.uniform(-2, 2)
                c.paint(c.poly(sliver(x, -8 - 14 * (t - 0.55), -90 + (-35, -10, 15, 38)[i], 9, 2.4, 0.3)),
                        DUST if i % 2 else DUST_SHADE)
        if 1 <= f <= 6:
            k = f - 1
            for i, (deg, speed, size) in enumerate(pebbles):
                x = math.cos(math.radians(deg)) * speed * k * 0.55
                y = math.sin(math.radians(deg)) * speed * k * 0.55 + 0.9 * k * k - 4
                if y < -1:
                    c.paint(c.poly(shard(x, y, deg + 40 * k, size * 2, size, rng)), DUST_LIGHT if i % 2 else DUST_SHADE)
        c.cut(c.below(0))
        frames.append(c)
    return frames


def fire_smoke(n):
    """失火冒的黑煙（面向鏡頭，錨點在底）：一小團從底下冒出來、邊升邊長大→破洞→撕成煙絲。"""
    lumps = [(0, 0, 14), (-12, -10, 10), (11, -13, 11.5), (-3, -24, 8.5)]
    holes = [(0, -1, 9.5, 0.35), (11, -13, 7.5, 0.5), (-12, -10, 6.5, 0.45)]
    frames = []
    for f in range(n):
        c = Cel(96, 160, 1.6, 48, 150)
        rng = random.Random(8400 + f)
        t = f / (n - 1)
        rise = -8 - 62 * t
        g = 0.5 + 0.5 * ease(t * 1.8)
        shrink = 1 - 0.5 * max(0.0, (t - 0.55) / 0.45)
        for i, (x, y, r) in enumerate(lumps):
            if t > 0.75 and i % 2 == f % 2:
                continue
            lump(c, x * g + 4 * math.sin(t * 5 + i), y * g + rise, r * g * shrink, rng, SMOKE, SMOKE_SHADE, SMOKE_LIGHT, 4)
        grow_holes(c, [(x * g, y * g + rise, r, s) for x, y, r, s in holes], t, rng)
        if t > 0.5:
            for i in range(3):
                if (i + f) % 3 == 0:
                    continue
                c.paint(c.poly(sliver((-9, 2, 10)[i], rise - 14 - 4 * i, -90 + (-22, 10, 26)[i], 11, 2.6, 0.3)),
                        SMOKE if i % 2 else SMOKE_SHADE)
        frames.append(c)
    return frames


# ── 火 ──────────────────────────────────────
def fire_flame(n):
    """失火的火舌（面向鏡頭，錨點在底，會循環）：三根高矮不一的紅火舌輪流竄高，裡面橘、黃，底下一小塊奶油白；
    上面偶爾甩出一兩片離開的小火。每格火舌的彎向、高度都重抽。"""
    frames = []
    for f in range(n):
        c = Cel(96, 128, 1.28, 48, 120)
        rng = random.Random(9500 + f)
        ph = math.tau * f / n
        tongues = [(-13, 40 + 12 * math.sin(ph), 17, -0.12), (2, 62 + 14 * math.sin(ph + 2.1), 21, 0.1),
                   (15, 36 + 12 * math.sin(ph + 4.2), 15, 0.16)]
        for layer, (col, k, wk) in enumerate([(RED, 1.0, 1.0), (ORANGE, 0.78, 0.72), (YELLOW, 0.5, 0.42)]):
            for x, hgt, w, bend in tongues:
                b = bend * (1 if (f + layer) % 2 else -1) + rng.uniform(-0.05, 0.05)
                c.paint(c.poly(sliver(x * (1 - 0.15 * layer), 2, -90 + rng.uniform(-6, 6), hgt * k, w * wk, b, 0.22)), col)
        c.paint(c.poly(blob(1, -5, 6, rng, 0.25, 3)), CREAM)
        # 離開的小火
        for i in range(2):
            if (f + i) % 3 == 0:
                continue
            y = -58 - 10 * ((f + 2 * i) % 3) - 6 * i
            c.paint(c.poly(sliver((-8, 9)[i] + rng.uniform(-3, 3), y, -90 + rng.uniform(-25, 25), 9, 3.4, 0.2)),
                    ORANGE if i else RED)
        c.cut(c.below(0))
        frames.append(c)
    return frames


def fuse_spark(n):
    """炸彈引信的火花（面向鏡頭，會循環）：一小顆長短不一的四芒星，每格換方向。"""
    frames = []
    for f in range(n):
        c = Cel(48, 48, 0.48, 24, 24)
        rng = random.Random(9900 + f)
        c.paint(c.poly(star4(0, 0, 40 if f % 2 else 30, rng, 37 * f)), ORANGE)
        c.paint(c.poly(star4(0, 0, 28 if f % 2 else 20, rng, 37 * f + 20)), YELLOW)
        c.paint(c.poly(blob(0, 0, 8, rng, 0.2, 3)), WHITE)
        frames.append(c)
    return frames


def bomb_blast(n):
    """炸彈爆炸（面向鏡頭）：白芯→紅橘黃火球撐開→黑煙一團團從後面冒上來蓋過火、火從煙的破洞露出來→
    煙往上升、破洞變大、撕成煙絲；碎片往外飛。"""
    tips = [(-100, 1.0), (-55, 0.6), (-12, 0.9), (38, 0.52), (95, 0.85), (150, 0.6), (198, 0.95), (250, 0.5)]
    smoke = [(0, -6, 21), (-23, 3, 15), (22, -1, 17), (-11, -27, 14), (16, -26, 11.5), (-32, -17, 9), (34, -18, 8)]
    holes = [(-2, -6, 13.5, 0.3), (-23, 2, 9, 0.45), (22, -2, 10, 0.4), (-11, -28, 8, 0.55), (16, -26, 7.5, 0.5)]
    shards = [(-80, 0.55, 3.6), (-30, 0.45, 2.8), (15, 0.55, 3.2), (160, 0.5, 3.4), (205, 0.45, 2.6), (255, 0.55, 3.0)]
    frames = []
    for f in range(n):
        c = Cel(256, 256, 2.56, 128, 150)
        rng = random.Random(12000 + f)
        if f <= 2:
            impact_frame(c, f, 8, PAL_FIRE, tips, 40, 121, shards)
        else:
            t = (f - 3) / (n - 4)
            g = 0.75 + 0.35 * ease(t * 1.5)
            rise = -16 * t
            shrink = 1 - 0.45 * max(0.0, (t - 0.55) / 0.45)
            # 火（在煙後面，前半段才有）：從破洞露出來
            if t < 0.55:
                c.paint(c.poly(burst(0, -6 + rise, retip(tips, rng, 34 * (1 - t), 20 * f), 15, rng)), ORANGE)
                c.paint(c.poly(burst(0, -6 + rise, retip(tips, rng, 22 * (1 - t), 20 * f + 30), 10, rng)), YELLOW)
            for i in sorted(range(len(smoke)), key=lambda k: smoke[k][1]):
                x, y, r = smoke[i]
                if t > 0.8 and i % 3 == f % 3:
                    continue
                lump(c, x * g + rng.uniform(-1, 1), y * g + rise * (1 + 0.08 * i), r * g * shrink * min(1.0, 0.6 + t * 2),
                     rng, SMOKE, SMOKE_SHADE, SMOKE_LIGHT)
            grow_holes(c, [(x * g, y * g + rise, r * 1.1, s - 0.25) for x, y, r, s in holes], t, rng)
            if t > 0.45:
                for i in range(5):
                    if (i + f) % 4 == 0:
                        continue
                    x = (-26, -10, 4, 17, 29)[i] * g
                    y = (-22, -34, -30, -33, -20)[i] * g + rise * 1.5
                    c.paint(c.poly(sliver(x, y, -90 + (-30, -8, 6, 18, 34)[i], 14 * (1.3 - t), 3.6 * (1.3 - t), 0.25)),
                            SMOKE if i % 2 else SMOKE_SHADE)
            # 碎片接著飛
            for i, (deg, far, size) in enumerate(shards):
                if t > 0.5:
                    break
                x, y = P(0, -4, 40 * (0.8 + far * t), deg)
                c.paint(c.poly(shard(x, y + 20 * t * t, deg + 60 * t, size * 2.2 * (1 - t), size * (1 - t), rng)),
                        (YELLOW, ORANGE, RED)[i % 3])
        frames.append(c)
    return frames


# ── 復活、撿東西、必殺球光環、風 ──────────────────────────────
TEAL, MINT, PALE = "20d6c7", "a6fcdb", "cdf7e2"


def respawn_shimmer(n):
    """復活光（面向鏡頭，錨點在腳下）：腳下幾彎青綠新月擴開→三條高矮不一的光帶從地面往上衝（不是一根整齊的柱子）→
    光帶變細、斷成一截一截往上漂→剩幾顆長短芒的小閃光。"""
    ribbons = [(-10, 0.72, 14, -0.05), (1, 1.0, 21, 0.03), (12, 0.6, 12, 0.07)]
    motes = [(-17, -30, 4), (15, -48, 5), (-10, -66, 6), (19, -22, 7), (4, -80, 8), (-20, -52, 9), (12, -70, 10)]
    frames = []
    for f in range(n):
        c = Cel(128, 128, 1.28, 64, 108)
        rng = random.Random(13000 + f)
        t = f / (n - 1)
        # 腳下的新月（斜看的橢圓）
        r = 8 + 26 * ease(min(1.0, f / 4), 2.2)
        gt = max(0.0, (f - 4) / (n - 5))
        if gt < 0.85:
            spans = [(-30 + 12 * f, 110), (120 + 12 * f, 70), (215 + 12 * f, 50)]
            c.paint(c.polys(arcs(0, 0, r, 9 * (1 - gt) + 2.4, spans, gt, rng, sy=0.34)), TEAL)
            c.paint(c.polys(arcs(0, 0, r - 1.5, 4.5 * (1 - gt) + 1.0, spans[:2], gt, rng, sy=0.34)), MINT)
        # 光帶：第 2～5 格衝上去，之後變細、斷開
        if 2 <= f <= n - 3:
            up = ease((f - 1) / 3.0, 2.0)
            thin = 1 - 0.7 * max(0.0, (f - 5) / (n - 8))
            lift = -10 * max(0, f - 5)
            for i, (x, hk, w, bend) in enumerate(ribbons):
                hgt = 92 * hk * up
                b = bend * (1 if f % 2 else -1)
                m = c.poly(sliver(x + rng.uniform(-1, 1), 2 + lift * (0.6 + 0.3 * i), -90, hgt, w * thin, b, 0.3))
                c.paint(m, TEAL if i != 1 else MINT)
                if i == 1:
                    c.paint(c.poly(sliver(x, -2 + lift * 0.8, -90, hgt * 0.8, w * thin * 0.45, b, 0.3)), WHITE)
                    c.paint(m & ~c.shift(m, -1.6, 0), TEAL)
            if f >= 6:
                # 斷成一截一截：橫著挖掉幾段，越後面挖越多
                for k in range(f - 4):
                    y = -8 - rng.uniform(0, 80)
                    c.cut(c.poly(sliver(-16, y, rng.uniform(-12, 12), 32, 3.5 + 1.2 * (f - 6), 0.0, 0.5)))
        for i, (x, y, start) in enumerate(motes):
            k = f - start
            if 0 <= k <= 3:
                c.paint(c.poly(star4(x, y - 5 * k, (4, 7, 5.5, 3)[k], rng, 25 * k + 15 * i)), WHITE if k < 3 else MINT)
        frames.append(c)
    return frames


def star_burst_pickup(n):
    """撿到東西（面向鏡頭）：白色小閃光→一顆四芒長短不一的黃色大閃光（白芯）→轉一個角度、中間破洞、
    旁邊兩彎新月→四顆小閃光往外飛（遠近不一，每格重畫換角度）、越來越小。"""
    small = [(-112, 1.0, 14), (-28, 0.8, 11), (58, 1.05, 12.5), (160, 0.85, 9.5)]
    frames = []
    for f in range(n):
        c = Cel(96, 96, 0.96, 48, 60)
        rng = random.Random(14000 + f)
        if f == 0:
            c.paint(c.poly(star4(0, 0, 15, rng, 10)), WHITE)
        elif f == 1:
            c.paint(c.poly(star4(1, 1, 40, rng, 0, 0.22)), AMBER)
            c.paint(c.poly(star4(0, 0, 34, rng, 4, 0.2)), YELLOW)
            c.paint(c.poly(star4(-1, -1, 17, rng, 15)), WHITE)
        elif f == 2:
            c.paint(c.poly(star4(1, 1, 43, rng, 24, 0.25)), AMBER)
            c.paint(c.poly(star4(0, 0, 36, rng, 30, 0.22)), YELLOW)
            c.cut(c.poly(blob(0, 0, 6.5, rng, 0.25, 3)))
            c.paint(c.polys(arcs(0, 0, 24, 5, [(-60, 80), (130, 60)], 0.0, rng)), LEMON)
        else:
            t = (f - 3) / (n - 4)
            r = 28 + 16 * ease(t)
            if t < 0.7:
                c.paint(c.polys(arcs(0, 0, r, 6.5 * (1 - t) + 1.6, [(-70 + 14 * f, 90), (95 + 14 * f, 55), (200 + 14 * f, 40)],
                                     t, rng)), AMBER if t > 0.3 else LEMON)
            for i, (deg, far, size) in enumerate(small):
                if t > 0.7 and (i + f) % 2:
                    continue
                d = 16 + 26 * far * ease(t, 1.8)
                x, y = P(0, 0, d, deg)
                s = size * (1 - 0.65 * t)
                c.paint(c.poly(star4(x + 0.8, y + 0.8, s * 1.15, rng, 33 * f + 40 * i, 0.3)), AMBER)
                c.paint(c.poly(star4(x, y, s, rng, 33 * f + 40 * i, 0.28)), YELLOW)
                if s > 5:
                    c.paint(c.poly(blob(x - 0.5, y - 0.5, s * 0.22, rng, 0.2, 3)), WHITE)
        frames.append(c)
    return frames


def orb_halo(n):
    """必殺球／三連斬的光環（面向鏡頭，會循環）：一圈長短不一的火焰尖刺，分四段顏色（琥珀、粉、紫、青），
    中間是空的（球身或角色擋在那裡）。每格尖刺整圈挪一點、長度重抽，裡面再墊一層奶油白短刺。"""
    base = [(0, 1.0), (31, 0.72), (58, 0.92), (97, 0.66), (128, 1.0), (166, 0.76), (201, 0.9), (236, 0.68),
            (262, 0.98), (301, 0.74), (332, 0.88)]
    colors = [AMBER, "e86a73", "bc4a9b", TEAL]
    frames = []
    for f in range(n):
        c = Cel(192, 192, 1.92, 96, 96)
        rng = random.Random(15000 + f)
        rot = 360.0 / len(base) * f / n * 2
        tips = retip(base, rng, 47, rot, 5, 0.12)
        outer = c.poly(burst(0, 0, tips, 35, rng, sharp=2.2))
        hh, ww = outer.shape
        yy, xx = np.mgrid[0:hh, 0:ww]
        ang = (np.degrees(np.arctan2(yy - hh / 2, xx - ww / 2)) + 360 + 40 - rot * 0.5) % 360
        for k, col in enumerate(colors):
            c.paint(outer & (ang >= 90 * k) & (ang < 90 * (k + 1)), col)
        c.paint(c.poly(burst(0, 0, retip(base[::2], rng, 33, rot + 14, 6, 0.12), 27, rng, sharp=2.0)), CREAM)
        c.cut(c.poly(blob(0, 0, 23.5, rng, 0.05, 5)))
        frames.append(c)
    return frames


def wind_streak(seed, layout):
    """風線（平鋪在空中，會循環）：一長一短兩道彎彎的尖條加一個小勾，奶油白裡夾一小截白；每格重畫、缺口換位置。
    layout：[(x, y, 長, 寬, 彎)]，風往 +x 吹。"""
    def draw(n):
        frames = []
        for f in range(n):
            c = Cel(256, 64, 2.56, 128, 32)
            rng = random.Random(seed * 100 + f)
            for i, (x, y, length, width, bend) in enumerate(layout):
                b = bend * rng.uniform(0.7, 1.3)
                m = c.poly(sliver(x + rng.uniform(-2, 2), y + rng.uniform(-0.6, 0.6), 0, length, width, b, 0.7))
                # 缺口：每格換位置
                gx = x + length * (0.25 + 0.5 * ((f + i) % 3) / 3.0)
                m &= ~c.poly(sliver(gx, y - 4, 70, 9, 2.2 + 0.4 * i, 0.0, 0.5))
                c.paint(m, CREAM)
                if i == 0:
                    c.paint(c.poly(sliver(x + length * 0.55, y + b * length * 0.6, 0, length * 0.3, width * 0.4, b, 0.6)) & m, WHITE)
            # 頭上的小勾
            hx, hy, hl = layout[0][0] + layout[0][2] - 4, layout[0][1], 9
            c.paint(c.poly(arc(hx, hy - 3.5, 3.5, -80, 120 + 20 * (f % 2), 1.6, rng)), CREAM)
            frames.append(c)
        return frames
    return draw


def ground_sketch(n):
    """一直顯示在地上的圈（落點圈、瞄準圈、炸彈預告圈、必殺球腳下的圈）用的手繪線（貼地、會循環）：
    白色，遊戲裡乘上呼叫的人給的顏色。幾段粗細不均的弧接成一圈、留四五個斷口，每格重畫、斷口挪位置；
    裡面再補兩小段重複描的線。圈線外緣在 47 單位（＝判定半徑，shaders/ring.gdshader 的 sketch 照這個對）。"""
    spans = [(-84, 96), (18, 62), (86, 84), (176, 58), (240, 34)]
    frames = []
    for f in range(n):
        c = Cel(256, 256, 2.56, 128, 128)
        rng = random.Random(16000 + f)
        for a0, span in spans:
            a0 += 23 * f + rng.uniform(-4, 4)
            c.paint(c.poly(arc(0, 0, 47, a0, a0 + span * rng.uniform(0.92, 1.02), rng.uniform(3.2, 5.2), rng,
                               ends=0.35, rag=0.35)), WHITE)
        for a0, span in [(40 + 31 * f, 30), (205 + 31 * f, 22)]:
            c.paint(c.poly(arc(0, 0, 41.5, a0, a0 + span, 1.7, rng, ends=0.5, rag=0.2)), WHITE)
        frames.append(c)
    return frames


# ── 規格表 ──────────────────────────────────────
# 名稱: (畫的函式, 格數, 每格毫秒, 錨點像素, 貼地)
EFFECTS = {
    "hit-spark": (hit_spark, 8, 50, (64, 64), False),
    "crit-hit": (crit_hit, 10, 55, (96, 80), False),
    "kill-burst": (kill_burst, 10, 45, (128, 128), False),
    "slam-burst": (slam_burst, 9, 45, (128, 128), True),
    "shockwave-ring": (shockwave_ring, 10, 55, (128, 128), True),
    "dust-puff": (dust_puff, 10, 65, (108, 100), False),
    "death-poof": (death_poof, 12, 65, (72, 84), False),
    "respawn-shimmer": (respawn_shimmer, 13, 65, (64, 108), False),
    "star-burst-pickup": (star_burst_pickup, 10, 60, (48, 60), False),
    # 以下是這次新增的（只有平塗版）
    "ring-cream": (ground_ring((CREAM, CREAM, WHITE), 8.0, 21, False), 8, 40, (96, 96), True),
    "ring-amber": (ground_ring((ORANGE, AMBER, YELLOW), 16.0, 22, True), 8, 40, (96, 96), True),
    "ring-red": (ground_ring((DEEP_RED, RED, ORANGE), 17.0, 23, True), 8, 40, (96, 96), True),
    "halo-amber": (halo((ORANGE, AMBER), 24), 4, 35, (64, 64), False),
    "halo-red": (halo((DEEP_RED, RED), 25), 4, 35, (64, 64), False),
    "bomb-blast": (bomb_blast, 13, 60, (128, 150), False),
    "fire-flame": (fire_flame, 6, 90, (48, 120), False),
    "fire-smoke": (fire_smoke, 9, 100, (48, 150), False),
    "fuse-spark": (fuse_spark, 4, 60, (24, 24), False),
    "orb-halo": (orb_halo, 6, 110, (96, 96), False),
    "ground-sketch": (ground_sketch, 4, 120, (128, 128), True),
    "wind-streak-a": (wind_streak(31, [(-46, -3, 92, 5.0, 0.05), (-30, 6, 48, 3.0, -0.04)]), 3, 110, (128, 32), False),
    "wind-streak-b": (wind_streak(32, [(-40, 3, 78, 4.2, -0.06), (-10, -6, 40, 2.6, 0.05)]), 3, 110, (128, 32), False),
    "wind-streak-c": (wind_streak(33, [(-44, 0, 60, 3.6, 0.08), (-20, 7, 62, 2.4, 0.03)]), 3, 110, (128, 32), False),
}
# 原本就有、要跟舊版對照的九種
OLD_EFFECTS = ["hit-spark", "crit-hit", "kill-burst", "slam-burst", "shockwave-ring", "dust-puff", "death-poof",
               "respawn-shimmer", "star-burst-pickup"]
SHEET_MAX_WIDTH = 2048

IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"
path="res://.godot/imported/{file}-{md5}.ctex"
metadata={{
"vram_texture": false
}}

[deps]

source_file="{res}"
dest_files=["res://.godot/imported/{file}-{md5}.ctex"]

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def write_import(png_path):
    """新圖沒有 .import 就照既有的格式寫一份（Lossless、不產生 mipmap）；已經有的不動（裡面有 Godot 給的 uid）。"""
    target = png_path + ".import"
    if os.path.exists(target):
        return
    res = "res://" + os.path.relpath(png_path, ROOT).replace("\\", "/")
    md5 = hashlib.md5(res.encode("utf-8")).hexdigest()
    with open(target, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(IMPORT_TEMPLATE.format(file=os.path.basename(png_path), md5=md5, res=res))


def build(name):
    """畫一種、拼成 sprite sheet、寫 manifest。回傳每格的圖。"""
    draw, count, ms, pivot, ground = EFFECTS[name]
    cels = draw(count)
    if len(cels) != count:
        raise RuntimeError(f"{name}：畫了 {len(cels)} 格，規格表寫 {count} 格")
    cell_w, cell_h = cels[0].w, cels[0].h
    per_row = max(1, SHEET_MAX_WIDTH // cell_w)
    rows = math.ceil(count / per_row)
    sheet = Image.new("RGBA", (cell_w * min(count, per_row), cell_h * rows), (0, 0, 0, 0))
    entries, cells = [], []
    for i, cel in enumerate(cels):
        if (cel.w, cel.h) != (cell_w, cell_h):
            raise RuntimeError(f"{name}：第 {i} 格大小不一樣")
        cell = cel.rgba()
        if cell.getbbox() is None:
            raise RuntimeError(f"{name}：第 {i} 格是空的")
        x, y = (i % per_row) * cell_w, (i // per_row) * cell_h
        sheet.paste(cell, (x, y))
        entries.append({
            "frame": i,
            "duration": {"numerator_ms": ms, "denominator": 1},
            "sheet": {"image": "sprite-sheet.png", "x": x, "y": y, "width": cell_w, "height": cell_h, "scale": 1},
        })
        cells.append(cell)
    manifest = {
        "schema": "pvfx.fx.export-manifest/1",
        "program": f"tools/art/draw_flat_vfx.py:{name}",
        "tier": "strict",
        "loop_mode": "none",
        "source_size": [cell_w, cell_h],
        "pivot": list(pivot),
        "frames": entries,
    }
    if ground:
        # 從正上方畫的：鋪在地上時不用再縱向拉長（卡通版素材是斜看的橢圓，呼叫的人給的 3.4 倍只給那邊用）。
        manifest["ground_stretch"] = 1.0
    out_dir = os.path.join(OUT, name)
    os.makedirs(out_dir, exist_ok=True)
    png = os.path.join(out_dir, "sprite-sheet.png")
    sheet.save(png)
    write_import(png)
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    print(f"{name}: {count} 格 x {ms} ms，一格 {cell_w}x{cell_h}，整張 {sheet.size[0]}x{sheet.size[1]}")
    return cells


def build_chips():
    """碎片粒子用的小圖：2×2 四種白色不規則尖片（遊戲裡乘上顏色）。不是序列圖，沒有 manifest。"""
    size = 48
    sheet = Image.new("RGBA", (size * 2, size * 2), (0, 0, 0, 0))
    rng = random.Random(77)
    shapes = [
        [(-34, 22), (30, -30), (38, -6), (-8, 34)],
        [(-30, -26), (36, -8), (-4, 8), (10, 36), (-36, 6)],
        [(-38, 6), (4, -36), (36, 30)],
        [(-26, -34), (34, -20), (20, 4), (38, 30), (-10, 20), (-36, 2)],
    ]
    for i, pts in enumerate(shapes):
        c = Cel(size, size, size / 100.0, size / 2, size / 2)
        c.paint(c.poly([(x + rng.uniform(-3, 3), y + rng.uniform(-3, 3)) for x, y in pts]), WHITE)
        sheet.paste(c.rgba(), ((i % 2) * size, (i // 2) * size))
    out_dir = os.path.join(OUT, "chips")
    os.makedirs(out_dir, exist_ok=True)
    png = os.path.join(out_dir, "chips.png")
    sheet.save(png)
    write_import(png)
    print(f"chips: 2x2，一格 {size}x{size}")
    return sheet


# ── 對照總表 ──────────────────────────────────────
ROW_H = 132
LABEL_W = 250
GAP = 6


def old_cells(name):
    """舊版（git HEAD）的每一格；貼地的兩種照遊戲裡的做法縱向拉長 3.4 倍。"""
    def show(path):
        return subprocess.run(["git", "show", f"HEAD:assets/flat/vfx/{name}/{path}"], cwd=ROOT, capture_output=True, check=True).stdout
    manifest = json.loads(show("manifest.json").decode("utf-8"))
    sheet = Image.open(io.BytesIO(show("sprite-sheet.png"))).convert("RGBA")
    cells = []
    for entry in manifest["frames"]:
        s = entry["sheet"]
        cell = sheet.crop((s["x"], s["y"], s["x"] + s["width"], s["y"] + s["height"]))
        if name in ("shockwave-ring", "slam-burst"):
            cell = cell.resize((cell.width, round(cell.height * 3.4)), Image.LANCZOS)
        cells.append(cell)
    ms = manifest["frames"][0]["duration"]["numerator_ms"] // manifest["frames"][0]["duration"]["denominator"]
    return cells, ms


def comparison(all_cells):
    font = ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", 17)
    small = ImageFont.truetype("C:/Windows/Fonts/msjh.ttc", 14)
    rows = []
    for name, cells in all_cells.items():
        if name in OLD_EFFECTS:
            old, ms = old_cells(name)
            rows.append((f"{name}", f"舊：{len(old)} 格 x {ms} ms", old, Image.LANCZOS))
        _, count, ms, _, ground = EFFECTS[name]
        note = f"新：{count} 格 x {ms} ms" + ("（貼地，俯視）" if ground else "")
        rows.append((name, note, cells, Image.LANCZOS))
    scaled = []
    for title, note, cells, how in rows:
        k = ROW_H / cells[0].height
        k = min(k, 400 / cells[0].width)
        scaled.append((title, note, [cell.resize((max(1, round(cell.width * k)), max(1, round(cell.height * k))), how)
                                     for cell in cells]))
    width = LABEL_W + max(sum(cell.width + GAP for cell in cells) for _, _, cells in scaled) + GAP
    height = sum(ROW_H + 2 * GAP for _ in scaled) + GAP
    img = Image.new("RGBA", (width, height), rgb(FLOOR) + (255,))
    pen = ImageDraw.Draw(img)
    y = GAP
    for title, note, cells in scaled:
        pen.text((10, y + ROW_H / 2 - 22), title, font=font, fill=rgb(CREAM))
        pen.text((10, y + ROW_H / 2 + 2), note, font=small, fill=rgb("221c1a"))
        x = LABEL_W
        for cell in cells:
            pen.rectangle((x - 1, y - 1, x + cell.width, y + ROW_H), outline=rgb("a08662"))
            img.alpha_composite(cell, (x, y + (ROW_H - cell.height) // 2))
            x += cell.width + GAP
        y += ROW_H + 2 * GAP
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    img.convert("RGB").save(PREVIEW)
    print(f"對照總表：{PREVIEW}（{width}x{height}）")


if __name__ == "__main__":
    built = {}
    for effect in EFFECTS:
        built[effect] = build(effect)
    build_chips()
    comparison(built)
