from PIL import Image, ImageDraw, ImageFont
O="out/"; f=lambda s:ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc",s)
I=lambda n:Image.open(O+n+".png").convert("RGB")
import json
NX=[640+e["x"]*68.6 for e in json.load(open("five.json"))]
W=1280; pad=24
rows=[("現在：同一個人換顏色，縮成黑影幾乎一樣",I("old_black").crop((0,225,1280,470)),None),
("改後：同一個距離的黑影",I("five_black").crop((0,225,1280,470)),"names"),
("近看",I("five_close").crop((0,150,1280,530)),None),
("遊戲裡的樣子（一樣的鏡頭和像素濾鏡）",I("five_game").crop((0,190,1280,490)),None),
("混戰：綠色是你，其他人在跑、在出招",I("fight_game").crop((0,130,1280,690)),None)]
H=sum(r[1].height+58 for r in rows)+pad
s=Image.new("RGB",(W+2*pad,H),"#2a180e"); d=ImageDraw.Draw(s); y=8
for t,im,n in rows:
    d.text((pad,y+8),t,font=f(26),fill="#fbeccb"); y+=50; s.paste(im,(pad,y))
    if n:
        for name,x in zip(["大塊頭","瘦猴","盾兵","矛兵","炸彈兵"],NX): d.text((pad+x,y+im.height-8),name,font=f(20),fill="#5a3a22",anchor="ms")
    y+=im.height+8
s.save(O+"sheet.png"); print(s.size)
