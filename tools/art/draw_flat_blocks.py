# 第四版樣板的立體方塊素材：草方塊（草叢）與可破壞木箱，兩種畫風共用同一套圖。
#
# 多米 2026-12-17 點頭的樣板：素材原圖/第四版樣板_草方塊箱子.png（腳本 draw_style_samples_grid.py）。
#   草叢：大量細長尖草葉、前後層次、外輪廓不規則、從正上方也看得出是草、深青綠／草綠／亮綠三層，一格一格的草方塊。
#   木箱：米色立體方塊（牆的三階＋琥珀角鐵），被跳斬踩扁後碎掉、浮出問號箱。
#   同日補充：整體配色要極簡、場景寧可素 → 草葉層次照樣板但不加細節，木箱只留最必要的板條。
#
# 遊戲裡怎麼用（grass_patch.gd、crate.gd）：
#   草方塊 = 每格一個矮的 BoxMesh（頂面 grass_block_top、四個側面 grass_block_side），格子上插兩排直立的草葉片
#            （grass_block_tuft），整叢最後面那一排格子的後緣再插一排高的草冠（grass_block_crown），輪廓才是鋸齒的。
#            被壓平時方塊壓扁、草葉片藏起來、頂面換 grass_block_flat。
#   木箱   = 一個 BoxMesh（頂面 crate_top、側面 crate_side），碎掉時地上留一張 crate_broken 一下子。
#   方塊的外框由程式畫（outline_flat，3 螢幕像素）；貼圖只畫交界線與貼地線。朝右的側面 shader 自己壓暗。
#
# 輸出到 assets/flat/<相對路徑>，同一張也寫到 assets/<相對路徑>（卡通版）：Art.tex 要求卡通版同路徑存在，
# 卡通模式也用同一套圖（草方塊、木箱是第四版才有的東西，卡通版沒有對應的舊圖）。另拼一張預覽 素材原圖/平塗素材_方塊.png。
#
# 用法：python tools/art/draw_flat_blocks.py
#
# ── 尺寸換算（同 draw_flat_env.py：畫面中間 48 螢幕像素 = 1 公尺，直立面上下乘 cos55°，地面前後乘 sin55°）──
#   一格 = 22 / 18 = 1.222 公尺（arena.gd GRID_CELLS）。
#   草方塊高 0.5 公尺、草葉片高 0.55 公尺、草冠高 1.0 公尺（grass_patch.gd 的常數，要一起改）。
#   木箱 1.0 x 0.9 x 1.0 公尺（crate.gd 的常數，要一起改）。
#   每張都先在「畫面比例」的畫布上畫（橫向 K = 貼圖像素 / 螢幕像素），最後直向拉成輸出高度。
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flat_palette as PAL  # noqa: E402
from draw_flat_env import COS_PITCH, PX_PER_M, SIN_PITCH, bleed, checker, finish  # noqa: E402
from flat_lib import SS, Canvas, line, poly, rotate_pts, rrect, rgb  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DEST_FLAT = os.path.join(ROOT, "assets", "flat")
DEST_CARTOON = os.path.join(ROOT, "assets")
PREVIEW = os.path.join(ROOT, "素材原圖", "平塗素材_方塊.png")

INK = PAL.INK
WALL, AMBER = PAL.WALL, PAL.AMBER
GRASS_DEEP = PAL.GRASS[1]        # 方塊頂面、正面的底色
GRASS_BACK = PAL.GRASS_BLOCK[1]  # 後排草葉、垂下來的葉子（= 草的本色）
GRASS_MID = PAL.GRASS_BLOCK[0]   # 前排草葉
GRASS_TIP = PAL.GRASS_BLOCK[2]   # 受光的葉尖

CELL_M = 22.0 / 18
GRASS_H_M = 0.5
TUFT_H_M = 0.55
CROWN_H_M = 1.0
CRATE_M = (1.0, 0.9, 1.0)

