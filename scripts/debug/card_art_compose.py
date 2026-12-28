# -*- coding: utf-8 -*-
"""「打進羅馬」牌面圖、強化圖、怪事圖的後製：把 CardArtBake 拍的黑底、白底兩張算成透明底，裁成圖。

先跑烘圖（scripts/debug/card_art_bake.gd 開頭有指令），再在專案根目錄跑：
    python scripts/debug/card_art_compose.py                  全部重出，加三張總覽與小圖檢查
    python scripts/debug/card_art_compose.py --card=wall_hurt,boon_shock   只重出這幾張（其他的讀現成的圖來排總覽）
    python scripts/debug/card_art_compose.py --sheets [格名開頭…]   只出拍到的每一格（挑哪一格用）

讀 .autotest/card_art/raw/<格名>_b.png、_w.png（怪事是 <格名>.png，有背景、不去背）
寫 assets/run/perks/<牌 id>.png（1024×768 透明）、<牌 id>_s.png（256×192）
   assets/run/boons/<強化 id>.png、_s.png（同上）
   assets/run/events/<怪事 id>.png（1024×768，不透明）
   .uiux/介面重做-2026-12-27/牌面圖總覽.png、強化圖總覽.png、怪事圖總覽.png、小圖檢查.png
加一張：烘圖那邊加拍法，這裡在 PICKS 加一筆、NAMES 加名字、GROUND 加底色。圖變了要再跑一次 Godot 的 --headless --import。
"""
import glob
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, ".autotest", "card_art", "raw")
SHEETS = os.path.join(ROOT, ".autotest", "card_art", "sheets")
OUT = {
    "perk": os.path.join(ROOT, "assets", "run", "perks"),
    "boon": os.path.join(ROOT, "assets", "run", "boons"),
    "event": os.path.join(ROOT, "assets", "run", "events"),
}
UIUX = os.path.join(ROOT, ".uiux", "介面重做-2026-12-27")
OVERVIEWS = {"perk": "牌面圖總覽.png", "boon": "強化圖總覽.png", "event": "怪事圖總覽.png"}
SMALL_CHECK = os.path.join(UIUX, "小圖檢查.png")
# 小圖在畫面上會出現的兩種大小（像素）：擠的時候最小約 50×40，寬鬆的時候約 100×78。小圖檢查就縮到這兩種看認不認得出來。
SLOTS = [(50, 40), (100, 78)]
BIG = (1024, 768)
SMALL = (256, 192)
# 比這個還淡的當成沒東西（裁切找邊界用）。
SOLID = 120

