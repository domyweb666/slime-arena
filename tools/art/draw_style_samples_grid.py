# 第四版風格樣板：草方塊＋可破壞木箱（多米 2026-12-17 看實機：大葉草叢像多肉；要細長尖草葉、前後層次、
# 外輪廓不規則、從正上方也看得出是草、深青綠／草綠／亮綠三層，可以像荒野亂鬥那樣一格一格的草方塊；
# 也想看可以踩爛、掉道具的立體箱子擺在場上的樣子）。同一天追加：地板改素色（幾乎單一陶土色、只有兩大片很淡的色塊
# 和三道淡裂痕）、圍牆與角柱改成一塊一塊獨立的方塊。
# 只是樣板，不是遊戲素材。史萊姆、技能書、地雷、問號箱、HUD 沿用 draw_style_samples.py（那支不改）。
# 用法：python tools/art/draw_style_samples_grid.py
#   產出 素材原圖/第四版樣板_草方塊箱子.png、素材原圖/第四版樣板_對照.png
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from flat_lib import STROKE, STROKE_THIN, Canvas, Mask, circle, font, line, outlined, poly, rotate_pts
import numpy as np
from PIL import Image, ImageDraw

from draw_style_samples import (OUT_DIR, PALETTES, SHADOW_ALPHA, H, P, W, draw_book, draw_hud, draw_itembox, draw_mine,
                                draw_outside, draw_slime, name_and_hp, s_of)

# ── 新加的草色（避開玩家綠 #5CDB75：草綠偏暗、亮綠偏青）────────────
GRASS_DEEP = "175C52"   # 深青綠：草方塊頂面的底色、正面、草叢之間的陰影（= 色票草的暗面）
GRASS_BACK = "23806F"   # 深青綠：後排草葉、正面垂下來的葉子（= 色票草的本色）
GRASS_MID = "3E9A5E"    # 草綠（新）：前排草葉主體
GRASS_TIP = "8FDBA6"    # 亮綠（新）：葉尖、朝左上受光的葉子

# ── 格子：12 欄（一格 = 場地寬的 1/12），一列 0.13（跟第三版石板一列一樣高）─────
COLS = 12
CELL_U = 1 / COLS
CELL_V = 0.13
GRASS_H = 22      # 草方塊本體多高（畫面像素，近大遠小再乘 s）
CRATE_H = 42      # 木箱一層多高
CRATE_INSET = 0.12  # 木箱比一格小一圈（每邊縮幾成）


def cell_rect(c, r):
    return c * CELL_U, (c + 1) * CELL_U, r * CELL_V, (r + 1) * CELL_V


# ── 草葉 ──────────────────────────────────────
def blade_pts(bx, by, L, w, ang, bend=0.0, t0=0.0, n=10):
    """一片尖草葉：從 (bx,by) 往 ang 方向（0 = 朝上，正 = 往右倒）長 L，底寬 w，尖端收成一點。
    bend 是往旁邊彎多少（L 的幾成）。t0 > 0 只取葉子 t0 以上那一段（畫葉尖用）。"""
    a = math.radians(ang)
    dx, dy = math.sin(a), -math.cos(a)
    px, py = math.cos(a), math.sin(a)
    left, right = [], []
    for i in range(n + 1):
        t = t0 + (1 - t0) * i / n
        cx = bx + dx * L * t + px * bend * L * t * t
        cy = by + dy * L * t + py * bend * L * t * t
        hw = w / 2 * (1 - t) ** 0.85
        left.append((cx - px * hw, cy - py * hw))
        right.append((cx + px * hw, cy + py * hw))
    return left + right[::-1]


def union_all(masks):
    """很多個形狀一次合起來（比一個一個 | 快）。"""
    X0 = min(m.x0 for m in masks)
    Y0 = min(m.y0 for m in masks)
    X1 = max(m.x1 for m in masks)
    Y1 = max(m.y1 for m in masks)
    a = np.zeros((Y1 - Y0, X1 - X0), np.uint8)
    for m in masks:
        sl = a[m.y0 - Y0:m.y1 - Y0, m.x0 - X0:m.x1 - X0]
        np.maximum(sl, m.a, out=sl)
    return Mask(X0, Y0, a)