# 每張圖：(寬, 高, 不透明)
SPEC = {
    "env/grass_block_top.png": (256, 256, True),
    "env/grass_block_flat.png": (256, 256, True),
    "env/grass_block_side.png": (256, 128, True),
    "env/grass_block_tuft.png": (256, 128, False),
    "env/grass_block_crown.png": (256, 192, False),
    "props/crate_top.png": (256, 256, True),
    "props/crate_side.png": (256, 256, True),
    "props/crate_broken.png": (256, 256, False),
}
made = {}


def save(rel, im):
    if rel not in SPEC:
        raise KeyError(f"{rel} 不在要畫的清單裡")
    w, h, opaque = SPEC[rel]
    if im.size != (w, h):
        raise ValueError(f"{rel} 尺寸 {im.size} 不對，要 {(w, h)}")
    a = np.array(im)[..., 3]
    if opaque:
        if a.min() != 255:
            raise ValueError(f"{rel} 應該整張不透明，最小透明度 {a.min()}")
        im = im.convert("RGB")
    else:
        if a[0, 0] or a[0, -1]:
            raise ValueError(f"{rel} 上面兩個角應該透明")
        im = bleed(im)
    for dest in (DEST_FLAT, DEST_CARTOON):
        path = os.path.join(dest, *rel.split("/"))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        im.save(path)
    made[rel] = im.convert("RGBA")
    print(f"[draw_flat_blocks] {rel} {im.size}")


def screen_h(world_m, out_w, width_m, pitch_factor):
    """畫面比例畫布的高：寬 out_w 貼圖像素蓋 width_m 公尺，這個面在畫面上高 world_m * 48 * pitch_factor 像素。"""
    k = out_w / (width_m * PX_PER_M)
    return k, round(world_m * PX_PER_M * pitch_factor * k)


def blade_pts(bx, by, L, w, ang, bend=0.0, t0=0.0, n=10):
    """一片尖草葉（同 draw_style_samples_grid.py）：從 (bx,by) 往 ang 方向（0 朝上、正的往右倒）長 L，底寬 w。
    t0 > 0 只取 t0 以上那一段（畫葉尖用）。"""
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


def border(cv, w, h, width, color):
    """四邊各一條線（相鄰兩格各畫一半，拼起來是 2 像素的格線）。"""
    cv.paint(rrect(-10, -10, w + 20, width + 10, 0), color)
    cv.paint(rrect(-10, h - width, w + 20, width + 10, 0), color)
    cv.paint(rrect(-10, -10, width + 10, h + 20, 0), color)
    cv.paint(rrect(w - width, -10, width + 10, h + 20, 0), color)


# ═══ 草方塊 ═══════════════════════════════════════
def grass_top():
    """頂面（從上往下看）：深青綠底，幾叢後排色的尖草葉（從正上方也看得出是草），四邊各 1 像素格線。
    亮的草葉交給直立的草葉片，頂面保持安靜。"""
    w = 256
    k, hs = screen_h(CELL_M, w, CELL_M, SIN_PITCH)
    cv = Canvas(w, hs, bg=GRASS_DEEP)
    rng = random.Random(41)
    for fv in (0.3, 0.62, 0.92):
        for fu in (0.2, 0.52, 0.84):
            bx = (fu + rng.uniform(-0.04, 0.04) + (0.06 if fv > 0.5 and fv < 0.8 else 0)) * w
            by = (fv + rng.uniform(-0.03, 0.03)) * hs
            for i in range(3):
                f = i - 1
                ang = f * 28 + rng.uniform(-8, 8)
                L = rng.uniform(11, 14) * k * (1 - 0.2 * abs(f))
                cv.paint(poly(blade_pts(bx + f * 4 * k, by, L, 5.5 * k, ang, 0.08 * (1 if ang > 0 else -1))), GRASS_BACK)
    border(cv, w, hs, 1 * k, INK)
    save("env/grass_block_top.png", finish(cv, w, 256))


