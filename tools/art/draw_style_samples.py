# 第三版畫風的風格樣板（多米 2026-12-17：卡通版 AI 味重、HD-2D 太雜亂；要大色塊、粗細一致的深色描邊、
# 明確亮暗面、大葉片草叢、簡單但有變化的地板、道具建築 UI 同一套顏色）。規格在 docs/畫風規格-第三版.md。
# 一張 1280x720 假遊戲畫面，同一個場景用三組色票各畫一次，再拼一張對比圖。只是樣板，不是遊戲素材。
# 用法：python tools/art/draw_style_samples.py
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from flat_lib import (STROKE, STROKE_THIN, Canvas, Mask, cel, circle, ellipse, heart_pts, label, line,
                      outlined, poly, rotate_pts, rrect, rrect_pts, text, text_width)
from PIL import Image, ImageDraw

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "素材原圖")
W, H = 1280, 720

# ── 角色色（四個方向共用，固定不變）────────────────────
SLIMES = {
    "green": ("5CDB75", "2E9E5B", "B4F2B0"),
    "red": ("F56166", "B8384F", "FFB3AE"),
    "blue": ("5C9EFA", "3461C4", "B5D6FF"),
    "yellow": ("FACC47", "D68A22", "FFECA3"),
}

# ── 三個色票方向（每個 18 色：描邊、奶油白、地板 4、草 3、牆 3、場外 2、琥珀 3、紫 3）──
PALETTES = {
    "A": {
        "name": "A 午後石板（暖灰亮地）",
        "ink": "2B2233", "cream": "FFF6E3",
        "floor": ("C4B6A6", "9E8F80", "DCD0C2"), "floor_var": "B8A998",
        "grass": ("2E8A80", "1E625C", "4CAFA0"),
        "wall": ("8F84A0", "6B6180", "B3A9C2"),
        "out": ("3B4668", "2C3552"),
        "amber": ("F29A3A", "BF6526", "FFC680"),
        "purple": ("9C6BDB", "6D45AB", "C9A3F5"),
    },
    "B": {
        "name": "B 青石夜色（冷調暗地）",
        "ink": "1A1828", "cream": "F3F0FF",
        "floor": ("5C6382", "474D6A", "737B9C"), "floor_var": "545B79",
        "grass": ("2C7D6E", "1D5A50", "44A08C"),
        "wall": ("B6AFC6", "8C85A1", "D6D1E3"),
        "out": ("1E2842", "151C31"),
        "amber": ("FFA04A", "CC6A2C", "FFCB88"),
        "purple": ("B47AEA", "8350C2", "D8B3FF"),
    },
    "C": {
        "name": "C 陶土庭院（接近舊卡通）",
        "ink": "2D1F25", "cream": "FFF2DC",
        "floor": ("B5785A", "8F5A44", "CC926F"), "floor_var": "A86E53",
        "grass": ("23806F", "175C52", "3BA28B"),
        "wall": ("E0C79F", "B99D76", "F3E3C4"),
        "out": ("1E3A4C", "142A38"),
        "amber": ("F5A13B", "C2672A", "FFCC80"),
        "purple": ("9C6BE0", "6D45AE", "C8A2F6"),
    },
}

SHADOW_ALPHA = 0.22


# ── 投影：場地座標 (u 左右 0~1, v 遠 0~近 1, h 高度) → 畫面 ─────────
def s_of(v):
    return 0.82 + 0.18 * v


def Y_of(v):
    return 205 + 555 * (0.85 * v + 0.15 * v * v)


def P(u, v, h=0.0):
    s = s_of(v)
    return (640 + (u - 0.5) * 1150 * s, Y_of(v) - h * s)


def face_u(u, v0, v1, h0, h1, n=16):
    """u 固定的直立面（左右牆的內側面）。"""
    vs = [v0 + (v1 - v0) * i / n for i in range(n + 1)]
    return [P(u, v, h0) for v in vs] + [P(u, v, h1) for v in reversed(vs)]


def face_v(v, u0, u1, h0, h1):
    return [P(u0, v, h0), P(u1, v, h0), P(u1, v, h1), P(u0, v, h1)]