def tuft(rng, bx, by, s, k, lean, tone):
    """一小叢 3～5 片尖草葉，底部散開（不是從同一點放射）。tone：lit 受光／mid／shade 背光。
    回傳 [(排序 y, 葉子形狀, 顏色)]（葉尖另外一筆）。"""
    out = []
    n = rng.choice([3, 4, 4, 5])
    for i in range(n):
        f = (i / (n - 1)) * 2 - 1
        ang = f * 30 + rng.uniform(-12, 12) + lean
        L = (22 + rng.uniform(-3, 5)) * s * k * (1.0 - 0.22 * abs(f))
        w = rng.uniform(7.0, 8.5) * s
        x = bx + f * 7 * s + rng.uniform(-2, 2)
        bend = rng.uniform(0.04, 0.14) * (1 if ang > 0 else -1)
        back = i % 2 == 0 and n > 3  # 一叢裡隔一片放後面，顏色深一階
        y = by + (0 if back else 0.5)
        if tone == "shade":
            body, tip = GRASS_BACK, None
        elif tone == "mid":
            body, tip = (GRASS_BACK, None) if back else (GRASS_MID, None)
        else:
            body, tip = (GRASS_MID, None) if back else (GRASS_MID, GRASS_TIP if ang < 14 else None)
        out.append((y, poly(blade_pts(x, by, L, w, ang, bend)), body))
        if tip:
            out.append((y + 0.01, poly(blade_pts(x, by, L, w, ang, bend, t0=0.55)), tip))
    return out


def grass_cell(rng, c, r, cs):
    """一格草方塊：頂面＋朝鏡頭的正面（＋露出來的側面），頂面四周長一圈往外翹的尖草葉（後緣最高），
    中間幾叢深色細葉。回傳 (這格的外形, 上色步驟[(形狀, 顏色)])。"""
    u0, u1, v0, v1 = cell_rect(c, r)
    du, dv = u1 - u0, v1 - v0
    hh = GRASS_H
    s = s_of((v0 + v1) / 2)
    uc = (u0 + u1) / 2
    top = poly([P(u0, v0, hh), P(u1, v0, hh), P(u1, v1, hh), P(u0, v1, hh)])
    front = poly([P(u0, v1, 0), P(u1, v1, 0), P(u1, v1, hh), P(u0, v1, hh)])
    side = None
    if uc < 0.5 and (c + 1, r) not in cs:
        side = poly([P(u1, v0, 0), P(u1, v1, 0), P(u1, v1, hh), P(u1, v0, hh)])
    if uc > 0.5 and (c - 1, r) not in cs:
        side = poly([P(u0, v0, 0), P(u0, v1, 0), P(u0, v1, hh), P(u0, v0, hh)])

    crown, crown_tips = [], []
    # 後緣：一排往上的尖葉，中間高、兩頭低，兩頭往外倒
    n = 8
    for i in range(n):
        t = (i + 0.5 + rng.uniform(-0.3, 0.3)) / n
        x, y = P(u0 + du * t, v0 + dv * 0.2, hh)
        dome = 1 - abs(t - 0.5) * 1.3
        ang = (t - 0.5) * 70 + rng.uniform(-14, 14)
        L = (14 + 12 * dome + rng.uniform(-3, 4)) * s
        w = rng.uniform(7.5, 9) * s
        bend = rng.uniform(0.05, 0.15) * (1 if ang > 0 else -1)
        crown.append(blade_pts(x, y, L, w, ang, bend))
        if t < 0.7:  # 光從左上來：左邊大半的葉尖亮
            crown_tips.append(blade_pts(x, y, L, w, ang, bend, t0=0.55))
    # 左右兩邊：往外斜上翹
    for sgn, uu in ((-1, u0 + du * 0.1), (1, u1 - du * 0.1)):
        for j in range(3):
            fv = (j + 0.6) / 3.4 + rng.uniform(-0.05, 0.05)
            x, y = P(uu, v0 + dv * fv, hh)
            ang = sgn * rng.uniform(38, 62)
            L = rng.uniform(13, 19) * s
            w = rng.uniform(7, 8.5) * s
            crown.append(blade_pts(x, y, L, w, ang, sgn * 0.08))
            if sgn < 0:
                crown_tips.append(blade_pts(x, y, L, w, ang, sgn * 0.08, t0=0.55))
    # 頂面：3 排 x 3 叢尖草葉，左上受光（亮綠葉尖）、右下背光（深青綠）
    tufts = []
    for j, fv0 in enumerate((0.16, 0.42, 0.68, 0.93)):
        for i, fu0 in enumerate((0.17, 0.5, 0.83)):
            fu = fu0 + rng.uniform(-0.05, 0.05)
            fv = fv0 + rng.uniform(-0.03, 0.03)
            if j % 2:
                fu += 0.08
            x, y = P(u0 + du * fu, v0 + dv * fv, hh)
            light = (0.5 - fu) + (0.5 - fv)
            tone = "lit" if light > 0.1 else ("shade" if light < -0.45 else "mid")
            mound = 1 - min(1, math.hypot(fu - 0.5, fv - 0.5) / 0.55)
            tufts += tuft(rng, x, y, s, 0.8 + 0.35 * mound, (fu - 0.5) * 30, tone)
    tufts.sort(key=lambda t: t[0])

    hang, spikes = [], []
    if (c, r + 1) not in cs:
        for i in range(7):
            t = (i + 0.5 + rng.uniform(-0.3, 0.3)) / 7
            x, y = P(u0 + du * t, v1, hh + 2)
            dome = 1 - abs(t - 0.5) * 1.4
            hang.append(blade_pts(x, y, (8 + 7 * dome) * s, 8 * s, 180 + rng.uniform(-22, 22)))
        for i in range(5):
            t = (i + 0.5 + rng.uniform(-0.3, 0.3)) / 5
            x, y = P(u0 + du * t, v1 + 0.008, 0)
            spikes.append(blade_pts(x, y + 1, rng.uniform(9, 13) * s, 6.5 * s, rng.uniform(-28, 28)))

    crown_m = union_all([poly(b) for b in crown])
    head = union_all([top, crown_m] + [t[1] for t in tufts])
    parts = [front] + ([side] if side is not None else []) + [poly(b) for b in hang + spikes]
    sil = union_all([head] + parts)
    steps = [(front, GRASS_DEEP)]
    if side is not None:
        steps.append((side, GRASS_DEEP))
    steps += [(poly(b), GRASS_BACK) for b in spikes]
    steps += [(poly(b), GRASS_BACK) for b in hang]
    steps.append((top, GRASS_DEEP))
    steps.append((crown_m, GRASS_MID))
    steps += [(poly(b), GRASS_TIP) for b in crown_tips]
    steps += [(m, col) for _, m, col in tufts]
    return sil, steps


