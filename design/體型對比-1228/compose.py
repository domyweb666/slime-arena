# 把 Compare.tscn 拍的圖拼成交件圖。在專案根目錄跑。
from PIL import Image, ImageDraw, ImageFont
S, D = ".autotest/tricmp/", "design/體型對比-1228/"; INK = (28, 22, 40); F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n)
WHO = (("big", "大塊頭"), ("monkey", "瘦猴"), ("bull", "瘋牛"))
def tag(im, cx, y, t, n):
    d = ImageDraw.Draw(im); w = d.textlength(t, font=F(n)); d.rounded_rectangle((cx-w/2-n*.5, y, cx+w/2+n*.5, y+n*1.55), n*.35, fill=INK); d.text((cx-w/2, y+n*.08), t, font=F(n), fill="white")
def cut(n, w, h):
    im = Image.open(S+n+".png").convert("RGB"); k = im.height*w/h; return im.crop((int(im.width/2-k/2), 0, int(im.width/2+k/2), im.height)).resize((w, h), Image.LANCZOS)
W, H = 560, 520; g = 6
s = Image.new("RGB", (4*W+3*g+20, 3*H+2*g+70), INK); d = ImageDraw.Draw(s)
for c, t in enumerate(("Tripo 正面", "我捏的 正面", "Tripo 背面", "我捏的 背面")):
    x = c*(W+g)+(20 if c > 1 else 0); d.text((x+W/2-d.textlength(t, font=F(34))/2, 10), t, font=F(34), fill="white")
for r, (f, n) in enumerate(WHO):
    for c, k in enumerate(("t_0", "m_0", "t_1", "m_1")):
        im = cut("%s_%s" % (f, k), W, H); tag(im, W/2, H-50, n, 26); s.paste(im, (c*(W+g)+(20 if c > 1 else 0), 70+r*(H+g)))
s.save(D+"1_身體對照.png")
W, H = 700, 620; s = Image.new("RGB", (3*W+2*g, 2*(H+g))); s.paste(INK, (0, 0, *s.size))
for r, (k, t) in enumerate((("t", "Tripo"), ("m", "我捏的"))):
    for c, (f, n) in enumerate(WHO):
        im = cut("%s_%s_face" % (f, k), W, H); tag(im, W/2, H-60, n+"　"+t, 30); s.paste(im, (c*(W+g), r*(H+g)))
s.save(D+"2_臉部對照.png")