# 每張圖用哪幾格。kind 是 perk（牌，沒寫就是）、boon（強化）、event（怪事）。layers 由後往前疊，每一層是：
#   (格名, 濃度)                 整格疊上去
#   (格名, 濃度, (左, 上, 右, 下)) 只留原圖上這一塊（邊緣淡出）
#   ("@bounce", 角度)            連彈三次的路線，照烘圖記下的 <牌>_<角度>.json 畫
#   ("@hops", 格名, [濃度…])     連跳幾下並排（<格名>_0、_1…各留自己那一直條）
# crop 是原圖上的 (左, 上, 右, 下)，None 就照有東西的範圍自己抓。
# small 是小圖要裁哪一塊：(中心 x, 中心 y, 寬)，用大圖 1024×768 的座標；只裁最能代表這張牌的那一塊，主體塞滿。
# small_layers：小圖另外用別的格子疊（大圖太遠、縮小認不出來的時候另拍一張特寫），這時 small 用那張特寫原圖（1600×1200）的座標。
# 怪事只有 photo（哪一格）與 crop（原圖上的框，None 是整張）。
PICKS = {
    # 撞牆更痛的大圖人太小，小圖另外用同一刻的特寫（wall_hurt_close）。
    "wall_hurt": {"layers": [("wall_hurt_1", 1.0)], "small_layers": [("wall_hurt_close", 1.0)], "small": (975, 540, 1050)},
    "wall_daze": {"layers": [("wall_daze_5", 1.0)], "small": (850, 360, 360)},
    "wall_blast": {"layers": [("wall_blast_1", 1.0)], "small": (500, 330, 560)},
    # 連彈三次是擺拍分層：牆與三個靶 → 路線 → 主角 → 飛走的人。殘影（_vb、_vd）也拍了，疊上去太亂所以沒用。
    "wall_triple": {
        "layers": [("wall_triple_H_bg", 1.0), ("@bounce", "wall_triple_H"), ("wall_triple_H_p", 1.0), ("wall_triple_H_vf", 1.0)],
        "small": (530, 370, 560),
    },
    "crash_hurt": {"layers": [("crash_hurt_1", 1.0)], "small": (690, 320, 460)},
    "crash_far": {"layers": [("crash_far_next_0", 1.0)], "crop": (-30, -90, 1570, 1110), "small": (735, 370, 600)},
    "crash_chain": {"layers": [("crash_chain_A_domino_spark", 1.0)], "crop": (-25, -68, 1615, 1087), "small": (640, 390, 720)},
    "crash_quake": {"layers": [("crash_quake_3", 1.0)], "small": (430, 440, 720)},
    # 連跳、陷阱、玩命三派。回得更快：落地那一格淡淡疊在後面，人已經又跳起來。多存一跳、存四跳：幾次落地並排。
    # 再震一次：還沒震的那一格（地上金色虛線圈）只留圈那一塊墊在後面，前面是震開的那一格。
    "combo_quick": {"layers": [("combo_quick_0", 0.6), ("combo_quick_air_3", 1.0)], "small": (512, 384, 800)},
    "combo_store": {"layers": [("@hops", "combo_store", [0.5, 0.75, 1.0])], "small": (512, 384, 900)},
    "combo_streak": {"layers": [("combo_streak_1", 1.0)], "small": (512, 384, 800)},
    "combo_four": {"layers": [("@hops", "combo_four", [0.45, 0.6, 0.8, 1.0])], "small": (512, 384, 1000)},
    "trap_echo": {"layers": [("trap_echo_wait", 1.0, (600, 560, 1700, 1300)), ("trap_echo_6", 1.0)], "small": (710, 330, 580)},
    "trap_decoy": {"layers": [("trap_decoy_dive2", 1.0)], "small": (640, 395, 760)},
    "trap_pull": {"layers": [("trap_pull_4", 1.0)], "small": (512, 384, 800)},
    "trap_fire": {"layers": [("trap_fire_2", 1.0)], "small": (512, 384, 800)},
    "risk_outside": {"layers": [("risk_outside_2", 1.0)], "small": (512, 384, 800)},
    "risk_feast": {"layers": [("risk_feast_3", 1.0)], "small": (512, 384, 800)},
    "risk_last": {"layers": [("risk_last_2", 1.0)], "small": (512, 384, 800)},
    "risk_giant": {"layers": [("risk_giant_3", 1.0)], "small": (512, 384, 800)},
    # 強化。二段是兩次落地疊在一起：第一次（小圈）只留左半邊、淡一點，第二次（大圈）在前面。
    "boon_instant": {"kind": "boon", "layers": [("boon_instant_3", 1.0)], "small": (640, 400, 620)},
    "boon_double": {"kind": "boon", "layers": [("boon_double_a_0", 0.7, (-100, -100, 700, 1300)), ("boon_double_b_2", 1.0)], "small": (512, 400, 1000)},
    "boon_shock": {"kind": "boon", "layers": [("boon_shock_2", 1.0)], "small": (560, 380, 700)},
    "boon_lethal": {"kind": "boon", "layers": [("boon_lethal_3", 1.0)], "small": (512, 384, 760)},
    "boon_chain": {"kind": "boon", "layers": [("boon_chain_4", 1.0)], "small": (512, 384, 960)},
    # 怪事（有背景，不去背）。
    "veteran": {"kind": "event", "photo": "event_veteran", "crop": (300, 100, 1500, 1020)},
    "gambler": {"kind": "event", "photo": "event_gambler", "crop": (200, 150, 1460, 1050)},
    "gift": {"kind": "event", "photo": "event_gift"},
    "trader": {"kind": "event", "photo": "event_trader", "crop": (240, 170, 1360, 1040)},
    "follower": {"kind": "event", "photo": "event_follower"},
}
# 連彈三次的路線經過哪幾點（烘圖 _note 記的名字）。hit 開頭的是牆上的靶，線畫到靶的外緣就停。
BOUNCE_ROUTE = ["start", "hit1", "vb", "hit2", "vd", "hit3", "vf"]
BOUNCE_GAP = 1.6
# 線畫到離靶心多遠就停（公尺）。
BOUNCE_STOP = 0.2
INK = (34, 28, 26)
RED = (223, 62, 35)
CREAM = (254, 243, 192)
# 圖的四邊淡出多寬（占邊長的比例）：爆炸、煙塵這種超出畫面的東西才不會有一條硬邊。
FEATHER = 0.05
NAMES = {
    "wall_hurt": "撞牆更痛", "wall_daze": "撞牆會暈", "wall_blast": "撞牆爆炸", "wall_triple": "連彈三次",
    "crash_hurt": "撞人更痛", "crash_far": "撞了還飛", "crash_chain": "撞倒一串", "crash_quake": "全場震飛",
    "combo_quick": "回得更快", "combo_store": "多存一跳", "combo_streak": "越砸越痛", "combo_four": "存四跳",
    "trap_echo": "再震一次", "trap_decoy": "留個假人", "trap_pull": "吸過來", "trap_fire": "一路放火",
    "risk_outside": "圈外回血", "risk_feast": "打倒回血", "risk_last": "擋下致命一擊", "risk_giant": "超大一跳",
    "boon_instant": "瞬發跳斬", "boon_double": "二段跳斬", "boon_shock": "震盪跳斬", "boon_lethal": "致命跳斬", "boon_chain": "連鎖跳斬",
    "veteran": "老兵", "gambler": "賭徒", "gift": "貴族的禮物", "trader": "換牌的人", "follower": "想跟你走的新兵",
}
# 總覽上當底的顏色：牌是樣張的普通、稀有、傳說三種底（每一派都是普通、普通、稀有、傳說）；
# 強化是選強化那一頁牌上半的顏色（技能書的顏色調暗 0.18，run_boon.gd 的 HERO_DARKEN）。
COMMON, RARE, LEGEND = (128, 136, 156), (58, 132, 240), (214, 152, 44)
GROUND = {
    "boon_instant": (26, 175, 163), "boon_double": (204, 134, 22), "boon_shock": (99, 48, 105), "boon_lethal": (148, 26, 34), "boon_chain": (154, 61, 127),
}
for school in ("wall", "crash", "combo", "trap", "risk"):
    for card, ground in zip([name for name in NAMES if name.startswith(school + "_")], (COMMON, COMMON, RARE, LEGEND)):
        GROUND[card] = ground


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


