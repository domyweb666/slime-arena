# 第三版畫風（向量平塗）的環境素材，共 19 張：地板、場外、圍牆、角柱、草叢、地上點綴、場外裝飾。
#
# 多米的要求（2026-12-17，規格在 docs/畫風規格-第三版.md，目標長相看 素材原圖/第三版樣板_C.png）：
#   大色塊、清楚的幾何形狀、粗細一致的深色描邊、三階明暗（本色／右下暗面／左上亮面，光從左上）、圓角幾何。
#   草叢由大葉片組成（一叢 5～7 片，後排暗、前排本色、每叢一片亮青綠葉，每片自己描邊、一條葉脈）。
#   第四版（同日）：地板改素色（荒野亂鬥那種，只有兩大片很淡的變化色）、圍牆改一塊一塊的方塊（見「圍牆、角柱」），
#   整體配色要極簡、場景寧可素；平塗模式地上不放點綴（arena.gd）。
#   不准像素、抖色、漸層、雜訊、後製。顏色只能用 flat_palette.py 的。
#
# 輸出到 assets/flat/<相對路徑>，尺寸跟卡通版一樣（圍牆三張是平塗專用的方塊面，尺寸自己定）；
# 卡通版透明的地方這裡也透明，地板類不透明。另外拼一張預覽 素材原圖/平塗素材_環境.png。
#
# 用法：python tools/art/draw_flat_env.py
#
# ── 描邊粗細的換算（K＝幾個貼圖像素等於畫面上 1 像素）────────────────────────
# 視窗 1280x720，鏡頭 camera_size 15 公尺、俯角 55°、垂直視角 30° → 畫面中間約 720/15 = 48 螢幕像素 = 1 公尺
# （上緣約 40、下緣約 57）。地面的前後方向再乘 sin55° = 0.82；直立的面（牆、柱、Sprite3D FIXED_Y）
# 上下方向乘 cos55° = 0.57。外描邊畫面上 3 像素 = 3K 貼圖像素，細線 2 像素 = 2K。
#   floor.png       1024 蓋 11 公尺（arena.gd 的 FLAT_GROUND_TEXTURE_WORLD_SIZE；22 公尺的場地剛好 2x2 張，
#                   一張只有兩片變化色，整場約 8 片，跟樣板一樣素）→ 93 px/m，K = 1.94。
#   floor_outside   512 蓋 8 公尺（arena.gd OUTER_TEXTURE_WORLD_SIZE）→ K = 1.33。
#   wall_side       256x128 貼一塊牆塊的側面（1.222 x 0.9 公尺）→ 橫向 K = 4.36。
#                   做法：在「畫面比例」的畫布（256x108，等比）上畫，最後直向拉長成 128。
#   wall_top        256x256 貼一塊牆塊的頂面（1.222 x 1.0 公尺），先畫 256x172 再拉成 256。
#   post.png        256x256 貼角柱的一個側面（1.0 x 1.4 公尺）→ 橫向 K = 5.33，先畫 256x206 再拉成 256。
#   grass_base/flat 512 蓋 2*1.9*1.08 = 4.10 公尺 → 125 px/m，K = 2.6。
#   grass_tuft_*    平塗一撮 2.2～2.8 公尺寬（grass_patch.gd，一叢 3～4 撮），取 2.5 → K = 4.3。
#                   畫的是「畫面上該長的樣子」；FIXED_Y 會把高度壓成 57%，要程式把 scale.y 設 1/cos55° = 1.74 才會一樣。
#   floor_deco_*    256 蓋 0.5～0.9 公尺，取 0.7 → K = 7.6。
#   prop_*          512 蓋 2.2～3.0 公尺寬，取 2.6 → K = 4.1。同草撮，FIXED_Y 會壓扁高度。
#
# ── 跟 shader 的配合（細節寫在報告，要負責程式的人改）──────────────────────
#   ground.gdshader 卡通預設會壓暗 0.8、降對比 0.75、降飽和 0.3，平塗要跟 HD-2D 一樣設 1／1／0，不然顏色跑掉。
#   textured_box.gdshader 平塗模式（flat_style）：頂面、正面、朝左的面照原色，朝右的面乘 flat_side_shade ≈ 牆的暗面。
#   所以牆側與柱面畫「本色」、牆頂畫「亮面」，讓 shader 去把右側面壓成暗面，不用另外改。
import math
import os
import random
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flat_palette as PAL  # noqa: E402
from flat_lib import SS, Canvas, Mask, cel, circle, ellipse, font, line, poly, rrect, rgb  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DEST = os.path.join(ROOT, "assets", "flat")
PREVIEW = os.path.join(ROOT, "素材原圖", "平塗素材_環境.png")

INK = PAL.INK
FLOOR, FLOOR_VAR = PAL.FLOOR, PAL.FLOOR_VAR
GRASS, LEAF = PAL.GRASS, PAL.LEAF_BRIGHT
WALL, OUTSIDE, AMBER = PAL.WALL, PAL.OUT, PAL.AMBER

PX_PER_M = 48.0
COS_PITCH = math.cos(math.radians(55))   # 直立的面上下方向被壓扁的比例
SIN_PITCH = math.sin(math.radians(55))   # 地面前後方向被壓扁的比例

FLOOR_WORLD_M = 11.0
FLOOR_PX = 1024
K_FLOOR = FLOOR_PX / FLOOR_WORLD_M / PX_PER_M
K_OUTSIDE = 512 / 8.0 / PX_PER_M
K_GRASS_BASE = 512 / (2 * 1.9 * 1.08) / PX_PER_M
K_TUFT = 512 / 2.5 / PX_PER_M
K_DECO = 256 / 0.7 / PX_PER_M
K_PROP = 512 / 2.6 / PX_PER_M

