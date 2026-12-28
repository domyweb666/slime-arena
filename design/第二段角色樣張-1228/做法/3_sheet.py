"""標字、拼版。python 3_sheet.py"""
import json, os
from PIL import Image, ImageDraw, ImageFont
H = os.path.dirname(os.path.abspath(__file__)) + "/"; S, OUT = H + "素材/", H + "../"
F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n); BG = (31, 27, 25); GOLD = (255, 213, 92)
NAME = dict(hero="主角", wall="鐵牆", spin="陀螺", net="網手", recruit="新兵", shield="盾兵", lancer="矛兵", bomber="炸彈兵", big="大塊頭", monkey="瘦猴", bull="瘋牛"); NEW = ("wall", "spin", "net")
def word(d, x, y, t, n, c): d.text((x, y), t, font=F(n), fill=c, anchor="mm", stroke_width=max(n // 9, 2), stroke_fill=(20, 14, 12))
im = Image.open(S + "near.png").convert("RGB"); at = json.load(open(S + "near.json")); w, h = im.size; o = Image.new("RGB", (w, h + 190), BG); o.paste(im); d = ImageDraw.Draw(o)
SAY = dict(hero=("主角", "現在遊戲裡的樣子，對照大小用"), wall=("鐵牆（頭目）", "一座會走路的城牆，舉盾擋你"), spin=("陀螺（帶隊）", "裙擺、辮子、圓刃，整個人在轉"), net=("網手（小兵）", "被魚吞住頭的漁夫，會撒網"))
for k, (who, (a, b)) in enumerate(SAY.items()): x = w * (k * 2 + 1) / 8; d.text((x, h + 62), a, font=F(58), fill=GOLD if who in NEW else (255, 255, 255), anchor="mm"); d.text((x, h + 136), b, font=F(34), fill=(215, 205, 195), anchor="mm")
o.save(OUT + "1_三隻正面.png")
im = Image.open(S + "game.png").convert("RGB"); mask = Image.open(S + "game_mask.png").convert("RGBA").getchannel("A"); at = json.load(open(S + "game.json")); w, h = im.size; o = Image.new("RGB", (w, 64 + h + 64 + h - 260), BG); d = ImageDraw.Draw(o)
d.text((24, 32), "遊戲鏡頭：俯角 42 度、羅馬場實際大小（黃字是這次的三隻）", font=F(32), fill=(255, 255, 255), anchor="lm"); o.paste(im, (0, 64))
for who, ((x, y), _) in at.items(): word(d, x, 64 + y + (92 if who == "wall" else 46), NAME[who], 30, GOLD if who in NEW else (255, 255, 255))
y0 = 64 + h; d.text((24, y0 + 32), "只看剪影：分不分得出來", font=F(32), fill=(255, 255, 255), anchor="lm"); y0 += 64
black = Image.new("RGB", (w, h), (214, 178, 122)); black.paste((38, 30, 30), (0, 0), mask); black = black.crop((0, 140, w, h - 120)); o.paste(black, (0, y0))
for who, ((x, y), _) in at.items(): word(d, x, y0 - 140 + y + (92 if who == "wall" else 46), NAME[who], 30, GOLD if who in NEW else (255, 255, 255))
o.save(OUT + "2_遊戲鏡頭.png"); print("ok")