class GrassGroup:
    """一組草方塊：cells 是 [(欄, 列)]。一格一格由後往前、由左往右疊，格跟格之間一條 2 像素描邊色細線，
    整組外圍 3 像素描邊色。分「列」畫（draw_row），史萊姆、箱子才能夾在兩列中間（前一列擋不到、後一列擋得到）。"""

    def __init__(self, pal, cells, rng):
        self.pal = pal
        self.cells = cells
        cs = set(cells)
        order = sorted(cells, key=lambda cr: (cr[1], cr[0]))
        self.built = {cr: grass_cell(rng, cr[0], cr[1], cs) for cr in order}
        self.order = order
        self.sil = union_all([b[0] for b in self.built.values()])
        self.done = None  # 已經畫過的格子合起來的形狀

    def rows(self):
        return sorted({r for _, r in self.cells})

    def draw_row(self, cv, r):
        ink = self.pal["ink"]
        if self.done is None:
            shadow = union_all([poly([P(u0, v0), P(u1, v0), P(u1, v1), P(u0, v1)]).shift(7, 4)
                                for u0, u1, v0, v1 in (cell_rect(c, rr) for c, rr in self.cells)])
            cv.paint(shadow, ink, SHADOW_ALPHA)
        row = [cr for cr in self.order if cr[1] == r]
        row_sil = union_all([self.built[cr][0] for cr in row])
        outline = row_sil.grow(STROKE)
        if self.done is not None:
            outline = outline - self.done
        cv.paint(outline, ink)
        for cr in row:
            sil, steps = self.built[cr]
            cv.paint(sil.grow(STROKE_THIN) & self.sil, ink)
            for m, col in steps:
                cv.paint(m, col)
        self.done = row_sil if self.done is None else self.done | row_sil


def convex_hull(pts):
    pts = sorted(set((round(x, 3), round(y, 3)) for x, y in pts))
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, hi = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0:
            hi.pop()
        hi.append(p)
    return lo[:-1] + hi[:-1]


# ── 木箱 ──────────────────────────────────────
def quad_at(A, B, C, D):
    """四邊形 ABCD（A 後左、B 後右、C 前右、D 前左）上的雙線性座標 → 畫面點。"""
    def f(fu, fv):
        x0, y0 = A[0] + (B[0] - A[0]) * fu, A[1] + (B[1] - A[1]) * fu
        x1, y1 = D[0] + (C[0] - D[0]) * fu, D[1] + (C[1] - D[1]) * fu
        return x0 + (x1 - x0) * fv, y0 + (y1 - y0) * fv
    return f