# 每張圖：(寬, 高, 不透明)。尺寸不對就報錯。
SPEC = {
    "tiles/floor.png": (1024, 1024, True),
    "tiles/floor_outside.png": (512, 512, True),
    "tiles/wall_side.png": (256, 128, True),
    "tiles/wall_top.png": (256, 256, True),
    "tiles/post.png": (256, 256, True),
    "env/grass_base.png": (512, 512, False),
    "env/grass_flat.png": (512, 512, False),
    "env/grass_tuft_1.png": (512, 512, False),
    "env/grass_tuft_2.png": (512, 512, False),
    "env/grass_tuft_3.png": (512, 512, False),
    **{f"env/floor_deco_{i}.png": (256, 256, False) for i in range(1, 7)},
    "env/prop_boulder.png": (512, 512, False),
    "env/prop_crystal.png": (512, 512, False),
    "env/prop_tree.png": (512, 512, False),
}

made = {}  # 相對路徑 → PIL 圖


# ── 小工具 ───────────────────────────────────────
def finish(cv, out_w, out_h):
    """畫布縮回輸出尺寸。畫布比輸出矮時（畫面比例畫布），直向拉長成輸出高度；左右不動，所以接縫不變。"""
    if cv.w != out_w:
        raise ValueError(f"畫布寬 {cv.w} 跟輸出寬 {out_w} 不一樣，只准直向拉長")
    pre = cv.a * cv.alpha[..., None]
    al = cv.alpha
    if cv.h != out_h:
        size = (out_w * SS, out_h * SS)
        pre = cv2.resize(pre, size, interpolation=cv2.INTER_LINEAR)
        al = cv2.resize(al, size, interpolation=cv2.INTER_LINEAR)
    h, w = out_h, out_w
    pre = pre.reshape(h, SS, w, SS, 3).mean((1, 3))
    al = al.reshape(h, SS, w, SS).mean((1, 3))
    col = pre / np.maximum(al[..., None], 1e-6)
    out = np.dstack([col, al[..., None] * 255.0])
    return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGBA")


def bleed(im):
    """透明像素的 RGB 填成旁邊不透明的顏色，Godot 線性取樣、mipmap 時邊緣才不會滲出黑邊。透明度不動。"""
    arr = np.array(im).astype(np.float32)
    a = arr[..., 3]
    known = a > 0
    if known.all():
        return im
    if not known.any():
        raise ValueError("整張圖都是透明的")
    col = arr[..., :3] * known[..., None]
    w = known.astype(np.float32)
    filled = known.copy()
    for _ in range(64):
        if filled.all():
            break
        cb = cv2.blur(col, (3, 3))
        wb = cv2.blur(w, (3, 3))
        new = (~filled) & (wb > 0)
        col[new] = cb[new] / wb[new][:, None]
        w[new] = 1.0
        filled |= new
    if not filled.all():
        col[~filled] = arr[..., :3][known].mean(0)
    arr[..., :3] = np.where(known[..., None], arr[..., :3], col)
    return Image.fromarray(np.clip(arr + 0.5, 0, 255).astype(np.uint8), "RGBA")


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
    path = os.path.join(DEST, *rel.split("/"))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)
    made[rel] = im.convert("RGBA")
    print(f"[draw_flat_env] {rel} {im.size}")


def wrap_paint(cv, m, color, period_x, period_y=None):
    """無縫重複的貼圖：形狀在上下左右的鄰格各畫一次。"""
    for dx in (-period_x, 0, period_x):
        for dy in ((0,) if period_y is None else (-period_y, 0, period_y)):
            cv.paint(m.shift(dx, dy), color)


def bbox(m):
    """形狀實際有塗到的範圍（最終像素，浮點）：x0, y0, x1, y1。"""
    ys, xs = np.nonzero(m.a)
    if len(xs) == 0:
        raise ValueError("空的形狀")
    return ((m.x0 + xs.min()) / SS, (m.y0 + ys.min()) / SS, (m.x0 + xs.max() + 1) / SS, (m.y0 + ys.max() + 1) / SS)


def union(ms):
    out = ms[0]
    for m in ms[1:]:
        out = out | m
    return out


def leaf_pts(bx, by, ang, length, width, bend=0.0, n=40):
    """一片葉子：從葉柄 (bx, by) 往 ang 度長（0 朝上、正的往右倒），最寬在偏下，葉尖尖。bend 是往側邊彎的量。"""
    a = math.radians(ang)
    ux, uy = math.sin(a), -math.cos(a)
    px, py = -uy, ux
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        half = width / 2 * math.sin(math.pi * t ** 0.8) ** 0.8
        off = bend * math.sin(math.pi * t * 0.9)
        cx, cy = bx + ux * length * t + px * off, by + uy * length * t + py * off
        left.append((cx - px * half, cy - py * half))
        right.append((cx + px * half, cy + py * half))
    return left + right[::-1]


def leaf_vein(bx, by, ang, length, bend, t0=0.12, t1=0.72, n=12):
    a = math.radians(ang)
    ux, uy = math.sin(a), -math.cos(a)
    px, py = -uy, ux
    pts = []
    for i in range(n + 1):
        t = t0 + (t1 - t0) * i / n
        off = bend * math.sin(math.pi * t * 0.9)
        pts.append((bx + ux * length * t + px * off, by + uy * length * t + py * off))
    return pts


