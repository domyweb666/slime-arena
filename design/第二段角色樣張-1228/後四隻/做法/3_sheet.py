"""標字、拼版。python 3_sheet.py"""
import json, os
from PIL import Image, ImageDraw, ImageFont
H = os.path.dirname(os.path.abspath(__file__)) + "/"; S, OUT = H + "素材/", H + "../"
F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n); BG = (31, 27, 25); GOLD = (255, 213, 92); PALE = (215, 205, 195)
NAME = dict(hero="主角", wall="鐵牆", spin="陀螺", net="網手", recruit="新兵", shield="盾兵", lancer="矛兵", bomber="炸彈兵", big="大塊頭", monkey="瘦猴", bull="瘋牛", hunter="獵人", champion="冠軍", crack="裂地", triple="三連跳"); NEW = ("hunter", "champion", "crack", "triple")
def word(d, x, y, t, n, c): d.text((x, y), t, font=F(n), fill=c, anchor="mm", stroke_width=max(n // 9, 2), stroke_fill=(20, 14, 12))
def near():
    im = Image.open(S + "near.png").convert("RGB"); at = json.load(open(S + "near.json")); w, h = im.size; o = Image.new("RGB", (w, h + 190), BG); o.paste(im); d = ImageDraw.Draw(o)
    SAY = dict(hero=("主角", "對照大小用"), hunter=("獵人（頭目）", "狼頭皮、背一排矛，丟魚叉拉人"), champion=("冠軍（頭目）", "金甲桂冠，跳三下再放震波"), crack=("裂地（帶隊）", "抱著石劍，砸出一條裂縫"), triple=("三連跳（帶隊）", "三根羽毛、彈簧靴，連跳三下"))
    for who, (a, b) in SAY.items(): x = at[who][0][0]; d.text((x, h + 62), a, font=F(56), fill=GOLD if who in NEW else (255, 255, 255), anchor="mm"); d.text((x, h + 136), b, font=F(32), fill=PALE, anchor="mm")
    o.save(OUT + "1_四隻正面.png")
def game():
    im = Image.open(S + "game.png").convert("RGB"); mask = Image.open(S + "game_mask.png").convert("RGBA").getchannel("A"); at = json.load(open(S + "game.json")); w, h = im.size; top = 60; o = Image.new("RGB", (w, 64 + h + 64 + h - top), BG); d = ImageDraw.Draw(o)
    def names(y0):
        for who, ((x, y), _) in at.items(): word(d, x, min(y0 + y + (40 if who != "wall" else 84), y0 + h - 18), NAME[who], 28, GOLD if who in NEW else (255, 255, 255))
    d.text((24, 32), "遊戲鏡頭：俯角 42 度、羅馬場實際大小（黃字是這次的四隻）", font=F(32), fill=(255, 255, 255), anchor="lm"); o.paste(im, (0, 64)); names(64)
    y0 = 64 + h; d.text((24, y0 + 32), "只看剪影：分不分得出來", font=F(32), fill=(255, 255, 255), anchor="lm"); y0 += 64
    black = Image.new("RGB", (w, h), (214, 178, 122)); black.paste((38, 30, 30), (0, 0), mask); o.paste(black.crop((0, top, w, h)), (0, y0)); names(y0 - top); o.save(OUT + "2_遊戲鏡頭.png")
def moves():
    rows = [Image.open(S + "move_%s.png" % k).convert("RGB") for k in NEW]; w, h = rows[0].size; left = 190; o = Image.new("RGB", (left + w, 70 + (h + 8) * 4), BG); d = ImageDraw.Draw(o); SP = dict(hunter="準備丟矛", champion="放震波", crack="劍卡住", triple="跳完在喘")
    for i, t in enumerate(("站著", "跑（一）", "跑（二）", "起跳", "空中", "砸地", "專屬招式", "倒下")): d.text((left + w * (.5 + (i - 3.4 + (.35 if i == 7 else 0)) * 3.3 / 27.85), 36), t, font=F(36), fill=GOLD, anchor="mm")
    for i, (k, im) in enumerate(zip(NEW, rows)): y = 70 + i * (h + 8); o.paste(im, (left, y)); d.text((left / 2, y + h / 2), NAME[k], font=F(44), fill=(255, 255, 255), anchor="mm"); word(d, left + w * (.5 + 2.6 * 3.3 / 27.85), y + h - 28, SP[k], 28, (255, 255, 255))
    o.save(OUT + "3_動作.png")
for f in (near, game, moves):
    try: f(); print(f.__name__, "ok")
    except FileNotFoundError as e: print(f.__name__, "還沒出圖", e)
