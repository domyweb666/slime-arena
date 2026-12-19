# 圓形草叢的素材（第四版，2026-12-17）：三撮草的側面 grass_tuft_1~3、俯視的圓形草皮 grass_base、壓平的 grass_flat。
#
# 多米 2026-12-17：草方塊（一格一格）不好看，改回第一版那種「一叢由好幾撮尖葉草堆成、前後有層次」的大顆圓草叢，
#   但配色跟草方塊一樣（flat_palette.py 的 GRASS_BLOCK：草綠、亮綠，加上草方塊在用的深青綠底 GRASS[1]、後排 GRASS_BLOCK[1]、描邊 INK），
#   複雜度比第一版低：一撮 5～8 片大葉、內部線條少、不要漸層與細碎筆觸。三階平塗（後排／前排／葉尖）＋統一粗細描邊。
# 兩種畫風用同一套圖：輸出到 assets/flat/<相對路徑>，同一張也寫到 assets/<相對路徑>（卡通版）。
# 另拼一張樣板 素材原圖/圓草叢新配色樣板.png（平塗素色地板上的一叢草，旁邊一隻史萊姆、一個木箱比大小，正常與壓平兩種）。
#
# 遊戲裡怎麼用（grass_patch.gd）：地上一塊圓形草皮（grass_base，壓平時換 grass_flat），上面插 TUFT_COUNT 撮草
#   （grass_tuft_*，Sprite3D 只繞直立軸轉向鏡頭，寬 TUFT_WIDTH_MIN～MAX 公尺）。
#
# 用法：python tools/art/draw_flat_grass.py
#
# ── 尺寸換算（同 draw_flat_env.py：畫面中間 48 螢幕像素 = 1 公尺，直立面上下乘 cos55°，地面前後乘 sin55°）──
#   grass_base/flat 512 蓋 2 * 1.9 * 1.08 = 4.10 公尺（grass_patch.gd 的 grass_radius × BASE_SIZE_RATIO）→ K = 2.6。
#                   先在畫面比例的畫布（512 x 420）上畫，再直向拉成 512。
#   grass_tuft_*    512 蓋一撮 1.4～2.0 公尺寬，取 1.7 → K = 6.3。Sprite3D 是 BILLBOARD_FIXED_Y，畫面上高度會壓成 57%，
#                   所以先在畫面比例的畫布（512 x 294）上畫，再直向拉成 512，程式不用另外拉高。
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flat_palette as PAL  # noqa: E402
from draw_flat_env import COS_PITCH, PX_PER_M, SIN_PITCH, bleed, finish  # noqa: E402
from flat_lib import SS, Canvas, ellipse, poly, rgb  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DEST_FLAT = os.path.join(ROOT, "assets", "flat")
DEST_CARTOON = os.path.join(ROOT, "assets")
SAMPLE = os.path.join(ROOT, "素材原圖", "圓草叢新配色樣板.png")

INK = PAL.INK
GRASS_DEEP = PAL.GRASS[1]        # 草皮底色（= 草方塊頂面、正面的底色）
GRASS_BACK = PAL.GRASS_BLOCK[1]  # 後排的葉子
GRASS_MID = PAL.GRASS_BLOCK[0]   # 前排的葉子
GRASS_TIP = PAL.GRASS_BLOCK[2]   # 受光的葉尖（光從左上來）

GRASS_RADIUS_M = 1.9
BASE_M = 2 * GRASS_RADIUS_M * 1.08
TUFT_M = 1.7
K_BASE = 512 / BASE_M / PX_PER_M
K_TUFT = 512 / TUFT_M / PX_PER_M

SPEC = {
    "env/grass_base.png": (512, 512),
    "env/grass_flat.png": (512, 512),
    "env/grass_tuft_1.png": (512, 512),
    "env/grass_tuft_2.png": (512, 512),
    "env/grass_tuft_3.png": (512, 512),
}
made = {}


def save(rel, im):
    if rel not in SPEC:
        raise KeyError(f"{rel} 不在要畫的清單裡")
    if im.size != SPEC[rel]:
        raise ValueError(f"{rel} 尺寸 {im.size} 不對，要 {SPEC[rel]}")
    a = np.array(im)[..., 3]
    if a[0, 0] or a[0, -1]:
        raise ValueError(f"{rel} 上面兩個角應該透明")
    im = bleed(im)
    # 2026-12-19 換 AAP-64 色盤起只寫平塗那份：卡通畫風的同名圖留舊色（多米：卡通不要動）。
    for dest in (DEST_FLAT,):
        path = os.path.join(dest, *rel.split("/"))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        im.save(path)
    made[rel] = im.convert("RGBA")
    print(f"[draw_flat_grass] {rel} {im.size}")