def grass_flat():
    """壓平的頂面：同樣深青綠底，草葉全部往同一邊倒、平躺，沒有亮色，一看就知道藏不了人。"""
    w = 256
    k, hs = screen_h(CELL_M, w, CELL_M, SIN_PITCH)
    cv = Canvas(w, hs, bg=GRASS_DEEP)
    rng = random.Random(47)
    for j in range(4):
        for i in range(4):
            bx = (i + 0.3 + rng.uniform(-0.15, 0.15)) / 4 * w
            by = (j + 0.6 + rng.uniform(-0.1, 0.1)) / 4 * hs
            cv.paint(poly(blade_pts(bx, by, rng.uniform(14, 18) * k, 5 * k, 70 + rng.uniform(-12, 12), 0.05)), GRASS_BACK)
    border(cv, w, hs, 1 * k, INK)
    save("env/grass_block_flat.png", finish(cv, w, 256))


def grass_side():
    """側面（四面共用）：深青綠底，上緣垂下一排後排色的尖葉，左右各 1 像素格線，貼地 3 像素描邊色。"""
    w = 256
    k, hs = screen_h(GRASS_H_M, w, CELL_M, COS_PITCH)
    cv = Canvas(w, hs, bg=GRASS_DEEP)
    rng = random.Random(53)
    n = 7
    for i in range(n):
        t = (i + 0.5 + rng.uniform(-0.25, 0.25)) / n
        dome = 1 - abs(t - 0.5) * 1.4
        L = (6 + 5 * dome) * k
        cv.paint(poly(blade_pts(t * w, -2 * k, L, 8 * k, 180 + rng.uniform(-20, 20))), GRASS_BACK)
    cv.paint(rrect(-10, -10, 1 * k + 10, hs + 20, 0), INK)
    cv.paint(rrect(w - 1 * k, -10, 1 * k + 10, hs + 20, 0), INK)
    cv.paint(rrect(-10, hs - 3 * k, w + 20, 3 * k + 10, 0), INK)
    save("env/grass_block_side.png", finish(cv, w, 128))


def grass_tuft():
    """直立的草葉片（插在每格頂面上兩排，前後層次）：三小叢尖葉，後排色與草綠交錯，左邊兩叢的葉尖亮綠（光從左上）。
    不描邊（整片都落在格子頂面的輪廓裡面，樣板頂面上的草叢也沒描邊）。底部貼下緣。"""
    w = 256
    k, hs = screen_h(TUFT_H_M, w, CELL_M, COS_PITCH)
    cv = Canvas(w, hs)
    rng = random.Random(61)
    for c, fu in enumerate((0.18, 0.5, 0.82)):
        bx = fu * w
        n = 4
        for i in range(n):
            f = (i / (n - 1)) * 2 - 1
            ang = f * 30 + rng.uniform(-10, 10)
            L = rng.uniform(12, 14.5) * k * (1 - 0.2 * abs(f))
            back = i % 2 == 0
            pts = blade_pts(bx + f * 6 * k, hs + 1 * k, L, 7.5 * k, ang, rng.uniform(0.04, 0.12) * (1 if ang > 0 else -1))
            cv.paint(poly(pts), GRASS_BACK if back else GRASS_MID)
            if not back and c < 2:
                tip = blade_pts(bx + f * 6 * k, hs + 1 * k, L, 7.5 * k, ang, 0, t0=0.55)
                cv.paint(poly(tip) & poly(pts).grow(0.5), GRASS_TIP)
    save("env/grass_block_tuft.png", finish(cv, w, 128))


