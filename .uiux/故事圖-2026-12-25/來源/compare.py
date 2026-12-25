"""新舊並排比較圖，與照 scripts/ui/league/league_story.gd 版面疊上字和按鈕的模擬圖。"""
import os, re, sys, io, subprocess
from PIL import Image, ImageDraw, ImageFont
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); O = os.path.dirname(HERE) + "/"; P = os.path.abspath(HERE + "/../../..") + "/"
N, GD = ("start", "promote", "free"), open(P + "scripts/ui/league/league_story.gd", encoding="utf-8").read()
SERIF, SANS = P + "assets/fonts/NotoSerifTC-Black-subset.ttf", "C:/Windows/Fonts/msjhbd.ttc"
old = lambda n: Image.open(io.BytesIO(subprocess.run(["git", "-C", P, "show", "c5f52bc:assets/gladiator/story/story_%s.png" % n], capture_output=True, check=True).stdout)).convert("RGB")
new = lambda n: Image.open(O + "story_%s.png" % n).convert("RGB")
f = ImageFont.truetype(SANS, 34)
w, h, g = 1266, 585, 24
s = Image.new("RGB", (w * 2 + g * 3, (h + 60) * 3 + g), "#1b1b20"); d = ImageDraw.Draw(s)
for i, (n, t) in enumerate(zip(N, ("開場", "升級", "破關"))):
    y = g + i * (h + 60)
    for k, im in enumerate((old(n), new(n))):
        d.text((g + k * (w + g), y - 8), t + ("　現在" if k == 0 else "　新的"), "white", f); s.paste(im.resize((w, h), Image.LANCZOS), (g + k * (w + g), y + 42))
s.save(O + "新舊比較.jpg", quality=90)


def screen(im, text, W, H, inset):
    """W×H 是手機像素，inset 是左邊瀏海寬（像素）。畫布固定高 720"""
    k = H / 720 if W / H >= 1280 / 720 else W / 1280
    r = max(W / im.width, H / im.height); b = im.resize((round(im.width * r), round(im.height * r)), Image.LANCZOS)
    b = b.crop(((b.width - W) // 2, (b.height - H) // 2, (b.width - W) // 2 + W, (b.height - H) // 2 + H))
    x = np.linspace(0, W / (W * .62), W); a = np.where(x > 1, 0, np.interp(x, [0, .45, 1], [.9, .72, 0]))[None, :, None]
    b = Image.fromarray((np.asarray(b) * (1 - a) + np.array([0x1d, 0x10, 0x09]) * a).astype("u1")); d = ImageDraw.Draw(b)
    ft = ImageFont.truetype(SERIF, round(38 * k)); asc, desc = ft.getmetrics(); lh = asc + desc + 10 * k
    lines = text.replace("\n", "\n\n").replace("，", "，\n").split("\n")
    tall = lh * len(lines) - 10 * k; x0 = inset + 64 * k; y = (H - tall - 40 * k - 84 * k) / 2
    for l in lines:
        d.text((x0, y), l, "#fbeccb", ft, stroke_width=round(5 * k), stroke_fill="#1d1009"); y += lh
    y += 30 * k
    t = Image.open(P + "assets/league/button_red.png").convert("RGBA"); bw, bh, m, q = round(240 * k), round(84 * k), 28, round(14 * k)
    n9 = Image.new("RGBA", (bw, bh)); sx, sy, dx, dy = [0, m, t.width - m, t.width], [0, m, t.height - m, t.height], [0, q, bw - q, bw], [0, q, bh - q, bh]
    for i in range(3):
        for j in range(3):
            n9.paste(t.crop((sx[i], sy[j], sx[i + 1], sy[j + 1])).resize((dx[i + 1] - dx[i], dy[j + 1] - dy[j])), (dx[i], dy[j]))
    b.paste(n9, (round(x0), round(y)), n9)
    d.text((x0 + bw / 2, y + bh / 2 - 3 * k), "繼續", "#fbeccb", ImageFont.truetype(SERIF, round(36 * k)), anchor="mm", stroke_width=round(3 * k), stroke_fill="#2e1a10")
    return b


T = re.findall(r'"picture": "story_(\w+)", "text": "(.*?)"', GD); T = [(n, t.replace("\\n", "\n")) for n, t in T]
pick = [T[0], T[1], T[3], T[4]]
s = Image.new("RGB", (1266 * 2 + g * 3, (585 + g) * 2 + g + 430 + g), "#1b1b20")
for i, (n, t) in enumerate(pick):
    s.paste(screen(new(n), t, 2532, 1170, 141).resize((1266, 585), Image.LANCZOS), (g + (i % 2) * (1266 + g), g + (i // 2) * (585 + g)))
for i, (n, t) in enumerate((T[0], T[2], T[4])):  # 16:9 小手機，左右會被裁掉
    s.paste(screen(new(n), t, 1334, 750, 0).resize((764, 430), Image.LANCZOS), (g + i * (764 + g), g + 2 * (585 + g)))
s.save(O + "模擬遊戲畫面.jpg", quality=90)