def blade_pts(bx, by, L, w, ang, bend=0.0, t0=0.0, n=14):
    """一片尖草葉：從 (bx,by) 往 ang 方向（0 朝上、正的往右倒）長 L，底寬 w，越往上越窄、尖頭。
    bend 讓葉子往倒的那邊再彎一點。t0 > 0 只取 t0 以上那一段（畫葉尖用）。"""
    a = math.radians(ang)
    dx, dy = math.sin(a), -math.cos(a)
    px, py = math.cos(a), math.sin(a)
    left, right = [], []
    for i in range(n + 1):
        t = t0 + (1 - t0) * i / n
        cx = bx + dx * L * t + px * bend * L * t * t
        cy = by + dy * L * t + py * bend * L * t * t
        hw = w / 2 * (1 - t) ** 0.8
        left.append((cx - px * hw, cy - py * hw))
        right.append((cx + px * hw, cy + py * hw))
    return left + right[::-1]


def union(ms):
    out = ms[0]
    for m in ms[1:]:
        out = out | m
    return out


def check_inside(rel, m, w, h, margin=1):
    ys, xs = np.nonzero(m.a)
    x0, x1 = (m.x0 + xs.min()) / SS, (m.x0 + xs.max() + 1) / SS
    y0 = (m.y0 + ys.min()) / SS
    if x0 < margin or x1 > w - margin or y0 < margin:
        raise ValueError(f"{rel} 超出圖邊：x {x0:.0f}～{x1:.0f}，上緣 {y0:.0f}")


# ═══ 草撮（側面）═══════════════════════════════════
# 每片：(前後, 角度, 長（畫布高的幾成）, 底寬（長的幾成）, 彎, 葉柄左右偏移（畫布寬的幾成）)。
# 葉柄沿著底部排開（不是全從一點長出來），中間的直、兩邊的往外倒、葉尖再往外彎，整撮的輪廓是一個圓頂。
# 後排 5 片長、前排 3 片短一點站在中間，前排靠左的葉尖受光。一撮 7～8 片。
TUFTS = {
    # 1 矮寬：8 片
    "env/grass_tuft_1.png": [
        ("back", -52, 0.58, 0.48, -0.22, -0.26),
        ("back", -24, 0.78, 0.42, -0.16, -0.13),
        ("back", 2, 0.86, 0.39, 0.08, 0.0),
        ("back", 26, 0.76, 0.42, 0.16, 0.13),
        ("back", 54, 0.56, 0.48, 0.22, 0.26),
        ("front", -34, 0.58, 0.45, -0.18, -0.15),
        ("front", -4, 0.66, 0.42, -0.08, -0.01),
        ("front", 30, 0.56, 0.45, 0.18, 0.14),
    ],
    # 2 高瘦：7 片
    "env/grass_tuft_2.png": [
        ("back", -30, 0.74, 0.36, -0.18, -0.14),
        ("back", -10, 0.94, 0.33, -0.10, -0.05),
        ("back", 10, 1.0, 0.33, 0.08, 0.05),
        ("back", 32, 0.76, 0.36, 0.18, 0.14),
        ("front", -18, 0.70, 0.36, -0.14, -0.08),
        ("front", 6, 0.78, 0.33, 0.06, 0.02),
        ("front", 26, 0.62, 0.36, 0.16, 0.10),
    ],
    # 3 中等：8 片
    "env/grass_tuft_3.png": [
        ("back", -46, 0.66, 0.42, -0.20, -0.22),
        ("back", -20, 0.88, 0.38, -0.14, -0.11),
        ("back", 4, 0.96, 0.36, 0.08, 0.0),
        ("back", 24, 0.86, 0.38, 0.14, 0.11),
        ("back", 48, 0.64, 0.42, 0.20, 0.22),
        ("front", -28, 0.64, 0.41, -0.16, -0.12),
        ("front", 0, 0.74, 0.38, -0.06, 0.0),
        ("front", 28, 0.62, 0.41, 0.16, 0.12),
    ],
}


