"""把 look.gd 拍的格子拼成一張：python sheet.py 圖的資料夾 出圖的資料夾。"""
import glob, os, re, sys
from PIL import Image, ImageDraw, ImageFont
SRC, OUT = sys.argv[1], sys.argv[2]; SIDE = 230; NAME = {"big": "大塊頭", "monkey": "瘦猴", "bull": "瘋牛"}; FONT = ImageFont.truetype("C:/Windows/Fonts/msjh.ttc", 15)
def tile(cells, wide):
    im = Image.new("RGB", (wide * SIDE, (len(cells) + wide - 1) // wide * (SIDE + 20)), (28, 24, 40)); d = ImageDraw.Draw(im)
    for i, (path, text) in enumerate(cells): x, y = i % wide * SIDE, i // wide * (SIDE + 20); im.paste(Image.open(path).resize((SIDE - 2, SIDE)), (x, y)); d.text((x + 4, y + SIDE), text, (255, 255, 255), FONT)
    return im
for who, name in NAME.items():
    rows = sorted(glob.glob("%s/sheet_%s_*.jpg" % (SRC, who)))
    if rows: tile([(p, re.match(r"sheet_%s_(.*)_(\d)\.jpg" % who, os.path.basename(p)).expand(r"\1 \2/6")) for p in rows], 14).save("%s/三隻_%s_所有動作.png" % (OUT, name))
    a = sorted(glob.glob("%s/cmp_%s_*_0.jpg" % (SRC, who))); 
    if a: tile([(p, "樣張 " + os.path.basename(p)[5 + len(who):-6]) for p in a] + [(p[:-5] + "1.jpg", "烘好的") for p in a], len(a)).save("%s/三隻_%s_跟樣張比.png" % (OUT, name))
