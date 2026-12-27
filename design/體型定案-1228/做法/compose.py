# 把 FinalShot.tscn 拍的圖拼成三張交件圖。在專案根目錄跑。
import json, os
from PIL import Image, ImageDraw, ImageFont
S, D = ".autotest/final/shot/", "design/體型定案-1228/"; NEW = ("大塊頭", "瘦猴", "瘋牛"); INK = (28, 22, 40); F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n)
WORD = {"run": "跑步", "leap_start": "起跳", "leap_air": "空中", "leap_slam": "落地斬", "hit": "受擊", "death": "倒下", "victory": "勝利", "bull_ready": "衝撞準備", "bull_charge": "衝撞", "bull_crash": "撞到"}
def tag(img, cx, y, text, size):
    d = ImageDraw.Draw(img); w = d.textlength(text, font=F(size)); d.rounded_rectangle((cx-w/2-size*.5, y, cx+w/2+size*.5, y+size*1.55), size*.35, fill=INK); d.text((cx-w/2, y+size*.08), text, font=F(size), fill="white")
def notes(k):
    for f in sorted(os.listdir(S), key=lambda f: -os.path.getmtime(S+f)):
        if f.startswith("notes_"):
            n = json.load(open(S+f, encoding="utf8"))
            if k in n: return n[k]
def fit(name, w, h, up=.5, keep=1.0):
    im = Image.open(S+name+".png").convert("RGB"); k = im.height*keep; q = k*w/h; return im.crop((int(im.width/2-q/2), int((im.height-k)*up), int(im.width/2+q/2), int((im.height-k)*up+k))).resize((w, h), Image.LANCZOS)
ims = []
for p in (0, 1):
    im = Image.open(S+"near_%d.png" % p).convert("RGB"); w, h = im.size
    for who, (x, y) in notes("near_%d" % p).items(): tag(im, x*w, y*h+h*.055, who, 34)
    ims.append(im.crop((0, int(h*.02), w, int(h*.90))))
who4 = ("主角",)+NEW; fw = (ims[0].width-18)//4; fh = 600; s = Image.new("RGB", (ims[0].width, ims[0].height*2+fh+12), INK); s.paste(ims[0], (0, 0)); s.paste(ims[1], (0, ims[0].height+6))
for i, who in enumerate(who4): im = fit("face_"+who, fw, fh, .5, .98); tag(im, fw/2, fh-62, who, 32); s.paste(im, (i*(fw+6), ims[0].height*2+12))
s.save(D+"1_近看.png")
g = Image.open(S+"game_1280.png").convert("RGB"); b = Image.open(S+"game_1920.png").convert("RGB"); N = notes("game"); W, H = b.size; xs = [v[0]*W for v in N.values()]; ys = [v[1]*H for v in N.values()]
box = (max(0, min(xs)-190), max(0, min(ys)-330), min(W, max(xs)+190), min(H, max(ys)+80)); z = b.crop(tuple(map(round, box))); q = 1280/z.width; z = z.resize((1280, round(z.height*q)), Image.LANCZOS)
for who, (x, y) in N.items(): tag(z, (x*W-box[0])*q, min((y*H-box[1]+20)*q, z.height-34), who, 20)
s = Image.new("RGB", (1280, 728+z.height), INK); s.paste(g, (0, 0)); s.paste(z, (0, 728)); s.save(D+"2_遊戲鏡頭.png")
P = json.load(open(D+"做法/動作挑格.json", encoding="utf8")); w, h = 400, 400; rows = [(m, who, P[who][:7]) for who in NEW for m in ("原本", "很誇張")]+[("原本", "瘋牛", P["瘋牛"][7:14])]; s = Image.new("RGB", (7*w+36, len(rows)*(h+6)-6), INK)
for r, (m, who, cells) in enumerate(rows):
    for c, one in enumerate(cells): im = fit("move_%s_%s_%s_%d" % (m, who, one[0], one[2]), w, h); tag(im, w/2, h-38, "%s　%s%s" % (who, WORD[one[0]], "" if r == 6 else "（%s）" % m), 18); s.paste(im, (c*(w+6), r*(h+6)))
s.save(D+"3_動作.png")
