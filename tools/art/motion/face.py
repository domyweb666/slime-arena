"""臉更明顯（多米 2026-12-28 選「全套」）：頭放大、頭盔往後推、標出哪裡是臉。八個角色都用，hero_v2/build.py 與 shapes_v2/build.py 叫它。
座標都是遊戲方向的公尺：+x 左手邊、+y 上、+z 前面。"""
import numpy as np

BIG = 1.25                              # 頭（連頭盔、頭髮、鬍子、牛角）以 head 骨頭為中心放大幾倍，做進頂點
## 頭盔怎麼退：往後仰幾度、往上幾公尺、往後幾公尺、縮放。繞著 MIDDLE 轉。沒寫的（瘋牛的角）不動。
MIDDLE = np.array([0, 1.85, 0])
HATS = {"hero": (5, .012, .03, .98), "recruit": (14, .04, .07, .93), "shield": (6, .03, .02, .97), "lancer": (7, .03, .04, .96),
        "bomber": (3, 0, .015, .99), "big": (5, 0, .02, 1), "monkey": (8, .02, .02, 1)}


def ease(a, b, x): x = np.clip((x - a) / (b - a), 0, 1); return x * x * (3 - 2 * x)


def push_back(who, P, N):
    """頭盔往後推，露出眉毛和眼睛。放大之前先做。"""
    if who not in HATS: return P, N
    lean, up, back, size = HATS[who]; a = np.radians(-lean); R = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    return MIDDLE + (P - MIDDLE) * size @ R.T + [0, up, -back], N @ R.T


def grow(P, share, pivot):
    """照每個點有幾成跟著頭放大：脖子慢慢變粗，接得起來。pivot 是 head 骨頭的位置。"""
    return P + (P - pivot) * ((BIG - 1) * share)[:, None]


def mark(P, share, pivot):
    """有貼圖的點用頂點色的紅色標出臉：1＝不是，0＝臉（gladiator_team.gdshader 只把臉打亮）。放大之前量。"""
    C = np.ones((len(P), 4)); C[:, 0] = 1 - ease(.02, .14, P[:, 2] - pivot[2]) * ease(.5, .95, share); return C