def boxed(image, box, soft=28):
    """只留 box 這一塊，邊緣 soft 像素淡出。"""
    width, height = image.size
    left, top, right, bottom = box
    xs = np.clip(np.minimum(np.arange(width) - left, right - np.arange(width)) / soft, 0.0, 1.0)
    ys = np.clip(np.minimum(np.arange(height) - top, bottom - np.arange(height)) / soft, 0.0, 1.0)
    pixels = np.asarray(image, dtype=np.float32).copy()
    pixels[..., 3] *= np.minimum(xs[None, :], ys[:, None])
    return Image.fromarray((pixels + 0.5).astype(np.uint8), "RGBA")


def bounce(view, size):
    """連彈三次的路線：一條粗的紅線（深色描邊、奶油白的芯，跟遊戲裡被打飛的拖尾同色）。
    主角 → 第一個靶是直的；靶跟靶之間是一個往場內鼓出去的弧（像球在彈），弧頂就是殘影的位置；最後一段彈到飛走的人身上。
    畫兩倍大再縮，邊緣才平滑。"""
    with open(os.path.join(RAW, view + ".json"), encoding="utf-8") as file:
        notes = json.load(file)
    up = 2
    scale = size[0] / notes["size"][0] * up
    points = {key: np.array(value, dtype=np.float64) * scale for key, value in notes.items() if key != "size"}
    # 畫面上一公尺大約幾個像素：兩個靶隔 BOUNCE_GAP 公尺（烘圖的 TRIPLE_HITS）。
    metre = np.linalg.norm(points["hit2"] - points["hit1"]) / BOUNCE_GAP
    hits = [points[key] for key in BOUNCE_ROUTE if key.startswith("hit")]

    def curve(begin, control, finish):
        steps = np.linspace(0.0, 1.0, 40)[:, None]
        return (1 - steps) ** 2 * begin + 2 * (1 - steps) * steps * control + steps ** 2 * finish

    start, hit1, top1, hit2, top2, hit3, away = [points[key] for key in BOUNCE_ROUTE]
    runs = [
        curve(start, (start + hit1) / 2, hit1),
        curve(hit1, 2 * top1 - (hit1 + hit2) / 2, hit2),
        curve(hit2, 2 * top2 - (hit2 + hit3) / 2, hit3),
        curve(hit3, np.array([(hit3[0] + away[0]) / 2, away[1]]), away),
    ]
    # 線畫到靶心前面一點就停，靶心才看得到。
    runs = [[point for point in run if all(np.linalg.norm(point - hit) >= BOUNCE_STOP * metre for hit in hits)] for run in runs]
    picture = Image.new("RGBA", (size[0] * up, size[1] * up), (0, 0, 0, 0))
    draw = ImageDraw.Draw(picture)
    for colour, width in [(INK, 0.34), (RED, 0.22), (CREAM, 0.08)]:
        thick = max(int(round(width * metre)), 2)
        for run in runs:
            line = [tuple(point) for point in run]
            draw.line(line, fill=colour + (255,), width=thick, joint="curve")
            for point in (line[0], line[-1]):
                draw.ellipse([point[0] - thick / 2, point[1] - thick / 2, point[0] + thick / 2, point[1] + thick / 2], fill=colour + (255,))
    return picture.resize(size, Image.LANCZOS)