def face_top(u0, u1, v0, v1, h, n=16):
    vs = [v0 + (v1 - v0) * i / n for i in range(n + 1)]
    return [P(u0, v, h) for v in vs] + [P(u1, v, h) for v in reversed(vs)]


# ── 場外 ───────────────────────────────────────
def draw_outside(cv, pal, rng):
    base, dark = pal["out"]
    for _ in range(70):
        x, y = rng.uniform(-40, W + 40), rng.uniform(-30, 260)
        if y > 140 and 170 < x < 1110:
            continue
        r = rng.uniform(16, 38)
        cv.paint(ellipse(x, y, r * 1.3, r), dark)
    for side in (0, 1):
        for _ in range(16):
            v = rng.uniform(0.1, 1.1)
            u = rng.uniform(-0.25, -0.07) if side == 0 else rng.uniform(1.07, 1.25)
            x, y = P(u, v)
            r = rng.uniform(14, 30) * s_of(v)
            cv.paint(ellipse(x, y, r * 1.3, r), dark)


# ── 地板：大石板 ──────────────────────────────────
def draw_floor(cv, pal, rng):
    base, dark, light = pal["floor"]
    var = pal["floor_var"]
    region = poly(face_top(0, 1, -0.02, 1.35, 0))  # 只鋪在兩道牆中間
    cv.paint(region, dark)  # 先鋪一層暗面當石縫
    gap_u, gap_v = 5 / 1150, 5 / 600
    rows = []
    v = -0.02
    while v < 1.35:
        dv = 0.13 + rng.uniform(-0.012, 0.012)
        rows.append((v, v + dv))
        v += dv
    slabs = []
    for ri, (v0, v1) in enumerate(rows):
        u = -0.06 - (0.1 if ri % 2 else 0.0) - rng.uniform(0, 0.05)
        while u < 1.06:
            du = rng.choice([0.17, 0.2, 0.23, 0.26])
            slabs.append((u, u + du, v0, v1))
            u += du
    for u0, u1, v0, v1 in slabs:
        pts = [P(u0 + gap_u, v0 + gap_v), P(u1 - gap_u, v0 + gap_v), P(u1 - gap_u, v1 - gap_v), P(u0 + gap_u, v1 - gap_v)]
        m = poly(pts).rounded(5) & region
        tone = var if rng.random() < 0.4 else base
        cv.paint(m, tone)
        cv.paint(m - m.shift(3, 3), light)  # 左上一條亮邊
        if rng.random() < 0.2:
            draw_crack(cv, pts, dark, rng, region)


def draw_crack(cv, pts, color, rng, region):
    (ax, ay), (bx, by), (cx_, cy_), (dx, dy) = pts
    def at(a, b):
        x0 = ax + (bx - ax) * a
        x1 = dx + (cx_ - dx) * a
        y0 = ay + (by - ay) * a
        y1 = dy + (cy_ - dy) * a
        return (x0 + (x1 - x0) * b, y0 + (y1 - y0) * b)
    a, b = rng.uniform(0.15, 0.4), 0.05
    p = [at(a, b)]
    for _ in range(3):
        a = min(0.92, max(0.08, a + rng.uniform(-0.15, 0.25)))
        b = min(0.85, b + rng.uniform(0.18, 0.3))
        p.append(at(a, b))
    cv.paint(line(p, STROKE_THIN) & region, color)
    if rng.random() < 0.6:
        q = p[1]
        cv.paint(line([q, (q[0] + rng.uniform(10, 22), q[1] + rng.uniform(-4, 6))], STROKE_THIN) & region, color)


# ── 牆與角柱 ───────────────────────────────────
WALL_H = 44
T_U, T_V = 0.04, 0.05


def seam(cv, a, b, color):
    cv.paint(line([a, b], STROKE_THIN), color)


