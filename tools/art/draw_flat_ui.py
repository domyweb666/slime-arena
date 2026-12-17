# 第三版「平塗」畫風：UI 與角色相關的 19 張素材（臉 4、頭像 4、HUD 小圖示 5、橫幅、結算面板、搖桿 3（底座、握把、跳斬握把）、App 圖示）。
# 多米 2026-12-17：卡通版 AI 味重、HD-2D 太雜亂；要大色塊、清楚的幾何形狀、粗細一致的深色描邊、
# 明確的亮面和暗面（光從左上、三階）、道具建築 UI 共用一套顏色。規格在 docs/畫風規格-第三版.md，
# 長相照 素材原圖/第三版樣板_C.png（多米點頭的那張）。不用像素、不抖色、不漸層、不加雜訊。
# 顏色只用 tools/art/flat_palette.py；向量工具在 tools/art/flat_lib.py（這兩個檔不在這裡改）。
#
# 輸出到 assets/flat/<跟卡通版同一個相對路徑>，尺寸、透不透明都跟卡通版 assets/<相對路徑> 一樣（不一樣就報錯）。
# 預覽：素材原圖/平塗素材_UI.png（每張照遊戲裡的大小＋放大版；臉疊在四種史萊姆色上）。
# 用法：python tools/art/draw_flat_ui.py
#
# ── 換算（貼圖像素 / 螢幕像素，視窗 1280x720）──────────────────────────
# flat_lib 的 STROKE=3、STROKE_THIN=2 是「螢幕上」的粗細，這裡乘上每張圖的倍數 K 變成貼圖像素。
# - 臉 256：貼在史萊姆正面，寬 = 身體半徑 0.6 m × 0.95（slime_animation.gd FACE_WIDTH_RATIO）= 0.57 m，
#   3D 場景中間約 48 螢幕像素 = 1 m → 臉約 27.4 螢幕像素寬，K = 256 / 27.4 ≈ 9.36。
# - 頭像 256：HUD 排名欄 28 px（RANK_AVATAR_SIZE）、結算 40 px（ROW_AVATAR_SIZE），照 30 px 算，K ≈ 8.53；
#   小圖示，外描邊 2 px。
# - 小圖示 128：擊殺 36 px（K 3.56）、皇冠／出局 26 px（K 4.92）、縮圈 34 px（K 3.76）、愛心程式沒用到，照 32 px（K 4）。
#   規格表把愛心、皇冠、劍列為 2 px 描邊的小圖示；縮圈是 34 px 的圓徽章，照 ≥32 px 用 3 px。
# - 橫幅 768x124、結算面板 512：StyleBoxTexture 九宮格，邊條照原尺寸畫在螢幕上，K = 1。
# - 搖桿底座 512 畫成直徑 190 px（base_radius 95），K ≈ 2.69；握把 256 畫成直徑 84 px（knob_radius 42），K ≈ 3.05。
# - App 圖示 1024：主畫面約 180 px 看，K ≈ 5.7。
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from flat_lib import (STROKE, STROKE_THIN, Canvas, Mask, cel, circle, ellipse, heart_pts, line, outlined, poly,
                      rgb, rotate_pts, rrect, rrect_pts)
from flat_palette import (AMBER, CREAM, FLOOR, FLOOR_VAR, INK, PINK, SHADOW_ALPHA, SLIME_BLUE, SLIME_GREEN, SLIME_RED,
                          SLIME_YELLOW, WALL, HEART)
from PIL import Image, ImageDraw

import flat_palette

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
CARTOON = os.path.join(ROOT, "assets")
OUT = os.path.join(ROOT, "assets", "flat")
PREVIEW = os.path.join(ROOT, "素材原圖", "平塗素材_UI.png")

K_FACE = 256 / (0.6 * 0.95 * 48)
K_AVATAR = 256 / 30
K_KILL = 128 / 36
K_SMALL = 128 / 26      # 皇冠、出局
K_ZONE = 128 / 34
K_HEART = 128 / 32
K_STICK_BASE = 512 / 190
K_STICK_KNOB = 256 / 84
K_APP = 1024 / 180

# 九宮格（要跟程式對得上）：game_hud.gd BANNER_SLICE_X=110（左右切、上下不切）、game_result.gd PANEL_SLICE=48。
BANNER_SLICE_X = 110
PANEL_SLICE = 48

made = {}  # 相對路徑 → PIL 圖


def save(cv, rel, opaque=False, extra_colors=(), margin=True, ref_rel=None):
    """存檔前檢查：尺寸跟卡通版一樣、透不透明跟卡通版一樣、色塊內部只有色票色；margin：透明圖最外圈要空著。
    ref_rel：平塗專用、卡通版沒有同名圖的，拿哪張卡通圖對照尺寸（預設同路徑）。"""
    im = cv.image() if opaque else cv.rgba()
    if margin and not opaque:
        check_margin(rel, im)
    ref_path = os.path.join(CARTOON, ref_rel or rel)
    if not os.path.exists(ref_path):
        raise FileNotFoundError(f"找不到卡通版對照圖：{ref_path}")
    ref = Image.open(ref_path)
    if ref.size != im.size:
        raise ValueError(f"{rel} 尺寸 {im.size} 跟卡通版 {ref.size} 不一樣")
    if opaque != (ref.mode == "RGB"):
        raise ValueError(f"{rel} 透明與否跟卡通版不一樣（卡通版 {ref.mode}）")
    check_palette(rel, im, extra_colors)
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)
    made[rel] = im
    print("寫出", os.path.relpath(path, ROOT))


