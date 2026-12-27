# 檢查用：把 check_版本_*.png 拼成一張。python sheet.py 出圖 版本 [格高] [左右裁幾成]
import sys, glob, os
from PIL import Image, ImageDraw
S = ".autotest/final/shot/"; h = int(sys.argv[3]) if len(sys.argv) > 3 else 400; cut = float(sys.argv[4]) if len(sys.argv) > 4 else .56; ims = []
order = ["idle", "run", "leap_start", "leap_air", "leap_slam", "attack", "hit", "death", "victory", "bull"]
fs = sorted(glob.glob(S+"check_%s_*.png" % sys.argv[2]), key=lambda f: ([i for i, o in enumerate(order) if os.path.basename(f)[7+len(sys.argv[2]):].startswith(o)][0], f))
for f in fs:
    im = Image.open(f).convert("RGB"); w = int(im.width*cut); im = im.crop(((im.width-w)//2, 0, (im.width+w)//2, im.height)); im = im.resize((im.width*h//im.height, h), Image.LANCZOS); ImageDraw.Draw(im).text((6, 4), os.path.basename(f)[7+len(sys.argv[2]):-4], fill="red"); ims.append(im)
n = 5; w = ims[0].width; s = Image.new("RGB", (n*w, -(-len(ims)//n)*h))
for i, im in enumerate(ims): s.paste(im, (i % n*w, i//n*h))
s.save(sys.argv[1])
