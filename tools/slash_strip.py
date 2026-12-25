# 把跳斬試跳場拍的連續格（.autotest/slashlab/<組名>/）拼成橫條圖，存到 .uiux/羅馬競技場-2026-12-24/跳斬樣張/。
# 用法：python tools/slash_strip.py            （全部）
#       python tools/slash_strip.py s1_hit ... （只拼這幾組）
# 每一格左上角寫：放開後第幾毫秒、現在是哪一段（蓄勢／上升／停頓／下墜／收招）。整個畫面頓住的那幾格字是紅的。
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, ".autotest", "slashlab")
OUT = os.path.join(ROOT, ".uiux", "羅馬競技場-2026-12-24", "跳斬樣張")
FONT = "C:/Windows/Fonts/msjhbd.ttc"
# 每一格只留畫面中間這一塊（0～1），縮成這麼寬；一列幾格。
CROP = (0.14, 0.10, 0.86, 0.84)
TILE_WIDTH = 420
PER_ROW = 8
STYLE_NAMES = ["0 現在的", "1 重摔", "2 裂地", "3 蓄力"]
CASE_NAMES = {"miss": "打空", "hit": "打中人", "kill": "打倒人", "full_hit": "蓄滿打中人", "full_miss": "蓄滿打空"}


def title_of(name):
    style = int(name[1])
    return "樣式%s_%s" % (STYLE_NAMES[style].replace(" ", ""), CASE_NAMES[name[3:]])


def build(name):
    folder = os.path.join(SRC, name)
    rows = [line.split("\t") for line in open(os.path.join(folder, "frames.txt"), encoding="utf-8").read().splitlines() if line]
    if not rows:
        raise SystemExit("沒有格子：%s" % name)
    font = ImageFont.truetype(FONT, 22)
    head_font = ImageFont.truetype(FONT, 30)
    tiles = []
    for file, frame, phase, height, time_scale in rows:
        image = Image.open(os.path.join(folder, file)).convert("RGB")
        w, h = image.size
        image = image.crop((int(CROP[0] * w), int(CROP[1] * h), int(CROP[2] * w), int(CROP[3] * h)))
        image = image.resize((TILE_WIDTH, round(TILE_WIDTH * image.size[1] / image.size[0])), Image.LANCZOS)
        draw = ImageDraw.Draw(image)
        frozen = float(time_scale) < 0.2
        slow = float(time_scale) < 0.99 and not frozen
        text = ("蓄力 %d 毫秒" if file.startswith("a") else "%d 毫秒") % round(int(frame) * 1000 / 60)
        text += "　" + phase + ("　畫面頓住" if frozen else "　慢動作" if slow else "")
        draw.text((8, 6), text, font=font, fill=(255, 90, 70) if frozen else (255, 243, 192), stroke_width=3, stroke_fill=(34, 28, 26))
        tiles.append(image)
    tile_w, tile_h = tiles[0].size
    gap = 6
    head = 48
    count_rows = (len(tiles) + PER_ROW - 1) // PER_ROW
    sheet = Image.new("RGB", (PER_ROW * (tile_w + gap) + gap, head + count_rows * (tile_h + gap) + gap), (34, 28, 26))
    title = title_of(name)
    ImageDraw.Draw(sheet).text((gap + 4, 6), title.replace("_", "　") + "　（每 3 格一張，一格 1/60 秒；由左到右、由上到下）", font=head_font, fill=(255, 243, 192))
    for i, tile in enumerate(tiles):
        sheet.paste(tile, (gap + (i % PER_ROW) * (tile_w + gap), head + gap + (i // PER_ROW) * (tile_h + gap)))
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "連續格_%s.png" % title)
    sheet.save(path)
    print(path, sheet.size, len(tiles))


def main():
    names = sys.argv[1:] or sorted(d for d in os.listdir(SRC) if d.startswith("s") and os.path.isfile(os.path.join(SRC, d, "frames.txt")))
    for name in names:
        build(name)


if __name__ == "__main__":
    main()
