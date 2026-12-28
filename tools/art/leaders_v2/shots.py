"""把 shots.gd 拍好的近看圖拼成一張：一排一個人，一格一個動作。python shots.py 輸出.png [wall spin net]"""
import os, sys
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__)); D = HERE + "/../../../.autotest/leaders_v2/shot/"; NAME = {"wall": "鐵牆", "spin": "陀螺", "net": "網手", "spear": "獵人", "champion": "冠軍", "crack": "裂地", "triple": "三連跳"}
MOVES = {"wall": ("舉盾", "亮紅扇形", "撞出去"), "spin": ("亮紅圈", "轉圈", "頭暈"), "net": ("亮紅條", "丟網", "收網"), "spear": ("亮紅條", "丟魚叉", "空手去撿"), "champion": ("亮紅圈", "震波", "收招"), "crack": ("舉劍", "裂地", "劍卡住"), "triple": ("起手", "連跳", "喘氣")}; ACTS = ("站", "跑", "起跳", "最高點", "砸地", "被打飛", "招1", "招2", "招3", "仰倒", "趴倒"); W, H = 330, 400
font = ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", 24); who = sys.argv[2:] or list(NAME); half = 6; out = Image.new("RGB", (W * half, H * 2 * len(who)), "#1f1b18"); d = ImageDraw.Draw(out)
for r, w in enumerate(who):
    for c, a in enumerate(ACTS):
        p = D + "近_%s_%s.png" % (w, a)
        if not os.path.exists(p): continue
        im = Image.open(p).convert("RGB"); k = im.height / 720; im = im.crop([int(v * k) for v in (640 - 270, 20, 640 + 270, 20 + 654)]).resize((W, H), Image.LANCZOS); x, y = c % half * W, (r * 2 + c // half) * H; out.paste(im, (x, y)); t = MOVES[w][int(a[1]) - 1] if a[0] == "招" else a
        d.text((x + 8, y + H - 36), NAME[w] + "　" + t, font=font, fill="white", stroke_width=3, stroke_fill="black")
out.save(sys.argv[1])
