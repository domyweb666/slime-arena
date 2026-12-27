# 把 GearShot.tscn 拍的圖拼成四張交件圖。在專案根目錄跑。
import json
from PIL import Image, ImageDraw, ImageFont
S, D = ".autotest/gear/shot/", "design/裝備系統樣張-1228/"
N = json.load(open(S+"notes.json", encoding="utf8"))
F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n)
INK = (28, 22, 40)
def tag(img, cx, y, text, size):
    d = ImageDraw.Draw(img); w = d.textlength(text, font=F(size))
    d.rounded_rectangle((cx-w/2-size*.5, y, cx+w/2+size*.5, y+size*1.55), size*.35, fill=INK)
    d.text((cx-w/2, y+size*.08), text, font=F(size), fill="white")
def shot(n, w): im = Image.open(S+n+".png").convert("RGB"); return im.resize((w, round(im.height*w/im.width)), Image.LANCZOS)
def panel(n, w, size, say=lambda who: who):
    im = shot(n, w); k = w/N[n]["size"][0]
    for who, (x, y) in N[n]["spots"].items(): tag(im, x*k, (y+46)*k, say(who), size)
    return im
def grid(ims, cols, gap=6):
    w, h = ims[0].size; rows = -(-len(ims)//cols); s = Image.new("RGB", (cols*w+(cols-1)*gap, rows*h+(rows-1)*gap), INK)
    for i, im in enumerate(ims): s.paste(im, (i % cols*(w+gap), i//cols*(h+gap)))
    return s
grid([panel(n, 1280, 30) for n in ("near_00", "near_10", "near_01", "near_11")], 2).save(D+"1_五套裝備_近看.png")

g = Image.open(S+"game_720.png").convert("RGB"); assert g.size == (1280, 720)
box = (90, 170, 1190, 500); k = 1280/(box[2]-box[0]); z = g.crop(box).resize((1280, round((box[3]-box[1])*k)), Image.LANCZOS)
for who, (x, y) in N["game"]["spots"].items(): tag(z, (x-box[0])*k, min((y-box[1]+20)*k, z.height-34), who, 20)
s = Image.new("RGB", (1280, 720+8+z.height), INK); s.paste(g, (0, 0)); s.paste(z, (0, 728)); s.save(D+"2_遊戲鏡頭.png")

cells = []
for clip, say in (("run", "跑步"), ("leap_air", "跳起"), ("leap_slam", "落地斬")):
    for who in ("主角", "新兵", "盾兵", "矛兵", "炸彈兵"):
        im = shot("move_%s_%s" % (who, clip), 1280).crop((370, 0, 910, 650)); tag(im, 270, 596, who+"　"+say, 26); cells.append(im)
grid(cells, 5).save(D+"3_動作.png")

MIX = {"百夫長": "羅馬盔＋披風＋短劍＋方盾", "城門衛兵": "桶盔＋金肩甲＋長矛", "爆破手": "錐盔＋領巾＋火藥桶＋大劍"}
a, b = (panel(n, 1600, 32) for n in ("mix", "mix_back"))
for im, n in ((a, "mix"), (b, "mix_back")):
    for who, (x, y) in N[n]["spots"].items(): tag(im, x*1.25, 14, MIX[who], 24) if n == "mix" else None
grid([a, b], 1).save(D+"4_混搭.png")
