# 第三版畫風（向量平塗）的道具素材與道具圖示，共 18 張。
#
# 多米的要求（2026-12-17，規格在 docs/畫風規格-第三版.md，目標長相看 素材原圖/第三版樣板_C.png）：
#   大色塊、清楚的幾何形狀、粗細一致的深色描邊、三階明暗（本色／右下暗面／左上亮面，光從左上）、
#   圓角幾何、道具建築 UI 共用一套顏色。不准像素、抖色、漸層、雜訊、後製。顏色只能用 flat_palette.py 的。
#
# 畫哪些（尺寸、透明與否都跟卡通版 assets/<相對路徑> 一樣），輸出到 assets/flat/<相對路徑>：
#   props/book_*.png（512x768，不透明）：3D 書的封面，程式貼在書本方塊前後兩面。
#   ui/icon_book_*.png（128x128，透明）：HUD 左上已撿書欄的小書。
#   props/itembox.png（512x512，不透明）：問號箱，六面都貼同一張。
#   props/mine.png（256x256，透明）：黏液地雷，平貼在地上。
#   ui/item_*.png（256x256，透明）：道具鈕上的圓形徽章，圓填滿整張圖。
#   ui/item_slot.png（256x256，透明）：沒道具時的空框。
# 另外拼一張預覽 素材原圖/平塗素材_道具.png（遊戲裡的大小＋放大版，陶土地板本色底）。
#
# 用法：python tools/art/draw_flat_props.py
#
# ── 描邊粗細的換算（K＝幾個貼圖像素等於畫面上 1 像素）────────────────
# 視窗 1280x720，鏡頭 camera_size 15 公尺 → 畫面中間約 720/15 = 48 螢幕像素 = 1 公尺。
#   書封：書本 0.72x1.08 公尺（book_pickup.gd BOOK_SIZE），正對鏡頭時約 35x52 螢幕像素。
#         K = 512 / (0.72*48) = 14.8。外圈不畫粗框：書本方塊外面已有程式描邊（outline.gdshader，
#         OUTLINE_THICKNESS 0.045 公尺 ≈ 2.2 螢幕像素）；貼圖只在最外緣畫 1 螢幕像素的描邊色，
#         正對時跟程式描邊加起來約 3 像素，側過來時就是封面跟書側的交界線。內部細線 2 像素 = 30 貼圖像素。
#   書圖示：HUD BOOK_ICON_SIZE 26 → K = 128/26 = 4.92。畫面上 < 32 像素算小圖示，外描邊 2 像素 ≈ 10 貼圖像素；
#         圖案描邊 1.5 像素（2 像素會把 14 像素大的圖案吃掉一半）。
#   問號箱：方塊 0.75 公尺（item_box.gd BOX_SIZE）≈ 36 螢幕像素 → K = 512/36 = 14.2。
#         外圈同書：程式描邊管外框，貼圖最外緣畫 1 螢幕像素描邊色，兩面相接時剛好拼成 2 像素的交界線。
#   地雷：平面邊長 2*mine_trigger_radius(1.0)*BLOB_RADIUS_RATIO(0.55)*BLOB_SIZE_BOOST(1.3) = 1.43 公尺
#         ≈ 69 螢幕像素寬（直的方向被 55° 俯角壓成約 56）→ K = 256/69 = 3.73。
#         地雷沒有程式描邊，外描邊 3 像素 = 11 貼圖像素自己畫；泡泡、細線 2 像素 = 7.5。
#   道具徽章、空框：item_button.gd radius 46 → 圓直徑 92 螢幕像素 → K = 256/92 = 2.78。
#         外描邊 3 像素 = 8.3 貼圖像素，圖案描邊 2 像素 = 5.6。
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

sys.path.insert(0, os.path.dirname(__file__))
import flat_palette as PAL  # noqa: E402
from flat_lib import (FONT_DIR, Canvas, Mask, cel, circle, ellipse, ellipse_pts, line, poly,  # noqa: E402
                      rotate_pts, rrect, rrect_pts)

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "flat")
PREVIEW = os.path.join(ROOT, "素材原圖", "平塗素材_道具.png")

INK, CREAM = PAL.INK, PAL.CREAM

# 每張圖的 K（貼圖像素 / 螢幕像素），算法在檔頭。
K_BOOK = 512 / (0.72 * 48)
K_BOOK_ICON = 128 / 26
K_BOX = 512 / (0.75 * 48)
K_MINE = 256 / (2 * 1.0 * 0.55 * 1.3 * 48)
K_ITEM = 256 / 92

made = []  # (相對路徑, 圖)


# ── 小工具 ───────────────────────────────────────
def rect_full(w, h):
    return poly([(0, 0), (w, 0), (w, h), (0, h)])