def crate_panel(cv, f, frame_u, frame_v, panel_col, brace_col, seam_col, n_planks, brace_dir=1):
    """在一個面上畫木箱的面板：外框（留原色）、裡面幾條橫板、一條斜撐。f 是 quad_at 回傳的座標函式。"""
    pu0, pu1, pv0, pv1 = frame_u, 1 - frame_u, frame_v, 1 - frame_v
    panel = poly([f(pu0, pv0), f(pu1, pv0), f(pu1, pv1), f(pu0, pv1)])
    cv.paint(panel.grow(STROKE_THIN), seam_col)
    cv.paint(panel, panel_col)
    for i in range(1, n_planks):
        fv = pv0 + (pv1 - pv0) * i / n_planks
        cv.paint(line([f(pu0, fv), f(pu1, fv)], STROKE_THIN) & panel, seam_col)
    bw = 0.13  # 斜撐寬（佔面板寬的幾成）
    if brace_dir > 0:  # 左下 → 右上
        pts = [f(pu0, pv1 - 0.001), f(pu0, pv1 - bw * 2.2), f(pu1 - bw, pv0), f(pu1, pv0), f(pu1, pv0 + bw * 2.2), f(pu0 + bw, pv1)]
    else:
        pts = [f(pu0, pv0), f(pu0 + bw, pv0), f(pu1, pv1 - bw * 2.2), f(pu1, pv1), f(pu1 - bw, pv1), f(pu0, pv0 + bw * 2.2)]
    brace = poly(pts) & panel
    cv.paint(brace.grow(STROKE_THIN) & panel, seam_col)
    cv.paint(brace, brace_col)


def crate_box_faces(u0, u1, v0, v1, h0, h1):
    top = [P(u0, v0, h1), P(u1, v0, h1), P(u1, v1, h1), P(u0, v1, h1)]
    front = [P(u0, v1, h1), P(u1, v1, h1), P(u1, v1, h0), P(u0, v1, h0)]  # 後左、後右、前右、前左 → 上左、上右、下右、下左
    uc = (u0 + u1) / 2
    su = u1 if uc < 0.5 else u0
    side = [P(su, v0, h0), P(su, v1, h0), P(su, v1, h1), P(su, v0, h1)]
    return top, front, side, uc < 0.5


def crate(cv, pal, c, r, level=0):
    """一個木箱：一格大小（縮一圈），level 0 放地上、1 疊在上面。
    頂面亮、正面本色、朝右的側面暗（右半場的箱子看到的是朝左的側面，用本色）。外框留亮、面板深一階、斜撐亮，四角琥珀角鐵。"""
    ink = pal["ink"]
    wb, wd, wl = pal["wall"]
    am, amd, aml = pal["amber"]
    u0, u1, v0, v1 = cell_rect(c, r)
    du, dv = (u1 - u0) * CRATE_INSET, (v1 - v0) * CRATE_INSET
    u0, u1, v0, v1 = u0 + du, u1 - du, v0 + dv * 0.6, v1 - dv * 1.4
    h0, h1 = level * CRATE_H, (level + 1) * CRATE_H
    s = s_of(v1)
    if level == 0:
        cv.paint(poly([P(u0, v0), P(u1, v0), P(u1, v1), P(u0, v1)]).shift(8, 4), ink, SHADOW_ALPHA)
    top, front, side, right_side = crate_box_faces(u0, u1, v0, v1, h0, h1)
    sil = poly(top) | poly(front) | poly(side)
    outlined(cv, sil, ink)
    cv.paint(poly(side), wd if right_side else wb)
    cv.paint(poly(top), wl)
    cv.paint(poly(front), wb)
    # 側面：中間一條板縫
    a, b = P(side[0][0] and (u1 if right_side else u0), v0, (h0 + h1) / 2), P((u1 if right_side else u0), v1, (h0 + h1) / 2)
    cv.paint(line([a, b], STROKE_THIN), ink if right_side else wd)
    # 頂面、正面的面板
    crate_panel(cv, quad_at(*top), 0.12, 0.15, wb, wl, wd, 3, -1)
    crate_panel(cv, quad_at(*front), 0.12, 0.17, wd, wb, ink, 2, 1)
    # 正面上緣一條 2px 暗線（頂面跟正面的交界）
    cv.paint(line([front[0], front[1]], STROKE_THIN), wd)
    # 角鐵：正面四角
    (x0, y0), (x1, _), (_, y1) = front[0], front[1], front[2]
    k = 10 * s
    fm = poly(front)
    for cx_, cy_, sx, sy in ((x0, y0, 1, 1), (x1, y0, -1, 1), (x0, y1, 1, -1), (x1, y1, -1, -1)):
        m = poly([(cx_, cy_), (cx_ + sx * k, cy_), (cx_ + sx * k, cy_ + sy * k * 0.42), (cx_ + sx * k * 0.42, cy_ + sy * k * 0.42),
                  (cx_ + sx * k * 0.42, cy_ + sy * k), (cx_, cy_ + sy * k)]) & fm
        cv.paint(m, am)
        cv.paint(m - m.shift(sx * 1.2, sy * 1.2), amd)