def palette_set():
    cols = set()
    for name in dir(flat_palette):
        v = getattr(flat_palette, name)
        for c in (v if isinstance(v, tuple) else (v,)):
            if isinstance(c, str) and len(c) == 6:
                cols.add(tuple(int(x) for x in rgb(c)))
    return cols


PALETTE = palette_set()


def check_palette(rel, im, extra):
    """3x3 鄰居都一樣的像素（色塊內部，不是反鋸齒邊）一定要是色票色，差 1 以內算一樣。"""
    a = np.asarray(im.convert("RGBA")).astype(np.int16)
    c = a[1:-1, 1:-1]
    same = np.ones(c.shape[:2], bool)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            nb = a[1 + dy:a.shape[0] - 1 + dy, 1 + dx:a.shape[1] - 1 + dx]
            same &= np.all(np.abs(nb - c) <= 1, axis=2)
    same &= c[..., 3] > 0
    allowed = np.array(sorted(PALETTE | set(extra)), np.int16)
    px = c[same][:, :3]
    if len(px) == 0:
        return
    uniq = np.unique(px, axis=0)
    bad = [tuple(u) for u in uniq if np.min(np.max(np.abs(allowed - u), axis=1)) > 1]
    if bad:
        raise ValueError(f"{rel} 有色票以外的顏色：{['%02X%02X%02X' % b for b in bad[:8]]}")


def check_margin(rel, im, need=1):
    """透明小圖：最外圈 need 像素要全透明，不然描邊被切掉。"""
    a = np.asarray(im)[..., 3]
    if a[:need].any() or a[-need:].any() or a[:, :need].any() or a[:, -need:].any():
        ys, xs = np.nonzero(a)
        raise ValueError(f"{rel} 畫到邊上了（不透明範圍 x {xs.min()}~{xs.max()}、y {ys.min()}~{ys.max()}）")


def centered_pts(pts, cx, cy):
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    ox, oy = cx - (min(xs) + max(xs)) / 2, cy - (min(ys) + max(ys)) / 2
    return [(x + ox, y + oy) for x, y in pts]


def ring(m, width):
    """形狀內側一圈固定寬度的邊。"""
    return m - m.shrink(width)


# ── 臉（只有描邊色與奶油白，因為會貼在四種顏色的身體上）────────────────
# u 是五官的單位長度：兩眼中心距離 2u，嘴巴在眼睛下面 1u。眼睛線條（> < 和叉叉）比嘴的線粗一點，看起來跟實心眼一樣重。
def brow_cut(ex, ey, u, sx, lift=0.0):
    """認真／生氣的眉線：外高內低（sx：左眼 -1、右眼 +1）。回傳線的兩端。"""
    outer = (ex + sx * 0.4 * u, ey - 0.5 * u - lift)
    inner = (ex - sx * 0.4 * u, ey - 0.14 * u - lift)
    return outer, inner