def half_plane(px, py, nx, ny, big=4000):
    """法向量 (nx, ny) 那一側的半平面（過點 px, py）。"""
    n = math.hypot(nx, ny)
    nx, ny = nx / n, ny / n
    tx, ty = -ny, nx
    return poly([(px + tx * big, py + ty * big), (px + tx * big + nx * big, py + ty * big + ny * big),
                 (px - tx * big + nx * big, py - ty * big + ny * big), (px - tx * big, py - ty * big)])


def union(masks):
    out = None
    for m in masks:
        out = m if out is None else out | m
    if out is None:
        raise ValueError("union 至少要一個形狀")
    return out


def fill_sym(cv, sil, tone, d):
    """圖案上色：CREAM 是平的奶油白加一彎牆的亮面當暗面（「白色系」）；色票三階就照 cel。"""
    if tone == "cream":
        cel(cv, sil, CREAM, PAL.WALL[2], None, d)
    else:
        base, dark, light = tone
        cel(cv, sil, base, dark, light, d, d * 0.7)


def draw_sym(cv, sil, tone, outline, d):
    cv.paint(sil.grow(outline), INK)
    fill_sym(cv, sil, tone, d)


def cel_clip(cv, sil, clip, tone, d):
    """只在 clip 範圍內重畫一次 sil（鎖鏈上下交疊用）。"""
    if tone == "cream":
        cv.paint(sil & clip, CREAM)
        cv.paint((sil - sil.shift(-d, -d * 0.9)) & clip, PAL.WALL[2])
    else:
        base, dark, light = tone
        cv.paint(sil & clip, base)
        cv.paint((sil - sil.shift(-d, -d * 0.9)) & clip, dark)
        cv.paint((sil - sil.shift(d * 0.7, d * 0.63)) & clip, light)


def bleed(img):
    """全透明像素的 RGB 換成最近的有色像素，貼圖縮小或線性取樣時邊緣才不會滲進黑色。"""
    a = np.array(img)
    empty = a[..., 3] == 0
    if empty.all():
        raise ValueError("整張都是透明的")
    if empty.any():
        idx = ndimage.distance_transform_edt(empty, return_distances=False, return_indices=True)
        a[..., :3] = a[idx[0], idx[1], :3]
    return Image.fromarray(a, "RGBA")


PALETTE_RGB = None


def palette_share(img):
    """不透明像素裡，跟色票某色差 6 以內的比例（剩下的是兩色交界的抗鋸齒）。"""
    global PALETTE_RGB
    if PALETTE_RGB is None:
        cols = set()
        for v in vars(PAL).values():
            for h in (v if isinstance(v, tuple) else (v,)):
                if isinstance(h, str) and len(h) == 6:
                    cols.add(h)
        PALETTE_RGB = np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in cols], np.int32)
    a = np.array(img.convert("RGBA")).astype(np.int32)
    px = a[a[..., 3] == 255][:, :3]
    d = np.abs(px[:, None, :] - PALETTE_RGB[None, :, :]).max(2).min(1)
    return float((d <= 6).mean())


def save(cv, rel, opaque, min_share):
    img = cv.rgba()
    if opaque:
        if np.array(img)[..., 3].min() != 255:
            raise ValueError(f"{rel} 應該整張不透明，卻有透明像素")
        img = img.convert("RGB")
    else:
        img = bleed(img)
    share = palette_share(img)
    if share < min_share:
        raise ValueError(f"{rel} 只有 {share:.0%} 的像素是色票色（門檻 {min_share:.0%}），可能用了色票外的顏色")
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    made.append((rel, img))
    print(f"  {rel:28s} {img.size[0]}x{img.size[1]} 色票色 {share:.1%}")


# ═══ 圖案（中心 cx, cy，大小 s，回傳形狀遮罩）═══════════════
def sym_bolt(cx, cy, s):
    k = s / 22
    p = [(2, -11), (-6, 1), (-0.5, 1), (-3, 11), (6, -2), (0.5, -2), (3, -11)]
    return poly([(cx + a * k, cy + b * k) for a, b in p]).rounded(0.035 * s)


def taper_stroke(p0, p1, p2, w, n=32):
    """二次曲線、中間粗兩頭尖的一筆。"""
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        dx = 2 * (1 - t) * (p1[0] - p0[0]) + 2 * t * (p2[0] - p1[0])
        dy = 2 * (1 - t) * (p1[1] - p0[1]) + 2 * t * (p2[1] - p1[1])
        ln = math.hypot(dx, dy)
        nx, ny = -dy / ln, dx / ln
        half = w * 0.5 * max(0.12, math.sin(math.pi * t) ** 0.6)
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    return poly(left + right[::-1])


