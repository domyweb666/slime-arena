"""把一個角色的十一段動作加大幅度：輸入 glb，輸出動作誇張過的 glb。骨頭名字一樣的角色都能用。
python exaggerate.py 輸入.glb 輸出.glb [--hold=one] [--floor] [--grip='{"idle":[0,0,.1]}']
--hold=one：單手拿武器，左手不去握。--floor：整把武器都不准插進地裡（沒寫就只看武器尖，主角用）。--grip：這段動作的握把再移幾公尺，武器卡到身體時用。
要調多誇張只改 STRENGTH；要改「誇張成什麼樣子」才改 PLAN。每段長度、劍打到的那一刻都不變。"""
import json, os, sys
import numpy as np
from scipy.interpolate import PchipInterpolator
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from clash import Clash
from rig import Rig, unit, turn, logv, expv, between, mix

# ---------- 強度表：0 = 原本的動作，1 = 下面 PLAN 寫的全部做滿（多米 2026-12-28 選「很誇張」） ----------
# 寫成 {第幾格: 強度} 就會慢慢變：砸地從 1 開始才接得上空中那段，揮下來之後收到 0.55，身體才不會折到擋住自己。
STRENGTH = dict(idle=1, run=1, leap_start=1, leap_air=1, leap_slam={0: 1, 3: .55}, attack_1=1, attack_2=1, attack_3=1, hit=1, death=1, victory=1)
LOOP = ("idle", "run", "leap_air", "victory")

