# 總覽圖：四個候選並排，各附 180／60／40 圓角小圖，放在淺色與深色桌布上
import os,sys
from PIL import Image,ImageDraw,ImageFont,ImageFilter
D=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); F='C:/Windows/Fonts/msjhbd.ttc'
def ft(s): return ImageFont.truetype(F,s)
def rd(im,s):
    im=im.resize((s,s),Image.LANCZOS).convert('RGBA'); m=Image.new('L',(s*8,s*8),0); ImageDraw.Draw(m).rounded_rectangle([0,0,s*8-1,s*8-1],radius=int(s*8*.2237),fill=255); im.putalpha(m.resize((s,s),Image.LANCZOS)); return im
def grad(w,h,a,b):
    g=Image.new('RGB',(1,h)); [g.putpixel((0,y),tuple(int(a[i]+(b[i]-a[i])*y/h) for i in range(3))) for y in range(h)]; return g.resize((w,h))
N={'A':'頭盔與大劍','B':'跳斬','C':'劍插沙地','D':'走進競技場'}; W=520; G=30
o=Image.new('RGB',(G+4*(W+G),1290),'#24252c'); d=ImageDraw.Draw(o)
for i,(k,t) in enumerate(N.items()):
    x=G+i*(W+G); im=Image.open(f'{D}/候選{k}.png').convert('RGB')
    d.text((x,18),f'{k}　{t}',font=ft(40),fill='white')
    a=rd(im,W); o.paste(a,(x,86),a)
    for j,(c0,c1,fc) in enumerate((((232,240,248),(196,214,232),'#333'),((26,30,46),(8,9,16),'#ddd'))):
        y=640+j*320; o.paste(grad(W,290,c0,c1),(x,y))
        for s,px,py in ((180,30,40),(60,270,100),(40,400,110)):
            b=rd(im,s); o.paste(b,(x+px,y+py),b); d.text((x+px+s/2,y+236),str(s),font=ft(22),fill=fc,anchor='ma')
o.save(f'{D}/總覽.png'); print(o.size)