def hops(shot, amounts):
    """連跳幾下並排成一張：第幾次落地就只留它那一直條（左右各到跟隔壁落點的中間），amounts 是每一條的濃度（前面幾下淡一點）。
    落點在畫面上的位置是烘圖 _hops 記的 <shot>.json。"""
    with open(os.path.join(RAW, shot + ".json"), encoding="utf-8") as file:
        notes = json.load(file)
    picture = None
    for index, amount in enumerate(amounts):
        layer = fade(matte("%s_%d" % (shot, index)), amount)
        scale = layer.size[0] / notes["size"][0]
        xs = [spot[0] * scale for spot in notes["spots"]]
        left = -layer.size[0] if index == 0 else (xs[index - 1] + xs[index]) / 2
        right = layer.size[0] * 2 if index == len(xs) - 1 else (xs[index] + xs[index + 1]) / 2
        layer = boxed(layer, (left, -layer.size[1], right, layer.size[1] * 2), 36)
        picture = layer if picture is None else Image.alpha_composite(picture, layer)
    return picture


def stack(layers):
    picture = None
    for entry in layers:
        if entry[0] == "@hops":
            layer = hops(entry[1], entry[2])
        elif entry[0] == "@bounce":
            layer = bounce(entry[1], picture.size)
        else:
            layer = fade(matte(entry[0]), entry[1])
            if len(entry) > 2:
                layer = boxed(layer, entry[2])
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


def kind_of(card):
    return PICKS[card].get("kind", "perk")


def make_card(card):
    """回傳（大圖, 小圖）。小圖從原圖直接裁，不是拿大圖縮。怪事沒有小圖（回傳 None）。"""
    pick = PICKS[card]
    if kind_of(card) == "event":
        photo = Image.open(os.path.join(RAW, pick["photo"] + ".png")).convert("RGB")
        box = pick.get("crop")
        if box is not None:
            photo = photo.crop(fit_box(box, photo.size, 0.0))
        return photo.resize(BIG, Image.LANCZOS), None
    # 原圖的四邊先淡出一點：裁切框超出原圖時，被鏡頭邊緣切掉的煙塵、火花才不會留一條硬邊。
    picture = feather(stack(pick["layers"]), 0.025)
    box = pick.get("crop")
    if box is None:
        solid = picture.getchannel("A").point(lambda value: 255 if value > SOLID else 0)
        box = fit_box(solid.getbbox(), picture.size)
    else:
        box = fit_box(box, picture.size, 0.0)
    big = feather(crop_to(picture, box).resize(BIG, Image.LANCZOS))
    cx, cy, width = pick["small"]
    height = width * SMALL[1] / SMALL[0]
    if "small_layers" in pick:
        # 小圖另外拍的特寫：框直接是那張原圖的座標。
        picture = feather(stack(pick["small_layers"]), 0.025)
        cut = (cx - width / 2, cy - height / 2, cx + width / 2, cy + height / 2)
    else:
        # 小圖的框是大圖座標，換回原圖。
        per = (box[2] - box[0]) / BIG[0]
        cut = (box[0] + (cx - width / 2) * per, box[1] + (cy - height / 2) * per, box[0] + (cx + width / 2) * per, box[1] + (cy + height / 2) * per)
    small = feather(crop_to(picture, tuple(int(round(value)) for value in cut)).resize(SMALL, Image.LANCZOS), 0.04)
    return big, small


