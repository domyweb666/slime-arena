"""八個菁英共用：路徑、體型、材質編號。座標與骨頭沿用 ../gladiator/common.py。

需要的中間檔：先跑 ../gladiator 的 1～4 步（GLAD_WORK 裡要有 model.blend、anim.blend）。
"""
import os
import sys
HERE_E = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE_E, "..", "gladiator"))
from common import *

ELITE_OUT = os.environ.get("ELITE_OUT", os.path.join(REPO, "assets", "gladiator", "elite"))
ELITE_SHOTS = os.path.join(SHOTS, "菁英")
EW = WORK + "/elite"
os.makedirs(EW, exist_ok=True)
os.makedirs(ELITE_OUT + "/icons", exist_ok=True)
os.makedirs(ELITE_SHOTS, exist_ok=True)

IDS = ("bull", "net", "spin", "wall", "triple", "crack", "spear", "champion")

# 體型：k＝整隻等比放大（骨架、網格、位移一起乘進去，場景不用再縮放）；
# 其他是各部位的粗細倍率，骨頭長度不變，所以原本的動作直接能用。
# skin：身體貼圖用哪一版；drop：身體上拿掉哪些材質的面
ELITES = dict(
    bull=dict(k=1.22, torso=(1.20, 1.20), arm=1.40, fore=1.34, hand=1.24, leg=1.16, shin=1.24, foot=1.22, head=0.90, skin="tan", drop=("scarf", "strap"), hold="great"),
    net=dict(k=1.12, torso=(0.94, 0.96), arm=1.06, fore=1.14, hand=1.16, leg=0.98, shin=1.06, foot=1.14, head=0.93, skin="tan", drop=("scarf", "strap"), hold="pole"),
    spin=dict(k=1.12, torso=(1.02, 1.02), arm=1.16, fore=1.22, hand=1.18, leg=1.02, shin=1.10, foot=1.16, head=0.93, skin="dark", drop=("strap", "cloth"), hold="staff"),
    wall=dict(k=1.18, torso=(1.12, 1.12), arm=1.24, fore=1.26, hand=1.18, leg=1.14, shin=1.26, foot=1.20, head=0.92, skin="dark", drop=("scarf", "strap", "hair"), hold="shield"),
    triple=dict(k=1.10, torso=(0.98, 0.98), arm=1.10, fore=1.16, hand=1.16, leg=1.04, shin=1.02, foot=1.14, head=0.92, skin="tan", drop=("strap",), hold="dual"),
    crack=dict(k=1.22, torso=(1.14, 1.16), arm=1.36, fore=1.32, hand=1.24, leg=1.12, shin=1.20, foot=1.20, head=0.90, skin="dark", drop=("scarf", "strap", "hair"), hold="great"),
    spear=dict(k=1.12, torso=(1.00, 1.00), arm=1.14, fore=1.18, hand=1.18, leg=1.02, shin=1.12, foot=1.16, head=0.93, skin="dark", drop=("scarf", "strap"), hold="pole"),
    champion=dict(k=1.32, torso=(1.10, 1.10), arm=1.26, fore=1.26, hand=1.20, leg=1.12, shin=1.16, foot=1.18, head=0.92, skin="dark", drop=("scarf", "strap", "hair"), hold="great"),
)

E_MATS = ["iron", "blackP", "goldP", "goldR", "teamP", "bronzeE", "wood", "leatherE", "fur", "pelt", "horn", "stone", "ropeE",
          "netE", "bladeE", "teamC", "featherE", "eagle", "glowE", "chainE", "laurel", "wrapE", "shieldF", "rune", "bodyS", "faceE", "bladeC"]
for _i, _n in enumerate(E_MATS):
    MATS[_n] = 60 + _i

# 武器握柄的範圍（掛點座標的 y，沒乘倍率）：左手只能在這裡面，5_check.py 也用它量手有沒有貼住
SHAFT = dict(bull=(-.42, .62), net=(-.62, .94), spin=(-.42, .42), wall=(-.11, .07), triple=(-.12, .08), crack=(-.38, .78), spear=(-.72, .96), champion=(-.34, .10))