def draw_face(cv, cx, cy, u, mood, w_eye, w_mouth, shine=True):
    """cx, cy：兩眼中間；mood：normal / aim / hurt / dead / angry / plain / open。"""
    for sx in (-1, 1):
        ex, ey = cx + sx * u, cy
        if mood in ("hurt",):
            # 擠眼：左眼 >、右眼 <，尖端朝中間
            tip = ex - sx * 0.3 * u
            cv.paint(line([(ex + sx * 0.3 * u, ey - 0.38 * u), (tip, ey), (ex + sx * 0.3 * u, ey + 0.38 * u)], w_eye), INK)
            continue
        if mood == "dead":
            d = 0.32 * u
            cv.paint(line([(ex - d, ey - d), (ex + d, ey + d)], w_eye), INK)
            cv.paint(line([(ex - d, ey + d), (ex + d, ey - d)], w_eye), INK)
            continue
        eye = ellipse(ex, ey, 0.36 * u, 0.5 * u)
        if mood in ("aim", "angry"):
            outer, inner = brow_cut(ex, ey, u, sx)
            # 眼睛上緣沿眉線切平：看起來瞇著眼、認真
            far = [(outer[0] + sx * u, outer[1] - 0.2 * u), (outer[0], outer[1] + 0.12 * u), (inner[0], inner[1] + 0.12 * u),
                   (inner[0] - sx * u, inner[1] - 0.2 * u), (inner[0] - sx * u, ey - 2 * u), (outer[0] + sx * u, ey - 2 * u)]
            eye = eye - poly(far)
            cv.paint(eye, INK)
            lo, li = brow_cut(ex, ey, u, sx, lift=0.2 * u)
            cv.paint(line([lo, li], w_mouth), INK)
            if shine:
                cv.paint(circle(ex - 0.1 * u, ey + 0.02 * u, 0.13 * u) & eye, CREAM)
            continue
        cv.paint(eye, INK)
        if shine:
            cv.paint(circle(ex - 0.11 * u, ey - 0.2 * u, 0.14 * u), CREAM)
    my = cy + 1.0 * u
    if mood == "normal":
        pts = [(cx + t * 0.42 * u, my - 0.1 * u + 0.26 * u * (1 - t * t)) for t in np.linspace(-1, 1, 15)]
        cv.paint(line(pts, w_mouth), INK)
    elif mood in ("aim", "plain_line"):
        cv.paint(line([(cx - 0.22 * u, my + 0.02 * u), (cx + 0.22 * u, my + 0.02 * u)], w_mouth), INK)
    elif mood == "angry":
        pts = [(cx + t * 0.3 * u, my + 0.12 * u - 0.16 * u * (1 - t * t)) for t in np.linspace(-1, 1, 13)]
        cv.paint(line(pts, w_mouth), INK)
    elif mood == "hurt":
        pts = [(cx + t * 0.42 * u, my + 0.1 * u * math.sin(t * math.pi)) for t in np.linspace(-1, 1, 25)]
        cv.paint(line(pts, w_mouth), INK)
    elif mood == "dead":
        cv.paint(ellipse(cx, my + 0.05 * u, 0.15 * u, 0.19 * u), INK)
    elif mood == "plain":
        cv.paint(ellipse(cx, my - 0.02 * u, 0.13 * u, 0.15 * u), INK)
    elif mood == "open":
        # 張嘴笑：上緣平、下緣圓的 D 字形
        pts = [(cx + 0.34 * u * math.cos(t), my - 0.14 * u + 0.36 * u * math.sin(t)) for t in np.linspace(0, math.pi, 25)]
        cv.paint(poly(pts).rounded(0.06 * u), INK)
    else:
        raise ValueError(f"不認得的表情：{mood}")


def faces():
    u = 0.3 * (256 / 0.95)  # 樣板史萊姆的兩眼間距是 ±0.3 r；臉寬 = 0.95 r
    w_eye = 2.4 * K_FACE
    w_mouth = STROKE_THIN * K_FACE
    for mood, rel in (("normal", "face_normal"), ("aim", "face_aim"), ("hurt", "face_hurt"), ("dead", "face_dead")):
        cv = Canvas(256, 256)
        draw_face(cv, 128, 104, u, mood, w_eye, w_mouth)
        save(cv, f"characters/{rel}.png")


# ── 史萊姆身體（頭像、App 圖示）───────────────────────────
def blob_mask(cx, bottom, r, top_k=1.15, bot_k=0.48):
    """跟樣板的 slime_mask 同一個做法：上半圓頂、下半壓扁的底。top_k、bot_k 是上下各幾倍 r。"""
    y0 = bottom - bot_k * r
    pts = []
    for i in range(160):
        t = 2 * math.pi * i / 160
        c, s = math.cos(t), math.sin(t)
        if s <= 0:
            pts.append((cx + r * c, y0 + r * top_k * s))
        else:
            pts.append((cx + r * c * (1 + 0.07 * s), y0 + r * bot_k * s))
    return poly(pts)


def draw_blob(cv, sil, cx, top, r, colors, stroke):
    base, dark, light = colors
    outlined(cv, sil, INK, stroke)
    cv.paint(sil, base)
    cv.paint(sil - sil.shift(-r * 0.3, -r * 0.24), dark)
    cv.paint(ellipse(cx - r * 0.42, top + r * 0.36, r * 0.3, r * 0.19, -30) & sil, light)
    cv.paint(circle(cx - r * 0.68, top + r * 0.64, r * 0.08) & sil, CREAM)


AVATARS = {
    "avatar_player": (SLIME_GREEN, "normal"),
    "avatar_red": (SLIME_RED, "angry"),
    "avatar_blue": (SLIME_BLUE, "plain"),
    "avatar_yellow": (SLIME_YELLOW, "open"),
}


def avatars():
    stroke = STROKE_THIN * K_AVATAR   # 小圖示：外描邊 2 px
    feat = 1.6 * K_AVATAR             # 五官線條：28 px 時約 1.5 px，40 px 時約 2 px
    r = 104
    top_k, bot_k = 1.12, 0.5
    h = (top_k + bot_k) * r
    bottom = 128 + h / 2
    top = bottom - h
    for rel, (colors, mood) in AVATARS.items():
        cv = Canvas(256, 256)
        sil = blob_mask(128, bottom, r, top_k, bot_k)
        draw_blob(cv, sil, 128, top, r, colors, stroke)
        draw_face(cv, 132, top + 0.62 * r, 0.36 * r, mood, feat * 1.2, feat)
        save(cv, f"ui/{rel}.png")