def grass_crown():
    """草冠（整叢最後面那一排格子的後緣）：一排往上的尖葉，中間高、兩頭往外倒，3 像素描邊（這裡是草叢的外輪廓），
    左邊大半的葉尖亮綠。底部貼下緣（貼著頂面後緣，底下那條描邊由方塊外框補上）。"""
    w = 256
    k, hs = screen_h(CROWN_H_M, w, CELL_M, COS_PITCH)
    cv = Canvas(w, hs)
    rng = random.Random(67)
    blades, tips = [], []
    n = 9
    for i in range(n):
        t = 0.16 + 0.68 * (i + 0.5 + rng.uniform(-0.2, 0.2)) / n
        dome = 1 - abs(t - 0.5) * 1.3
        ang = (t - 0.5) * 80 + rng.uniform(-10, 10)
        L = (11 + 9 * dome + rng.uniform(-2, 2)) * k
        bend = rng.uniform(0.06, 0.14) * (1 if ang > 0 else -1)
        pts = blade_pts(t * w, hs + 2 * k, L, 6.5 * k, ang, bend)
        blades.append(poly(pts))
        if t < 0.7:
            tips.append(poly(blade_pts(t * w, hs + 2 * k, L, 6.5 * k, ang, bend, t0=0.55)))
    sil = blades[0]
    for m in blades[1:]:
        sil = sil | m
    xs = np.nonzero(sil.a.any(0))[0]
    x0 = (sil.x0 + xs.min()) / SS
    x1 = (sil.x0 + xs.max() + 1) / SS
    if x0 < 3 * k or x1 > w - 3 * k:
        raise ValueError(f"草冠超出圖邊：{x0:.0f}～{x1:.0f}")
    cv.paint(sil.grow(3 * k), INK)
    cv.paint(sil, GRASS_MID)
    for m in tips:
        cv.paint(m & sil, GRASS_TIP)
    save("env/grass_block_crown.png", finish(cv, w, 192))


# ═══ 木箱 ═══════════════════════════════════════
def crate_panel(cv, x0, y0, x1, y1, panel, seam, planks, brace=None):
    """面板：一塊深一階的板，中間幾條橫的板縫（2 像素）；brace 給顏色就加一條左下到右上的斜撐（不另描邊，線越少越好）。"""
    k = cv.k
    p = rrect(x0, y0, x1 - x0, y1 - y0, 1.5 * k)
    cv.paint(p.grow(2 * k) - p, seam)
    cv.paint(p, panel)
    for i in range(1, planks):
        yy = y0 + (y1 - y0) * i / planks
        cv.paint(line([(x0, yy), (x1, yy)], 2 * k) & p, seam)
    if brace is not None:
        bw = (x1 - x0) * 0.14
        pts = [(x0, y1), (x0, y1 - bw * 1.2), (x1 - bw, y0), (x1, y0), (x1, y0 + bw * 1.2), (x0 + bw, y1)]
        cv.paint(poly(pts) & p, brace)


def crate_top():
    """木箱頂面：亮面外框，裡面一塊本色板、兩條板縫（三片板），沒有斜撐（極簡，只留板條）。"""
    w = 256
    k, hs = screen_h(CRATE_M[2], w, CRATE_M[0], SIN_PITCH)
    cv = Canvas(w, hs, bg=WALL[2])
    cv.k = k
    crate_panel(cv, w * 0.13, hs * 0.15, w * 0.87, hs * 0.85, WALL[0], WALL[1], 3)
    save("props/crate_top.png", finish(cv, w, 256))


def crate_side():
    """木箱側面（四面共用）：本色外框、裡面暗一階的板（一條板縫）加一條本色斜撐（不描邊），四角琥珀角鐵；
    上緣 2 像素暗面（跟頂面的交界），貼地 3 像素描邊色。朝右的面 shader 自己壓暗。"""
    w = 256
    k, hs = screen_h(CRATE_M[1], w, CRATE_M[0], COS_PITCH)
    cv = Canvas(w, hs, bg=WALL[0])
    cv.k = k
    top_line, bottom = 2 * k, 3 * k
    crate_panel(cv, w * 0.12, top_line + hs * 0.13, w * 0.88, hs - bottom - hs * 0.13, WALL[1], INK, 2, WALL[0])
    a = 9 * k
    t = a * 0.42
    ys0, ys1 = top_line, hs - bottom
    for cx, cy, sx, sy in ((0, ys0, 1, 1), (w, ys0, -1, 1), (0, ys1, 1, -1), (w, ys1, -1, -1)):
        m = poly([(cx, cy), (cx + sx * a, cy), (cx + sx * a, cy + sy * t), (cx + sx * t, cy + sy * t),
                  (cx + sx * t, cy + sy * a), (cx, cy + sy * a)])
        cv.paint(m.grow(1.5 * k) & rrect(-1, ys0, w + 2, ys1 - ys0, 0), INK)
        cv.paint(m, AMBER[0])
    cv.paint(rrect(-10, -10, w + 20, top_line + 10, 0), WALL[1])
    cv.paint(rrect(-10, hs - bottom, w + 20, bottom + 10, 0), INK)
    save("props/crate_side.png", finish(cv, w, 256))