def draw_walls(cv, pal):
    base, dark, light = pal["wall"]
    ink = pal["ink"]
    left_in = face_u(0, -T_V, 1.4, 0, WALL_H)
    left_top = face_top(-T_U, 0, -T_V, 1.4, WALL_H)
    right_in = face_u(1, -T_V, 1.4, 0, WALL_H)
    right_top = face_top(1, 1 + T_U, -T_V, 1.4, WALL_H)
    far_front = face_v(0, 0, 1, 0, WALL_H)
    far_top = [P(-T_U, -T_V, WALL_H), P(1 + T_U, -T_V, WALL_H), P(1 + T_U, 0, WALL_H), P(-T_U, 0, WALL_H)]

    far = poly(far_front) | poly(far_top)
    outlined(cv, far, ink)
    cv.paint(poly(far_front), base)
    cv.paint(poly(far_top), light)
    seam(cv, P(0, 0, WALL_H), P(1, 0, WALL_H), dark)
    seam(cv, P(0, 0, WALL_H / 2), P(1, 0, WALL_H / 2), dark)
    for i, u in enumerate([x / 100 for x in range(5, 100, 10)]):
        uu = u + (0.05 if i % 2 else 0)
        if 0.02 < uu < 0.98:
            seam(cv, P(uu, 0, WALL_H / 2 + 2), P(uu, 0, WALL_H - 2), dark)
        uu2 = u + (0 if i % 2 else 0.05)
        if 0.02 < uu2 < 0.98:
            seam(cv, P(uu2, 0, 2), P(uu2, 0, WALL_H / 2 - 2), dark)
    for u in [x / 100 for x in range(8, 100, 14)]:
        seam(cv, P(u, -T_V, WALL_H), P(u, 0, WALL_H), base)

    for inner, top, face_tone, u_in, u_out in ((left_in, left_top, dark, 0, -T_U), (right_in, right_top, base, 1, 1 + T_U)):
        sil = poly(inner) | poly(top)
        outlined(cv, sil, ink)
        cv.paint(poly(inner), face_tone)
        cv.paint(poly(top), light)
        joint = dark if face_tone == base else pal["ink"]
        seam(cv, P(u_in, -T_V, WALL_H), P(u_in, 1.4, WALL_H), dark if face_tone == base else base)
        mid = [P(u_in, -T_V + i * (1.4 + T_V) / 20, WALL_H / 2) for i in range(21)]
        cv.paint(line(mid, STROKE_THIN), joint if face_tone == base else ink_mix(pal))
        for i, v in enumerate([x / 100 for x in range(6, 140, 13)]):
            off = 0.065 if i % 2 else 0
            c = joint if face_tone == base else ink_mix(pal)
            seam(cv, P(u_in, v + off, WALL_H / 2 + 2), P(u_in, v + off, WALL_H - 2), c)
            seam(cv, P(u_in, v, 2), P(u_in, v, WALL_H / 2 - 2), c)
        for v in [x / 100 for x in range(10, 140, 16)]:
            seam(cv, P(u_in, v, WALL_H), P(u_out, v, WALL_H), base)


def ink_mix(pal):
    """暗面上的接縫：用描邊色，但只出現在暗面這一處（暗面上再壓暗面看不到）。"""
    return pal["ink"]


def draw_post(cv, pal, cu, cv_, side):
    base, dark, light = pal["wall"]
    ink = pal["ink"]
    a0, a1, b0, b1 = cu - 0.045, cu + 0.045, cv_ - 0.06, cv_ + 0.025
    body_h, cap_h0, cap_h1 = WALL_H + 30, WALL_H + 30, WALL_H + 40
    front = face_v(b1, a0, a1, 0, body_h)
    side_face = face_u(a1, b0, b1, 0, body_h, 4) if side == "left" else face_u(a0, b0, b1, 0, body_h, 4)
    e = 0.012
    c0, c1, d0, d1 = a0 - e, a1 + e, b0 - e, b1 + e
    cap_front = face_v(d1, c0, c1, cap_h0, cap_h1)
    cap_side = face_u(c1, d0, d1, cap_h0, cap_h1, 4) if side == "left" else face_u(c0, d0, d1, cap_h0, cap_h1, 4)
    cap_top = face_top(c0, c1, d0, d1, cap_h1, 4)
    body = poly(front) | poly(side_face)
    outlined(cv, body, ink)
    side_tone = dark if side == "left" else base
    cv.paint(poly(front), base)
    cv.paint(poly(side_face), side_tone)
    seam(cv, P(a1 if side == "left" else a0, b1, 1), P(a1 if side == "left" else a0, b1, body_h - 1), dark)
    # 正面徽記：琥珀菱形（跟問號箱、跳斬鈕同一個顏色）
    cx, cy = P(cu, b1, body_h * 0.48)
    am, amd, aml = pal["amber"]
    gem = poly([(cx, cy - 15), (cx + 13, cy), (cx, cy + 15), (cx - 13, cy)]).rounded(2.5)
    outlined(cv, gem, ink, STROKE_THIN)
    cel(cv, gem, am, amd, aml, 4, 3)
    cap = poly(cap_front) | poly(cap_side) | poly(cap_top)
    outlined(cv, cap, ink)
    cv.paint(poly(cap_front), base)
    cv.paint(poly(cap_side), side_tone)
    cv.paint(poly(cap_top), light)