# ── HUD 小圖示（128）──────────────────────────────────
def icon_heart():
    stroke = STROKE_THIN * K_HEART
    pts = centered_pts(heart_pts(0, 0, 100), 64, 64)
    m = poly(pts)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    cv = Canvas(128, 128)
    outlined(cv, m, INK, stroke)
    base, dark, light = HEART
    cel(cv, m, base, dark, None, 10)
    cv.paint(ellipse(cx - 24, cy - 16, 11, 7.5, -30), light)
    cv.paint(circle(cx - 34, cy - 8, 4.5), CREAM)
    save(cv, "ui/icon_heart.png")


def sword_parts(px, py, angle, L, w, guard_y):
    """一把劍，局部座標朝上（尖端在上），繞 (px, py) 轉 angle 度。guard_y：護手中心在局部座標的 y。"""
    def T(pts):
        return rotate_pts([(px + x, py + y) for x, y in pts], px, py, angle)

    def at(x, y):
        return T([(x, y)])[0]

    g = guard_y
    blade = poly(T([(-w / 2, g), (w / 2, g), (w / 2, g - L + w * 0.9), (0, g - L), (-w / 2, g - L + w * 0.9)])).rounded(w * 0.1)
    blade_dark = poly(T([(0, g), (w, g), (w, g - L - w), (0, g - L - w)]))  # 劍身右半（離光遠的那邊）
    guard = poly(rrect_pts(*at(0, g), w * 2.7, w * 0.8, w * 0.35, angle))
    grip = poly(rrect_pts(*at(0, g + w * 0.85), w * 0.72, w * 1.5, w * 0.3, angle))
    pommel = circle(*at(0, g + w * 1.75), w * 0.46)
    return blade, blade_dark, guard, grip, pommel


def paint_sword(cv, parts, stroke, thin, light_shift):
    blade, blade_dark, guard, grip, pommel = parts
    sil = blade | guard | grip | pommel
    outlined(cv, sil, INK, stroke)
    cv.paint(blade, WALL[2])                 # 劍身：牆的亮面
    cv.paint(blade & blade_dark, WALL[0])    # 背光那半：牆的本色
    hilt = grip | pommel
    cv.paint(hilt, AMBER[1])
    cel(cv, guard, AMBER[0], AMBER[1], AMBER[2], light_shift, light_shift * 0.8)
    cel(cv, pommel, AMBER[0], AMBER[1], None, light_shift)


def icon_kill():
    stroke = STROKE_THIN * K_KILL  # 規格表：劍是 2 px 描邊的小圖示
    cv = Canvas(128, 128)
    L, w = 92, 17
    g = (L - 2.2 * w) / 2
    # 先畫往左上的那把，再畫往右上的那把壓在上面，交叉處靠描邊分開
    for ang in (-45, 45):
        paint_sword(cv, sword_parts(64, 64, ang, L, w, g), stroke, 2, 3)
    save(cv, "ui/icon_kill.png")


def icon_out():
    """出局：骷髏，牆的石色。"""
    stroke = STROKE_THIN * K_SMALL
    cv = Canvas(128, 128)
    cx, cy = 64, 60
    skull = (circle(cx, cy - 4, 42) | rrect(cx - 27, cy + 14, 54, 38, 12)).rounded(4)
    outlined(cv, skull, INK, stroke)
    cel(cv, skull, WALL[0], WALL[1], WALL[2], 8, 7)
    for sx in (-1, 1):
        cv.paint(ellipse(cx + sx * 18, cy + 2, 12, 13, sx * -12), INK)
    cv.paint(poly([(cx, cy + 16), (cx + 6, cy + 26), (cx - 6, cy + 26)]).rounded(1.5), INK)
    for dx in (-10, 10):
        cv.paint(line([(cx + dx, cy + 36), (cx + dx, cy + 47)], 6), INK)
    save(cv, "ui/icon_out.png")


def icon_crown():
    stroke = STROKE_THIN * K_SMALL
    cv = Canvas(128, 128)
    k = 4.9
    raw = [(-9, 5), (-10, -6), (-4.5, -1), (0, -8), (4.5, -1), (10, -6), (9, 5)]
    pts = centered_pts([(a * k, b * k) for a, b in raw], 64, 66)
    m = poly(pts).rounded(4)
    outlined(cv, m, INK, stroke)
    cel(cv, m, AMBER[0], AMBER[1], AMBER[2], 9, 7)
    # 冠底一條帶子（暗面細線），三個尖端各一顆奶油白小圓
    by = max(p[1] for p in pts) - 15
    cv.paint(line([(pts[0][0] + 4, by), (pts[-1][0] - 4, by)], 6) & m, AMBER[1])
    for i in (1, 3, 5):
        x, y = pts[i]
        b = circle(x + (3 if i == 1 else -3 if i == 5 else 0), y + 4, 7)
        cv.paint(b & m, CREAM)
    save(cv, "ui/icon_crown.png")