def jagged_plank(cx, cy, L, wd):
    x0, x1 = cx - L / 2, cx + L / 2
    t = wd / 2
    return [(x0, cy - t), (x1 - 3, cy - t), (x1, cy - t * 0.2), (x1 - 4, cy + t * 0.3), (x1 - 1, cy + t), (x0, cy + t)]


def crate_broken():
    """碎掉的木箱（從上往下看，平貼在地上一下子）：壓扁的箱蓋（四邊鋸齒、一道裂縫、板縫），四周散幾片斷板，
    3 像素描邊。照樣板右下角的碎箱，但不畫煙塵（煙塵是粒子特效）。"""
    w = 256
    # 地上平貼，一張蓋 1.6 公尺（比箱子大一圈，碎板才放得下）。
    span = 1.6
    k = w / (span * PX_PER_M)
    rng = random.Random(5)
    cv = Canvas(w, w)
    c = w / 2
    lid_r = CRATE_M[0] * 0.5 * w / span
    edge = []
    n = 6
    for side in range(4):
        for i in range(n):
            f = -1 + 2 * i / n
            j = rng.uniform(0, 0.16) * lid_r
            if side == 0:
                edge.append((c + f * lid_r, c - lid_r + j))
            elif side == 1:
                edge.append((c + lid_r - j, c + f * lid_r))
            elif side == 2:
                edge.append((c - f * lid_r, c + lid_r - j))
            else:
                edge.append((c - lid_r + j, c - f * lid_r))
    lid = poly(edge)
    shards = []
    for i in range(6):
        a = i / 6 * 2 * math.pi + rng.uniform(-0.3, 0.3)
        d = lid_r * rng.uniform(1.25, 1.45)
        sx, sy = c + math.cos(a) * d, c + math.sin(a) * d
        shards.append(poly(rotate_pts(jagged_plank(sx, sy, rng.uniform(18, 24) * k, 6 * k), sx, sy,
                                      math.degrees(a) + 90 + rng.uniform(-25, 25))))
    for m in shards:
        cv.paint(m.grow(2 * k), INK)
        cv.paint(m, WALL[0])
    cv.paint(lid.grow(3 * k), INK)
    cv.paint(lid, WALL[2])
    ins = lid_r * 0.62
    panel = rrect(c - ins, c - ins, 2 * ins, 2 * ins, 1.5 * k) & lid
    cv.paint(panel.grow(2 * k) & lid, WALL[1])
    cv.paint(panel, WALL[0])
    for f in (-1 / 3, 1 / 3):
        cv.paint(line([(c - ins, c + f * ins), (c + ins, c + f * ins)], 2 * k) & panel, WALL[1])
    crack = [(c - lid_r * 0.15, c - lid_r), (c + lid_r * 0.05, c - lid_r * 0.4), (c - lid_r * 0.1, c + lid_r * 0.1),
             (c + lid_r * 0.12, c + lid_r * 0.55), (c, c + lid_r)]
    cv.paint(line(crack, 3 * k) & lid, INK)
    save("props/crate_broken.png", finish(cv, w, w))


