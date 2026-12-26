"""羅馬第二版的貼圖集格子：在共用格子表上，把羅馬用不到的木頭、乾草、別場旗子換成新格子"""
from a2_tilemap import TILE
for old in ["stone%d" % i for i in range(4)] + ["plank%d" % i for i in range(8)] + ["flag0", "flag1", "flag2", "seatwood", "thatch", "mason", "hay"]:
    TILE.pop(old, None)
TILE.update({"rub%d" % i: (i * 256, 0, 256, 256) for i in range(4)})
TILE.update(bigarch=(0, 512, 512, 512), hatch=(1024, 512, 512, 512), blade=(512, 1152, 512, 64), cornice=(512, 1792, 512, 64), inscr=(512, 1856, 512, 64))