# ── 草叢：5～7 片大葉子 ─────────────────────────────
def leaf_mask(bx, by, angle, L, Wd):
    pts = []
    n = 28
    for i in range(n + 1):
        t = i / n
        w = Wd * math.sin(math.pi * min(1, t * 1.02)) ** 0.7 * (1 - 0.25 * t)
        pts.append((bx + w / 2, by - t * L))
    for i in range(n, -1, -1):
        t = i / n
        w = Wd * math.sin(math.pi * min(1, t * 1.02)) ** 0.7 * (1 - 0.25 * t)
        pts.append((bx - w / 2, by - t * L))
    return poly(rotate_pts(pts, bx, by, angle)).rounded(3), rotate_pts([(bx, by - 0.08 * L), (bx, by - 0.72 * L)], bx, by, angle)


def draw_bush(cv, pal, x, y, R, n):
    base, dark, light = pal["grass"]
    ink = pal["ink"]
    cv.paint(ellipse(x, y + 4, R * 1.05, R * 0.38), ink, SHADOW_ALPHA)
    if n == 7:
        back = [(-42, 1.0), (-14, 1.08), (14, 1.08), (42, 1.0)]
        front = [(-68, 0.78), (0, 0.72), (68, 0.78)]
    else:
        back = [(-28, 1.0), (0, 1.1), (28, 1.0)]
        front = [(-60, 0.8), (60, 0.8)]
    for ang, k in back:
        m, rib = leaf_mask(x, y, ang, R * 1.25 * k, R * 0.62)
        outlined(cv, m, ink)
        cel(cv, m, dark, None, base, 0, 3)
        cv.paint(line(rib, STROKE_THIN), ink)
    for ang, k in front:
        m, rib = leaf_mask(x + ang * 0.12, y + 6, ang, R * 1.25 * k, R * 0.66)
        outlined(cv, m, ink)
        cel(cv, m, base, dark, light, 6, 3)
        cv.paint(line(rib, STROKE_THIN), dark)


# ── 史萊姆：三階明暗＋粗描邊 ─────────────────────────
def slime_mask(x, y, r):
    pts = []
    for i in range(120):
        t = 2 * math.pi * i / 120
        c, s = math.cos(t), math.sin(t)
        if s <= 0:  # 上半：圓頂
            px, py = r * c, r * 0.95 * s
        else:       # 下半：壓扁的底
            px, py = r * c * (1 + 0.08 * s), r * 0.38 * s
        pts.append((x + px, y - r * 0.38 + py))
    return poly(pts)