# ---------- 每段誇張成什麼樣子 ----------
# 時間用格（每秒 30 格）。角度是度、距離是公尺，照角色自己的方向：+x 左手邊、+y 上、+z 前面。
# 角度三個數＝（往前彎, 往左轉, 往右歪）。
#   hip 髖部移動　pelvis 骨盆　spine 上半身（腰和胸分著彎）　head 頭　grip 劍柄移動　blade 劍的方向　lhand 左手（沒握劍時）
#   footL／footR 腳（x, y, z, 腳尖往下幾度）　cape 披風往後飄幾度
#   gain 原本就有的動作放大幾倍（身體, 劍）　look 身體彎、轉的時候頭留在原方向幾成　hold 這幾格劍要跟原本一模一樣　lag 頭慢半拍的份量　stride 步幅放大　lift 抬腳放大
AIR = dict(hip=(0, .02, .05), pelvis=(-6, -10, 4), spine=(-16, -16, 10), head=(6, 10, -8), grip=(-.31, -.05, .05), blade=(-28, 0, 30), footL=(.10, .24, .30, -26), footR=(-.16, .12, -.34, 40), cape=(20,), elbow=(.4,))
PLAN = {
    "idle": dict(gain=(1.6, 1.4), look=.5, lag=.8,
        hip={0: (0, 0, 0), 15: (.070, -.018, 0), 30: (0, -.032, .01), 45: (-.070, -.018, 0), 60: (0, 0, 0)},
        pelvis={0: (0, 0, 0), 15: (0, 5, 5), 30: (2, 0, 0), 45: (0, -5, -5), 60: (0, 0, 0)},
        spine={0: (0, 0, 0), 13: (-6, 4, -9), 30: (7, 0, 0), 47: (-6, -4, 9), 60: (0, 0, 0)},
        head={0: (0, 0, 0), 20: (-2, 5, -7), 36: (5, 0, 0), 53: (-2, -5, 7), 60: (0, 0, 0)},
        grip={0: (0, 0, 0), 18: (.01, .035, 0), 36: (0, -.035, .01), 52: (0, .03, 0), 60: (0, 0, 0)}, blade={0: (0, 0, 0), 20: (-6, 3, 0), 38: (3, -2, 0), 52: (-4, -3, 0), 60: (0, 0, 0)}, cape={0: (0,), 20: (4,), 42: (-3,), 60: (0,)}),
    "run": dict(gain=(1.3, 1.3), look=.8, lag=.8, stride=1.75, lift=1.5,
        hip={0: (.03, .02, .02), 3: (.04, .03, .02), 5: (.02, -.09, .04), 6: (0, -.12, .04), 8: (0, -.07, .03), 10: (-.03, .02, .02), 13: (-.04, .03, .02), 15: (-.02, -.09, .04), 16: (0, -.12, .04), 18: (0, -.07, .03), 20: (.03, .02, .02)},
        pelvis={0: (8, 4, 3), 5: (11, 18, -6), 10: (8, -4, -3), 15: (11, -18, 6), 20: (8, 4, 3)},
        spine={0: (13, 6, 0), 5: (17, -30, 10), 8: (22, -20, 6), 10: (13, -6, 0), 15: (17, 30, -10), 18: (22, 20, -6), 20: (13, 6, 0)},
        head={0: (-4, 0, 6), 3: (-8, 0, 0), 8: (10, 0, -10), 10: (-4, 0, -6), 13: (-8, 0, 0), 18: (10, 0, 10), 20: (-4, 0, 6)},
        grip={0: (0, .03, .02), 4: (-.02, .10, .22), 5: (-.02, .08, .22), 8: (0, -.04, .08), 10: (0, .03, -.02), 14: (-.04, .08, -.18), 15: (-.04, .06, -.18), 18: (0, -.04, -.06), 20: (0, .03, .02)},
        blade={0: (6, 0, 0), 4: (22, 14, 0), 8: (-4, 8, 0), 10: (6, 0, 0), 14: (-14, -14, 0), 18: (-8, -8, 0), 20: (6, 0, 0)},
        cape={0: (10,), 4: (2,), 9: (24,), 10: (22,), 14: (2,), 19: (24,), 20: (10,)}),
    "leap_start": dict(dodge=-1, gain=(1.0, 1.0), look=.75, lag=.3,
        hip={0: (0, 0, 0), 2: (-.03, -.12, -.05), 3: (-.05, -.19, -.08), 4: (-.03, -.17, -.05), 5: (0, -.03, 0), 6: AIR["hip"]},
        pelvis={0: (0, 0, 0), 2: (6, -14, 0), 3: (10, -20, 0), 4: (8, -18, 0), 6: AIR["pelvis"]},
        spine={0: (0, 0, 0), 2: (10, -20, 6), 3: (15, -30, 10), 4: (10, -28, 10), 5: (-8, -20, 8), 6: AIR["spine"]},
        head={0: (0, 0, 0), 3: (-4, 6, -8), 6: AIR["head"]},
        grip={0: (0, 0, 0), 2: (-.16, .10, -.10), 3: (-.20, .10, -.20), 4: (-.20, .06, -.22), 6: AIR["grip"]},
        blade={0: (0, 0, 0), 1: (-14, -10, 14), 2: (-34, -10, 38), 3: (-52, 0, 44), 4: (-54, 0, 40), 6: AIR["blade"]},
        footR={0: (0, 0, 0, 0), 2: (-.07, 0, -.12, 0), 4: (-.07, 0, -.12, 8), 6: (-.09, .04, -.20, 26)}, footL={0: (0, 0, 0, 0), 2: (.04, 0, .04, 0), 4: (.04, 0, .04, 0), 6: (.06, .12, .14, -10)},
        cape={0: (0,), 3: (-10,), 5: (-10,), 6: AIR["cape"]}, elbow={0: (0,), 2: (.3,), 6: AIR["elbow"]}),
    "leap_air": dict(dodge=-1, gain=(1.5, 1.5), look=.8, lag=.5, **{k: {0: v, 3: tuple(np.add(v, d)), 9: tuple(np.subtract(v, d)), 12: v} for k, v, d in (
        ("hip", AIR["hip"], (0, 0, 0)), ("pelvis", AIR["pelvis"], (1, 0, 0)), ("spine", AIR["spine"], (-2, 0, 0)), ("head", AIR["head"], (-2, 0, 1)), ("grip", AIR["grip"], (0, 0, -.01)), ("blade", AIR["blade"], (-4, 0, 1)),
        ("footL", AIR["footL"], (0, .02, .02, 3)), ("footR", AIR["footR"], (0, .02, -.02, 4)), ("cape", AIR["cape"], (9,)), ("elbow", AIR["elbow"], (0,)))}),
    "leap_slam": dict(dodge=-1, gain=(1.0, 1.0), look=.78, lag=.35, hold=(3, 9),
        hip={0: AIR["hip"], 1: (0, .03, .02), 2: (0, -.03, .02), 3: (0, -.06, -.02), 4: (0, -.09, -.05), 6: (0, -.07, -.04), 9: (0, -.07, -.04), 12: (0, -.02, -.02), 14: (0, .03, -.03), 16: (0, -.02, 0), 18: (0, 0, 0)},
        pelvis={0: AIR["pelvis"], 1: (-8, -8, 0), 3: (12, 4, 0), 4: (12, 4, 0), 9: (12, 3, 0), 12: (2, 0, 0), 14: (-4, 0, 0), 18: (0, 0, 0)},
        spine={0: AIR["spine"], 1: (-20, -12, 4), 2: (2, 0, 0), 3: (18, 5, 0), 4: (25, 6, 0), 6: (20, 5, 0), 9: (20, 5, 0), 12: (0, 0, 0), 14: (-14, -5, 0), 16: (4, 1, 0), 18: (0, 0, 0)},
        head={0: AIR["head"], 2: (-14, 0, 0), 3: (-14, 0, 0), 4: (-27, 0, 0), 6: (-28, 0, 0), 9: (-25, 0, 0), 12: (-6, 0, 0), 14: (6, 0, 0), 16: (-6, 0, 0), 18: (0, 0, 0)},
        grip={0: AIR["grip"], 1: (-.20, -.12, .10), 2: (-.06, -.20, .12), 3: (0, -.26, -.04), 4: (0, -.29, -.05), 9: (0, -.27, -.04), 12: (0, -.02, .02), 14: (-.02, .13, 0), 16: (0, -.02, 0), 18: (0, 0, 0)},
        blade={0: AIR["blade"], 1: (-46, 0, 24), 2: (-26, 0, 8), 3: (0, 0, 0), 9: (0, 0, 0), 12: (-14, 0, 0), 14: (-26, 0, 8), 16: (6, 0, 0), 18: (0, 0, 0)},
        footL={0: AIR["footL"], 1: (.03, .16, .16, -18), 2: (.04, .06, .12, -8), 3: (.05, 0, .12, 0), 9: (.05, 0, .12, 0), 12: (.02, .03, .06, 0), 15: (0, 0, 0, 0), 18: (0, 0, 0, 0)},
        footR={0: AIR["footR"], 1: (-.04, .10, -.24, 30), 2: (-.05, .04, -.20, 12), 3: (-.05, 0, -.16, 0), 9: (-.05, 0, -.16, 0), 13: (-.02, .02, -.06, 0), 16: (0, 0, 0, 0), 18: (0, 0, 0, 0)},
        cape={0: AIR["cape"], 2: (40,), 3: (30,), 5: (-24,), 7: (-14,), 9: (-20,), 14: (-6,), 18: (0,)}, elbow={0: AIR["elbow"], 2: (.3,), 3: (0,), 18: (0,)}),
    "attack_1": dict(dodge=0, gain=(1.03, 1.08), look=.65, lag=.6, hold=(6, 6), stride=1.25,
        hip={0: (0, 0, 0), 3: (-.06, -.05, -.06), 4: (-.06, -.07, -.05), 6: (0, -.10, .07), 9: (.06, -.10, .06), 12: (.02, 0, 0), 15: (0, 0, 0)},
        pelvis={0: (0, 0, 0), 3: (0, -7, 0), 4: (2, -8, 0), 6: (4, 0, 0), 9: (3, 4, 0), 12: (0, 2, 0), 15: (0, 0, 0)},
        spine={0: (0, 0, 0), 3: (-9, -8, 9), 4: (-8, -9, 11), 6: (8, 0, 0), 9: (14, 3, -12), 10: (12, 4, -12), 12: (-6, 0, 0), 13: (-8, -3, 0), 15: (0, 0, 0)},
        head={0: (0, 0, 0), 4: (-2, 6, -8), 6: (-6, 0, 0), 8: (2, 0, 0), 10: (0, -4, 8), 12: (-5, 0, 0), 15: (0, 0, 0)},
        grip={0: (0, 0, 0), 4: (-.08, .08, -.08), 6: (0, -.13, .02), 9: (.08, .04, -.06), 12: (0, .06, 0), 15: (0, 0, 0)},
        blade={0: (0, 0, 0), 2: (0, -6, 6), 4: (0, -24, 14), 6: (0, 0, 0), 9: (0, 26, 0), 10: (0, 28, -8), 12: (-10, 6, 0), 13: (-8, -6, 0), 15: (0, 0, 0)}, cape={0: (0,), 4: (6,), 7: (16,), 10: (10,), 15: (0,)}),
    "attack_2": dict(dodge=0, gain=(1.03, 1.08), look=.65, lag=.6, hold=(6, 6), stride=1.15,
        hip={0: (0, 0, 0), 3: (.06, -.05, -.05), 4: (.05, -.08, -.02), 6: (0, -.11, .07), 9: (-.06, -.09, .05), 12: (-.02, 0, 0), 15: (0, 0, 0)},
        pelvis={0: (0, 0, 0), 3: (0, 3, 0), 4: (2, 3, 0), 6: (4, 0, 0), 9: (3, -7, 0), 12: (0, -3, 0), 15: (0, 0, 0)},
        spine={0: (0, 0, 0), 3: (6, 4, -12), 4: (9, 3, -10), 6: (7, 0, 0), 9: (-3, -7, 11), 10: (-8, -8, 13), 12: (-8, -3, 2), 13: (-3, 4, 0), 15: (0, 0, 0)},
        head={0: (0, 0, 0), 3: (2, -4, 6), 6: (-6, 0, 0), 10: (-3, 8, -10), 13: (4, 0, 0), 15: (0, 0, 0)},
        grip={0: (0, 0, 0), 3: (.08, -.03, -.06), 6: (0, -.10, .02), 9: (-.08, .10, -.06), 12: (0, .05, 0), 15: (0, 0, 0)},
        blade={0: (0, 0, 0), 3: (0, 24, 0), 4: (0, 14, 0), 6: (0, 0, 0), 9: (0, -22, 8), 10: (0, -24, 14), 12: (-8, -4, 0), 13: (-6, 4, 0), 15: (0, 0, 0)}, cape={0: (0,), 4: (6,), 7: (16,), 10: (10,), 15: (0,)}),
    "attack_3": dict(dodge=-1, gain=(1.1, 1.05), look=.75, lag=.6, hold=(10, 14), stride=1.25,
        hip={0: (0, 0, 0), 2: (0, -.07, -.03), 5: (-.03, .01, -.08), 6: (-.03, .02, -.07), 8: (0, -.02, .02), 10: (0, -.08, -.03), 11: (0, -.12, -.06), 14: (0, -.08, -.08), 17: (0, .02, -.02), 19: (0, 0, 0), 20: (0, 0, 0)},
        pelvis={0: (0, 0, 0), 5: (-6, -8, 0), 6: (-7, -8, 0), 10: (12, 4, 0), 14: (10, 3, 0), 17: (-3, 0, 0), 20: (0, 0, 0)},
        spine={0: (0, 0, 0), 2: (6, -6, 0), 5: (-16, -14, 10), 6: (-19, -14, 10), 8: (4, 0, 0), 10: (18, 4, 0), 11: (24, 4, 0), 14: (18, 3, 0), 17: (-11, -3, 0), 19: (3, 0, 0), 20: (0, 0, 0)},
        head={0: (0, 0, 0), 5: (5, 4, -8), 6: (5, 4, -8), 8: (-6, 0, 0), 10: (-22, 0, 0), 11: (-22, 0, 0), 14: (-26, 0, 0), 17: (6, 0, 0), 19: (-5, 0, 0), 20: (0, 0, 0)},
        grip={0: (0, 0, 0), 2: (-.16, -.02, -.02), 3: (-.24, -.04, .02), 5: (-.30, -.16, .08), 6: (-.30, -.16, .06), 7: (-.26, -.10, .06), 8: (-.10, 0, .02), 10: (-.04, -.24, -.04), 11: (-.04, -.27, -.05), 14: (-.04, -.25, -.04), 17: (0, .08, 0), 20: (0, 0, 0)},
        blade={0: (0, 0, 0), 3: (-10, 0, 20), 5: (-12, 0, 26), 6: (-34, 0, 20), 7: (-34, 0, 14), 8: (-20, 0, 4), 10: (0, 0, 0), 14: (0, 0, 0), 17: (-22, 0, 0), 19: (4, 0, 0), 20: (0, 0, 0)}, cape={0: (0,), 5: (4,), 9: (26,), 12: (-4,), 14: (4,), 20: (0,)}),
    "hit": dict(gain=(1.15, 1.2), look=0, lag=.5,
        hip={0: (0, 0, 0), 2: (0, -.05, -.10), 3: (0, -.07, -.13), 5: (0, -.05, -.08), 7: (0, -.03, .03), 10: (0, 0, 0)},
        pelvis={0: (0, 0, 0), 2: (-8, 6, 0), 3: (-10, 8, 0), 5: (-4, 4, 0), 7: (4, 0, 0), 10: (0, 0, 0)},
        spine={0: (0, 0, 0), 1: (-6, 5, 0), 2: (-11, 14, 5), 3: (-12, 16, 7), 5: (-3, 6, 2), 7: (13, -5, 0), 8: (8, -4, 0), 10: (0, 0, 0)},
        head={0: (0, 0, 0), 1: (10, 0, 0), 2: (0, 4, 8), 3: (-9, 8, 14), 4: (-16, 6, 12), 5: (-8, 2, 6), 6: (4, 0, 0), 7: (15, 0, -5), 8: (10, 0, -3), 10: (0, 0, 0)},
        grip={0: (0, 0, 0), 1: (-.10, -.02, .03), 2: (-.24, -.06, .06), 3: (-.26, -.02, .12), 4: (-.24, -.05, .10), 6: (-.05, -.04, .02), 7: (0, -.05, 0), 10: (0, 0, 0)}, blade={0: (0, 0, 0), 1: (10, -30, 40), 2: (14, -45, 85), 3: (6, -40, 84), 4: (10, -45, 85), 5: (10, -30, 52), 6: (8, -14, 22), 7: (12, 0, 0), 10: (0, 0, 0)},
        footR={0: (0, 0, 0, 0), 2: (-.03, .07, -.10, -10), 3: (-.04, 0, -.18, 0), 6: (-.04, 0, -.18, 0), 8: (-.02, .05, -.08, 0), 10: (0, 0, 0, 0)}, footL={0: (0, 0, 0, 0), 3: (0, .05, .03, -24), 5: (0, 0, 0, 0), 10: (0, 0, 0, 0)}),
    "death": dict(gain=(1.0, 1.0), look=0, lag=.4,
        hip={0: (0, 0, 0), 4: (0, -.05, -.12), 8: (0, 0, .02), 12: (.04, -.06, -.02), 17: (0, .02, 0), 22: (0, .05, 0), 25: (0, 0, 0), 27: (0, .10, 0), 30: (0, 0, 0), 32: (0, .025, 0), 34: (0, 0, 0), 36: (0, 0, 0)},
        pelvis={0: (0, 0, 0), 4: (-9, 10, 0), 8: (4, -6, -4), 12: (6, -14, 8), 17: (0, 0, 0), 36: (0, 0, 0)},
        spine={0: (0, 0, 0), 4: (-15, 14, 4), 8: (12, -8, -8), 12: (16, -16, 14), 17: (-8, 0, 4), 22: (-8, 0, 0), 26: (4, 0, 0), 30: (0, 0, 0), 36: (0, 0, 0)},
        head={0: (0, 0, 0), 2: (6, 0, 0), 5: (-22, 6, 8), 9: (16, 0, -10), 13: (12, 0, 14), 18: (-14, 0, 0), 23: (8, 0, 0), 27: (6, 0, 0), 30: (0, 0, 0), 36: (0, 0, 0)},
        grip={0: (0, 0, 0), 5: (-.10, .10, .08), 10: (-.10, -.05, 0), 14: (-.08, .10, 0), 20: (-.06, .12, 0), 26: (0, 0, 0), 28: (0, .06, 0), 30: (0, 0, 0), 36: (0, 0, 0)}, blade={0: (0, 0, 0), 5: (0, -24, 26), 10: (10, 10, 0), 15: (-20, -14, 0), 20: (-26, 0, 0), 26: (0, 0, 0), 36: (0, 0, 0)},
        lhand={0: (0, 0, 0), 5: (.06, .10, .10), 10: (.10, .02, .06), 15: (.14, .24, .06), 20: (.10, .24, .10), 26: (.02, .02, 0), 28: (.03, .10, 0), 31: (0, 0, 0), 36: (0, 0, 0)},
        footL={0: (0, 0, 0, 0), 5: (0, .05, .03, -20), 8: (0, 0, 0, 0), 16: (0, 0, .02, 0), 21: (.03, .12, .04, -10), 26: (.02, .20, .02, -14), 29: (0, .10, 0, 0), 31: (0, 0, 0, 0), 36: (0, 0, 0, 0)},
        footR={0: (0, 0, 0, 0), 3: (-.03, .06, -.10, 0), 5: (-.04, 0, -.16, 0), 12: (-.04, 0, -.12, 0), 16: (0, 0, 0, 0), 21: (-.03, .18, .04, -10), 26: (-.02, .28, .02, -14), 29: (0, .14, 0, 0), 32: (0, 0, 0, 0), 36: (0, 0, 0, 0)}),
    "victory": dict(dodge=-1, gain=(1.5, 1.6), look=.45, lag=.8,
        hip={0: (.02, -.01, 0), 8: (0, -.09, 0), 14: (-.05, .015, .03), 24: (-.04, -.01, .02), 34: (0, -.08, 0), 40: (.05, .015, .03), 50: (.05, -.01, .02), 60: (.02, -.01, 0)},
        pelvis={0: (-3, 6, 3), 8: (3, 0, 0), 14: (-6, -10, -5), 24: (-5, -10, -4), 34: (3, 0, 0), 40: (-6, 10, 6), 50: (-5, 10, 5), 60: (-3, 6, 3)},
        spine={0: (-8, 4, -3), 8: (9, 0, 0), 14: (-17, -14, 6), 18: (-13, -14, 5), 24: (-14, -12, 5), 34: (8, 0, 0), 40: (-17, 12, -6), 44: (-13, 12, -5), 50: (-14, 10, -5), 60: (-8, 4, -3)},
        head={0: (0, 0, 2), 9: (9, 0, 0), 16: (-9, 4, -6), 20: (-3, 4, -6), 24: (-7, 4, -6), 28: (-3, 2, -3), 35: (9, 0, 0), 42: (-9, -4, 6), 46: (-3, -4, 6), 50: (-7, -4, 6), 60: (0, 0, 2)},
        grip={0: (-.02, 0, 0), 8: (-.06, -.22, .04), 14: (-.05, .09, -.02), 24: (-.05, .06, -.02), 34: (-.06, -.20, .04), 40: (-.13, .10, 0), 50: (-.12, .06, 0), 60: (-.02, 0, 0)},
        blade={0: (0, 0, 6), 8: (12, 0, 16), 14: (-8, 0, 2), 17: (4, 0, 10), 24: (0, 0, 8), 34: (12, 0, 16), 40: (-8, 0, 0), 43: (4, 0, 8), 50: (0, 0, 6), 60: (0, 0, 6)},
        footR={0: (0, 0, 0, 0), 8: (0, 0, 0, 0), 14: (0, 0, 0, 0), 60: (0, 0, 0, 0)}, cape={0: (10,), 9: (3,), 16: (24,), 24: (12,), 35: (3,), 42: (24,), 50: (14,), 60: (10,)}),
}
SIZE = dict(hip=3, pelvis=3, spine=3, head=3, grip=3, blade=3, footL=4, footR=4, lhand=3, cape=1, elbow=1)
CAPE_PIN = np.array([0, 0, -.306])      # 披風掛在脖子後面：離披風那根骨頭多遠
FPS = 30
DEEP = -.02                             # --floor：武器最低可以到地下幾公尺
SLAM_LEAN = (range(2, 11), 8.6)         # 遊戲在砸地那幾格會讓整個人再往前倒 0.15 弧度（gladiator_visual.gd 的 lean_slam）：先算進去，長矛才不會插進地裡