# ═══ 地板 ═══════════════════════════════════════
def floor():
    """場內地板（512，一張蓋 8 公尺，上下左右無縫）：第四版素色（多米 2026-12-17：要荒野亂鬥那種素色地板、
    不要一堆紋路；同日又說整體配色要極簡、場景寧可素）。整片地板本色，只有兩大片圓滾滾、跟本色只差一點的變化色，
    沒有石板、石縫、裂縫。"""
    s = FLOOR_PX
    px_per_m = s / FLOOR_WORLD_M
    cv = Canvas(s, s, bg=FLOOR[0])
    # (中心 x, 中心 y, 半寬, 半高, 角度)，單位公尺；一大一小錯開，拼起來看不出重複。
    for cx, cy, rx, ry, ang in ((3.0, 3.2, 2.2, 1.4, 8), (8.2, 8.0, 1.3, 0.85, -6)):
        pts = []
        for i in range(48):
            t = 2 * math.pi * i / 48
            k = 1 + 0.08 * math.sin(2 * t + math.radians(ang)) + 0.04 * math.cos(3 * t)
            pts.append(((cx + rx * k * math.cos(t)) * px_per_m, (cy + ry * k * math.sin(t)) * px_per_m))
        wrap_paint(cv, poly(pts).rounded(6 * K_FLOOR), FLOOR_VAR, s, s)
    save("tiles/floor.png", finish(cv, s, s))


def floor_outside():
    """場外（512，一張蓋 8 公尺，無縫）：深藍底，散一些圓滾滾的暗色團塊（樣板的背景），不搶戲。"""
    s = 512
    k = K_OUTSIDE
    rng = random.Random(88)
    centers = []
    for _ in range(4000):
        if len(centers) >= 9:
            break
        c = (rng.uniform(0, s), rng.uniform(0, s))
        far = True
        for o in centers:
            dx = min(abs(c[0] - o[0]), s - abs(c[0] - o[0]))
            dy = min(abs(c[1] - o[1]), s - abs(c[1] - o[1]))
            if math.hypot(dx, dy) < 150:
                far = False
                break
        if far:
            centers.append(c)
    if len(centers) < 7:
        raise RuntimeError(f"場外團塊只放得下 {len(centers)} 個")
    cv = Canvas(s, s, bg=OUTSIDE[0])
    for cx, cy in centers:
        r = rng.uniform(26, 38) * k
        blob = circle(cx, cy, r)
        for _ in range(rng.choice((1, 2, 2))):
            a = rng.uniform(0, 2 * math.pi)
            r2 = r * rng.uniform(0.55, 0.8)
            blob = blob | circle(cx + math.cos(a) * r * 0.9, cy + math.sin(a) * r * 0.9, r2)
        wrap_paint(cv, blob, OUTSIDE[1], s, s)
    save("tiles/floor_outside.png", finish(cv, s, s))


# ═══ 圍牆、角柱 ══════════════════════════════════
# 第四版（多米 2026-12-17：圍牆要一塊一塊正方形拼成、每塊紋路很簡單）：圍牆在平塗模式是一塊一塊的方塊
# （arena.gd 的 FLAT_WALL_BLOCK_*），每塊自己一個 BoxMesh、自己一圈程式外框（outline_flat 3 像素），塊跟塊之間留縫。
# 這三張只給平塗模式用，每個面剛好貼一張：
#   wall_side.png  牆塊的側面（1.222 x 0.9 公尺）：整片本色，上緣 2 像素暗面（跟頂面的交界），貼地 3 像素描邊色
#                  （外框撐出去的那圈在地板底下被蓋掉，貼地這條要自己畫）。朝右的面 shader 會自己壓成暗面。
#   wall_top.png   牆塊與角柱的頂面（1.222 x 1.0 公尺）：整片亮面，中間一個凹框（2 像素本色線）。
#   post.png       角柱的側面（1.0 x 1.4 公尺，比牆塊高一截）：本色，正中一顆琥珀菱形。
# 寬度方向都不畫線（左右邊緣由外框和塊間的縫分開），所以 1.0 公尺寬的端面裁掉一點也看不出來。
WALL_BLOCK_M = (22.0 / 18, 0.9, 1.0)   # 長、高、厚（arena.gd：場地 22 公尺分 18 塊）
POST_BLOCK_M = (1.0, 1.4)
K_BLOCK = 256 / (WALL_BLOCK_M[0] * PX_PER_M)


def wall_side():
    k = K_BLOCK
    w, h = 256, 128
    hs = round(WALL_BLOCK_M[1] * PX_PER_M * COS_PITCH * k)   # 畫面比例的畫布高
    cv = Canvas(w, hs, bg=WALL[0])
    cv.paint(rrect(-10, -10, w + 20, 2 * k + 10, 0), WALL[1])
    cv.paint(rrect(-10, hs - 3 * k, w + 20, 3 * k + 10, 0), INK)
    save("tiles/wall_side.png", finish(cv, w, h))


def wall_top():
    k = K_BLOCK
    w, h = 256, 256
    hs = round(WALL_BLOCK_M[2] * PX_PER_M * SIN_PITCH * k)
    cv = Canvas(w, hs, bg=WALL[2])
    ins_x, ins_y = w * 0.24, hs * 0.24
    frame = rrect(ins_x, ins_y, w - 2 * ins_x, hs - 2 * ins_y, 1.5 * k)
    cv.paint(frame.grow(2 * k) - frame, WALL[0])
    save("tiles/wall_top.png", finish(cv, w, h))