def draw_slime(cv, pal, x, y, r, color, mood):
    base, dark, light = SLIMES[color]
    ink, cream = pal["ink"], pal["cream"]
    cv.paint(ellipse(x + 2, y + 2, r * 1.12, r * 0.36), ink, SHADOW_ALPHA)
    sil = slime_mask(x, y, r)
    outlined(cv, sil, ink)
    cv.paint(sil, base)
    cv.paint(sil - sil.shift(-r * 0.3, -r * 0.24), dark)
    hl = ellipse(x - r * 0.42, y - r * 0.92, r * 0.3, r * 0.19, -30) & sil
    cv.paint(hl, light)
    cv.paint(circle(x - r * 0.66, y - r * 0.7, r * 0.08), cream)
    # 臉
    ey = y - r * 0.6
    for sx in (-1, 1):
        ex = x + sx * r * 0.3 + r * 0.06
        cv.paint(ellipse(ex, ey, r * 0.1, r * 0.15), ink)
        cv.paint(circle(ex - r * 0.03, ey - r * 0.06, r * 0.04), cream)
        if mood == "angry":
            cv.paint(line([(ex - sx * r * 0.16, ey - r * 0.32), (ex + sx * r * 0.1, ey - r * 0.2)], STROKE_THIN), ink)
    mx = x + r * 0.06
    if mood == "happy":
        cv.paint(line([(mx - r * 0.13, y - r * 0.33), (mx, y - r * 0.24), (mx + r * 0.13, y - r * 0.33)], STROKE_THIN), ink)
    elif mood == "angry":
        cv.paint(line([(mx - r * 0.1, y - r * 0.27), (mx + r * 0.1, y - r * 0.27)], STROKE_THIN), ink)
    else:
        cv.paint(ellipse(mx, y - r * 0.3, r * 0.06, r * 0.07), ink)


def name_and_hp(cv, pal, x, y_top, name, color, hp):
    ink, cream = pal["ink"], pal["cream"]
    label(cv, name, x, y_top - 22, 15, cream, ink)
    w, h = 46, 8
    bar = rrect(x - w / 2, y_top - 11, w, h, 4)
    outlined(cv, bar, ink, STROKE_THIN)
    cv.paint(bar, ink)
    cv.paint(rrect(x - w / 2, y_top - 11, w * hp, h, 4) & bar, SLIMES[color][0])


# ── 道具 ───────────────────────────────────────
def draw_itembox(cv, pal, x, y, s):
    am, amd, aml = pal["amber"]
    ink, cream = pal["ink"], pal["cream"]
    w, hf, ht = 64 * s, 50 * s, 18 * s
    cv.paint(ellipse(x + 3, y + 2, w * 0.62, 10 * s), ink, SHADOW_ALPHA)
    front = rrect(x - w / 2, y - hf, w, hf, 8)
    top = rrect(x - w / 2, y - hf - ht, w, ht + 8, 8)
    sil = front | top
    outlined(cv, sil, ink)
    cel(cv, front, am, amd, None, 6)
    cv.paint(top - front, aml)
    cv.paint(line([(x - w / 2 + 4, y - hf), (x + w / 2 - 4, y - hf)], STROKE_THIN), amd)
    # 框線與問號
    inner = rrect(x - w / 2 + 9, y - hf + 7, w - 18, hf - 14, 5)
    cv.paint(inner - inner.shrink(STROKE_THIN), amd)
    q = text("?", x, y - hf / 2 + 1, 34 * s)
    outlined(cv, q, ink, STROKE_THIN + 0.5)
    cv.paint(q, cream)


def bolt_pts(cx, cy, k):
    p = [(2, -11), (-6, 1), (-0.5, 1), (-3, 11), (6, -2), (0.5, -2), (3, -11)]
    return [(cx + a * k, cy + b * k) for a, b in p]


def draw_book(cv, pal, x, y, s, title):
    pu, pud, pul = pal["purple"]
    ink, cream = pal["ink"], pal["cream"]
    am, amd, aml = pal["amber"]
    ring = ellipse(x, y, 44 * s, 15 * s)
    cv.paint(ring, pul, 0.35)
    cv.paint(ring - ring.shrink(STROKE_THIN), pu)
    bw, bh = 40 * s, 50 * s
    cx, cy = x, y - bh * 0.62
    pages = poly(rrect_pts(cx + 5, cy + 4, bw, bh, 5, -10))
    cover = poly(rrect_pts(cx, cy, bw, bh, 5, -10))
    sil = pages | cover
    outlined(cv, sil, ink)
    cv.paint(pages, cream)
    cv.paint(pages - pages.shift(-3, -3), pal["floor"][2])
    for k in (1, 2):
        cv.paint(line(rotate_pts([(cx + bw / 2 + 1, cy - bh / 2 + 3 + k * 4), (cx + bw / 2 + 1, cy + bh / 2 + k * 4 - 6)], cx, cy, -10), 1.5), pal["floor"][1])
    cel(cv, cover, pu, pud, pul, 4, 3)
    spine = poly(rrect_pts(cx - bw / 2 + 5, cy, 8, bh - 4, 3, -10)) & cover
    cv.paint(spine, pud)
    bolt = poly(rotate_pts(bolt_pts(cx + 3, cy, 1.45 * s), cx, cy, -10)).rounded(0.8)
    outlined(cv, bolt, ink, STROKE_THIN)
    cel(cv, bolt, am, amd, aml, 2.5, 0)
    label(cv, title, x, y - bh * 1.3, 15, cream, ink)