# ── 被踩扁的木箱：箱蓋壓扁平躺在地上（裂成鋸齒邊）、碎板散一圈，問號箱從裡面彈出來 ─────────
def smashed_crate(cv, pal, c, r, rng):
    ink, cream = pal["ink"], pal["cream"]
    wb, wd, wl = pal["wall"]
    am, amd, aml = pal["amber"]
    u0, u1, v0, v1 = cell_rect(c, r)
    du, dv = (u1 - u0) * 0.06, (v1 - v0) * 0.06
    u0, u1, v0, v1 = u0 + du, u1 - du, v0 + dv, v1 - dv
    uc, vc = (u0 + u1) / 2, (v0 + v1) / 2
    x, y = P(uc, vc)
    s = s_of(vc)

    def draw_shard(m):
        outlined(cv, m, ink, STROKE_THIN)
        cv.paint(m, wb)
        cv.paint(m - m.shift(-1.5, -2), wd)

    # 碎板：散在四周、平貼地上
    shards = []
    for i in range(8):
        a = i / 8 * 2 * math.pi + rng.uniform(-0.25, 0.25)
        d = rng.uniform(60, 72) * s
        sx, sy = x + math.cos(a) * d, y + math.sin(a) * d * 0.5
        ang = math.degrees(a) * 0.4 + rng.uniform(-25, 25)
        shards.append((sy, poly(rotate_pts(jagged_plank(sx, sy, rng.uniform(22, 30) * s, 8 * s, rng), sx, sy, ang))))
    for _, m in sorted(shards, key=lambda t: t[0]):
        if _ < y:
            draw_shard(m)
    # 壓扁的箱蓋：一格大的板子平躺，四邊鋸齒，有外框、橫板、斜撐（一看就是木箱的那一面）
    n = 6
    edge = []
    for i in range(n):
        edge.append((u0 + (u1 - u0) * i / n, v0 + rng.uniform(0, 0.12) * (v1 - v0)))
    for i in range(n):
        edge.append((u1 - rng.uniform(0, 0.1) * (u1 - u0), v0 + (v1 - v0) * i / n))
    for i in range(n):
        edge.append((u1 - (u1 - u0) * i / n, v1 - rng.uniform(0, 0.12) * (v1 - v0)))
    for i in range(n):
        edge.append((u0 + rng.uniform(0, 0.1) * (u1 - u0), v1 - (v1 - v0) * i / n))
    lid = poly([P(u, v, 3) for u, v in edge])
    cv.paint(lid.shift(6, 3), ink, SHADOW_ALPHA)
    outlined(cv, lid, ink)
    cv.paint(lid, wl)
    lid_quad = [P(u0, v0, 3), P(u1, v0, 3), P(u1, v1, 3), P(u0, v1, 3)]
    f = quad_at(*lid_quad)
    pu0, pu1, pv0, pv1 = 0.16, 0.84, 0.18, 0.82
    panel = poly([f(pu0, pv0), f(pu1, pv0), f(pu1, pv1), f(pu0, pv1)]) & lid
    cv.paint(panel.grow(STROKE_THIN) & lid, wd)
    cv.paint(panel, wb)
    for i in (1, 2):
        fv = pv0 + (pv1 - pv0) * i / 3
        cv.paint(line([f(pu0, fv), f(pu1, fv)], STROKE_THIN) & panel, wd)
    brace = poly([f(pu0, pv0), f(pu0 + 0.13, pv0), f(pu1, pv1 - 0.28), f(pu1, pv1), f(pu1 - 0.13, pv1), f(pu0, pv0 + 0.28)]) & panel
    cv.paint(brace.grow(STROKE_THIN) & panel, wd)
    cv.paint(brace, wl)
    # 一道裂開的縫
    crack = [f(0.42, 0.0), f(0.5, 0.3), f(0.44, 0.55), f(0.55, 0.8), f(0.5, 1.0)]
    cv.paint(line(crack, STROKE).grow(0.5) & lid, ink)
    # 角鐵掉在旁邊
    for fu, fv in ((-0.08, 1.05), (1.1, 0.15)):
        cx_, cy_ = f(fu, fv)
        k = 9 * s
        m = poly([(cx_, cy_), (cx_ + k, cy_), (cx_ + k, cy_ + k * 0.42), (cx_ + k * 0.42, cy_ + k * 0.42), (cx_ + k * 0.42, cy_ + k), (cx_, cy_ + k)])
        outlined(cv, m, ink, STROKE_THIN)
        cv.paint(m, am)
    for _, m in sorted(shards, key=lambda t: t[0]):
        if _ >= y:
            draw_shard(m)
    # 飛起來的兩塊
    for dx, dy, ang in ((-62, -60, -40), (64, -48, 32)):
        px, py = x + dx * s, y + dy * s
        m = poly(rotate_pts(jagged_plank(px, py, 26 * s, 8 * s, rng), px, py, ang))
        outlined(cv, m, ink, STROKE_THIN)
        cv.paint(m, wl)
        cv.paint(m - m.shift(-1.5, -2), wb)
    # 煙塵
    for dx, dy, rr in ((-56, -4, 7), (-46, -12, 9), (52, -8, 8), (62, 0, 6)):
        m = circle(x + dx * s, y + dy * s, rr * s)
        outlined(cv, m, ink, STROKE_THIN)
        cv.paint(m, cream)
    # 問號箱浮起來（遊戲裡的問號箱本來就浮在半空）
    draw_itembox(cv, pal, x, y - 64 * s, s * 0.82)
    for ang in (-155, -125, -55, -25):
        a = math.radians(ang)
        r0, r1 = 50 * s, 64 * s
        cx_, cy_ = x, y - 90 * s
        seg = [(cx_ + math.cos(a) * r0, cy_ + math.sin(a) * r0 * 0.8), (cx_ + math.cos(a) * r1, cy_ + math.sin(a) * r1 * 0.8)]
        cv.paint(line(seg, STROKE).grow(STROKE_THIN), ink)
        cv.paint(line(seg, STROKE), cream)