def post():
    k = 256 / (POST_BLOCK_M[0] * PX_PER_M)
    w, h = 256, 256
    hs = round(POST_BLOCK_M[1] * PX_PER_M * COS_PITCH * k)
    cv = Canvas(w, hs, bg=WALL[0])
    cx, cy = w / 2, (2 * k + hs - 3 * k) / 2
    dw, dh = 9 * k, 11 * k
    gem = poly([(cx, cy - dh), (cx + dw, cy), (cx, cy + dh), (cx - dw, cy)]).rounded(1.5 * k)
    cv.paint(gem.grow(2 * k), INK)
    cv.paint(gem, AMBER[0])
    right = rrect(cx, cy - dh - 10, dw + 10, 2 * dh + 20, 0)
    cv.paint(gem & right, AMBER[1])
    cv.paint(rrect(-10, -10, w + 20, 2 * k + 10, 0), WALL[1])
    cv.paint(rrect(-10, hs - 3 * k, w + 20, 3 * k + 10, 0), INK)
    save("tiles/post.png", finish(cv, w, h))


# ═══ 草叢 ═══════════════════════════════════════
def grass_base():
    """俯視的圓形草皮（512，圓直徑約等於圖寬）：從上往下看的一圈大葉子。外圈 9 片暗面（亮面一彎用本色）、
    中間 5 片本色，整圈外描邊 3 像素、葉子之間 2 像素細線。上面還會插 8 撮草，所以這張要安靜。"""
    k = K_GRASS_BASE
    s = 512
    c = s / 2
    stroke, thin = 3 * k, 2 * k
    tip_r = c - stroke - 4
    rng = random.Random(31)
    outer = []
    n_out = 9
    for i in range(n_out):
        a = i * 360 / n_out + rng.uniform(-6, 6)
        r0 = 40
        length = tip_r - r0
        bx, by = c + math.sin(math.radians(a)) * r0, c - math.cos(math.radians(a)) * r0
        bend = rng.uniform(-12, 12)
        outer.append((poly(leaf_pts(bx, by, a, length, 170, bend)).rounded(1.5 * k), (bx, by, a, length, bend)))
    inner = []
    n_in = 5
    for i in range(n_in):
        a = (i + 0.5) * 360 / n_in + rng.uniform(-8, 8)
        r0 = 10
        length = rng.uniform(140, 160)
        bx, by = c + math.sin(math.radians(a)) * r0, c - math.cos(math.radians(a)) * r0
        bend = rng.uniform(-10, 10)
        inner.append((poly(leaf_pts(bx, by, a, length, 125, bend)).rounded(1.5 * k), (bx, by, a, length, bend)))
    core = circle(c, c, 150)
    sil = union([core] + [m for m, _ in outer])
    x0, y0, x1, y1 = bbox(sil.grow(stroke))
    if x0 < 1 or y0 < 1 or x1 > s - 1 or y1 > s - 1:
        raise ValueError(f"草皮超出圖邊：{(x0, y0, x1, y1)}")

    cv = Canvas(s, s)
    cv.paint(sil.grow(stroke), INK)
    cv.paint(core, GRASS[1])
    for m, (bx, by, a, length, bend) in outer:
        cv.paint(m.grow(thin), INK)
        cel(cv, m, GRASS[1], None, GRASS[0], 0, 3 * k)
        cv.paint(line(leaf_vein(bx, by, a, length, bend, 0.3), thin) & m, INK)
    for m, (bx, by, a, length, bend) in inner:
        cv.paint(m.grow(thin), INK)
        cel(cv, m, GRASS[0], GRASS[1], GRASS[2], 3.5 * k, 3 * k)
    save("env/grass_base.png", finish(cv, s, s))


def grass_flat():
    """被壓平的草皮：同樣大小的圓，葉子東倒西歪地貼在地上，全部用暗面、沒有亮面，一看就知道藏不了人。"""
    k = K_GRASS_BASE
    s = 512
    c = s / 2
    stroke, thin = 3 * k, 2 * k
    rng = random.Random(47)
    disc = circle(c, c, 205)
    for i in range(14):
        a = math.radians(i * 360 / 14 + rng.uniform(-5, 5))
        disc = disc | circle(c + math.cos(a) * 200, c + math.sin(a) * 200, rng.uniform(34, 44))
    x0, y0, x1, y1 = bbox(disc.grow(stroke))
    if x0 < 1 or y0 < 1 or x1 > s - 1 or y1 > s - 1:
        raise ValueError(f"壓平草皮超出圖邊：{(x0, y0, x1, y1)}")
    cv = Canvas(s, s)
    cv.paint(disc.grow(stroke), INK)
    cv.paint(disc, GRASS[1])
    inside = disc.shrink(thin)
    for i in range(13):
        r = math.sqrt(rng.uniform(0.02, 1.0)) * 170
        t = rng.uniform(0, 2 * math.pi)
        bx, by = c + math.cos(t) * r, c + math.sin(t) * r
        # 葉子大致順著同一個方向倒（被砸扁），帶一點亂。
        ang = 100 + rng.uniform(-35, 35)
        m = poly(leaf_pts(bx - 70, by, ang, rng.uniform(120, 160), rng.uniform(60, 80), rng.uniform(-15, 15))).rounded(1.5 * k)
        m = m & inside
        cv.paint(m.grow(thin) & inside, INK)
        cv.paint(m, GRASS[0] if i % 4 == 0 else GRASS[1])
    save("env/grass_flat.png", finish(cv, s, s))