def tuft(rel, blades):
    """一撮草的側面（底貼下緣、左右置中）：大的尖葉從底部中間放射長出來。整撮外描邊 3 像素，
    裡面不畫線（前後排只靠顏色分），沒有葉脈。後排 GRASS_BLOCK 暗、前排草綠、前排靠左幾片的葉尖亮綠。"""
    k = K_TUFT
    w = 512
    hs = round(w * COS_PITCH)
    stroke = 3 * k
    by = hs + 4 * k  # 葉柄埋在下緣底下，草的底部是平的
    # 整撮等比放大縮小到剛好塞滿圖寬（或頂到圖的上緣），葉柄位置、長、寬一起縮放，草的底部還是貼下緣。
    pts = [p for row, ang, lf, wf, bend, dx in blades
           for p in blade_pts(w / 2 + dx * w, by, lf * hs, wf * lf * hs, ang, bend)]
    reach = max(abs(x - w / 2) for x, _y in pts)
    rise = max(by - y for _x, y in pts)
    fit = min((w / 2 - stroke - 3) / reach, (by - stroke - 3) / rise)
    print(f"  {rel} 縮放 {fit:.2f}")
    parts = []
    for row, ang, lf, wf, bend, dx in blades:
        L = lf * hs * fit
        bx = w / 2 + dx * w * fit
        m = poly(blade_pts(bx, by, L, wf * L, ang, bend))
        tip = poly(blade_pts(bx, by, L, wf * L, ang, bend, t0=0.6)) if row == "front" and ang < 20 else None
        parts.append((row, m, tip))
    rows = [p[0] for p in parts]
    if not (5 <= len(parts) <= 8 and rows.count("front") >= 2):
        raise ValueError(f"{rel} 的葉子組成不合規格：{rows}")
    sil = union([m for _, m, _ in parts])
    check_inside(rel, sil.grow(stroke), w, hs)

    cv = Canvas(w, hs)
    cv.paint(sil.grow(stroke), INK)
    for row, m, _ in parts:
        if row == "back":
            cv.paint(m, GRASS_BACK)
    for row, m, tip in parts:
        if row != "front":
            continue
        cv.paint(m, GRASS_MID)
        if tip is not None:
            cv.paint(tip & m, GRASS_TIP)
    save(rel, finish(cv, w, w))


# ═══ 草皮（俯視）══════════════════════════════════
def disc_outline(rng, r_body, r_tip, n_tips):
    """一圈圓，邊上長一圈尖葉尖（從上往下看草叢的外緣），畫面比例（前後乘 sin55°）。"""
    w = 512
    c = w / 2
    cy = 512 * SIN_PITCH / 2
    body = ellipse(c, cy, r_body, r_body * SIN_PITCH)
    tips = []
    for i in range(n_tips):
        a = math.radians(i * 360 / n_tips + rng.uniform(-6, 6))
        r0 = r_body - 30
        L = r_tip - r0 + rng.uniform(-6, 0)
        bx, by = c + math.sin(a) * r0, cy - math.cos(a) * r0 * SIN_PITCH
        ang = math.degrees(math.atan2(math.sin(a), math.cos(a) * SIN_PITCH)) + rng.uniform(-8, 8)
        tips.append(poly(blade_pts(bx, by, L, 52, ang, 0.0)))
    return body, union(tips)


def grass_base():
    """俯視的圓形草皮：深青綠底、外緣一圈小葉尖（鋸齒邊）、3 像素外描邊；裡面幾小叢後排色的尖葉（從正上方也看得出是草）。
    上面還會插幾撮站起來的草，這張保持安靜。"""
    k = K_BASE
    w = 512
    hs = round(w * SIN_PITCH)
    rng = random.Random(31)
    body, tips = disc_outline(rng, 222, 238, 22)
    sil = body | tips
    check_inside("env/grass_base.png", sil.grow(3 * k), w, hs)
    cv = Canvas(w, hs)
    cv.paint(sil.grow(3 * k), INK)
    cv.paint(sil, GRASS_DEEP)
    c, cy = w / 2, hs / 2
    inner = body.shrink(26)
    for i in range(9):
        r = 0 if i == 0 else (95 if i < 4 else 160) + rng.uniform(-12, 12)
        a = math.radians((i * 360 / 3 if i < 4 else (i - 4) * 360 / 5 + 36) + rng.uniform(-10, 10))
        bx, by = c + math.sin(a) * r, cy + 20 - math.cos(a) * r * SIN_PITCH
        for f in (-1, 0, 1):
            ang = f * 32 + rng.uniform(-6, 6)
            L = rng.uniform(46, 54) * (1 - 0.2 * abs(f))
            cv.paint(poly(blade_pts(bx + f * 10, by, L, 22, ang, 0.08 * f)) & inner, GRASS_BACK)
    save("env/grass_base.png", finish(cv, w, w))