# ── 地板：素色（多米：像荒野亂鬥那樣幾乎單一陶土色，只有很少、很淡、很大塊的變化）────────
def draw_floor_plain(cv, pal, rng):
    from draw_style_samples import face_top
    base, dark, light = pal["floor"]
    var = pal["floor_var"]
    region = poly(face_top(0, 1, -0.02, 1.35, 0))
    cv.paint(region, base)
    # 三大片稍深的色塊（變化色，跟本色只差一點）
    for u, v, ru, rv, ang in ((0.62, 0.4, 0.2, 0.13, 8), (0.16, 0.95, 0.17, 0.1, -6)):
        pts = []
        for i in range(40):
            t = 2 * math.pi * i / 40
            k = 1 + 0.08 * math.sin(2 * t + ang) + 0.04 * math.cos(3 * t)
            pts.append(P(u + ru * k * math.cos(t), v + rv * k * math.sin(t)))
        cv.paint(poly(pts).rounded(8) & region, var)
    # 三道很淡的長裂痕（變化色、2 像素、不分叉）
    for pts in (((0.08, 0.16), (0.14, 0.21), (0.17, 0.3), (0.24, 0.34)),
                ((0.5, 0.72), (0.57, 0.75), (0.6, 0.81)),
                ((0.78, 0.1), (0.8, 0.17), (0.86, 0.2))):
        cv.paint(line([P(u, v) for u, v in pts], STROKE_THIN) & region, var)


