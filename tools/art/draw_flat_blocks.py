# 第四版樣板的立體方塊素材：可破壞木箱，兩種畫風共用同一套圖。
#
# 多米 2026-12-17 點頭的樣板：素材原圖/第四版樣板_草方塊箱子.png（腳本 draw_style_samples_grid.py）。
#   木箱：米色立體方塊（牆的三階＋琥珀角鐵），被跳斬踩扁後碎掉、浮出問號箱。
#   同日補充：整體配色要極簡、場景寧可素 → 木箱只留最必要的板條。
#   （草方塊同日拿掉、改回圓形草叢，草叢的圖改由 draw_flat_grass.py 畫；舊的 grass_block_* 圖還留在 assets/ 沒有程式在用。）
#
# 遊戲裡怎麼用（crate.gd）：
#   木箱 = 一個 BoxMesh（頂面 crate_top、側面 crate_side），碎掉時地上留一張 crate_broken 一下子。
#   方塊的外框由程式畫（outline_flat，3 螢幕像素）；貼圖只畫交界線與貼地線。朝右的側面 shader 自己壓暗。
#
# 輸出到 assets/flat/<相對路徑>，同一張也寫到 assets/<相對路徑>（卡通版）：Art.tex 要求卡通版同路徑存在，
# 卡通模式也用同一套圖（木箱是第四版才有的東西，卡通版沒有對應的舊圖）。另拼一張預覽 素材原圖/平塗素材_方塊.png。
#
# 用法：python tools/art/draw_flat_blocks.py
#
# ── 尺寸換算（同 draw_flat_env.py：畫面中間 48 螢幕像素 = 1 公尺，直立面上下乘 cos55°，地面前後乘 sin55°）──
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
from flat_lib import Canvas, line, poly, rotate_pts, rrect, rgb  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DEST_FLAT = os.path.join(ROOT, "assets", "flat")
DEST_CARTOON = os.path.join(ROOT, "assets")
PREVIEW = os.path.join(ROOT, "素材原圖", "平塗素材_方塊.png")

INK = PAL.INK
WALL, AMBER = PAL.WALL, PAL.AMBER

CRATE_M = (1.0, 0.9, 1.0)

# 每張圖：(寬, 高, 不透明)
SPEC = {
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
    # 2026-12-19 換 AAP-64 色盤起只寫平塗那份：卡通畫風的同名圖留舊色（多米：卡通不要動）。
    for dest in (DEST_FLAT,):
        path = os.path.join(dest, *rel.split("/"))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        im.save(path)
    made[rel] = im.convert("RGBA")
    print(f"[draw_flat_blocks] {rel} {im.size}")


def screen_h(world_m, out_w, width_m, pitch_factor):
    """畫面比例畫布的高：寬 out_w 貼圖像素蓋 width_m 公尺，這個面在畫面上高 world_m * 48 * pitch_factor 像素。"""
    k = out_w / (width_m * PX_PER_M)
    return k, round(world_m * PX_PER_M * pitch_factor * k)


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
    z = 2 * PX_PER_M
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