def icon_zone():
    """縮圈警告：粉紅圓徽章（跟 HUD 縮圈字的粉紅同一色系，不跟四個角色色撞）＋奶油白驚嘆號。"""
    stroke = STROKE * K_ZONE
    thin = STROKE_THIN * K_ZONE
    cv = Canvas(128, 128)
    r = 64 - stroke - 2
    b = circle(64, 64, r)
    outlined(cv, b, INK, stroke)
    cel(cv, b, PINK[0], PINK[1], PINK[2], 9, 7)
    bar = poly([(52, 24), (76, 24), (70, 80), (58, 80)]).rounded(5)
    dot = circle(64, 98, 10)
    mark = bar | dot
    outlined(cv, mark, INK, thin)
    cv.paint(mark, CREAM)
    save(cv, "ui/icon_zone.png")


# ── 橫幅與結算面板（九宮格，K = 1）──────────────────────────
PANEL_ALPHA = 0.9  # 樣板 HUD 面板是 82%；橫幅與結算面板上面要放大字，再實一點


def banner():
    """擊殺橫幅 768x124：描邊色膠囊、內圈一條琥珀細線、兩端各一顆琥珀菱形（跟角柱徽記一樣）。
    左右 110 px 九宮格切邊內放圓頭和菱形，中間每一欄都一樣、可以拉長；上下不切。
    底下留 8 px 透明，膠囊的中心（y 59）跟程式的字（上 14、下 24 的內距 → y 57）對齊。"""
    W, H = 768, 124
    cv = Canvas(W, H)
    body = rrect(3, 3, W - 6, 112, 56)
    cv.paint(body, INK, PANEL_ALPHA)
    cv.paint(ring(body, STROKE), INK)
    inner = rrect(3 + 9, 3 + 9, W - 6 - 18, 112 - 18, 47)
    cv.erase(ring(inner, STROKE_THIN))
    cv.paint(ring(inner, STROKE_THIN), AMBER[0])
    for x in (60, W - 60):
        gem = poly([(x, 59 - 21), (x + 17, 59), (x, 59 + 21), (x - 17, 59)]).rounded(3)
        cv.erase(gem.grow(STROKE_THIN))
        outlined(cv, gem, INK, STROKE_THIN)
        cel(cv, gem, AMBER[0], AMBER[1], AMBER[2], 5, 4)
    save(cv, "ui/banner.png", margin=False)


def result_panel():
    """結算面板 512：外描邊 3 px、牆石色的框（三階，像角柱）、描邊色底、內圈琥珀細線、四角琥珀鉚釘。
    九宮格切 48：圓角、鉚釘、框都在 48 以內；字的內距 60／44 在琥珀線（離邊 27）裡面。"""
    S = 512
    cv = Canvas(S, S)
    outer = rrect(2, 2, S - 4, S - 4, 34)
    cv.paint(outer, INK)
    frame = outer.shrink(STROKE)
    band_w = 12
    body = frame.shrink(band_w)
    band = frame - body
    cel(cv, band, WALL[0], WALL[1], WALL[2], 3.5, 3)
    cv.paint(ring(body.grow(STROKE_THIN), STROKE_THIN), INK)  # 框和底之間一條描邊色
    cv.erase(body)
    cv.paint(body, INK, PANEL_ALPHA)
    gold = body.shrink(8)
    cv.erase(ring(gold, STROKE_THIN))
    cv.paint(ring(gold, STROKE_THIN), AMBER[0])
    c = 2 + 34
    d = (34 - STROKE - band_w / 2) / math.sqrt(2)
    for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        x = (c - d) if sx < 0 else S - (c - d)
        y = (c - d) if sy < 0 else S - (c - d)
        rv = circle(x, y, 7.5)
        outlined(cv, rv, INK, STROKE_THIN)
        cel(cv, rv, AMBER[0], AMBER[1], AMBER[2], 2.5, 2)
    save(cv, "ui/result_panel.png", margin=False)


# ── 搖桿 ──────────────────────────────────────────
def stick_base():
    """底座：半透明描邊色的圓、3 px 實心外圈、裡面一圈半透明牆亮面細線（跟樣板一樣）。
    透明度直接畫在圖裡：程式那邊要拿掉 accent 染色與 BASE_ALPHA，另外鋪的那層黑也不用了。"""
    K = K_STICK_BASE
    cv = Canvas(512, 512)
    r = 256 - 2
    b = circle(256, 256, r)
    cv.paint(b, INK, 0.45)
    cv.paint(ring(b, STROKE * K), INK)
    inner = circle(256, 256, r * 62 / 78)
    rg = ring(inner, STROKE_THIN * K)
    cv.erase(rg)
    cv.paint(rg, WALL[2], 0.5)
    save(cv, "ui/stick_base.png", margin=False)


def stick_knob():
    """握把：牆石色三階＋3 px 描邊（建築跟 UI 同一組顏色）。"""
    K = K_STICK_KNOB
    cv = Canvas(256, 256)
    r = 128 - STROKE * K - 2
    m = circle(128, 128, r)
    outlined(cv, m, INK, STROKE * K)
    cel(cv, m, WALL[0], WALL[1], WALL[2], r * 0.19, r * 0.14)
    save(cv, "ui/stick_knob.png")