# ── 牆：一塊一塊的方塊（多米：圍牆改成正方形拼成，每塊獨立、塊跟塊分得開、紋路很簡單）────
def stone_block(cv, pal, u0, u1, v0, v1, h0, h1, mark=None, radius=4):
    """一塊立方體石塊：頂面亮、正面本色、看得到的側面（左半場看到朝右的面＝暗，右半場看到朝左的面＝本色）。
    3 像素描邊、圓角，頂面一個凹框（2 像素本色線）。mark='gem' 在正面嵌琥珀菱形（角柱用）。"""
    ink = pal["ink"]
    wb, wd, wl = pal["wall"]
    top = [P(u0, v0, h1), P(u1, v0, h1), P(u1, v1, h1), P(u0, v1, h1)]
    front = [P(u0, v1, h0), P(u1, v1, h0), P(u1, v1, h1), P(u0, v1, h1)]
    uc = (u0 + u1) / 2
    su = u1 if uc < 0.5 else u0
    side = [P(su, v0, h0), P(su, v1, h0), P(su, v1, h1), P(su, v0, h1)]
    sil = (poly(top) | poly(front) | poly(side)).rounded(radius)
    outlined(cv, sil, ink)
    cv.paint(sil, wb)
    cv.paint(poly(side) & sil, wd if uc < 0.5 else wb)
    cv.paint(poly(top) & sil, wl)
    cv.paint(line([front[3], front[2]], STROKE_THIN) & sil, wd)  # 頂面跟正面的交界
    if uc >= 0.5:  # 側面也是本色時，交界畫一條暗線
        cv.paint(line([P(u0, v1, h0), P(u0, v1, h1)], STROKE_THIN) & sil, wd)
    f = quad_at(*top)
    ins = 0.24
    frame = poly([f(ins, ins), f(1 - ins, ins), f(1 - ins, 1 - ins), f(ins, 1 - ins)])
    cv.paint(frame.grow(STROKE_THIN) - frame, wb)
    if mark == "gem":
        am, amd, aml = pal["amber"]
        (x0, yb), (x1, _), (_, yt) = front[0], front[1], front[3]
        cx, cy = (x0 + x1) / 2, (yt + yb) / 2
        k = min(x1 - x0, yb - yt) * 0.22
        gem = poly([(cx, cy - k), (cx + k * 0.86, cy), (cx, cy + k), (cx - k * 0.86, cy)]).rounded(2)
        outlined(cv, gem, ink, STROKE_THIN)
        cv.paint(gem, am)
        cv.paint(gem - gem.shift(-3, -2.7), amd)
        cv.paint(gem - gem.shift(2.5, 2.2), aml)


BLOCK_GAP_U = 0.004   # 塊跟塊之間留一點縫，描邊才分得開
BLOCK_GAP_V = 0.006
WALL_BLOCK_H = 40
POST_H = 64


def draw_walls_blocks(cv, pal):
    gu, gv = BLOCK_GAP_U, BLOCK_GAP_V
    vb0, vb1 = -CELL_V, 0.0  # 後牆那一排的深度
    # 後牆：一欄一塊，由兩邊往中間畫（靠中間的蓋住旁邊的側面）
    cols = list(range(COLS))
    cols.sort(key=lambda c: -abs(c + 0.5 - COLS / 2))
    for c in cols:
        stone_block(cv, pal, c * CELL_U + gu, (c + 1) * CELL_U - gu, vb0 + gv, vb1 - gv, 0, WALL_BLOCK_H)
    # 左右牆：一列一塊，由後往前
    for r in range(0, 11):
        v0, v1 = r * CELL_V + gv, (r + 1) * CELL_V - gv
        stone_block(cv, pal, -CELL_U + gu, -gu, v0, v1, 0, WALL_BLOCK_H)
        stone_block(cv, pal, 1 + gu, 1 + CELL_U - gu, v0, v1, 0, WALL_BLOCK_H)
    # 角柱：高一截的方塊，正面嵌琥珀菱形
    stone_block(cv, pal, -CELL_U + gu, -gu, vb0 + gv, vb1 - gv, 0, POST_H, "gem", 5)
    stone_block(cv, pal, 1 + gu, 1 + CELL_U - gu, vb0 + gv, vb1 - gv, 0, POST_H, "gem", 5)


def jagged_plank(cx, cy, L, Wd, rng):
    """斷掉的木板：一頭平、一頭鋸齒。"""
    x0, x1 = cx - L / 2, cx + L / 2
    t = Wd / 2
    return [(x0, cy - t), (x1 - 3, cy - t), (x1, cy - t * 0.2), (x1 - 4, cy + t * 0.3), (x1 - 1, cy + t), (x0, cy + t)]


