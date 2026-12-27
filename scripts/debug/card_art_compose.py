# -*- coding: utf-8 -*-
"""「打進羅馬」牌面圖的後製：把 CardArtBake 拍的黑底、白底兩張算成透明底，裁成牌面圖。

先跑烘圖（scripts/debug/card_art_bake.gd 開頭有指令），再在專案根目錄跑：
    python scripts/debug/card_art_compose.py            出八張大圖、小圖、總覽
    python scripts/debug/card_art_compose.py --sheets   只出每一張牌拍到的每一格（挑哪一格用）

讀 .autotest/card_art/raw/<格名>_b.png、_w.png
寫 assets/run/perks/<牌 id>.png（1024×768）、<牌 id>_s.png（256×192）
   .uiux/介面重做-2026-12-27/牌面圖總覽.png
加一張牌：烘圖那邊加拍法，這裡在 PICKS 加一筆。
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, ".autotest", "card_art", "raw")
SHEETS = os.path.join(ROOT, ".autotest", "card_art", "sheets")
OUT = os.path.join(ROOT, "assets", "run", "perks")
OVERVIEW = os.path.join(ROOT, ".uiux", "介面重做-2026-12-27", "牌面圖總覽.png")
BIG = (1024, 768)
SMALL = (256, 192)
# 比這個還淡的當成沒東西（裁切找邊界用）。
SOLID = 120

# 每張牌用哪幾格。layers 由後往前疊：(格名, 濃度)。crop 是原圖上的 (左, 上, 右, 下)，None 就照有東西的範圍自己抓。
PICKS = {
    "wall_hurt": {"layers": [("wall_hurt_1", 1.0)]},
    "wall_daze": {"layers": [("wall_daze_5", 1.0)]},
    "wall_blast": {"layers": [("wall_blast_1", 1.0)]},
    "wall_triple": {"layers": [("wall_triple_4_0", 1.0)]},
    "crash_hurt": {"layers": [("crash_hurt_1", 1.0)]},
    "crash_far": {"layers": [("crash_far_3", 1.0)]},
    "crash_chain": {"layers": [("crash_chain_b_2", 1.0)]},
    "crash_quake": {"layers": [("crash_quake_3", 1.0)]},
}
# 圖的四邊淡出多寬（占邊長的比例）：爆炸、煙塵這種超出畫面的東西才不會有一條硬邊。
FEATHER = 0.05
NAMES = {
    "wall_hurt": "撞牆更痛", "wall_daze": "撞牆會暈", "wall_blast": "撞牆爆炸", "wall_triple": "連彈三次",
    "crash_hurt": "撞人更痛", "crash_far": "撞了還飛", "crash_chain": "撞倒一串", "crash_quake": "全場震飛",
}
# 總覽上當底的顏色：樣張的普通、稀有、傳說三種底。
RARITY_BG = {
    "wall_hurt": (128, 136, 156), "wall_daze": (128, 136, 156), "wall_blast": (58, 132, 240), "wall_triple": (214, 152, 44),
    "crash_hurt": (128, 136, 156), "crash_far": (128, 136, 156), "crash_chain": (58, 132, 240), "crash_quake": (214, 152, 44),
}


def to_linear(srgb):
    return np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)


def to_srgb(linear):
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * np.clip(linear, 0, None) ** (1 / 2.4) - 0.055)


def matte(name):
    """黑底、白底兩張 → 透明底一張。白減黑剩多少就是透出去多少。"""
    black = to_linear(np.asarray(Image.open(os.path.join(RAW, name + "_b.png")).convert("RGB"), dtype=np.float32) / 255.0)
    white = to_linear(np.asarray(Image.open(os.path.join(RAW, name + "_w.png")).convert("RGB"), dtype=np.float32) / 255.0)
    alpha = 1.0 - np.clip(white - black, 0.0, 1.0).min(axis=2)
    alpha = np.where(alpha < 0.012, 0.0, alpha)
    color = np.clip(black / np.maximum(alpha, 1e-4)[..., None], 0.0, 1.0)
    rgba = np.dstack([to_srgb(color), alpha])
    return Image.fromarray((np.clip(rgba, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA")


def fade(image, amount):
    if amount >= 1.0:
        return image
    faded = image.copy()
    faded.putalpha(image.getchannel("A").point(lambda value: int(value * amount)))
    return faded


def stack(layers):
    picture = None
    for name, amount in layers:
        layer = fade(matte(name), amount)
        picture = layer if picture is None else Image.alpha_composite(picture, layer)
    return picture


def fit_box(box, size, margin=0.05):
    """把範圍放大成 4:3、四周留一點邊。回傳可能超出原圖，貼的時候補透明。"""
    left, top, right, bottom = box
    width, height = right - left, bottom - top
    width, height = width * (1 + margin * 2), height * (1 + margin * 2)
    ratio = BIG[0] / BIG[1]
    if width / height < ratio:
        width = height * ratio
    else:
        height = width / ratio
    cx, cy = (left + right) / 2, (top + bottom) / 2
    return (int(round(cx - width / 2)), int(round(cy - height / 2)), int(round(cx + width / 2)), int(round(cy + height / 2)))


def crop_to(picture, box):
    left, top, right, bottom = box
    canvas = Image.new("RGBA", (right - left, bottom - top), (0, 0, 0, 0))
    canvas.paste(picture, (-left, -top))
    return canvas


def make_card(card):
    pick = PICKS[card]
    picture = stack(pick["layers"])
    box = pick.get("crop")
    if box is None:
        solid = picture.getchannel("A").point(lambda value: 255 if value > SOLID else 0)
        box = fit_box(solid.getbbox(), picture.size)
    else:
        box = fit_box(box, picture.size, 0.0)
    return feather(crop_to(picture, box).resize(BIG, Image.LANCZOS))


def feather(picture):
    width, height = picture.size
    reach = FEATHER * min(width, height)
    xs = np.minimum(np.arange(width), width - 1 - np.arange(width)) / reach
    ys = np.minimum(np.arange(height), height - 1 - np.arange(height)) / reach
    edge = np.clip(np.minimum(xs[None, :], ys[:, None]), 0.0, 1.0)
    edge = edge * edge * (3.0 - 2.0 * edge)
    pixels = np.asarray(picture, dtype=np.float32)
    pixels[..., 3] *= edge
    return Image.fromarray((pixels + 0.5).astype(np.uint8), "RGBA")


def font(size):
    for path in [os.path.join(ROOT, "assets", "fonts", "NotoSansTC-Bold-subset.otf"), "C:/Windows/Fonts/msjhbd.ttc", "C:/Windows/Fonts/msjh.ttc"]:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def rays(size, base):
    """樣張那種放射狀的底。"""
    width, height = size
    ys, xs = np.mgrid[0:height, 0:width]
    angle = np.arctan2(ys - height * 0.55, xs - width * 0.5)
    band = (np.floor(angle / (np.pi / 12)) % 2).astype(np.float32)
    shade = (0.9 + 0.2 * band)[..., None]
    return Image.fromarray(np.clip(np.array(base, dtype=np.float32) * shade, 0, 255).astype(np.uint8), "RGB")


def overview(cards):
    """八張貼在深色底、亮色底、稀有度的放射底上各一排，都縮到牌面上的大小（寬 500）；最下面是小格用的小圖。"""
    card_width, card_height = 500, 375
    gap, label = 16, 34
    order = list(PICKS.keys())
    rows = [("深色底", (38, 30, 52)), ("亮色底", (246, 240, 224)), ("牌上的底", None)]
    width = gap + len(order) // 2 * (card_width + gap)
    block = label + (card_height + gap) * 2
    small_row = label + SMALL[1] + gap
    sheet = Image.new("RGB", (width, gap + block * len(rows) + small_row), (90, 90, 96))
    draw = ImageDraw.Draw(sheet)
    text = font(22)
    y = gap
    for title, colour in rows:
        draw.text((gap, y), title, fill=(255, 255, 255), font=text)
        for index, card in enumerate(order):
            x = gap + (index % 4) * (card_width + gap)
            top = y + label + (index // 4) * (card_height + gap)
            ground = rays((card_width, card_height), RARITY_BG[card]) if colour is None else Image.new("RGB", (card_width, card_height), colour)
            shown = cards[card].resize((card_width, card_height), Image.LANCZOS)
            ground.paste(shown, (0, 0), shown)
            sheet.paste(ground, (x, top))
            draw.text((x + 8, top + 4), "%s %s" % (card, NAMES[card]), fill=(255, 255, 255) if colour != (246, 240, 224) else (40, 30, 20), font=text, stroke_width=2, stroke_fill=(0, 0, 0) if colour != (246, 240, 224) else (255, 255, 255))
        y += block
    draw.text((gap, y), "小圖（手上的牌用，256 寬原尺寸）", fill=(255, 255, 255), font=text)
    for index, card in enumerate(order):
        x = gap + index * (SMALL[0] + 6)
        ground = Image.new("RGB", SMALL, (58, 50, 84) if index % 2 == 0 else (236, 228, 206))
        small = cards[card].resize(SMALL, Image.LANCZOS)
        ground.paste(small, (0, 0), small)
        sheet.paste(ground, (x, y + label))
    os.makedirs(os.path.dirname(OVERVIEW), exist_ok=True)
    sheet.save(OVERVIEW)
    print("總覽", OVERVIEW)


def sheets():
    """每張牌拍到的每一格排在一起（灰底），挑要用哪一格。"""
    os.makedirs(SHEETS, exist_ok=True)
    names = sorted({os.path.basename(path)[:-6] for path in glob.glob(os.path.join(RAW, "*_b.png"))})
    groups = {}
    for name in names:
        card = next((key for key in NAMES if name.startswith(key)), name.split("_")[0])
        groups.setdefault(card, []).append(name)
    only = [argument for argument in sys.argv[1:] if not argument.startswith("--")]
    text = font(16)
    for card, frames in groups.items():
        if only and card not in only:
            continue
        cell = (400, 300)
        columns = 4
        lines = (len(frames) + columns - 1) // columns
        sheet = Image.new("RGB", (cell[0] * columns, cell[1] * lines), (120, 120, 128))
        draw = ImageDraw.Draw(sheet)
        for index, name in enumerate(frames):
            shown = matte(name).resize(cell, Image.LANCZOS)
            at = ((index % columns) * cell[0], (index // columns) * cell[1])
            ground = Image.new("RGB", cell, (120, 120, 128) if (index + index // columns) % 2 == 0 else (150, 150, 158))
            ground.paste(shown, (0, 0), shown)
            sheet.paste(ground, at)
            draw.text((at[0] + 8, at[1] + 4), name, fill=(255, 255, 255), font=text, stroke_width=2, stroke_fill=(0, 0, 0))
        sheet.save(os.path.join(SHEETS, card + ".png"))
        print("格子", card, len(frames))


def main():
    if "--sheets" in sys.argv:
        sheets()
        return
    os.makedirs(OUT, exist_ok=True)
    cards = {}
    for card in PICKS:
        cards[card] = make_card(card)
        cards[card].save(os.path.join(OUT, card + ".png"), optimize=True)
        cards[card].resize(SMALL, Image.LANCZOS).save(os.path.join(OUT, card + "_s.png"), optimize=True)
        print("牌", card)
    overview(cards)


if __name__ == "__main__":
    main()