def stick_knob_jump():
    """跳斬握把（平塗專用，卡通版沒有）：跟樣板一樣用琥珀三階＋3 px 描邊，尺寸同 stick_knob。
    virtual_joystick.gd 平塗模式的跳斬搖桿直接 load 這張（不走 Art.tex，因為卡通版沒有同路徑的圖）。"""
    K = K_STICK_KNOB
    cv = Canvas(256, 256)
    r = 128 - STROKE * K - 2
    m = circle(128, 128, r)
    outlined(cv, m, INK, STROKE * K)
    cel(cv, m, AMBER[0], AMBER[1], AMBER[2], r * 0.19, r * 0.14)
    save(cv, "ui/stick_knob_jump.png", ref_rel="ui/stick_knob.png")


# ── App 圖示（1024，不透明）───────────────────────────
def app_icon():
    """綠史萊姆站在陶土石板上，右手舉劍（卡通版是揮劍的構圖），背後一道奶油白斬擊弧。"""
    K = K_APP
    st, thin = STROKE * K, STROKE_THIN * K
    S = 1024
    cv = Canvas(S, S, FLOOR[1])  # 先鋪地板暗面當石縫
    # 地板：大石板交錯排，四成用變化色，左上一條亮邊（跟樣板地板同一個做法，畫大一點）
    rows = [(-40, 190), (150, 380), (340, 570), (530, 770), (730, 980), (940, 1180)]
    widths = [330, 290, 370, 310, 350]
    gap = 14
    tone_seq = [0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1]
    n = 0
    for ri, (y0, y1) in enumerate(rows):
        x = -120 - (150 if ri % 2 else 0)
        wi = ri
        while x < S + 40:
            w = widths[wi % len(widths)]
            wi += 1
            m = rrect(x + gap / 2, y0 + gap / 2, w - gap, y1 - y0 - gap, 14)
            cv.paint(m, FLOOR_VAR if tone_seq[n % len(tone_seq)] else FLOOR[0])
            cv.paint(m - m.shift(9, 9), FLOOR[2])
            n += 1
            x += w
    cv.paint(line([(130, 880), (190, 845), (230, 870), (300, 830)], thin), FLOOR[1])  # 一條裂縫，不分叉

    r = 320
    cx, bottom = 430, 880
    top_k, bot_k = 1.05, 0.42
    top = bottom - (top_k + bot_k) * r
    # 影子：平的半透明描邊色橢圓，硬邊
    cv.paint(ellipse(cx + 30, bottom + 10, r * 1.18, r * 0.3), INK, SHADOW_ALPHA)

    # 斬擊弧（在身體和劍後面）：兩個圓相減的彎月，奶油白＋描邊
    arc = circle(540, 640, 420) - circle(480, 710, 410)
    arc = (arc & poly([(90, 60), (940, 60), (940, 470), (90, 470)])).rounded(6)
    outlined(cv, arc, INK, st)
    cv.paint(arc, CREAM)

    sil = blob_mask(cx, bottom, r, top_k, bot_k)
    draw_blob(cv, sil, cx, top, r, SLIME_GREEN, st)
    draw_face(cv, cx + 25, top + 0.6 * r, 0.33 * r, "aim", thin * 1.5, thin * 1.25)

    # 劍：右手握著，劍尖朝右上
    hx, hy = 730, 650
    parts = sword_parts(hx, hy, 40, 330, 80, -40)
    paint_sword(cv, parts, st, thin, 14)
    # 握劍的小手：一顆綠色小團，蓋在劍柄上
    hand = ellipse(hx - 18, hy + 30, 62, 50, -20)
    outlined(cv, hand, INK, st)
    cel(cv, hand, SLIME_GREEN[0], SLIME_GREEN[1], SLIME_GREEN[2], 14, 10)
    # 飛濺的小水滴
    for x, y, rr in ((130, 360, 28), (80, 500, 17), (900, 850, 24), (960, 750, 14)):
        dm = circle(x, y, rr)
        outlined(cv, dm, INK, thin)
        cel(cv, dm, SLIME_GREEN[0], SLIME_GREEN[1], None, rr * 0.3)
        cv.paint(circle(x - rr * 0.35, y - rr * 0.35, rr * 0.25), CREAM)

    shadow = []
    for c in (FLOOR[0], FLOOR[1], FLOOR[2], FLOOR_VAR):
        mix = rgb(c) * (1 - SHADOW_ALPHA) + rgb(INK) * SHADOW_ALPHA
        shadow.append(tuple(int(v + 0.5) for v in mix))
    save(cv, "app_icon.png", opaque=True, extra_colors=shadow)