# ── 場上配置 ───────────────────────────────────
GRASS_GROUPS = [
    [(1, 3), (2, 3), (1, 4), (2, 4), (3, 4), (2, 5), (3, 5)],  # 左邊 7 格，鋸齒形
    [(9, 4), (10, 4), (8, 5), (9, 5), (10, 5)],               # 右邊 5 格，L 形
    [(5, 1), (6, 1), (6, 2), (7, 2)],                         # 後面 4 格，Z 形
]
CRATES = [  # (欄, 列, 層)
    (4, 5, 0),                         # 左邊草叢旁一個
    (8, 2, 0), (9, 2, 0), (9, 2, 1),   # 後右：兩個並排、上面再疊一個
]
SMASHED = (6, 6)


def render():
    pal = PALETTES["C"]
    rng = random.Random(1217)
    cv = Canvas(W, H, pal["out"][0])
    draw_outside(cv, pal, rng)
    draw_floor_plain(cv, pal, random.Random(42))
    draw_walls_blocks(cv, pal)

    mx, my = P(0.43, 0.86)
    draw_mine(cv, pal, mx, my, s_of(0.86))

    # (排序用的 v, 種類, 資料)：草叢用整組最後面那一列排，所以東西不能擺在草叢凹進去的格子裡
    things = []
    grng = random.Random(7)
    for cells in GRASS_GROUPS:
        g = GrassGroup(pal, cells, grng)
        for r in g.rows():
            things.append((r * CELL_V, "grass", (g, r)))
    for c, r, lv in CRATES:
        things.append(((r + 1) * CELL_V - 0.02 + lv * 0.001, "crate", (c, r, lv)))
    things.append(((SMASHED[1] + 0.5) * CELL_V, "smashed", SMASHED))
    slimes = [
        (0.47, 0.55, "green"), (0.70, 0.585, "red"),
        (0.875, 0.495, "blue"),  # 躲在右邊草叢後面
        (0.30, 0.25, "yellow"),
    ]
    for u, v, col in slimes:
        things.append((v, "slime", (u, v, col)))
    things.append((0.2, "book", (0.13, 0.2)))

    tags = []
    for key, kind, data in sorted(things, key=lambda t: t[0]):
        if kind == "grass":
            g, r = data
            g.draw_row(cv, r)
        elif kind == "crate":
            crate(cv, pal, *data)
        elif kind == "smashed":
            smashed_crate(cv, pal, *data, random.Random(5))
        elif kind == "slime":
            u, v, col = data
            x, y = P(u, v)
            s = s_of(v)
            mood = {"green": "happy", "red": "angry", "blue": "plain", "yellow": "plain"}[col]
            rr = 34 * s
            draw_slime(cv, pal, x, y, rr, col, mood)
            name = {"green": "你", "red": "小紅", "blue": "小藍", "yellow": "小黃"}[col]
            hp = {"green": 0.8, "red": 0.55, "blue": 1.0, "yellow": 0.35}[col]
            tags.append((x, y - rr * 1.3, name, col, hp))
        elif kind == "book":
            u, v = data
            x, y = P(u, v)
            draw_book(cv, pal, x, y, s_of(v), "震盪跳斬")
    for x, y, name, col, hp in tags:
        name_and_hp(cv, pal, x, y, name, col, hp)
    draw_hud(cv, pal)
    return cv.image()


def compare(old_path, new_im, out):
    f = font("Heavy", 26).font_variant(size=26)
    cw, ch, head = 960, 540, 52
    sheet = Image.new("RGB", (cw, (head + ch) * 2), "#1b1a24")
    d = ImageDraw.Draw(sheet)
    d.text((16, 12), "現在：大葉草叢", font=f, fill="#f3f0e8")
    sheet.paste(Image.open(old_path).convert("RGB").resize((cw, ch), Image.LANCZOS), (0, head))
    d.text((16, head + ch + 12), "新：草方塊＋箱子", font=f, fill="#f3f0e8")
    sheet.paste(new_im.resize((cw, ch), Image.LANCZOS), (0, head * 2 + ch))
    sheet.save(out)
    print("寫出", out)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    im = render()
    path = os.path.join(OUT_DIR, "第四版樣板_草方塊箱子.png")
    im.save(path)
    print("寫出", path)
    old = os.path.join(OUT_DIR, "第三版樣板_C.png")
    if not os.path.exists(old):
        raise FileNotFoundError(f"找不到第三版樣板：{old}")
    compare(old, im, os.path.join(OUT_DIR, "第四版樣板_對照.png"))


if __name__ == "__main__":
    main()