def sym_double(cx, cy, s):
    """兩道斜斬痕（雙重跳斬）。"""
    parts = []
    for off in (-0.17, 0.17):
        ox, oy = cx + off * s * 0.75, cy + off * s
        parts.append(taper_stroke((ox - 0.44 * s, oy + 0.26 * s), (ox - 0.12 * s, oy - 0.3 * s),
                                  (ox + 0.46 * s, oy - 0.34 * s), 0.2 * s))
    return union(parts).rounded(0.02 * s)


def star_pts(cx, cy, r, inner=0.48, n=5, rot=-90):
    pts = []
    for i in range(n * 2):
        rr = r if i % 2 == 0 else r * inner
        t = math.radians(rot + 180 * i / n)
        pts.append((cx + rr * math.cos(t), cy + rr * math.sin(t)))
    return pts


def sym_shock(cx, cy, s):
    """震盪：一顆衝擊星砸在地上，往外震開一圈環。
    （卡通版頭上還有兩顆暈眩星，縮小後兩顆星加一圈像一張臉，所以拿掉暈眩星、星改大。）"""
    ring_o = ellipse(cx, cy + 0.25 * s, 0.5 * s, 0.19 * s)
    ring_i = ellipse(cx, cy + 0.25 * s, 0.35 * s, 0.1 * s)
    burst = poly(star_pts(cx, cy - 0.12 * s, 0.28 * s, inner=0.5, n=6, rot=-90)).rounded(0.03 * s)
    return [ring_o - ring_i, burst]  # 分開上色、描邊一起描


def sym_skull(cx, cy, s, detail=True):
    """骷髏（致命）。回傳 (外形, 要塗描邊色的洞)。"""
    head = circle(cx, cy - 0.1 * s, 0.4 * s)
    jaw = rrect(cx - 0.25 * s, cy + 0.08 * s, 0.5 * s, 0.34 * s, 0.1 * s)
    sil = (head | jaw).rounded(0.02 * s)
    holes = []
    for side in (-1, 1):
        eye = ellipse(cx + side * 0.165 * s, cy + 0.0 * s, 0.13 * s, 0.11 * s)
        # 生氣的眼睛：內側往下壓（切掉一塊斜的）
        cut = half_plane(cx, cy - 0.03 * s, -side * 0.5, -1)
        holes.append((eye - cut).rounded(0.015 * s))
    holes.append(poly([(cx - 0.065 * s, cy + 0.15 * s), (cx + 0.065 * s, cy + 0.15 * s), (cx, cy + 0.24 * s)]).rounded(0.015 * s))
    if detail:
        for dx in (-0.09, 0.09):
            holes.append(line([(cx + dx * s, cy + 0.3 * s), (cx + dx * s, cy + 0.38 * s)], 0.05 * s))
    return sil, union(holes)


def chain_link(cx, cy, s, angle):
    w, h, t = 0.6 * s, 0.33 * s, 0.11 * s
    outer = poly(rrect_pts(cx, cy, w, h, h / 2, angle))
    inner = poly(rrect_pts(cx, cy, w - 2 * t, h - 2 * t, h / 2 - t, angle))
    return outer - inner


def draw_chain(cv, cx, cy, s, tone, outline, d):
    """兩節扣在一起的鎖鏈：先畫 A、再畫 B 蓋上去，最後在其中一個交叉點把 A 補回上面。"""
    ang = -35
    ux, uy = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    off = 0.2 * s
    a = chain_link(cx - ux * off, cy - uy * off, s, ang)
    b = chain_link(cx + ux * off, cy + uy * off, s, ang)
    draw_sym(cv, a, tone, outline, d)
    draw_sym(cv, b, tone, outline, d)
    # 兩節的交叉點在鏈子軸線兩側，取軸線「上方」那一個讓 A 壓在 B 上面。
    side = half_plane(cx, cy, uy, -ux)
    clip = (a.grow(outline) & b.grow(outline) & side).grow(outline * 0.6)
    cv.paint(a.grow(outline) & clip, INK)
    cel_clip(cv, a, clip, tone, d)


def sym_shield(cx, cy, s):
    pts = [(-0.38, -0.36), (0, -0.46), (0.38, -0.36), (0.4, 0.02)]
    # 右邊往下彎到底尖
    for i in range(1, 9):
        t = i / 8
        x = (1 - t) ** 2 * 0.4 + 2 * (1 - t) * t * 0.36 + t * t * 0
        y = (1 - t) ** 2 * 0.02 + 2 * (1 - t) * t * 0.32 + t * t * 0.48
        pts.append((x, y))
    right = pts[3:]
    pts += [(-x, y) for x, y in right[::-1][1:]]
    return poly([(cx + x * s, cy + y * s) for x, y in pts]).rounded(0.04 * s)