def draw_mine(cv, pal, x, y, s):
    pu, pud, pul = pal["purple"]
    ink, cream = pal["ink"], pal["cream"]
    blobs = [(0, 0, 40, 15), (-26, 4, 20, 10), (24, 5, 22, 10), (6, -6, 26, 11), (-10, 8, 18, 8)]
    sil = Mask.empty()
    first = True
    for dx, dy, rx, ry in blobs:
        m = ellipse(x + dx * s, y + dy * s, rx * s, ry * s)
        sil = m if first else sil | m
        first = False
    sil = sil.rounded(2)
    outlined(cv, sil, ink)
    cv.paint(sil, pu)
    cv.paint(sil - sil.shift(-5, -4), pud)
    for dx, dy, rx, ry in [(-14, -4, 9, 3.5), (12, -6, 6, 2.5)]:
        cv.paint(ellipse(x + dx * s, y + dy * s, rx * s, ry * s), pul)
    # 冒泡
    for dx, dy, r in [(-4, -18, 6), (14, -24, 4)]:
        b = circle(x + dx * s, y + dy * s, r * s)
        outlined(cv, b, ink, STROKE_THIN)
        cel(cv, b, pu, pud, None, 2)
        cv.paint(circle(x + (dx - r * 0.35) * s, y + (dy - r * 0.35) * s, r * 0.3 * s), cream)


# ── HUD ───────────────────────────────────────
def heart(cv, pal, x, y, size, full=True, width=STROKE_THIN):
    base, dark, light = SLIMES["red"]
    m = poly(heart_pts(x, y, size))
    outlined(cv, m, pal["ink"], width)
    if full:
        cel(cv, m, base, dark, None, size * 0.12)
        cv.paint(ellipse(x - size * 0.22, y - size * 0.12, size * 0.1, size * 0.07, -30), light)
    else:
        cv.paint(m, pal["wall"][1])


def swords_icon(cv, pal, x, y, k):
    ink, cream = pal["ink"], pal["cream"]
    wb, wbd, wbl = pal["wall"]
    am, amd, aml = pal["amber"]
    for ang in (45, -45):
        blade = poly(rrect_pts(x, y - 3 * k, 5 * k, 22 * k, 2.5 * k, ang))
        guard = poly(rrect_pts(*rotate_pts([(x, y + 7 * k)], x, y, ang)[0], 12 * k, 3.5 * k, 1.5 * k, ang))
        grip = poly(rrect_pts(*rotate_pts([(x, y + 11 * k)], x, y, ang)[0], 3.5 * k, 7 * k, 1.5 * k, ang))
        sil = blade | guard | grip
        outlined(cv, sil, ink, STROKE_THIN)
        cv.paint(blade, wbl)
        cv.paint(guard | grip, am)


def crown_icon(cv, pal, x, y, k):
    am, amd, aml = pal["amber"]
    pts = [(-9, 5), (-10, -6), (-4.5, -1), (0, -8), (4.5, -1), (10, -6), (9, 5)]
    m = poly([(x + a * k, y + b * k) for a, b in pts]).rounded(0.8)
    outlined(cv, m, pal["ink"], STROKE_THIN)
    cel(cv, m, am, amd, aml, 2, 1.5)