# 草撮：每片 (角色, 角度, 長, 寬, 彎, 葉柄左右偏移)。角色：back 後排暗、back_lit 後排改本色、front 前排、bright 亮葉。
# 2026-12-17 多米：草叢要「一叢由 5～7 片大葉子組成」、畫面乾淨。一叢只插 3～4 撮大的，葉子照樣板改寬（寬約長的一半），
# 一撮讀起來是幾片大葉，不是一束細尖葉。
TUFTS = {
    # 1 矮寬：6 片
    "env/grass_tuft_1.png": [
        ("back", -54, 235, 150, -14, -6),
        ("back_lit", -6, 270, 160, 10, 0),
        ("back", 46, 235, 150, 14, 6),
        ("front", -78, 195, 135, -18, -10),
        ("front", 76, 195, 135, 20, 10),
        ("bright", 10, 205, 150, 8, 2),
    ],
    # 2 高瘦：5 片
    "env/grass_tuft_2.png": [
        ("back", -26, 370, 170, -18, -6),
        ("back_lit", 6, 410, 178, 14, 0),
        ("back", 32, 360, 165, 22, 6),
        ("front", 42, 255, 150, 20, 10),
        ("bright", -14, 280, 162, -10, -4),
    ],
    # 3 中等：6 片
    "env/grass_tuft_3.png": [
        ("back", -50, 255, 150, -14, -8),
        ("back_lit", -6, 315, 165, 10, 0),
        ("back", 46, 255, 150, 16, 8),
        ("front", -70, 195, 135, -16, -10),
        ("front", 68, 192, 135, 16, 10),
        ("bright", 4, 240, 152, 6, 0),
    ],
}


def tuft(rel, leaves):
    """一撮草的側面（512，底貼下緣、左右置中）：大葉片從底部中間放射長出來，後排暗、前排本色，一片亮葉在最前面。"""
    k = K_TUFT
    s = 512
    stroke, thin = 3 * k, 2 * k
    bx0, by0 = 256, 400
    parts = []
    for role, ang, length, width, bend, dx in leaves:
        bx = bx0 + dx
        m = poly(leaf_pts(bx, by0, ang, length, width, bend)).rounded(1.5 * k)
        vein = line(leaf_vein(bx, by0, ang, length, bend, 0.14, 0.74), thin)
        parts.append((role, m, vein))
    sil = union([m for _, m, _ in parts]).grow(stroke)
    x0, y0, x1, y1 = bbox(sil)
    dx = s / 2 - (x0 + x1) / 2
    dy = (s - 1) - y1
    if x1 - x0 > s - 2 or y1 - y0 > s - 2:
        raise ValueError(f"{rel} 太大塞不進 {s}：{x1 - x0:.0f}x{y1 - y0:.0f}")
    parts = [(role, m.shift(dx, dy), v.shift(dx, dy)) for role, m, v in parts]
    roles = [p[0] for p in parts]
    if not (5 <= len(parts) <= 7 and roles.count("bright") == 1 and roles.count("back_lit") == 1):
        raise ValueError(f"{rel} 的葉子組成不合規格：{roles}")

    cv = Canvas(s, s)
    d_dark, d_light = 3.5 * k, 3 * k
    for role, m, vein in parts:
        cv.paint(m.grow(stroke), INK)
        if role == "back":
            cel(cv, m, GRASS[1], None, GRASS[0], 0, d_light)
            vc = INK
        elif role == "back_lit":
            cel(cv, m, GRASS[0], None, GRASS[2], 0, d_light)
            vc = GRASS[1]
        elif role == "front":
            cel(cv, m, GRASS[0], GRASS[1], GRASS[2], d_dark, d_light)
            vc = GRASS[1]
        elif role == "bright":
            cel(cv, m, LEAF[0], LEAF[1], LEAF[2], d_dark, d_light)
            vc = LEAF[1]
        else:
            raise ValueError(f"不認得的葉子角色 {role}")
        cv.paint(vein & m.shrink(thin), vc)
    save(rel, finish(cv, s, s))


# ═══ 地上點綴（256，平貼在地上；跟地板一樣不描深色邊，用地板和草的色，要很低調）══════
def deco_rock():
    k = K_DECO
    cv = Canvas(256, 256)
    # 一塊扁石頭加一顆小的：暗面描邊、右下暗面一彎、左上一小塊亮面（不用整彎，免得看起來中空）。
    big = (ellipse(128, 136, 64, 44, -12) | ellipse(102, 122, 40, 32)).rounded(4 * k)
    small = ellipse(194, 184, 24, 18, 10)
    for m in (big, small):
        cv.paint(m.grow(2 * k), FLOOR[1])
        cel(cv, m, FLOOR_VAR, FLOOR[1], None, 3 * k, 0)
        x0, y0, x1, y1 = bbox(m)
        cv.paint(ellipse(x0 + (x1 - x0) * 0.32, y0 + (y1 - y0) * 0.3, (x1 - x0) * 0.14, (y1 - y0) * 0.1, -20), FLOOR[2])
    save("env/floor_deco_1.png", finish(cv, 256, 256))


def deco_crack():
    k = K_DECO
    cv = Canvas(256, 256)
    pts = [(44, 92), (100, 118), (128, 104), (176, 150), (214, 160)]
    cv.paint(line(pts, 2 * k), FLOOR[1])
    save("env/floor_deco_2.png", finish(cv, 256, 256))


