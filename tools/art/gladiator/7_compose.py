"""第七步：把一格一格的動作拼成連續動作圖。用法：python 7_compose.py"""
from PIL import Image, ImageDraw, ImageFont
from common import *

F = ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", 26)
F2 = ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", 34)


def sheet(key, out, cols, caps, title):
    ims = [Image.open(WORK + "/q_%s_%d.png" % (key, i)).convert("RGB") for i in range(len(caps))]
    w, h = ims[0].size
    rows = (len(caps) + cols - 1) // cols
    im = Image.new("RGB", (w * cols + 4 * (cols - 1), 70 + (h + 4) * rows), (46, 34, 30))
    d = ImageDraw.Draw(im)
    d.text((20, 14), title, font=F2, fill=(246, 226, 180))
    for i, (a, c) in enumerate(zip(ims, caps)):
        x, y = (i % cols) * (w + 4), 70 + (i // cols) * (h + 4)
        im.paste(a, (x, y))
        d.text((x + 14, y + 10), c, font=F, fill=(60, 34, 24))
    im.save(SHOTS + "/" + out)
    print(out, im.size)


A = "第一下：右往左掃"
B = "第二下：反手掃回"
C = "第三下：斜劈到底"
sheet("attack", "c_連續動作_普攻三下.png", 7,
      ["待機", A + "　舉", "揮", "打到", "收", B + "　舉", "揮", "打到", "收", C + "　舉", "揮", "打到", "壓低", "收回"],
      "普攻：按住連揮三下")
sheet("leap", "c_連續動作_跳劈.png", 5,
      ["待機", "蹲", "離地", "舉劍過頭", "最高點", "往下劈", "砸到地", "壓住", "起身", "回到待機"], "跳劈")
