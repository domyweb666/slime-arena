# 平塗畫風的史萊姆頭上配件，共 2 張（透明底），輸出到 assets/flat/characters/：
#   acc_sprout.png（160x112）：小芽，一根莖加兩片葉（左邊亮綠、右邊深綠），每隻史萊姆平常頂著。
#   acc_crown.png（176x100）：王冠，琥珀色、三個尖，目前第一名的那隻把小芽換成它。
# 目標長相看 .uiux/目標畫面-2026-12-22/gen.py 的 scene_b()（sprout、crown 兩條路徑），形狀照那邊的座標放大。
# 遊戲端由 SlimeVisual（scripts/characters/slime_animation.gd）貼在一片永遠正對鏡頭的小板子上，圖的底邊中點插在頭頂。
#
# 顏色只能用 flat_palette.py 的（AAP-64）。不漸層、不抖色，描邊同一個深色。
#
# ── 描邊粗細的換算 ────────────────
# 視窗 1280x720、鏡頭 camera_size 15 公尺 → 1 公尺約 48 螢幕像素。
#   小芽板子 0.78 公尺寬 ≈ 37 螢幕像素 → 160 / 37 = 每螢幕像素 4.3 貼圖像素；描邊 2.5 螢幕像素 = 11 貼圖像素。
#   王冠板子 0.8 公尺寬 ≈ 38 螢幕像素 → 176 / 38 = 4.6；描邊 3.5 螢幕像素 = 16 貼圖像素。
#
# 用法：python tools/art/draw_flat_accessories.py
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
import flat_palette as PAL  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "flat", "characters")
SS = 4  # 超取樣倍數：先畫 4 倍大再用面積平均縮小，邊緣才平順

SPROUT_SIZE = (160, 112)
SPROUT_STROKE = 11
# 莖只有一條線，照描邊的粗細畫會細到糊掉，另外加粗。
SPROUT_STEM = 15
CROWN_SIZE = (176, 100)
CROWN_STROKE = 16


def color(hex_code, alpha=255):
    assert len(hex_code) == 6, f"顏色要寫 6 碼 hex：{hex_code}"
    return tuple(int(hex_code[i:i + 2], 16) for i in (0, 2, 4)) + (alpha,)


INK = color(PAL.INK)
LEAF_LIGHT = color(PAL.LEAF_BRIGHT[2])
LEAF_DEEP = color(PAL.GRASS[0])
CROWN = color(PAL.AMBER[0])
CROWN_DARK = color(PAL.AMBER[1])


def cubic(p0, p1, p2, p3, steps=24):
    """三次貝茲曲線取樣成折線（不含終點）。"""
    points = []
    for i in range(steps):
        t = i / steps
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        points.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return points


def shape(draw, points, fill, stroke):
    """填色的封閉形狀，外面一圈置中的描邊（圓角接頭）。points、stroke 都是最終像素。"""
    big = [(x * SS, y * SS) for x, y in points]
    draw.polygon(big, fill=fill)
    draw.line(big + big[:2], fill=INK, width=round(stroke * SS), joint="curve")
    radius = stroke * SS / 2
    for x, y in big:
        draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=INK)


def finish(image, size, name):
    out = image.resize(size, Image.BOX)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    out.save(path)
    print(f"畫好：{os.path.relpath(path, ROOT)}（{size[0]}x{size[1]}）")


def sprout():
    width, height = SPROUT_SIZE
    image = Image.new("RGBA", (width * SS, height * SS), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    # 目標畫面的座標（莖 (0,-47)→(0,-56)，葉子最高到 -70、左到 -22、右到 19）放大 3.6 倍；莖畫長一點，俯視時才看得出是插在頭上。
    scale = 3.6

    def at(x, y):
        return (width / 2 + (x + 1.5) * scale, height - 4 - (-41 - y) * scale)

    # 兩片葉先畫，莖最後疊上去（葉子在莖的頂端會合）。
    left = cubic(at(0, -56), at(-4, -68), at(-18, -70), at(-22, -62)) + cubic(at(-22, -62), at(-16, -54), at(-6, -54), at(0, -56))
    right = cubic(at(0, -56), at(4, -66), at(15, -68), at(19, -61)) + cubic(at(19, -61), at(13, -54), at(5, -54), at(0, -56))
    shape(draw, right, LEAF_DEEP, SPROUT_STROKE)
    shape(draw, left, LEAF_LIGHT, SPROUT_STROKE)
    base = at(0, -41)
    top = at(0, -56)
    draw.line([(base[0] * SS, base[1] * SS), (top[0] * SS, top[1] * SS)], fill=INK, width=round(SPROUT_STEM * SS))
    radius = SPROUT_STEM * SS / 2
    for x, y in (base, top):
        draw.ellipse([x * SS - radius, y * SS - radius, x * SS + radius, y * SS + radius], fill=INK)
    finish(image, SPROUT_SIZE, "acc_sprout.png")


def crown():
    width, height = CROWN_SIZE
    image = Image.new("RGBA", (width * SS, height * SS), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    # 目標畫面的座標（寬 -20～20、高 -63～-43）放大 3.9 倍，底邊貼著圖的下緣。
    scale = 3.9

    def at(x, y):
        return (width / 2 + x * scale, height - CROWN_STROKE / 2 - 1 - (-43 - y) * scale)

    outline = [at(-17, -43), at(-20, -60), at(-9, -51), at(0, -63), at(9, -51), at(20, -60), at(17, -43)]
    draw.polygon([(x * SS, y * SS) for x, y in outline], fill=CROWN)
    # 底下一條暗一階的冠圈。
    band = [at(-17, -43), at(-17.9, -48), at(17.9, -48), at(17, -43)]
    draw.polygon([(x * SS, y * SS) for x, y in band], fill=CROWN_DARK)
    big = [(x * SS, y * SS) for x, y in outline]
    draw.line(big + big[:2], fill=INK, width=round(CROWN_STROKE * SS), joint="curve")
    radius = CROWN_STROKE * SS / 2
    for x, y in big:
        draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=INK)
    finish(image, CROWN_SIZE, "acc_crown.png")


def main():
    sprout()
    crown()


if __name__ == "__main__":
    main()
