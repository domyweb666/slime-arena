# 把 HeadShot.tscn 拍的圖拼成三張交件圖（跟一張自己檢查用的）。在專案根目錄跑。
import json, os, sys
from PIL import Image, ImageDraw, ImageFont
S, D = ".autotest/heads/shot/", "design/頭部樣張-1228/"; ROW = ("主角", "新兵", "盾兵", "矛兵", "炸彈兵")
F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n); INK = (28, 22, 40)
def tag(img, cx, y, text, size):
    d = ImageDraw.Draw(img); w = d.textlength(text, font=F(size)); d.rounded_rectangle((cx-w/2-size*.5, y, cx+w/2+size*.5, y+size*1.55), size*.35, fill=INK); d.text((cx-w/2, y+size*.08), text, font=F(size), fill="white")
def tile(n, high, w, h, wide=1.36):
    """high：那張圖從上到下幾公尺；切出中間 wide 公尺寬。"""
    im = Image.open(S+n+".png").convert("RGB"); k = im.height/high*wide/2; k2 = k*h/w; c = im.width/2, im.height/2; return im.crop(tuple(round(v) for v in (c[0]-k, c[1]-k2, c[0]+k, c[1]+k2))).resize((w, h), Image.LANCZOS)
def sheet(rows, high, w, h, out, names=True, wide=1.36):
    g, foot = 6, 76 if names else 0; s = Image.new("RGB", (5*w+4*g, len(rows)*h+(len(rows)-1)*g+foot), INK)
    for r, form in enumerate(rows):
        for i, who in enumerate(ROW): s.paste(tile(form % who, high, w, h, wide), (i*(w+g), r*(h+g)))
    d = ImageDraw.Draw(s)
    if names:
        for i, who in enumerate(ROW): d.text((i*(w+g)+w/2, s.height-foot/2), who, font=F(46), fill="white", anchor="mm")
    s.save(out)
sheet(("near_%s_f", "near_%s_q"), 1.5, 520, 560, D+"1_五顆頭_沒戴盔.png")
sheet(("helm_%s_f", "helm_%s_q"), 2.25, 600, 830, D+"2_五顆頭_戴盔.png", wide=1.62)
if os.path.exists(S+"check_主角_s.png"):
    sheet(("check_%s_s", "check_%s_b"), 1.5, 400, 430, ".autotest/heads/check1.png"); sheet(("check_%s_hs", "check_%s_hb"), 2.25, 460, 640, ".autotest/heads/check2.png", wide=1.62)
if os.path.exists(S+"game_1280.png"):
    N = json.load(open(S+"notes.json", encoding="utf8")); g = Image.open(S+"game_1280.png").convert("RGB"); b = Image.open(S+"game_1920.png").convert("RGB"); k = 1280/1920
    xs = [v[0]*1920 for v in N.values()]; y = sum(v[1] for v in N.values())/5*1920; box = (max(0, min(xs)-190), y-340, min(1920, max(xs)+190), y+90); z = b.crop(tuple(map(round, box))); q = 1280/z.width; z = z.resize((1280, round(z.height*q)), Image.LANCZOS)
    for who, (x, yy) in N.items(): tag(z, (x*1920-box[0])*q, min((yy*1920-box[1]+24)*q, z.height-38), who, 22)
    s = Image.new("RGB", (1280, 728+z.height), INK); s.paste(g, (0, 0)); s.paste(z, (0, 728)); s.save(D+"3_遊戲鏡頭.png")