def sym_spring_parts(cx, cy, s):
    zig = []
    n = 5
    for i in range(n + 1):
        x = -0.27 if i % 2 == 0 else 0.27
        zig.append((cx + x * s, cy + (-0.3 + 0.6 * i / n) * s))
    coil = line(zig, 0.13 * s)
    plates = [rrect(cx - 0.38 * s, cy - 0.47 * s, 0.76 * s, 0.15 * s, 0.075 * s),
              rrect(cx - 0.38 * s, cy + 0.32 * s, 0.76 * s, 0.15 * s, 0.075 * s)]
    return coil, plates


def puddle(cx, cy, s, lobes):
    return union([ellipse(cx + dx * s, cy + dy * s, rx * s, ry * s) for dx, dy, rx, ry in lobes])


def sym_quake_parts(cx, cy, s, gap):
    """震地：一塊地板被從中間震裂成兩半、裂口往上噴三道衝擊線、兩顆碎石飛起來。"""
    slab = rrect(cx - 0.47 * s, cy + 0.14 * s, 0.94 * s, 0.24 * s, 0.07 * s)
    crack = line([(cx - 0.02 * s, cy + 0.1 * s), (cx + 0.05 * s, cy + 0.2 * s), (cx - 0.04 * s, cy + 0.29 * s),
                  (cx + 0.02 * s, cy + 0.42 * s)], gap)
    halves = slab - crack
    bursts = []
    for ang, ln in ((-90, 0.3), (-135, 0.24), (-45, 0.24)):
        t = math.radians(ang)
        x0, y0 = cx + math.cos(t) * 0.12 * s, cy + 0.02 * s + math.sin(t) * 0.12 * s
        bursts.append(line([(x0, y0), (x0 + math.cos(t) * ln * s, y0 + math.sin(t) * ln * s)], 0.085 * s))
    rocks = [poly(rrect_pts(cx - 0.36 * s, cy - 0.12 * s, 0.13 * s, 0.11 * s, 0.03 * s, 20)),
             poly(rrect_pts(cx + 0.37 * s, cy - 0.2 * s, 0.11 * s, 0.1 * s, 0.03 * s, -25))]
    return halves, bursts, rocks


def sym_grow_parts(cx, cy, s):
    """變大：一隻小史萊姆，四個角有往外的箭頭。"""
    body = (ellipse(cx, cy + 0.06 * s, 0.27 * s, 0.25 * s) | rrect(cx - 0.27 * s, cy + 0.06 * s, 0.54 * s, 0.2 * s, 0.09 * s))
    eyes = union([ellipse(cx + dx * s, cy + 0.08 * s, 0.035 * s, 0.05 * s) for dx in (-0.09, 0.09)])
    arrows = []
    for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        ux, uy = sx / math.sqrt(2), sy / math.sqrt(2)
        bx, by = cx + ux * 0.4 * s, cy + 0.04 * s + uy * 0.4 * s
        tx, ty = cx + ux * 0.62 * s, cy + 0.04 * s + uy * 0.62 * s
        shaft = line([(bx, by), (tx - ux * 0.08 * s, ty - uy * 0.08 * s)], 0.075 * s)
        px, py = -uy, ux
        head = poly([(tx, ty), (tx - ux * 0.17 * s + px * 0.12 * s, ty - uy * 0.17 * s + py * 0.12 * s),
                     (tx - ux * 0.17 * s - px * 0.12 * s, ty - uy * 0.17 * s - py * 0.12 * s)]).rounded(0.02 * s)
        arrows.append(shaft | head)
    return body, eyes, arrows


# ═══ 技能書 ════════════════════════════════════
# 封面色、圖案、圖案的顏色（琥珀三階，或奶油白）。
BOOKS = {
    "book_instant": (PAL.TEAL, "bolt", PAL.AMBER),
    "book_double": (PAL.AMBER, "double", "cream"),
    "book_shock": (PAL.PURPLE, "shock", PAL.AMBER),
    "book_lethal": (PAL.CRIMSON, "skull", "cream"),
    "book_chain": (PAL.PINK, "chain", "cream"),
}


def draw_book_sym(cv, kind, cx, cy, s, tone, outline, d, detail=True):
    if kind == "bolt":
        draw_sym(cv, sym_bolt(cx, cy, s), tone, outline, d)
    elif kind == "double":
        draw_sym(cv, sym_double(cx, cy, s), tone, outline, d)
    elif kind == "shock":
        parts = sym_shock(cx, cy, s)
        cv.paint(union(parts).grow(outline), INK)
        for m in parts:
            fill_sym(cv, m, tone, d)
    elif kind == "skull":
        sil, holes = sym_skull(cx, cy, s, detail)
        draw_sym(cv, sil, tone, outline, d)
        cv.paint(holes, INK)
    elif kind == "chain":
        draw_chain(cv, cx, cy, s, tone, outline, d)
    else:
        raise ValueError(f"沒有這種圖案：{kind}")