def deco_sprout():
    """原本是花，改成一小株三片葉的芽（不用花的顏色）。"""
    k = K_DECO
    cv = Canvas(256, 256)
    c = (128, 150)
    leaves = [(-58, 92, 62, -6), (0, 104, 66, 4), (60, 90, 60, 6)]
    for ang, length, width, bend in leaves:
        m = poly(leaf_pts(c[0], c[1], ang, length, width, bend)).rounded(1.5 * k)
        cv.paint(m.grow(2 * k), GRASS[1])
    for ang, length, width, bend in leaves:
        m = poly(leaf_pts(c[0], c[1], ang, length, width, bend)).rounded(1.5 * k)
        cel(cv, m, GRASS[0], GRASS[1], GRASS[2], 2.5 * k, 2 * k)
    save("env/floor_deco_3.png", finish(cv, 256, 256))


def deco_leaves():
    """兩片掉在地上的葉子。"""
    k = K_DECO
    cv = Canvas(256, 256)
    for bx, by, ang, length, width, bend in ((52, 176, 62, 120, 62, -10), (122, 214, 28, 100, 54, 8)):
        m = poly(leaf_pts(bx, by, ang, length, width, bend)).rounded(1.5 * k)
        cv.paint(m.grow(2 * k), GRASS[1])
        cel(cv, m, GRASS[0], GRASS[1], GRASS[2], 2.5 * k, 2 * k)
        cv.paint(line(leaf_vein(bx, by, ang, length, bend, 0.15, 0.7), 1.5 * k) & m.shrink(1.5 * k), GRASS[1])
    save("env/floor_deco_4.png", finish(cv, 256, 256))


def deco_pebbles():
    k = K_DECO
    cv = Canvas(256, 256)
    for cx, cy, rx, ry, a in ((96, 110, 36, 28, -10), (168, 136, 26, 21, 15), (110, 176, 21, 17, 0), (186, 84, 15, 12, 0)):
        m = ellipse(cx, cy, rx, ry, a)
        cv.paint(m.grow(2 * k), FLOOR[1])
        cel(cv, m, FLOOR[2], FLOOR[1], FLOOR[2], 2.5 * k, 0)
    save("env/floor_deco_5.png", finish(cv, 256, 256))


def deco_dry_grass():
    """一小撮倒在地上的乾草：幾根細長葉，地板亮面的顏色。"""
    k = K_DECO
    cv = Canvas(256, 256)
    blades = [(-62, 118, 28, -10), (-30, 138, 30, -6), (4, 146, 30, 4), (36, 132, 28, 8), (66, 108, 26, 10)]
    ms = [poly(leaf_pts(128, 196, a, length, w, b)).rounded(1 * k) for a, length, w, b in blades]
    for m in ms:
        cv.paint(m.grow(2 * k), FLOOR[1])
    for m in ms:
        cv.paint(m, FLOOR[2])
    save("env/floor_deco_6.png", finish(cv, 256, 256))


# ═══ 場外裝飾（512，底貼下緣、左右置中）══════════════
def place_bottom(masks, s=512, stroke=0):
    """把一組形狀整組平移到底貼下緣、左右置中，回傳平移後的清單。"""
    x0, y0, x1, y1 = bbox(union(masks).grow(stroke))
    if x1 - x0 > s - 2 or y1 - y0 > s - 2:
        raise ValueError(f"東西太大塞不進 {s}：{x1 - x0:.0f}x{y1 - y0:.0f}")
    dx, dy = s / 2 - (x0 + x1) / 2, (s - 1) - y1
    return dx, dy


def prop_boulder():
    """長青苔的大石頭：牆的石色三階，頂上一片草色苔，旁邊一顆小石頭。"""
    k = K_PROP
    stroke, thin = 3 * k, 2 * k
    rock = (ellipse(250, 360, 190, 118) | ellipse(190, 300, 120, 112) | ellipse(320, 318, 120, 100)).rounded(10 * k)
    rock = rock & rrect(0, 0, 600, 470, 0)  # 底部切平，站在地上
    rock = rock.rounded(4 * k)
    pebble = ellipse(452, 448, 46, 30)
    dx, dy = place_bottom([rock, pebble], stroke=stroke)
    rock, pebble = rock.shift(dx, dy), pebble.shift(dx, dy)
    x0, y0, x1, y1 = bbox(rock)
    moss = rock - rock.shift(0, 70)
    for cx in np.linspace(x0 + 40, x1 - 60, 5):
        moss = moss | (circle(cx, y0 + 70 + (cx % 23), 28) & rock)
    moss = moss.rounded(4 * k) & rock

    cv = Canvas(512, 512)
    cv.paint(rock.grow(stroke), INK)
    cel(cv, rock, WALL[0], WALL[1], WALL[2], 9 * k, 4 * k)
    cv.paint(moss.grow(thin) & rock, INK)
    cel(cv, moss, GRASS[0], GRASS[1], GRASS[2], 3 * k, 3 * k)
    crack = line([(x0 + 0.62 * (x1 - x0), y1 - 95), (x0 + 0.68 * (x1 - x0), y1 - 60), (x0 + 0.64 * (x1 - x0), y1 - 30)], thin)
    cv.paint(crack & rock.shrink(thin) - moss.grow(thin), WALL[1])
    cv.paint(pebble.grow(stroke), INK)
    cel(cv, pebble, WALL[0], WALL[1], WALL[2], 4 * k, 2.5 * k)
    save("env/prop_boulder.png", finish(cv, 512, 512))


def crystal_shard(cx, base, w, h, lean):
    tip = (cx + lean, base - h)
    shoulder = h - w * 1.5
    pts = [(cx - w, base), (cx - w + lean * shoulder / h, base - shoulder), tip,
           (cx + w + lean * shoulder / h, base - shoulder), (cx + w, base)]
    return poly(pts), tip