def feather(picture, amount=FEATHER):
    width, height = picture.size
    reach = amount * min(width, height)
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


def overview(kind, order, cards, smalls):
    """這一類的圖貼在深色底、亮色底、畫面上的底（牌是稀有度的放射底，強化是強化的顏色）各一塊，一排四張；最下面是小圖。
    怪事有自己的背景，只排一塊。"""
    card_width, card_height = 400, 300
    gap, label, columns = 14, 32, 4
    lines = (len(order) + columns - 1) // columns
    rows = [("原圖", None)] if kind == "event" else [("深色底", (38, 30, 52)), ("亮色底", (246, 240, 224)), ("畫面上的底", None)]
    width = gap + columns * (card_width + gap)
    block = label + (card_height + gap) * lines
    small_lines = 0 if kind == "event" else (len(order) + 5) // 6
    sheet = Image.new("RGB", (width, gap + block * len(rows) + (label + (SMALL[1] + gap) * small_lines if small_lines else 0)), (90, 90, 96))
    draw = ImageDraw.Draw(sheet)
    text = font(20)
    y = gap
    for title, colour in rows:
        draw.text((gap, y), title, fill=(255, 255, 255), font=text)
        for index, card in enumerate(order):
            x = gap + (index % columns) * (card_width + gap)
            top = y + label + (index // columns) * (card_height + gap)
            shown = cards[card].resize((card_width, card_height), Image.LANCZOS)
            if kind == "event":
                ground = shown
            else:
                if colour is not None:
                    ground = Image.new("RGB", (card_width, card_height), colour)
                elif kind == "perk":
                    ground = rays((card_width, card_height), GROUND[card])
                else:
                    ground = Image.new("RGB", (card_width, card_height), GROUND[card])
                ground.paste(shown, (0, 0), shown)
            sheet.paste(ground, (x, top))
            light = colour == (246, 240, 224)
            draw.text((x + 8, top + 4), "%s %s" % (card, NAMES[card]), fill=(40, 30, 20) if light else (255, 255, 255), font=text, stroke_width=2, stroke_fill=(255, 255, 255) if light else (0, 0, 0))
        y += block
    if small_lines:
        draw.text((gap, y), "小圖（256 寬原尺寸；只裁最能代表這一張的那一塊）", fill=(255, 255, 255), font=text)
        for index, card in enumerate(order):
            ground = Image.new("RGB", SMALL, (46, 35, 80) if index % 2 == 0 else GROUND[card])
            ground.paste(smalls[card], (0, 0), smalls[card])
            sheet.paste(ground, (gap + (index % 6) * (SMALL[0] + 6), y + label + (index // 6) * (SMALL[1] + gap)))
    path = os.path.join(UIUX, OVERVIEWS[kind])
    os.makedirs(UIUX, exist_ok=True)
    sheet.save(path)
    print("總覽", path)


def small_check(order, smalls):
    """小圖縮到畫面上會出現的兩種大小（SLOTS），貼在深紫色底與畫面上的底；最小那一種另外放大三倍（不補點）方便檢查。一排十張。"""
    grounds = [("深紫色底", lambda card: (46, 35, 80)), ("畫面上的底", lambda card: GROUND[card])]
    gap, label, zoom, columns = 12, 28, 3, 10
    text, tiny = font(18), font(13)
    cell = SLOTS[0][0] * zoom + gap
    lines = (len(order) + columns - 1) // columns
    width = gap + columns * cell + 90
    heights = [label + lines * len(grounds) * (slot[1] + gap) for slot in SLOTS]
    zoom_height = label + lines * len(grounds) * (SLOTS[0][1] * zoom + gap + 18)
    sheet = Image.new("RGB", (width, gap + sum(heights) + zoom_height), (70, 70, 76))
    draw = ImageDraw.Draw(sheet)
    y = gap
    for slot in SLOTS:
        draw.text((gap, y), "畫面上的實際大小（%d×%d）" % slot, fill=(255, 255, 255), font=text)
        y += label
        for line in range(lines):
            for title, colour in grounds:
                for index, card in enumerate(order[line * columns:(line + 1) * columns]):
                    ground = Image.new("RGB", slot, colour(card))
                    shrunk = smalls[card].resize(slot, Image.LANCZOS)
                    ground.paste(shrunk, (0, 0), shrunk)
                    sheet.paste(ground, (gap + index * cell, y))
                draw.text((gap + columns * cell, y + 8), title, fill=(255, 255, 255), font=tiny)
                y += slot[1] + gap
    draw.text((gap, y), "%d×%d 的像素放大三倍" % SLOTS[0], fill=(255, 255, 255), font=text)
    y += label
    slot = SLOTS[0]
    for line in range(lines):
        for title, colour in grounds:
            for index, card in enumerate(order[line * columns:(line + 1) * columns]):
                ground = Image.new("RGB", slot, colour(card))
                shrunk = smalls[card].resize(slot, Image.LANCZOS)
                ground.paste(shrunk, (0, 0), shrunk)
                x = gap + index * cell
                sheet.paste(ground.resize((slot[0] * zoom, slot[1] * zoom), Image.NEAREST), (x, y))
                draw.text((x + 2, y + slot[1] * zoom + 1), NAMES[card], fill=(255, 255, 255), font=tiny)
            y += slot[1] * zoom + gap + 18
    sheet.save(SMALL_CHECK)
    print("小圖檢查", SMALL_CHECK)


def sheets():
    """每張牌拍到的每一格排在一起（灰底），挑要用哪一格。"""
    os.makedirs(SHEETS, exist_ok=True)
    names = sorted({os.path.basename(path)[:-6] for path in glob.glob(os.path.join(RAW, "*_b.png"))})
    groups = {}
    for name in names:
        card = next((key for key in NAMES if name.startswith(key)), "_".join(name.split("_")[:2]))
        groups.setdefault(card, []).append(name)
    only = [argument for argument in sys.argv[1:] if not argument.startswith("--")]
    text = font(16)
    for card, frames in groups.items():
        if only and not any(card.startswith(name) for name in only):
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
    only = []
    for argument in sys.argv[1:]:
        if argument.startswith("--card="):
            only = argument[len("--card="):].split(",")
    unknown = [card for card in only if card not in PICKS]
    if unknown:
        sys.exit("PICKS 裡沒有：%s" % "、".join(unknown))
    cards, smalls = {}, {}
    for card in PICKS:
        folder = OUT[kind_of(card)]
        os.makedirs(folder, exist_ok=True)
        big_path, small_path = os.path.join(folder, card + ".png"), os.path.join(folder, card + "_s.png")
        if only and card not in only:
            # 沒有要重出的：讀現成的圖來排總覽。
            cards[card] = Image.open(big_path).convert("RGB" if kind_of(card) == "event" else "RGBA")
            smalls[card] = None if kind_of(card) == "event" else Image.open(small_path).convert("RGBA")
            continue
        cards[card], smalls[card] = make_card(card)
        cards[card].save(big_path, optimize=True)
        if smalls[card] is not None:
            smalls[card].save(small_path, optimize=True)
        print(kind_of(card), card)
    for kind in OVERVIEWS:
        order = [card for card in PICKS if kind_of(card) == kind]
        if order:
            overview(kind, order, cards, smalls)
    small_check([card for card in PICKS if kind_of(card) != "event"], smalls)


if __name__ == "__main__":
    main()