def book_cover(name, color, kind, tone):
    """書封 512x768（不透明）：本色＋左上亮彎＋右下暗彎、左邊書脊、內框細線、中間大圖案。"""
    K = K_BOOK
    W, H = 512, 768
    base, dark, light = color
    cv = Canvas(W, H, bg=base)
    whole = rect_full(W, H)
    cel(cv, whole, base, dark, light, 3.5 * K, 2.5 * K)
    spine_w = 0.17 * W
    spine = rect_full(spine_w, H)
    cv.paint(spine, dark)
    cv.paint(line([(spine_w + 1.0 * K, 0), (spine_w + 1.0 * K, H)], 1.0 * K) - (whole - whole.shift(-3.5 * K, -3.15 * K)), light)
    # 內框：2 像素細線，用暗面
    fx0, fy0 = spine_w + 3.2 * K, 3.6 * K
    frame = rrect(fx0, fy0, W - fx0 - 3.6 * K, H - 2 * fy0, 3 * K)
    cv.paint(frame - frame.shrink(2 * K), dark)
    # 圖案
    cx = (fx0 + W - 3.6 * K) / 2
    draw_book_sym(cv, kind, cx, H * 0.49, 0.55 * W, tone, 2 * K, 2.2 * K)
    # 最外緣 1 螢幕像素描邊色（正對時跟程式描邊拼成 3 像素；側面時是面與面的交界線）
    cv.paint(whole - whole.shrink(1.0 * K), INK)
    save(cv, f"props/{name}.png", True, 0.95)


def book_icon(name, color, kind, tone):
    """HUD 小書 128x128（透明）：往右倒一點的書、右下露出書頁、左邊書脊、中間圖案。"""
    K = K_BOOK_ICON
    base, dark, light = color
    cv = Canvas(128, 128)
    ang = -8
    cx, cy, w, h = 58, 61, 76, 98
    cover = poly(rrect_pts(cx, cy, w, h, 9, ang))
    pages = poly(rrect_pts(cx + 7, cy + 6, w, h, 9, ang))
    sil = cover | pages
    cv.paint(sil.grow(2 * K), INK)
    cv.paint(pages, CREAM)
    cv.paint(pages - pages.shift(-1.2 * K, -1.1 * K), PAL.WALL[2])
    cel(cv, cover, base, dark, light, 1.8 * K, 1.3 * K)
    spine = poly(rotate_pts([(cx - w / 2 - 2, cy - h / 2 - 2), (cx - w / 2 + 0.2 * w, cy - h / 2 - 2),
                             (cx - w / 2 + 0.2 * w, cy + h / 2 + 2), (cx - w / 2 - 2, cy + h / 2 + 2)], cx, cy, ang)) & cover
    cv.paint(spine, dark)
    scx, scy = rotate_pts([(cx + 0.09 * w, cy)], cx, cy, ang)[0]
    size = 0.62 * w if kind != "chain" else 0.66 * w
    draw_book_sym(cv, kind, scx, scy, size, tone, 1.5 * K, 1.1 * K, detail=False)
    save(cv, f"ui/icon_{name}.png", False, 0.85)


# ═══ 問號箱、地雷 ═══════════════════════════════
def question_mark(cx, cy, s):
    """幾何問號：一段鉤子＋一個點，粗細一致、圓頭。回傳 (鉤子, 點)。"""
    w = 0.15 * s
    r = 0.2 * s
    hx, hy = cx, cy - 0.2 * s
    pts = [(hx + r * math.cos(math.radians(t)), hy + r * math.sin(math.radians(t))) for t in range(-170, 31, 5)]
    ex, ey = pts[-1]
    sx, sy = cx, cy + 0.1 * s
    for i in range(1, 11):
        t = i / 10
        cxp, cyp = cx + 0.02 * s, cy + 0.0 * s
        pts.append(((1 - t) ** 2 * ex + 2 * (1 - t) * t * cxp + t * t * sx, (1 - t) ** 2 * ey + 2 * (1 - t) * t * cyp + t * t * sy))
    pts.append((sx, sy + 0.04 * s))
    return line(pts, w), circle(cx, cy + 0.33 * s, w * 0.62)


def itembox():
    """問號箱的一面 512x512（不透明，六面同一張）：琥珀本色、左上亮彎右下暗彎、內框細線、奶油白問號。
    朝哪一面亮、哪一面暗由 textured_box.gdshader 依面朝向乘 1.0／0.9／0.78，貼圖只管一面內的明暗。"""
    K = K_BOX
    S = 512
    base, dark, light = PAL.AMBER
    cv = Canvas(S, S, bg=base)
    whole = rect_full(S, S)
    cel(cv, whole, base, dark, light, 2.6 * K, 2.0 * K)
    inner = rrect(4.2 * K, 4.2 * K, S - 8.4 * K, S - 8.4 * K, 4 * K)
    cv.paint(inner - inner.shrink(2 * K), dark)
    hook, dot = question_mark(S / 2, S / 2 + 0.026 * S * 0.78, S * 0.78)
    q = hook | dot
    cv.paint(q.grow(2 * K), INK)
    cel(cv, q, CREAM, PAL.WALL[2], None, 1.6 * K)
    # 四角的鉚釘：小圓、暗面描邊，讓它像箱子不像牌子
    for x, y in ((2.6, 2.6), (S / K - 2.6, 2.6), (2.6, S / K - 2.6), (S / K - 2.6, S / K - 2.6)):
        rv = circle(x * K, y * K, 0.9 * K)
        cv.paint(rv.grow(0.6 * K), dark)
        cv.paint(rv, light)
    cv.paint(whole - whole.shrink(1.0 * K), INK)
    save(cv, "props/itembox.png", True, 0.95)