def curve(keys, n, wide, loop):
    if not keys: return np.zeros((n, wide))
    t = np.array(sorted(keys), float); v = np.array([keys[k] for k in sorted(keys)], float)
    if loop: L = t[-1]; t = np.r_[t[:-1] - L, t[:-1], t + L]; v = np.r_[v[:-1], v[:-1], v]
    return PchipInterpolator(t, v)(np.arange(n))

def euler(v, k=1.0): return turn([0, 1, 0], v[1] * k) @ turn([1, 0, 0], v[0] * k) @ turn([0, 0, 1], v[2] * k)

def follow(x, loop, hertz, damp):
    """彈簧追著 x 跑，回傳它落後多少：身體先動，它晚一點才到，停下來會多晃一下。"""
    w = 2 * np.pi * hertz; s, v = x[0].copy(), np.zeros(x.shape[1]); sub = 16; out = np.zeros_like(x); n = len(x) - 1
    for lap in range(5 if loop else 1):
        for k in range(len(x)):
            out[k] = s - x[k]
            if k < n:
                for i in range(sub):
                    goal = x[k] + (x[k+1] - x[k]) * (i + 1) / sub; v += (w * w * (goal - s) - 2 * damp * w * v) / FPS / sub; s = s + v / FPS / sub
    if not loop: out *= np.clip((n - np.arange(len(x))) / 4, 0, 1)[:, None]
    return out