def grass_flat():
    """壓平的草皮：同樣大小的圓（邊緣的葉尖倒成圓鼓鼓的一圈），深青綠底，裡面幾片長葉全往同一邊倒、平躺，
    只用後排色、沒有亮色，一看就知道藏不了人。"""
    k = K_BASE
    w = 512
    hs = round(w * SIN_PITCH)
    rng = random.Random(47)
    c, cy = w / 2, hs / 2
    body = ellipse(c, cy, 214, 214 * SIN_PITCH)
    for i in range(12):
        a = math.radians(i * 30 + rng.uniform(-5, 5))
        body = body | ellipse(c + math.sin(a) * 206, cy - math.cos(a) * 206 * SIN_PITCH, 30, 30 * SIN_PITCH)
    check_inside("env/grass_flat.png", body.grow(3 * k), w, hs)
    cv = Canvas(w, hs)
    cv.paint(body.grow(3 * k), INK)
    cv.paint(body, GRASS_DEEP)
    inner = body.shrink(22)
    spots = [(-0.55, -0.5), (0.1, -0.62), (-0.2, -0.12), (0.45, -0.2), (-0.62, 0.22), (0.08, 0.3), (-0.3, 0.62), (0.4, 0.62)]
    for fx, fy in spots:
        bx, by = c + fx * 200 - 40, cy + fy * 165
        ang = 75 + rng.uniform(-14, 14)
        cv.paint(poly(blade_pts(bx, by, rng.uniform(95, 125), 36, ang, rng.uniform(0.02, 0.1))) & inner, GRASS_BACK)
    save("env/grass_flat.png", finish(cv, w, w))


# ═══ 樣板：放在平塗素色地板上，旁邊一隻史萊姆、一個木箱比大小 ═══════════════
TUFT_COUNT = 7
TUFT_FORWARD_SHIFT = 0.5
TUFT_WIDTH = (1.7, 2.3)
GOLDEN_ANGLE = 2.39996


def tuft_layout(seed):
    """照 grass_patch.gd 的插法：TUFT_COUNT 撮，向日葵排列，寬 TUFT_WIDTH，半張寬留在半徑裡，整體往前挪 TUFT_FORWARD_SHIFT。回傳 (x, z, 寬, 第幾張, 翻面)。"""
    rng = random.Random(seed)
    out = []
    for i in range(TUFT_COUNT):
        pick = rng.randrange(3)
        width = rng.uniform(*TUFT_WIDTH)
        reach = max(GRASS_RADIUS_M - width * 0.5, 0.0)
        r = math.sqrt((i + 0.5) / TUFT_COUNT) * reach
        a = i * GOLDEN_ANGLE + rng.uniform(-0.35, 0.35)
        out.append((math.cos(a) * r, math.sin(a) * r + TUFT_FORWARD_SHIFT, width, pick, rng.random() < 0.5))
    return out


def draw_patch(sheet, cx, cy, z, flat, seed):
    """一叢草（畫面座標，cx, cy 是草叢中心在畫面上的位置，z 是放大倍數）。"""
    px = PX_PER_M * z
    base = made["env/grass_flat.png" if flat else "env/grass_base.png"]
    bw = round(BASE_M * px)
    bh = round(BASE_M * px * SIN_PITCH)
    sheet.alpha_composite(base.resize((bw, bh), Image.LANCZOS), (round(cx - bw / 2), round(cy - bh / 2)))
    if flat:
        return
    for x, zz, width, pick, flip in sorted(tuft_layout(seed), key=lambda t: t[1]):
        im = made[f"env/grass_tuft_{pick + 1}.png"]
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        tw = round(width * px)
        th = round(width * px * COS_PITCH)
        gx, gy = cx + x * px, cy + zz * px * SIN_PITCH
        sheet.alpha_composite(im.resize((tw, th), Image.LANCZOS), (round(gx - tw / 2), round(gy - th)))