def mini_slime(cv, pal, x, y, r, color):
    base, dark, light = SLIMES[color]
    sil = slime_mask(x, y + r * 0.45, r)
    outlined(cv, sil, pal["ink"], STROKE_THIN)
    cv.paint(sil, base)
    cv.paint(sil - sil.shift(-r * 0.3, -r * 0.24), dark)
    for sx in (-1, 1):
        cv.paint(ellipse(x + sx * r * 0.3 + r * 0.06, y - r * 0.15, r * 0.11, r * 0.16), pal["ink"])


def draw_hud(cv, pal):
    ink, cream = pal["ink"], pal["cream"]
    am, amd, aml = pal["amber"]
    # 左上：擊殺列＋愛心
    panel = rrect(16, 14, 360, 46, 23)
    cv.paint(panel, ink, 0.82)
    swords_icon(cv, pal, 42, 37, 1.0)
    label(cv, "擊殺 2 / 11", 66, 37, 22, cream, ink, anchor="lm")
    for i in range(4):
        heart(cv, pal, 236 + i * 34, 37, 26, full=i < 3)
    bar_bg = rrect(16, 68, 360, 12, 6)
    outlined(cv, bar_bg, ink, STROKE_THIN)
    cv.paint(bar_bg, ink)
    cv.paint(rrect(16, 68, 360 * 2 / 11, 12, 6) & bar_bg, am)
    cv.paint(rrect(16, 68, 360 * 2 / 11, 5, 3) & bar_bg, aml)
    # 中上：時間
    label(cv, "2:40", 640, 40, 44, cream, ink, STROKE)
    label(cv, "先拿 11 殺，或活到最後", 640, 76, 15, cream, ink)
    # 右上：排名
    rows = [("yellow", "小黃", 4, 4), ("red", "小紅", 2, 3), ("green", "你", 1, 4), ("blue", "小藍", 0, 2)]
    px, py, pw = 1010, 14, 256
    cv.paint(rrect(px, py, pw, 16 + 34 * len(rows), 18), ink, 0.82)
    for i, (col, name, kills, lives) in enumerate(rows):
        ry = py + 25 + i * 34
        label(cv, str(i + 1), px + 22, ry, 17, cream, ink)
        mini_slime(cv, pal, px + 54, ry, 12, col)
        if i == 0:
            crown_icon(cv, pal, px + 54, ry - 18, 0.85)
        label(cv, name, px + 76, ry, 17, SLIMES["green"][2] if name == "你" else cream, ink, anchor="lm")
        label(cv, f"{kills} 殺", px + 168, ry, 17, cream, ink, anchor="rm")
        heart(cv, pal, px + 196, ry + 1, 18)
        label(cv, str(lives), px + 214, ry, 17, cream, ink, anchor="lm")
    # 左下：搖桿（用牆的石色，UI 跟建築同一組顏色）
    wb, wbd, wbl = pal["wall"]
    jx, jy = 138, 598
    base = circle(jx, jy, 78)
    cv.paint(base, ink, 0.45)
    cv.paint(base - base.shrink(STROKE), ink)
    ring = circle(jx, jy, 62)
    cv.paint(ring - ring.shrink(STROKE_THIN), wbl, 0.5)
    knob = circle(jx + 10, jy - 6, 36)
    outlined(cv, knob, ink)
    cel(cv, knob, wb, wbd, wbl, 7, 5)
    # 右下：道具鈕（紫）＋跳斬鈕（琥珀）
    bx, by = 1158, 596
    btn = circle(bx, by, 70)
    outlined(cv, btn, ink)
    cel(cv, btn, am, amd, aml, 10, 7)
    inner = circle(bx, by, 56)
    cv.paint(inner - inner.shrink(STROKE_THIN), amd)
    label(cv, "跳斬", bx, by + 2, 30, cream, ink, STROKE)
    pu, pud, pul = pal["purple"]
    ix, iy = 1030, 652
    ib = circle(ix, iy, 40)
    outlined(cv, ib, ink)
    cel(cv, ib, pu, pud, pul, 7, 5)
    shield = poly([(ix - 13, iy - 18), (ix + 13, iy - 18), (ix + 13, iy - 4), (ix, iy + 10), (ix - 13, iy - 4)]).rounded(3)
    shield = shield.shift(0, 0)
    outlined(cv, shield, ink, STROKE_THIN)
    cel(cv, shield, wbl, wb, None, 3)
    label(cv, "道具", ix, iy + 24, 14, cream, ink)