def mine():
    """黏液地雷 256x256（透明，平貼地上，從上往下看）：一灘紫黏液、兩顆冒起來的泡泡、旁邊兩滴。"""
    K = K_MINE
    base, dark, light = PAL.PURPLE
    cv = Canvas(256, 256)
    cx, cy = 128, 134
    lobes = [(0, 0, 0.36, 0.22), (-0.2, 0.05, 0.2, 0.15), (0.21, 0.06, 0.18, 0.14), (0.04, -0.1, 0.22, 0.14),
             (-0.06, 0.13, 0.2, 0.12), (0.28, -0.04, 0.1, 0.09)]
    sil = puddle(cx, cy, 256, lobes).rounded(2 * K)
    drops = [circle(cx - 0.4 * 256, cy - 0.12 * 256, 0.045 * 256), circle(cx + 0.38 * 256, cy + 0.16 * 256, 0.035 * 256)]
    for m in [sil] + drops:
        cv.paint(m.grow(3 * K), INK)
    for m in [sil] + drops:
        cv.paint(m, base)
        cv.paint(m - m.shift(-3 * K, -2.6 * K), dark)
    # 表面的亮面：兩塊平的橢圓
    for dx, dy, rx, ry, ang in ((-0.17, -0.07, 0.1, 0.045, -12), (0.16, -0.12, 0.06, 0.03, -10)):
        cv.paint(ellipse(cx + dx * 256, cy + dy * 256, rx * 256, ry * 256, ang), light)
    # 冒起來的泡泡：自己描 2 像素細線
    for dx, dy, r in ((-0.03, -0.17, 0.085), (0.15, 0.02, 0.06)):
        b = circle(cx + dx * 256, cy + dy * 256, r * 256)
        cv.paint(b.grow(2 * K), INK)
        cel(cv, b, base, dark, light, 1.6 * K, 1.2 * K)
        cv.paint(circle(cx + (dx - r * 0.38) * 256, cy + (dy - r * 0.38) * 256, r * 0.3 * 256), CREAM)
    save(cv, "props/mine.png", False, 0.9)


# ═══ 道具徽章 ═══════════════════════════════════
# 底色理由：shield 青藍（果凍護盾、冷靜防守）、spring 琥珀（彈起來的能量，跟跳斬鈕同色系，因為效果是跳斬冷卻好）、
# mine 紫（跟地上的黏液地雷同色）、quake 深紅（衝擊、危險；不用地板色，免得 HUD 跟陶土地板糊在一起）、
# grow 粉紅（跟史萊姆角色色都分得開）。五色色相錯開，並排也分得清楚。
ITEMS = {
    "item_shield": PAL.TEAL,
    "item_spring": PAL.AMBER,
    "item_mine": PAL.PURPLE,
    "item_quake": PAL.CRIMSON,
    "item_grow": PAL.PINK,
}
# 道具鈕下緣會壓兩個字的短名（圓心往下 0.62r），圖案整體往上挪一點，不跟字疊。
SYM_CY = 128 - 0.1 * 128


def badge(color):
    K = K_ITEM
    base, dark, light = color
    cv = Canvas(256, 256)
    r = 128 - 3 * K - 0.5
    disc = circle(128, 128, r)
    cv.paint(disc.grow(3 * K), INK)
    cel(cv, disc, base, dark, light, 4 * K, 3 * K)
    return cv