# ── 預覽 ─────────────────────────────────────────
def nine_slice(im, l, t, r, b, w, h):
    W, H = im.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    xs = [(0, l, 0, l), (l, W - r, l, w - r), (W - r, W, w - r, w)]
    ys = [(0, t, 0, t), (t, H - b, t, h - b), (H - b, H, h - b, h)]
    for sx0, sx1, dx0, dx1 in xs:
        for sy0, sy1, dy0, dy1 in ys:
            if sx1 <= sx0 or sy1 <= sy0 or dx1 <= dx0 or dy1 <= dy0:
                continue
            piece = im.crop((sx0, sy0, sx1, sy1)).resize((dx1 - dx0, dy1 - dy0), Image.BILINEAR)
            out.alpha_composite(piece, (dx0, dy0))
    return out


def shrink(im, size):
    return im.resize((max(1, round(size[0])), max(1, round(size[1]))), Image.LANCZOS)


def slime_disc(r, colors):
    """預覽用：平塗的史萊姆圓（本色＋暗面彎＋描邊），看臉疊上去的樣子。"""
    pad = 4
    cv = Canvas(2 * r + 2 * pad, 2 * r + 2 * pad)
    m = circle(r + pad, r + pad, r)
    outlined(cv, m, INK, STROKE)
    cel(cv, m, colors[0], colors[1], colors[2], r * 0.22, r * 0.14)
    return cv.rgba()