def draw_slime(sheet, cx, cy, z):
    """比大小用的史萊姆（半徑 0.6 公尺，玩家綠），平塗三階＋描邊＋臉。"""
    r = 0.6 * PX_PER_M * z
    h = r * 1.25
    cv = Canvas(sheet.size[0], sheet.size[1])
    shadow = ellipse(cx, cy, r * 1.05, r * 1.05 * SIN_PITCH * 0.55)
    cv.paint(shadow, INK, PAL.SHADOW_ALPHA)
    body = ellipse(cx, cy - h * 0.5, r, h * 0.55) | ellipse(cx, cy - h * 0.18, r * 1.02, h * 0.32)
    g = PAL.SLIME_GREEN
    cv.paint(body.grow(3 * z), INK)
    cv.paint(body, g[0])
    cv.paint(body - body.shift(-5 * z, -4 * z), g[1])
    cv.paint(ellipse(cx - r * 0.42, cy - h * 0.78, r * 0.2, r * 0.12, -30), g[2])
    for ex in (-0.28, 0.28):
        cv.paint(ellipse(cx + ex * r, cy - h * 0.5, 3.2 * z, 4.6 * z), INK)
    sheet.alpha_composite(cv.rgba())


def draw_crate(sheet, cx, cy, z):
    """比大小用的木箱：直接拿遊戲裡的木箱貼圖拼（頂面＋正面），外框 3 像素。"""
    px = PX_PER_M * z
    top = Image.open(os.path.join(DEST_FLAT, "props", "crate_top.png")).convert("RGBA")
    side = Image.open(os.path.join(DEST_FLAT, "props", "crate_side.png")).convert("RGBA")
    bw = round(1.0 * px)
    th = round(1.0 * px * SIN_PITCH)
    sh = round(0.9 * px * COS_PITCH)
    x0 = round(cx - bw / 2)
    y_bottom = round(cy + th / 2)
    y0 = y_bottom - sh - th
    ol = round(3 * z)
    d = ImageDraw.Draw(sheet)
    d.rectangle([x0 - ol, y0 - ol, x0 + bw + ol - 1, y_bottom + ol - 1], fill="#" + INK)
    sheet.alpha_composite(top.resize((bw, th), Image.LANCZOS), (x0, y0))
    sheet.alpha_composite(side.resize((bw, sh), Image.LANCZOS), (x0, y0 + th))


def sample():
    from PIL import ImageFont
    fpath = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "Windows", "Fonts", "GenJyuuGothic-Bold.ttf")
    lab = ImageFont.truetype(fpath, 26)
    z = 2.0
    W, H = 1800, 980
    sheet = Image.new("RGBA", (W, H), "#" + PAL.FLOOR[0])
    d = ImageDraw.Draw(sheet)
    for i, (title, flat) in enumerate((("正常（站進去會隱身）", False), ("被跳斬壓平（6 秒後長回來）", True))):
        ox = 40 + i * 900
        d.rectangle([ox - 20, 0, ox + 860, 60], fill="#" + INK)
        d.text((ox, 14), title, font=lab, fill="#" + PAL.CREAM)
        cx, cy = ox + 360, 560
        # 木箱在草叢右後方、史萊姆在草叢右前方（照前後順序畫）。
        draw_crate(sheet, cx + 3.1 * PX_PER_M * z, cy - 0.9 * PX_PER_M * z * SIN_PITCH, z)
        draw_patch(sheet, cx, cy, z, flat, seed=7)
        draw_slime(sheet, cx + 2.9 * PX_PER_M * z, cy + 1.6 * PX_PER_M * z * SIN_PITCH, z)
    d.text((40, H - 50), "畫面比例放大 2 倍：草叢半徑 1.9 公尺、一叢 7 撮（每撮 1.7～2.3 公尺寬）、史萊姆半徑 0.6、木箱 1 公尺",
           font=ImageFont.truetype(fpath, 22), fill="#" + PAL.CREAM)
    os.makedirs(os.path.dirname(SAMPLE), exist_ok=True)
    sheet.convert("RGB").save(SAMPLE)
    print(f"[draw_flat_grass] 樣板 {SAMPLE}")


def palette_report():
    pal = [rgb(c) for c in (INK, GRASS_DEEP, GRASS_BACK, GRASS_MID, GRASS_TIP)]
    for rel, im in made.items():
        arr = np.array(im).astype(np.int32)
        px = arr[..., :3][arr[..., 3] == 255]
        hit = np.zeros(len(px), bool)
        for c in pal:
            hit |= np.abs(px - c).max(1) <= 1
        print(f"  {rel}: 色票色 {hit.mean():.1%}")


def main():
    grass_base()
    grass_flat()
    for rel, blades in TUFTS.items():
        tuft(rel, blades)
    missing = set(SPEC) - set(made)
    if missing:
        raise RuntimeError(f"沒畫到：{sorted(missing)}")
    palette_report()
    sample()


if __name__ == "__main__":
    main()