def item_icons():
    K = K_ITEM
    o, d = 2 * K, 2.2 * K
    s = 128 * 0.95
    cx, cy = 128, SYM_CY
    for name, color in ITEMS.items():
        cv = badge(color)
        if name == "item_shield":
            sh = sym_shield(cx, cy, s * 0.95)
            cv.paint(sh.grow(o), INK)
            cv.paint(sh, CREAM)
            cv.paint(sh & half_plane(cx, cy, 1, 0), PAL.WALL[2])
            cv.paint(line([(cx, cy - 0.4 * s), (cx, cy + 0.38 * s)], 2 * K) & sh.shrink(1.5 * K), PAL.WALL[1])
        elif name == "item_spring":
            coil, plates = sym_spring_parts(cx, cy, s * 0.92)
            draw_sym(cv, coil, "cream", o, d)
            for p in plates:
                draw_sym(cv, p, "cream", o, d)
        elif name == "item_mine":
            # 扁扁寬寬的一灘（太圓會像雲），旁邊兩滴，上面冒兩顆泡泡
            pl = puddle(cx, cy + 0.17 * s, s, [(0, 0, 0.44, 0.14), (-0.22, -0.05, 0.19, 0.11), (0.17, -0.06, 0.21, 0.12)]).rounded(0.03 * s)
            draw_sym(cv, pl, "cream", o, d)
            for bx, by, br in ((-0.5, 0.2, 0.055), (0.52, 0.12, 0.045)):
                draw_sym(cv, circle(cx + bx * s, cy + by * s, br * s), "cream", o, d * 0.5)
            for bx, by, br in ((-0.06, -0.12, 0.12), (0.19, -0.29, 0.08)):
                b = circle(cx + bx * s, cy + by * s, br * s)
                draw_sym(cv, b, "cream", o, d * 0.7)
        elif name == "item_quake":
            halves, bursts, rocks = sym_quake_parts(cx, cy, s, 0.06 * s)
            for m in bursts + rocks:
                cv.paint(m.grow(o), INK)
            for m in bursts + rocks:
                fill_sym(cv, m, "cream", d * 0.6)
            draw_sym(cv, halves, "cream", o, d)
        elif name == "item_grow":
            body, eyes, arrows = sym_grow_parts(cx, cy, s * 0.95)
            for a in arrows:
                cv.paint(a.grow(o), INK)
            for a in arrows:
                fill_sym(cv, a, "cream", d * 0.6)
            draw_sym(cv, body, "cream", o, d)
            cv.paint(eyes, INK)
        else:
            raise ValueError(name)
        save(cv, f"ui/{name}.png", False, 0.9)


def item_slot():
    """空道具格 256x256（透明）：一圈牆石色的環，中間空著（程式在下面鋪半透明深色）。
    環內緣（含描邊）在半徑 0.65 左右，程式鋪的底色到 0.8 會被環蓋住，不會從環外露出來。"""
    K = K_ITEM
    base, dark, light = PAL.WALL
    cv = Canvas(256, 256)
    r = 128 - 3 * K - 0.5
    ring = circle(128, 128, r) - circle(128, 128, 0.73 * 128)
    cv.paint(ring.grow(3 * K), INK)
    cel(cv, ring, base, dark, light, 3 * K, 2.4 * K)
    save(cv, "ui/item_slot.png", False, 0.85)


# ═══ 預覽 ══════════════════════════════════════
def _font(size):
    path = os.path.join(FONT_DIR, "GenJyuuGothic-Bold.ttf")
    if not os.path.exists(path):
        raise FileNotFoundError(f"預覽要用的字型不在：{path}")
    return ImageFont.truetype(path, size)


def _small(img, w, h):
    return img.convert("RGBA").resize((round(w), round(h)), Image.BOX)