def preview():
    from flat_lib import font
    f = font("Heavy", 18).font_variant(size=18)
    fs = font("Heavy", 14).font_variant(size=14)
    W = 1800
    sheet = Image.new("RGBA", (W, 3600), (40, 34, 40, 255))
    d = ImageDraw.Draw(sheet)
    hexc = lambda c: "#" + c
    floor_bg = hexc(FLOOR[0])

    def title(x, y, s):
        d.text((x, y), s, font=f, fill=hexc(CREAM))

    y = 10
    # 1. 臉：每種表情一列；左邊四個遊戲大小（身體直徑 58、臉 27），中間四個 2.4 倍，右邊一個大的
    colors = [SLIME_GREEN, SLIME_RED, SLIME_BLUE, SLIME_YELLOW]
    for name in ("face_normal", "face_aim", "face_hurt", "face_dead"):
        face = made[f"characters/{name}.png"]
        d.rectangle([0, y, W, y + 300], fill=floor_bg)
        title(10, y + 4, f"characters/{name}.png（左：遊戲大小 臉寬 27 px；中：2.4 倍；右：256 原圖貼在半徑 135 的身體上）")
        x = 20
        for col in colors:
            r = 29
            disc = slime_disc(r, col)
            sheet.alpha_composite(disc, (x, y + 60))
            fc = shrink(face, (27, 27))
            sheet.alpha_composite(fc, (x + 4 + r - 13, y + 60 + 4 + r - 19))
            x += 80
        x = 360
        for col in colors:
            r = 70
            disc = slime_disc(r, col)
            sheet.alpha_composite(disc, (x, y + 40))
            fc = shrink(face, (66, 66))
            sheet.alpha_composite(fc, (x + 4 + r - 33, y + 40 + 4 + r - 46))
            x += 160
        r = 135
        disc = slime_disc(r, SLIME_GREEN)
        sheet.alpha_composite(disc, (1100, y + 30 - 20))
        sheet.alpha_composite(shrink(face, (128, 128)), (1100 + 4 + r - 64, y + 10 + 4 + r - 90))
        sheet.alpha_composite(face, (1440, y + 30))
        d.rectangle([1440, y + 30, 1696, y + 286], outline=hexc(INK))
        y += 304

    # 2. 頭像與小圖示：深色 HUD 面板上與地板上，遊戲大小＋原圖
    d.rectangle([0, y, W, y + 330], fill=hexc(INK))
    title(10, y + 4, "頭像（28 px HUD、40 px 結算、原圖 256）與小圖示（遊戲大小、原圖 128）")
    x = 20
    for rel in ("ui/avatar_player.png", "ui/avatar_red.png", "ui/avatar_blue.png", "ui/avatar_yellow.png"):
        im = made[rel]
        sheet.alpha_composite(shrink(im, (28, 28)), (x, y + 40))
        sheet.alpha_composite(shrink(im, (40, 40)), (x + 36, y + 34))
        sheet.alpha_composite(shrink(im, (128, 128)), (x, y + 84))
        d.text((x, y + 216), os.path.basename(rel), font=fs, fill=hexc(CREAM))
        x += 150
    icons = [("ui/icon_heart.png", 32), ("ui/icon_kill.png", 36), ("ui/icon_out.png", 26), ("ui/icon_crown.png", 26),
             ("ui/icon_zone.png", 34)]
    x = 640
    for rel, sz in icons:
        im = made[rel]
        sheet.alpha_composite(shrink(im, (sz, sz)), (x, y + 40))
        sheet.alpha_composite(im, (x, y + 84))
        d.text((x, y + 216), os.path.basename(rel), font=fs, fill=hexc(CREAM))
        x += 150
    # 地板上再擺一次
    d.rectangle([0, y + 240, W, y + 330], fill=floor_bg)
    x = 20
    for rel in ("ui/avatar_player.png", "ui/avatar_red.png", "ui/avatar_blue.png", "ui/avatar_yellow.png"):
        sheet.alpha_composite(shrink(made[rel], (40, 40)), (x, y + 260))
        sheet.alpha_composite(shrink(made[rel], (64, 64)), (x + 50, y + 252))
        x += 150
    x = 640
    for rel, sz in icons:
        sheet.alpha_composite(shrink(made[rel], (sz, sz)), (x, y + 266))
        sheet.alpha_composite(shrink(made[rel], (64, 64)), (x + 50, y + 252))
        x += 150
    y += 334

    # 3. 橫幅：原圖、九宮格拉到 1100 寬
    d.rectangle([0, y, W, y + 330], fill=floor_bg)
    title(10, y + 4, f"ui/banner.png（原圖 768x124，下面是左右各切 {BANNER_SLICE_X} 拉到 1100 寬；虛線是字的內距）")
    b = made["ui/banner.png"]
    sheet.alpha_composite(b, (20, y + 34))
    nb = nine_slice(b, BANNER_SLICE_X, 0, BANNER_SLICE_X, 0, 1100, b.height)
    sheet.alpha_composite(nb, (20, y + 180))
    d.text((20 + 550, y + 180 + 57), "擊殺 小紅！小紅 出局，剩 3 人", font=font("Heavy", 40).font_variant(size=40),
           fill="#FFDB4D", anchor="mm", stroke_width=4, stroke_fill="#0D0D14")
    for xx in (20 + 112, 20 + 1100 - 112):
        d.line([xx, y + 180 + 14, xx, y + 180 + 124 - 24], fill=hexc(CREAM), width=1)
    y += 334

    # 4. 結算面板（九宮格拉到 700x560）＋搖桿＋App 圖示
    d.rectangle([0, y, W, y + 640], fill=floor_bg)
    title(10, y + 4, f"ui/result_panel.png（切 {PANEL_SLICE} 拉到 700x560，框線是字的內距）、搖桿（遊戲大小 190／84 與放大）、App 圖示")
    p = made["ui/result_panel.png"]
    np_ = nine_slice(p, PANEL_SLICE, PANEL_SLICE, PANEL_SLICE, PANEL_SLICE, 700, 560)
    sheet.alpha_composite(np_, (20, y + 40))
    d.rectangle([20 + 60, y + 40 + 44, 20 + 700 - 60, y + 40 + 560 - 44], outline=hexc(CREAM))
    for i, rel in enumerate(("ui/avatar_yellow.png", "ui/avatar_red.png", "ui/avatar_player.png", "ui/avatar_blue.png")):
        sheet.alpha_composite(shrink(made[rel], (40, 40)), (20 + 220, y + 40 + 150 + i * 50))
        d.text((20 + 270, y + 40 + 170 + i * 50), f"{i + 1}. 第 {i + 1} 名", font=font("Heavy", 30).font_variant(size=30),
               fill="#FFFFFF", anchor="lm", stroke_width=3, stroke_fill="#000000")
    sheet.alpha_composite(p, (740, y + 40))
    base, knob = made["ui/stick_base.png"], made["ui/stick_knob.png"]
    sb = shrink(base, (190, 190))
    sheet.alpha_composite(sb, (1270, y + 40))
    sheet.alpha_composite(shrink(knob, (84, 84)), (1270 + 95 - 42 + 22, y + 40 + 95 - 42 - 14))
    sheet.alpha_composite(sb, (1270, y + 250))
    # 下面那支用跳斬握把（琥珀）
    sheet.alpha_composite(shrink(made["ui/stick_knob_jump.png"], (84, 84)), (1270 + 95 - 42, y + 250 + 95 - 42))
    sheet.alpha_composite(knob, (1500, y + 40))
    sheet.alpha_composite(shrink(base, (256, 256)), (1500, y + 330))
    y += 644

    # 5. App 圖示
    d.rectangle([0, y, W, y + 560], fill=hexc(INK))
    title(10, y + 4, "app_icon.png（512 與 180 px）")
    a = made["app_icon.png"].convert("RGBA")
    sheet.alpha_composite(shrink(a, (512, 512)), (20, y + 36))
    sheet.alpha_composite(shrink(a, (180, 180)), (560, y + 36))
    sheet.alpha_composite(shrink(a, (90, 90)), (760, y + 36))
    y += 564
    sheet = sheet.crop((0, 0, W, y))
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    sheet.convert("RGB").save(PREVIEW)
    print("預覽", os.path.relpath(PREVIEW, ROOT))


def main():
    faces()
    avatars()
    icon_heart()
    icon_kill()
    icon_out()
    icon_crown()
    icon_zone()
    banner()
    result_panel()
    stick_base()
    stick_knob()
    stick_knob_jump()
    app_icon()
    if len(made) != 19:
        raise RuntimeError(f"應該畫 19 張，實際 {len(made)} 張")
    preview()


if __name__ == "__main__":
    main()