def limb(root, joint, end, goal, pole):
    """兩節骨頭彎過去：回傳（上節多轉多少, 新的關節, 實際到哪, 差多少）。"""
    a, b = np.linalg.norm(joint - root), np.linalg.norm(end - joint); way = goal - root; want = np.linalg.norm(way); far = np.clip(want, abs(a - b) + .02, (a + b) * .998); way = unit(way)
    side = pole - way * (pole @ way); side = unit(side); along = (a * a - b * b + far * far) / (2 * far)
    return root + way * along + side * np.sqrt(max(a * a - along * along, 0)), root + way * far, want - far


class Maker:
    def __init__(self, rig, hold="two", floor=False, grip={}):
        self.hold, self.grip = hold, grip; self.weapon = np.unique(np.round(rig.meshes["Sword"]["POSITION"].astype(float), 3), axis=0) if floor else None
        if floor: R, T = rig.rest["handslot.r"]; self.weapon = (self.weapon - T) @ R
        self.rig = rig; self.clash = Clash(rig); self.clips = rig.clips(); self.miss = {}
        B = rig.meshes["Body"]; own = np.array([rig.joints[j] for j in B["JOINTS_0"][np.arange(len(B["WEIGHTS_0"])), B["WEIGHTS_0"].argmax(1)].astype(int)])
        self.sole = {s: np.isin(own, ["foot" + s, "toes" + s]) for s in (".l", ".r")}
    def part_low(self, name, pose, mask=None):
        m = self.rig.meshes[name]; M = np.zeros((len(self.rig.joints), 3, 4))
        for i, b in enumerate(self.rig.joints): M[i, :, :3], M[i, :, 3] = pose[b]
        M = M @ m["inv"]; k = slice(None) if mask is None else mask; w = m["WEIGHTS_0"][k]
        return np.einsum("nk,nkj,nj->n", w, M[m["JOINTS_0"][k].astype(int)][..., 1, :], np.c_[m["POSITION"][k], np.ones(len(w))]).min()

    def lift(self, R, T, leaning):
        """武器最低的那一點拉回地面：長的繞著握把轉，圓的整個往上抬。"""
        for _ in range(6):
            X = self.weapon @ R.T; Y = X + T; y = Y[:, 1]
            if leaning: a = np.radians(SLAM_LEAN[1]); y = np.minimum(y, 1 + (y - 1) * np.cos(a) - Y[:, 2] * np.sin(a))
            i = y.argmin(); need = DEEP - y[i]
            if need < .001: break
            d = X[i]; far = np.linalg.norm(d)
            if far > .6 and abs(d[1] + need) < far * .95: up = d.copy(); up[1] += need; R = between(d, up) @ R
            else: T = T + [0, need, 0]
        return R, T
    def make(self, clip, power):
        """先做一次，看劍有沒有穿過頭盔；有就讓劍往旁邊讓開，前後幾格一起順著讓，再做一次。"""
        dodge = np.zeros((len(self.clips[clip][1]), 3)); shift = dodge.copy(); held = PLAN[clip].get("hold", (-9, -9))
        if "dodge" not in PLAN[clip]: return self.build(clip, power, dodge, shift)
        for go in range(3):
            times, out = self.build(clip, power, dodge, shift); need, axes = np.zeros(len(out)), np.zeros((len(out), 3))
            for k, p in enumerate(out):
                if held[0] <= k <= held[1]: continue
                R, T = p["handslot.r"]; X = self.clash.sw @ R.T + T; HR = p["head"][0] @ self.rig.rest["head"][0].T; side = PLAN[clip]["dodge"] or (1 if ((T + R @ self.rig.tip * .4 - p["head"][1]) @ HR)[0] > 0 else -1)
                away = HR @ np.array([side, 0, 0.0]); axis = unit(np.cross(R @ self.rig.tip, away)); axes[k] = axis
                for deg in range(0, 64, 4):
                    S = turn(axis, deg); Y = (X - T) @ S.T + T + away * deg * .003
                    if self.clash.helm(p, Y) <= 3: break
                need[k] = deg
            if need.max() == 0: break
            wide = np.array([max(need[j] * np.exp(-((j - k) / 1.6) ** 2) for j in range(len(need))) for k in range(len(need))])
            wide[max(held[0], 0):max(held[1] + 1, 0)] = 0     # 打到的那幾格不准讓
            for k in range(len(out)):
                j = min((j for j in range(len(need)) if need[j]), key=lambda j: abs(j - k)); ax = axes[k] if need[k] else axes[j]
                dodge[k] += ax * np.radians(wide[k]); R = out[k]["head"][0] @ self.rig.rest["head"][0].T; shift[k] += np.cross(ax, unit(out[k]["handslot.r"][0] @ self.rig.tip)) * wide[k] * .003
            if clip not in LOOP: dodge[0] = dodge[-1] = shift[0] = shift[-1] = 0
            else: dodge[-1], shift[-1] = dodge[0], shift[0]
        return self.build(clip, power, dodge, shift)

    def build(self, clip, power, dodge=None, dodge_t=None):
        rig = self.rig; times, old = self.clips[clip]; plan = PLAN[clip]; n = len(old); loop = clip in LOOP; assert abs(times[-1] * FPS - (n - 1)) < .01
        ramp = np.interp(range(n), list(power), list(power.values())) if isinstance(power, dict) else np.full(n, float(power)); power = float(ramp[-1])
        c = {k: curve(plan.get(k), n, w, loop) * ramp[:, None] for k, w in SIZE.items()}
        gain = [1 + (g - 1) * power for g in plan.get("gain", (1, 1))]; stride = 1 + (plan.get("stride", 1) - 1) * power; lift = 1 + (plan.get("lift", 1) - 1) * power
        first = old[0] if not loop or clip == "idle" else None
        def middle(b):   # 放大是相對誰放大：會循環的看整段平均，其他看第一格
            if first is not None: return first[b]
            R = old[0][b][0]
            for _ in range(3): R = expv(np.mean([logv(p[b][0] @ R.T) for p in old], 0)) @ R
            return R, np.mean([p[b][1] for p in old], 0)
        ref = {b: middle(b) for b in ("hips", "spine", "chest", "head", "handslot.r", "foot.l", "foot.r")}
        big = lambda b, p, g: expv(logv(p[b][0] @ ref[b][0].T) * g) @ ref[b][0]
        # 一、軀幹
        hipR, spineR, chestR, headR, hipT = [], [], [], [], []
        for k, p in enumerate(old):
            Ap, As, Ac = euler(c["pelvis"][k]), euler(c["spine"][k], .45), euler(c["spine"][k], .55)
            g = gain[0] if clip != "death" else 1; hipR.append(Ap @ big("hips", p, g)); spineR.append(Ap @ As @ big("spine", p, g)); chestR.append(Ap @ As @ Ac @ big("chest", p, g))
            carried = logv(chestR[-1] @ p["chest"][0].T); headR.append(expv(carried * (1 - plan["look"] if plan["look"] else 1)) @ euler(c["head"][k]) @ (p["head"][0] if clip != "idle" else big("head", p, g)))
            hipT.append(ref["hips"][1] + (p["hips"][1] - ref["hips"][1]) * (1 + (g - 1) * .5) + c["hip"][k])
        sway = np.array([logv(chestR[k] @ old[k]["chest"][0].T) for k in range(n)]); nod = follow(sway, loop, 3.2, .45) * plan["lag"] * min(power * 1.2, 1); trail = follow(sway, loop, 2.0, .5) * .5 * min(power * 1.2, 1)
        lim = np.radians(16); nod = nod / np.maximum(np.linalg.norm(nod, axis=1, keepdims=True) / lim, 1)
        out = []; worst = dict(右手=0, 左手=0, 腳=0)
        for k, p in enumerate(old):
            rel = lambda a, b: (p[a][0].T @ p[b][0], p[a][0].T @ (p[b][1] - p[a][1]))
            def put(q, a, b, R=None): r, t = rel(a, b); q[b] = (q[a][0] @ r if R is None else R, q[a][1] + q[a][0] @ t)
            q = {"root": p["root"], "hips": (hipR[k], hipT[k])}
            put(q, "hips", "spine", spineR[k]); put(q, "spine", "chest", chestR[k]); put(q, "chest", "head", expv(nod[k]) @ headR[k]); put(q, "hips", "cloth_f")
            for s in (".l", ".r"): put(q, "chest", "shoulder" + s); put(q, "shoulder" + s, "pauldron" + s); put(q, "shoulder" + s, "upperarm" + s); put(q, "hips", "upperleg" + s)
            # 二、劍：先跟著胸口走，再加自己的；hold 那幾格回到原本的位置
            body = q["chest"][0] @ p["chest"][0].T; SR, ST = p["handslot.r"]
            wide = expv(logv(SR @ ref["handslot.r"][0].T) * gain[1]) @ ref["handslot.r"][0] if clip != "death" and first is not None and clip != "leap_slam" and clip != "leap_start" else (big("handslot.r", p, gain[1]) if loop else SR)
            R = euler(c["blade"][k]) @ body @ wide; T = q["chest"][1] + body @ (ST - p["chest"][1]) + c["grip"][k]
            if clip in self.grip: T = T + np.array(self.grip[clip])
            lock = 0.0
            if "hold" in plan: a, b = plan["hold"]; lock = 1.0 if a <= k <= b else (.35 if k in (a - 1, b + 1) else 0.0)
            if lock:                                   # 劍尖留在原本的地方，握把可以壓低：身體折得深，手才不會撞到臉
                tip0 = ST + SR @ rig.tip; d0 = unit(tip0 - ST); d1 = unit(tip0 - ST - c["grip"][k]); T1 = tip0 - d1 * np.linalg.norm(rig.tip)
                R, T = mix(R, between(d0, d1) @ SR, lock), T + (T1 - T) * lock
            if dodge is not None: R, T = expv(dodge[k]) @ R, T + dodge_t[k]
            low, was = (T + R @ rig.tip)[1], (ST + SR @ rig.tip)[1]    # 劍尖不插到地下（原本就比較低的照原本）
            if low < min(was, .06): d = R @ rig.tip; up = d.copy(); up[1] = min(was, .06) - T[1]; R = between(d, up) @ R
            two = self.hold == "two" and np.linalg.norm(p["handslot.l"][1] - ST) < .32
            if self.weapon is not None: R, T = self.lift(R, T, clip == "leap_slam" and k in SLAM_LEAN[0])
            def reach(R, T):
                """兩隻手各要到哪：右手腕、左手腕。"""
                r = {".r": T + R @ SR.T @ (p["wrist.r"][1] - ST)}
                if two: r[".l"] = T + R @ SR.T @ (p["wrist.l"][1] - ST)
                return r
            for _ in range(40):                        # 手不夠長就把劍拉近一點
                pull = np.zeros(3)
                for s, w in reach(R, T).items():
                    d = w - q["upperarm" + s][1]; far = np.linalg.norm(d); pull -= unit(d) * max(far - .562, 0) * .6; pull += unit(d) * max(.16 - far, 0) * .6
                T = T + pull
                if np.linalg.norm(pull) < 1e-4: break
            goal = reach(R, T); turnS = R @ SR.T
            for s in (".r", ".l"):
                up, lo, wr, ha, sl = (b + s for b in ("upperarm", "lowerarm", "wrist", "hand", "handslot")); Rs = q["shoulder" + s][0] @ p["shoulder" + s][0].T
                at0 = lambda b: q[up][1] + Rs @ (p[b][1] - p[up][1])
                if s in goal: g, H = goal[s], turnS @ p[ha][0]
                else: g, H = at0(wr) + c["lhand"][k], Rs @ p[ha][0]
                pole = Rs @ ((p[lo][1] - p[up][1]) - unit(p[wr][1] - p[up][1]) * ((p[lo][1] - p[up][1]) @ unit(p[wr][1] - p[up][1])))
                if np.linalg.norm(pole) < .01: pole = Rs @ np.array([-.3 if s == ".r" else .3, -.5, -.5])
                pole = pole + c["elbow"][k][0] * np.array([-.5 if s == ".r" else .5, .1, 0])
                elbow, hand, miss = limb(q[up][1], at0(lo), at0(wr), g, pole); worst["右手" if s == ".r" else "左手"] = max(worst["右手" if s == ".r" else "左手"], miss)
                q[up] = (between(at0(lo) - q[up][1], elbow - q[up][1]) @ Rs @ p[up][0], q[up][1])
                low = between(at0(wr) - at0(lo), hand - elbow) @ Rs @ p[lo][0]; ax = unit(hand - elbow)
                spin = logv(H @ (low @ p[lo][0].T @ p[ha][0]).T) @ ax * .5; q[lo] = (expv(ax * spin) @ low, elbow)
                q[wr] = (H @ p[ha][0].T @ p[wr][0], hand); q[ha] = (H, hand); q[sl] = (H @ p[ha][0].T @ p[sl][0], hand + H @ p[ha][0].T @ (p[sl][1] - p[ha][1]))
            # 三、腳：位置照自己的，腿彎過去；踩在地上的那隻，離地跟原本一樣
            for s, key in ((".l", "footL"), (".r", "footR")):
                up, lo, fo, to = (b + s for b in ("upperleg", "lowerleg", "foot", "toes")); off = c[key][k]; Fp = p[fo][1]; mid = ref["foot" + s][1]
                was = self.part_low("Body", p, self.sole[s]); g = Fp + off[:3]; g[2] += (Fp[2] - mid[2]) * (stride - 1); air = max(was - .015, 0); want = was + air * (lift - 1) + off[1]
                FR = turn([1, 0, 0], off[3]) @ p[fo][0]; Rl = q["hips"][0] @ p["hips"][0].T; pole = Rl @ ((p[lo][1] - p[up][1]) - unit(Fp - p[up][1]) * ((p[lo][1] - p[up][1]) @ unit(Fp - p[up][1])))
                if np.linalg.norm(pole) < .02 or pole[2] < 0 and clip != "death": pole = pole + np.array([0, 0, .2])
                at0 = lambda b: q[up][1] + Rl @ (p[b][1] - p[up][1])
                for _ in range(4):
                    knee, foot, miss = limb(q[up][1], at0(lo), at0(fo), g, pole)
                    if miss > .001 and clip in ("run", "leap_slam", "hit", "attack_1", "attack_2", "attack_3", "leap_start", "victory"):   # 腿不夠長：腳跟離地，用腳尖撐
                        side = 1 if g[2] < q[up][1][2] else -1; FR = turn([1, 0, 0], side * min(miss * 130, 14)) @ FR
                    q[lo] = (between(at0(fo) - at0(lo), foot - knee) @ Rl @ p[lo][0], knee); q[fo] = (FR, foot); q[to] = (FR @ p[fo][0].T @ p[to][0], foot + FR @ p[fo][0].T @ (p[to][1] - Fp))
                    up_ = want - self.part_low("Body", {**p, **q}, self.sole[s])
                    if clip == "leap_air" or abs(up_) < .001: break
                    g = foot * [1, 1, 1] + [0, up_, 0]; g[0], g[2] = (Fp + off[:3])[0], (Fp + off[:3])[2] + (Fp[2] - mid[2]) * (stride - 1)
                q[up] = (between(at0(lo) - q[up][1], knee - q[up][1]) @ Rl @ p[up][0], q[up][1]); worst["腳"] = max(worst["腳"], miss)
            # 四、披風：跟著胸口，再往後飄；碰到地就再往後抬
            if "Cape" not in rig.meshes: put(q, "chest", "cloth_b"); out.append({b: q[b] for b in rig.bones}); continue
            r, t = rel("chest", "cloth_b"); extra_ = logv(q["chest"][0] @ p["chest"][0].T); heavy = expv(extra_ * [.25, 1, .6]) @ p["chest"][0]; CR = heavy @ r; CT = q["chest"][1] + q["chest"][0] @ (rig.rest["chest"][0].T @ (rig.rest["cloth_b"][1] + CAPE_PIN - rig.rest["chest"][1])) - CR @ rig.rest["cloth_b"][0].T @ CAPE_PIN; pin = CT + CR @ rig.rest["cloth_b"][0].T @ CAPE_PIN; side = unit(q["chest"][0] @ rig.rest["chest"][0].T @ np.array([1.0, 0, 0]))
            swing = float(c["cape"][k][0] - np.degrees(trail[k][0]) * .8); lowest = min(self.part_low("Cape", p), 0) if clip != "death" else -.2
            down = CR @ rig.rest["cloth_b"][0].T @ np.array([0, -1.0, 0]); rise = np.degrees(np.arcsin(np.clip(down[1], -1, 1))); swing = min(swing, max(-4 - rise, 0)) if clip != "death" else swing   # 披風不會翻到水平以上
            for extra in range(0, 90, 3):
                S = turn(side, swing + extra) @ turn([0, 1, 0], -np.degrees(trail[k][1]) * .5); q["cloth_b"] = (S @ CR, pin + S @ (CT - pin))
                if self.part_low("Cape", {**p, **q}) >= max(lowest, -.01): break
                if clip == "death" and k > 14: break
            out.append({b: q[b] for b in rig.bones})
        self.miss[clip] = worst; return times, out

    def all(self): return {name: self.make(name, STRENGTH[name]) for name in self.clips}


if __name__ == "__main__":
    src, to = sys.argv[1:3]; m = Maker(Rig(src), "one" if "--hold=one" in sys.argv else "two", "--floor" in sys.argv, next((json.loads(a[7:]) for a in sys.argv if a.startswith("--grip=")), {})); m.rig.save(to, m.all())
    print("動作加大：" + " ".join("%s:%s" % (c, "/".join("%.0f" % (v * 1000) for v in w.values())) for c, w in m.miss.items()), "（右手/左手/腳 差幾公釐）")
