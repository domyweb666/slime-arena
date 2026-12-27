# 四張風格圖：切開、去背、縮成遊戲裡的大小貼進競技場、拼成一張給多米選。在專案根目錄跑。
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np
from scipy import ndimage
D = "design/角色風格-1227/"
F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n)
NAMES = ["A 誇張英雄", "B 大頭卡通", "C 木雕公仔", "D 漫畫墨線"]
def tag(img, cx, y, text, size):
    d = ImageDraw.Draw(img); w = d.textlength(text, font=F(size))
    d.rounded_rectangle((cx-w/2-size*.5, y, cx+w/2+size*.5, y+size*1.55), size*.35, fill=(28, 22, 40))
    d.text((cx-w/2, y+size*.08), text, font=F(size), fill="white")
four = Image.open(".autotest/tripo/four.png").convert("RGB"); print(four.size)
W, H = four.width//2, four.height//2
arts, cuts = [], []
for i, n in enumerate(NAMES):
    im = four.crop(((i%2)*W, (i//2)*H, (i%2+1)*W, (i//2+1)*H)).resize((1056, 1402), Image.LANCZOS)
    im.save(D+n.replace(" ", "_")+".png"); arts.append(im)
    a = np.asarray(im).astype(int)
    # 背景：接到邊緣、灰而且亮的地方。
    grey = (a.max(2)-a.min(2) < 16) & (a.min(2) > 150)
    lab, _ = ndimage.label(grey)
    edge = set(np.unique(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]])) - {0}
    solid = ndimage.binary_erosion(~np.isin(lab, list(edge)), iterations=1)
    lab, k = ndimage.label(solid)
    solid = lab == 1+np.argmax(ndimage.sum(solid, lab, range(1, k+1)))
    c = im.convert("RGBA"); c.putalpha(Image.fromarray((solid*255).astype("uint8")))
    # 羽冠頂到腳底的高度（只看左邊六成，避開劍尖）。
    ys = np.where(solid[:, :620].any(1))[0]
    cuts.append((c, ys[0], np.where(solid.any(1))[0][-1], np.where(solid[int(H*0):].any(0))[0]))
g = Image.open(".autotest/tripo/game.png").convert("RGBA")
for i, (c, top, foot, xs) in enumerate(cuts):
    k = 118/(foot-top); s = c.resize((round(c.width*k), round(c.height*k)), Image.LANCZOS)
    x, y = (290, 450, 690, 850)[i], 520
    sh = Image.new("RGBA", g.size); ImageDraw.Draw(sh).ellipse((x-24, y-13, x+66, y+13), fill=(40, 25, 30, 95))
    g.alpha_composite(sh.filter(ImageFilter.GaussianBlur(4)))
    g.alpha_composite(s, (x-s.width//2, y-round(foot*k)))
g = g.convert("RGB"); g.save(".autotest/tripo/style_game.png")
z = g.crop((200, 110, 960, 560)).resize((2112, 1250), Image.LANCZOS)
s = Image.new("RGB", (2112, 700+1250), (28, 22, 40))
for i, im in enumerate(arts):
    s.paste(im.resize((528, 701), Image.LANCZOS), (528*i, 0)); tag(s, 528*i+264, 636, NAMES[i], 34)
s.paste(z, (0, 700))
for i, x in enumerate((290, 450, 690, 850)): tag(s, (x-200)*2112/760, 700+1175, NAMES[i], 34)
tag(s, (545-200)*2112/760, 700+625, "現在的", 30)
s.save(D+"對照.png")