# ═══ 預覽 ═══════════════════════════════════════
def preview():
    from PIL import ImageFont
    fpath = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "Windows", "Fonts", "GenJyuuGothic-Bold.ttf")
    lab = ImageFont.truetype(fpath, 18)
    sheet = Image.new("RGBA", (1400, 760), "#" + PAL.FLOOR[0])
    d = ImageDraw.Draw(sheet)
    x = 20
    for rel in SPEC:
        im = made[rel]
        bg = checker(*im.size) if SPEC[rel][2] is False else Image.new("RGBA", im.size)
        bg.alpha_composite(im)
        y = 20 if x < 1300 else 300
        sheet.alpha_composite(bg, (x if y == 20 else x - 1360, y))
        d.text((x if y == 20 else x - 1360, y + im.size[1] + 4), rel.split("/")[1], font=lab, fill="#FFF2DC")
        x += im.size[0] + 20
    # 草方塊示意：照畫面比例（2 倍）拼一個 3 格的 L 形，看頂面、草葉片、草冠、側面疊起來的樣子（外框省略）。
    z = 2 * PX_PER_M
    cw = round(CELL_M * z)
    top_h = round(CELL_M * z * SIN_PITCH)
    side_h = round(GRASS_H_M * z * COS_PITCH)
    tuft_h = round(TUFT_H_M * z * COS_PITCH)
    crown_h = round(CROWN_H_M * z * COS_PITCH)
    top = made["env/grass_block_top.png"].resize((cw, top_h), Image.LANCZOS)
    side = made["env/grass_block_side.png"].resize((cw, side_h), Image.LANCZOS)
    tuft = made["env/grass_block_tuft.png"].resize((cw, tuft_h), Image.LANCZOS)
    crown = made["env/grass_block_crown.png"].resize((cw, crown_h), Image.LANCZOS)
    ox, oy = 60, 560
    cells = [(0, 0), (1, 0), (1, 1)]
    for c, r in sorted(cells, key=lambda t: (t[1], t[0])):
        x0, y0 = ox + c * cw, oy + r * top_h
        if (c, r - 1) not in cells:
            sheet.alpha_composite(crown, (x0, y0 - crown_h))
        sheet.alpha_composite(top, (x0, y0))
        if (c, r + 1) not in cells:
            sheet.alpha_composite(side, (x0, y0 + top_h))
        for fv in (0.4, 0.8):
            sheet.alpha_composite(tuft, (x0, round(y0 + top_h * fv - tuft_h)))
    d.text((ox, oy + 2 * top_h + side_h + 10), "草方塊示意（L 形 3 格，畫面比例 2 倍，沒畫程式外框）", font=lab, fill="#FFF2DC")
    # 木箱示意
    bw = round(CRATE_M[0] * z)
    ct = made["props/crate_top.png"].resize((bw, round(CRATE_M[2] * z * SIN_PITCH)), Image.LANCZOS)
    cs = made["props/crate_side.png"].resize((bw, round(CRATE_M[1] * z * COS_PITCH)), Image.LANCZOS)
    bx, by = 560, 520
    sheet.alpha_composite(ct, (bx, by))
    sheet.alpha_composite(cs, (bx, by + ct.size[1]))
    sheet.alpha_composite(made["props/crate_broken.png"].resize((160, 160), Image.LANCZOS), (bx + 160, by))
    d.text((bx, by + ct.size[1] + cs.size[1] + 10), "木箱示意與碎箱", font=lab, fill="#FFF2DC")
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    sheet.convert("RGB").save(PREVIEW)
    print(f"[draw_flat_blocks] 預覽 {PREVIEW}")


def palette_report():
    pal = []
    for v in vars(PAL).values():
        if isinstance(v, str) and len(v) == 6:
            pal.append(rgb(v))
        elif isinstance(v, tuple):
            pal += [rgb(c) for c in v if isinstance(c, str)]
    pal = np.unique(np.array(pal, np.int32), axis=0)
    for rel, im in made.items():
        arr = np.array(im).astype(np.int32)
        px = arr[..., :3][arr[..., 3] == 255]
        hit = np.zeros(len(px), bool)
        for c in pal:
            hit |= np.abs(px - c).max(1) <= 1
        print(f"  {rel}: 色票色 {hit.mean():.1%}")


def main():
    grass_top()
    grass_flat()
    grass_side()
    grass_tuft()
    grass_crown()
    crate_top()
    crate_side()
    crate_broken()
    missing = set(SPEC) - set(made)
    if missing:
        raise RuntimeError(f"沒畫到：{sorted(missing)}")
    palette_report()
    preview()


if __name__ == "__main__":
    main()