def prop_crystal():
    """一叢亮青綠的水晶（借亮葉那組色），底下一圈石頭。每根自己描邊，左面亮、中間本色、右面暗。"""
    k = K_PROP
    stroke, thin = 3 * k, 2 * k
    shards = [crystal_shard(150, 440, 52, 230, -50), crystal_shard(370, 440, 50, 250, 46), crystal_shard(262, 450, 66, 400, 6)]
    rocks = [ellipse(150, 450, 100, 44), ellipse(370, 452, 104, 44), ellipse(262, 462, 84, 38)]
    dx, dy = place_bottom([m for m, _ in shards] + rocks, stroke=stroke)
    cv = Canvas(512, 512)
    for m, (tx, ty) in shards:
        m = m.shift(dx, dy).rounded(2 * k)
        tx, ty = tx + dx, ty + dy
        x0, y0, x1, y1 = bbox(m)
        cx = (x0 + x1) / 2
        cv.paint(m.grow(stroke), INK)
        cv.paint(m, LEAF[0])
        # 中線：從底部中間到尖端；左邊那片亮、右邊三分之一暗。
        left = poly([(x0 - 50, y1 + 50), (cx - 6, y1 + 50), (tx - 2, ty - 50), (x0 - 50, ty - 50)])
        right = poly([(x1 + 50, y1 + 50), (cx + (x1 - cx) * 0.4, y1 + 50), (tx + 2, ty - 50), (x1 + 50, ty - 50)])
        cv.paint(m & left, LEAF[2])
        cv.paint(m & right, LEAF[1])
        cv.paint(line([(cx - 6, y1), (tx - 2, ty)], thin) & m.shrink(thin), LEAF[1])
    for m in rocks:
        m = m.shift(dx, dy)
        cv.paint(m.grow(stroke), INK)
    for m in rocks:
        m = m.shift(dx, dy)
        cel(cv, m, WALL[0], WALL[1], WALL[2], 5 * k, 3 * k)
    save("env/prop_crystal.png", finish(cv, 512, 512))


def prop_tree():
    """一棵圓樹：樹冠幾團草色圓（後排暗、前排本色三階），樹幹用地板的陶土色。"""
    k = K_PROP
    stroke = 3 * k
    trunk = poly([(232, 330), (280, 330), (288, 470), (306, 500), (206, 500), (224, 470)]).rounded(3 * k)
    back = [circle(158, 262, 96), circle(352, 258, 98), circle(258, 142, 100)]
    front = [circle(206, 222, 106), circle(314, 210, 100)]
    dx, dy = place_bottom([trunk] + back + front, stroke=stroke)
    trunk = trunk.shift(dx, dy)
    back = [m.shift(dx, dy) for m in back]
    front = [m.shift(dx, dy) for m in front]
    cv = Canvas(512, 512)
    cv.paint(trunk.grow(stroke), INK)
    cel(cv, trunk, FLOOR[0], FLOOR[1], FLOOR[2], 5 * k, 3 * k)
    for m in back:
        cv.paint(m.grow(stroke), INK)
        cel(cv, m, GRASS[1], None, GRASS[0], 0, 5 * k)
    for m in front:
        cv.paint(m.grow(stroke), INK)
        cel(cv, m, GRASS[0], GRASS[1], GRASS[2], 8 * k, 5 * k)
    save("env/prop_tree.png", finish(cv, 512, 512))