# ── 整個場景 ────────────────────────────────────
def render(key):
    pal = PALETTES[key]
    rng = random.Random(1217)
    cv = Canvas(W, H, pal["out"][0])
    draw_outside(cv, pal, rng)
    draw_floor(cv, pal, random.Random(42))
    draw_walls(cv, pal)
    draw_post(cv, pal, 0.0, 0.0, "left")
    draw_post(cv, pal, 1.0, 0.0, "right")

    # 地上平貼的東西先畫
    mx, my = P(0.43, 0.86)
    draw_mine(cv, pal, mx, my, s_of(0.86))

    things = [
        (0.24, 0.62, "bush7"), (0.8, 0.2, "bush5"),
        (0.47, 0.54, "slime_green"), (0.68, 0.74, "slime_red"),
        (0.86, 0.5, "slime_blue"), (0.32, 0.26, "slime_yellow"),
        (0.58, 0.2, "box"), (0.12, 0.36, "book"),
    ]
    tags = []
    for u, v, kind in sorted(things, key=lambda t: t[1]):
        x, y = P(u, v)
        s = s_of(v)
        if kind == "bush7":
            draw_bush(cv, pal, x, y, 92 * s, 7)
        elif kind == "bush5":
            draw_bush(cv, pal, x, y, 70 * s, 5)
        elif kind.startswith("slime"):
            col = kind.split("_")[1]
            mood = {"green": "happy", "red": "angry", "blue": "plain", "yellow": "plain"}[col]
            r = 34 * s
            draw_slime(cv, pal, x, y, r, col, mood)
            name = {"green": "你", "red": "小紅", "blue": "小藍", "yellow": "小黃"}[col]
            hp = {"green": 0.8, "red": 0.55, "blue": 1.0, "yellow": 0.35}[col]
            tags.append((x, y - r * 1.3, name, col, hp))
        elif kind == "box":
            draw_itembox(cv, pal, x, y, s)
        elif kind == "book":
            draw_book(cv, pal, x, y, s, "震盪跳斬")
    for x, y, name, col, hp in tags:
        name_and_hp(cv, pal, x, y, name, col, hp)
    draw_hud(cv, pal)
    return cv.image()


def swatches(pal, w):
    """對比圖用的色票條。"""
    cols = [pal["ink"], pal["cream"], *pal["floor"], pal["floor_var"], *pal["grass"], *pal["wall"], *pal["out"],
            *pal["amber"], *pal["purple"]]
    h = 34
    im = Image.new("RGB", (w, h), "#" + pal["ink"])
    d = ImageDraw.Draw(im)
    cw = w / len(cols)
    for i, c in enumerate(cols):
        d.rectangle([round(i * cw) + 2, 4, round((i + 1) * cw) - 3, h - 5], fill="#" + c)
    return im


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    shots = {}
    for key in PALETTES:
        im = render(key)
        path = os.path.join(OUT_DIR, f"第三版樣板_{key}.png")
        im.save(path)
        shots[key] = im
        print("寫出", path)
    # 對比圖：三張由上往下排，每張上面標名字、下面一條色票
    cw, ch = 960, 540
    head, sw = 52, 34
    sheet = Image.new("RGB", (cw, (head + ch + sw + 16) * len(shots)), "#1b1a24")
    d = ImageDraw.Draw(sheet)
    from flat_lib import font
    f = font("Heavy", 26)
    f = f.font_variant(size=26)
    y = 0
    for key, im in shots.items():
        d.text((16, y + 12), PALETTES[key]["name"], font=f, fill="#f3f0e8")
        sheet.paste(im.resize((cw, ch), Image.LANCZOS), (0, y + head))
        sheet.paste(swatches(PALETTES[key], cw), (0, y + head + ch))
        y += head + ch + sw + 16
    path = os.path.join(OUT_DIR, "第三版樣板對比.png")
    sheet.save(path)
    print("寫出", path)


if __name__ == "__main__":
    main()