def preview():
    imgs = dict(made)
    floor = tuple(int(PAL.FLOOR[0][i:i + 2], 16) for i in (0, 2, 4))
    ink = tuple(int(INK[i:i + 2], 16) for i in (0, 2, 4))
    cream = tuple(int(CREAM[i:i + 2], 16) for i in (0, 2, 4))
    W, H = 1640, 1470
    sheet = Image.new("RGBA", (W, H), floor + (255,))
    dr = ImageDraw.Draw(sheet)
    f_name, f_head = _font(15), _font(22)

    def name(x, y, s):
        dr.text((x, y), s, font=f_name, fill=cream, stroke_width=3, stroke_fill=ink, anchor="mt")

    def head(x, y, s):
        dr.text((x, y), s, font=f_head, fill=cream, stroke_width=4, stroke_fill=ink, anchor="lt")

    def put(img, x, y):
        sheet.alpha_composite(img.convert("RGBA"), (round(x), round(y)))

    # 第一排：書封（放大 200 寬）＋遊戲裡大小（35x52）
    head(20, 14, "書封 props/book_*.png（左：放大；右下小的：遊戲裡正對鏡頭約 35x52）")
    x = 20
    for n in BOOKS:
        big = _small(imgs[f"props/{n}.png"], 200, 300)
        put(big, x, 50)
        put(_small(imgs[f"props/{n}.png"], 35, 52), x + 206, 298)
        name(x + 120, 356, n)
        x += 320
    # 第二排：書圖示（放大 128）＋遊戲裡 26
    head(20, 392, "HUD 書圖示 ui/icon_book_*.png（放大 128；旁邊是遊戲裡 26）")
    x = 20
    for n in BOOKS:
        put(imgs[f"ui/icon_{n}.png"], x, 428)
        put(_small(imgs[f"ui/icon_{n}.png"], 26, 26), x + 140, 520)
        name(x + 80, 562, f"icon_{n}")
        x += 320
    # 第三排：問號箱、地雷
    head(20, 600, "問號箱（放大 256／遊戲裡 36，程式依面朝向乘 1.0、0.9、0.78）　地雷（原尺寸 256／遊戲裡約 69x56）")
    put(_small(imgs["props/itembox.png"], 256, 256), 20, 636)
    bx = 290
    box_small = _small(imgs["props/itembox.png"], 36, 36)
    for band in (1.0, 0.9, 0.78):
        a = np.array(box_small).astype(np.float32)
        a[..., :3] *= band
        put(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA"), bx, 856)
        bx += 46
    name(160, 900, "props/itembox.png")
    put(imgs["props/mine.png"], 460, 636)
    put(_small(imgs["props/mine.png"], 69, 56), 730, 836)
    name(590, 900, "props/mine.png")
    # 第四排：道具徽章與空框：遊戲裡 92（模擬程式加的外圈與短名）＋放大 140
    head(20, 935, "道具徽章 ui/item_*.png、空框 ui/item_slot.png（左：遊戲裡 92，模擬程式畫的外圈、短名、染色；右：放大）")
    short = {"item_shield": "護盾", "item_spring": "彈簧", "item_mine": "地雷", "item_quake": "震地", "item_grow": "變大"}
    ring_cols = {"item_shield": (115, 217, 255), "item_spring": (255, 242, 89), "item_mine": (115, 255, 89),
                 "item_quake": (255, 153, 76), "item_grow": (255, 102, 191)}
    f_btn = _font(18)
    cy_row = 1050
    for i, n in enumerate(list(ITEMS) + ["item_slot"]):
        cxp = 20 + 51 + i * 270
        if n == "item_slot":
            # 程式：先鋪 0.8r 的半透明深色，再疊染過色的框，寫「道具」
            over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(over).ellipse((cxp - 46 * 0.8, cy_row - 46 * 0.8, cxp + 46 * 0.8, cy_row + 46 * 0.8), fill=(64, 69, 82, 140))
            sheet.alpha_composite(over)
            slot = np.array(_small(imgs["ui/item_slot.png"], 92, 92)).astype(np.float32)
            slot *= np.array([0.78, 0.8, 0.86, 0.75], np.float32)
            put(Image.fromarray(np.clip(slot, 0, 255).astype(np.uint8), "RGBA"), cxp - 46, cy_row - 46)
            dr.text((cxp, cy_row), "道具", font=_font(24), fill=(179, 184, 199, 204), anchor="mm")
        else:
            put(_small(imgs[f"ui/{n}.png"], 92, 92), cxp - 46, cy_row - 46)
            dr.ellipse((cxp - 51, cy_row - 51, cxp + 51, cy_row + 51), outline=ring_cols[n] + (153,), width=3)
            dr.text((cxp, cy_row + 46 * 0.62), short[n], font=f_btn, fill=(255, 255, 255), stroke_width=3,
                    stroke_fill=(13, 13, 20), anchor="mm")
        put(_small(imgs[f"ui/{n}.png"], 140, 140), cxp + 62, cy_row - 70)
        name(cxp + 90, cy_row + 76, n)
    # 第五排：原尺寸（看描邊、透明邊）
    head(20, 1160, "原尺寸（看描邊粗細、透明邊有沒有黑邊）")
    put(imgs["ui/item_grow.png"], 20, 1196)
    put(imgs["ui/item_quake.png"], 290, 1196)
    put(imgs["ui/item_spring.png"], 560, 1196)
    put(imgs["ui/item_slot.png"], 830, 1196)
    put(imgs["ui/icon_book_chain.png"], 1100, 1196)
    put(imgs["ui/icon_book_lethal.png"], 1240, 1196)
    put(imgs["ui/icon_book_shock.png"], 1380, 1196)
    put(imgs["ui/icon_book_double.png"], 1100, 1326)
    put(imgs["ui/icon_book_instant.png"], 1240, 1326)
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    sheet.convert("RGB").save(PREVIEW)
    print(f"預覽：{os.path.relpath(PREVIEW, ROOT)}")


def main():
    print(f"K：書封 {K_BOOK:.1f}、書圖示 {K_BOOK_ICON:.2f}、問號箱 {K_BOX:.1f}、地雷 {K_MINE:.2f}、道具徽章 {K_ITEM:.2f}")
    for n, (color, kind, tone) in BOOKS.items():
        book_cover(n, color, kind, tone)
        book_icon(n, color, kind, tone)
    itembox()
    mine()
    item_icons()
    item_slot()
    if len(made) != 18:
        raise RuntimeError(f"應該畫 18 張，實際 {len(made)} 張")
    preview()


if __name__ == "__main__":
    main()