# ═══ 預覽 ═══════════════════════════════════════
def checker(w, h, a="C9C3BA", b="B0AAA1", cell=16):
    im = Image.new("RGB", (w, h), "#" + a)
    d = ImageDraw.Draw(im)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            if (x // cell + y // cell) % 2:
                d.rectangle([x, y, x + cell - 1, y + cell - 1], fill="#" + b)
    return im.convert("RGBA")


def tile2(im, nx, ny):
    w, h = im.size
    out = Image.new("RGBA", (w * nx, h * ny))
    for y in range(ny):
        for x in range(nx):
            out.paste(im.convert("RGBA"), (x * w, y * h))
    return out


def preview():
    f = font("Bold", 1)  # 檢查字型存在
    del f
    from PIL import ImageFont
    fpath = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "Windows", "Fonts", "GenJyuuGothic-Bold.ttf")
    lab = ImageFont.truetype(fpath, 20)
    W = 1640
    sheet = Image.new("RGBA", (W, 2200), "#3A3236")
    d = ImageDraw.Draw(sheet)

    def put(im, x, y, name):
        sheet.alpha_composite(im, (x, y))
        d.text((x, y + im.size[1] + 4), name, font=lab, fill="#FFF2DC")

    # 第一列：地板、場外各拼 2x2（半尺寸）看接縫
    put(tile2(made["tiles/floor.png"], 2, 2).resize((512, 512), Image.LANCZOS), 20, 20, "floor.png 2x2（一張 11 公尺）")
    put(tile2(made["tiles/floor_outside.png"], 2, 2).resize((512, 512), Image.LANCZOS), 552, 20, "floor_outside.png 2x2")
    # 示意：地板原尺寸一角＋草皮＋幾撮草＋點綴（大小照遊戲裡的公尺換算，草撮高度沒壓扁）
    mock = made["tiles/floor.png"].convert("RGBA").resize((512, 512), Image.LANCZOS)
    px_m = 512 / FLOOR_WORLD_M
    base = made["env/grass_base.png"].resize((round(4.1 * px_m),) * 2, Image.LANCZOS)
    mock.alpha_composite(base, (330 - base.size[0] // 2, 330 - base.size[1] // 2))
    for i, (ox, oy, wm) in enumerate(((-20, -14, 2.4), (22, -4, 2.7), (-4, 22, 2.3))):
        t = made[f"env/grass_tuft_{i % 3 + 1}.png"]
        sz = round(wm * px_m)
        t = t.resize((sz, sz), Image.LANCZOS)
        mock.alpha_composite(t, (330 + ox - sz // 2, 330 + oy - sz))
    for j, (x, y) in enumerate(((90, 90), (200, 160), (110, 300), (420, 110), (80, 440), (240, 470))):
        dimg = made[f"env/floor_deco_{j + 1}.png"].resize((45, 45), Image.LANCZOS)
        arr = np.array(dimg)
        arr[..., 3] = (arr[..., 3] * 0.85).astype(np.uint8)
        mock.alpha_composite(Image.fromarray(arr), (x, y))
    put(mock, 1084, 20, "示意（原尺寸地板上放草叢與點綴）")

    # 第二列：牆塊示意（照畫面比例，預覽 2 像素 = 畫面 1 像素）：一排 6 塊、塊間留縫，加一根角柱；外框是程式畫的，這裡用描邊色補一圈示意。
    y = 580
    z = 2 * PX_PER_M
    bw, bh_top, bh_side = round(WALL_BLOCK_M[0] * z), round(WALL_BLOCK_M[2] * z * SIN_PITCH), round(WALL_BLOCK_M[1] * z * COS_PITCH)
    ph_side = round(POST_BLOCK_M[1] * z * COS_PITCH)
    pw = round(POST_BLOCK_M[0] * z)
    ol = round(3 * z / PX_PER_M)
    gap = round(0.06 * z)
    row = Image.new("RGBA", (pw + 6 * (bw + gap) + 4 * ol, ol * 2 + bh_top + ph_side), "#" + FLOOR[0])
    x = ol

    def block(x, top_im, side_im, w, side_h):
        y0 = row.size[1] - ol - side_h - bh_top
        dr = ImageDraw.Draw(row)
        dr.rectangle([x - ol, y0 - ol, x + w + ol - 1, y0 + bh_top + side_h + ol - 1], fill="#" + INK)
        row.alpha_composite(top_im.resize((w, bh_top), Image.LANCZOS), (x, y0))
        row.alpha_composite(side_im.resize((w, side_h), Image.LANCZOS), (x, y0 + bh_top))

    block(x, made["tiles/wall_top.png"], made["tiles/post.png"], pw, ph_side)
    x += pw + gap + ol
    for _ in range(6):
        block(x, made["tiles/wall_top.png"], made["tiles/wall_side.png"], bw, bh_side)
        x += bw + gap + ol
    put(row, 20, y, "牆塊與角柱示意（照畫面比例放大 2 倍）")
    put(made["tiles/wall_side.png"], 1084, y, "wall_side.png")
    put(made["tiles/wall_top.png"], 1084, y + 160, "wall_top.png")
    put(made["tiles/post.png"], 1360, y, "post.png")

    # 第三列以後：透明的圖，棋盤底
    y = 1000
    sprites = ["env/grass_base.png", "env/grass_flat.png", "env/grass_tuft_1.png", "env/grass_tuft_2.png", "env/grass_tuft_3.png",
               "env/prop_boulder.png", "env/prop_crystal.png", "env/prop_tree.png"]
    for i, rel in enumerate(sprites):
        x = 20 + (i % 5) * 320
        yy = y + (i // 5) * 340
        bg = checker(300, 300)
        bg.alpha_composite(made[rel].resize((300, 300), Image.LANCZOS))
        put(bg, x, yy, rel.split("/")[1])
    y = 1700
    for i in range(6):
        rel = f"env/floor_deco_{i + 1}.png"
        x = 20 + i * 270
        bg = Image.new("RGBA", (256, 256), "#" + FLOOR[0])
        bg.alpha_composite(made[rel])
        put(bg, x, y, rel.split("/")[1].replace(".png", "") + "（地板本色底）")
    sheet = sheet.crop((0, 0, W, 2000))
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    sheet.convert("RGB").save(PREVIEW)
    print(f"[draw_flat_env] 預覽 {PREVIEW}")


def palette_report():
    """每張圖有多少比例的不透明像素剛好是色票色（剩下的是兩色交界的抗鋸齒）。"""
    pal = []
    for v in vars(PAL).values():
        if isinstance(v, str) and len(v) == 6:
            pal.append(rgb(v))
        elif isinstance(v, tuple):
            pal += [rgb(c) for c in v if isinstance(c, str)]
    pal = np.unique(np.array(pal, np.int32), axis=0)
    for rel, im in made.items():
        arr = np.array(im.convert("RGBA")).astype(np.int32)
        solid = arr[..., 3] == 255
        px = arr[..., :3][solid]
        hit = np.zeros(len(px), bool)
        for c in pal:
            hit |= np.abs(px - c).max(1) <= 1
        ratio = hit.mean() if len(px) else 1.0
        flag = "" if ratio > 0.85 else "  <- 交界太多，檢查"
        print(f"  {rel}: 色票色 {ratio:.1%}{flag}")


def main():
    floor()
    floor_outside()
    wall_side()
    wall_top()
    post()
    grass_base()
    grass_flat()
    for rel, leaves in TUFTS.items():
        tuft(rel, leaves)
    deco_rock()
    deco_crack()
    deco_sprout()
    deco_leaves()
    deco_pebbles()
    deco_dry_grass()
    prop_boulder()
    prop_crystal()
    prop_tree()
    missing = set(SPEC) - set(made)
    if missing:
        raise RuntimeError(f"沒畫到：{sorted(missing)}")
    palette_report()
    preview()


if __name__ == "__main__":
    main()
