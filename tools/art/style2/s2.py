"""風格二共用：路徑、光向、色票、手繪貼圖的幾個基本動作。純 numpy。

做法一句話：先畫高低（高度圖），再由高低算出明暗，最後用「暗處偏冷紫、亮處偏暖黃」的色階上色。
"""
import os
import sys
import numpy as np
try:
    from PIL import Image
    from scipy.ndimage import gaussian_filter, map_coordinates
except ImportError:      # Blender 自帶的 python 沒有這兩個，那邊只用色票跟光向
    pass

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
# 產出的遊戲檔先放這裡（跟專案同樣的資料夾結構），確認後才蓋進遊戲。
OUT = os.environ.get("STYLE2_OUT", os.path.join(HERE, "payload"))
WORK = os.environ.get("STYLE2_WORK", os.path.join(os.environ.get("TEMP", "/tmp"), "style2_work"))
os.makedirs(WORK, exist_ok=True)

# 主光行進方向。Blender 座標（Z 上、鏡頭在 -Y）：光從畫面左上後方來，影子往右下掉。
SUN = np.array((0.55, -0.27, -0.79))
SUN /= np.linalg.norm(SUN)
# 貼圖上的光：左上（x 右、y 下、z 朝外）
TL = np.array((-0.55, -0.62, 0.56))
TL /= np.linalg.norm(TL)

# ---- 色票：每條由暗到亮，暗處一定偏冷、亮處一定偏暖 ----
RAMP = {
    "dirt": [(28, 19, 24), (58, 38, 32), (88, 61, 42), (116, 84, 54), (146, 110, 70), (186, 148, 98), (222, 190, 138)],
    "grass": [(8, 22, 20), (16, 44, 22), (30, 72, 22), (54, 104, 24), (92, 140, 32), (146, 180, 52), (206, 218, 104)],
    "stone": [(18, 18, 30), (40, 40, 54), (66, 66, 76), (96, 94, 96), (130, 126, 118), (172, 164, 144), (222, 212, 180)],
    "wood": [(22, 12, 20), (50, 27, 26), (84, 48, 32), (122, 74, 42), (160, 104, 58), (200, 146, 86), (238, 200, 136)],
    "iron": [(12, 12, 24), (30, 32, 48), (54, 58, 78), (84, 92, 114), (126, 138, 160), (184, 198, 212), (240, 248, 252)],
    "gold": [(34, 14, 20), (82, 38, 22), (138, 76, 24), (190, 122, 34), (228, 172, 62), (252, 220, 122), (255, 248, 206)],
    "bronze": [(32, 16, 26), (70, 36, 30), (114, 66, 34), (158, 102, 44), (200, 146, 70), (236, 196, 116), (255, 238, 186)],
    "skin": [(48, 18, 32), (98, 42, 42), (150, 78, 60), (194, 118, 82), (224, 158, 112), (246, 196, 148), (255, 230, 194)],
    "leather": [(24, 11, 18), (52, 25, 24), (84, 43, 30), (118, 66, 40), (154, 94, 56), (194, 134, 84), (232, 184, 128)],
    "leaf": [(6, 20, 26), (12, 42, 30), (22, 70, 30), (44, 104, 32), (86, 142, 38), (146, 184, 58), (212, 226, 118)],
    "straw": [(40, 22, 20), (88, 54, 26), (138, 92, 34), (184, 132, 48), (220, 174, 76), (246, 214, 124), (255, 242, 184)],
    "bone": [(40, 28, 36), (88, 68, 62), (138, 114, 92), (184, 160, 126), (218, 198, 160), (242, 228, 196), (255, 250, 230)],
}


def st(a, b, x):
    t = np.clip((np.asarray(x) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(t, name):
    c = np.asarray(RAMP[name] if isinstance(name, str) else name, np.float32) / 255
    p = np.linspace(0, 1, len(c))
    t = np.clip(t, 0, 1)
    return np.stack([np.interp(t, p, c[:, i]).astype(np.float32) for i in range(3)], -1)


def mix(a, b, w):
    w = np.asarray(w)
    return a * (1 - w[..., None]) + np.asarray(b) * w[..., None]


class Noise:
    """可接續（tileable）的雜訊：per＝幾格繞一圈"""

    def __init__(s, seed):
        s.r = np.random.default_rng(seed)

    def val(s, h, w, px, py):
        g = s.r.random((py, px)).astype(np.float32)
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        fx, fy = x / w * px, y / h * py
        ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int)
        u, v = fx - ix, fy - iy
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        a, b = g[iy % py, ix % px], g[iy % py, (ix + 1) % px]
        c, d = g[(iy + 1) % py, ix % px], g[(iy + 1) % py, (ix + 1) % px]
        return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v

    def fbm(s, h, w, px, py, o=4):
        t, a, z = 0, 1.0, 0
        for i in range(o):
            t = t + a * s.val(h, w, px << i, py << i)
            z += a
            a *= .55
        return t / z

    def cells(s, h, w, n, jit=.9):
        """最近兩個種子的距離與種子編號：石頭、裂紋、泥塊都靠它。可接續。"""
        gx = np.arange(n)
        P = np.stack(np.meshgrid(gx, gx), -1).reshape(-1, 2) + .5 + (s.r.random((n * n, 2)) - .5) * jit
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        x, y = x / w * n, y / h * n
        ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
        d1 = np.full((h, w), 9e9, np.float32)
        d2, ident = d1.copy(), np.zeros((h, w), int)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                cx, cy = (ix + dx) % n, (iy + dy) % n
                k = cy * n + cx
                qx = P[k, 0] - cx + ix + dx - x
                qy = P[k, 1] - cy + iy + dy - y
                d = np.hypot(qx, qy)
                near = d < d1
                d2 = np.where(near, d1, np.minimum(d2, d))
                ident = np.where(near, k, ident)
                d1 = np.where(near, d, d1)
        return d1, d2, ident


def shade(h, amp=1.0, wrap=True):
    """高度圖 → 0..1 的亮度：左上受光、右下背光"""
    m = "wrap" if wrap else "nearest"
    gx = gaussian_filter(h, .7, order=(0, 1), mode=m)
    gy = gaussian_filter(h, .7, order=(1, 0), mode=m)
    n = np.stack([-gx * amp, -gy * amp, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return np.clip((n @ TL - TL[2]) * .9 + .5, 0, 1)


def cavity(h, r, wrap=True):
    """凹的地方負、凸的地方正。暗溝與亮稜靠它"""
    m = "wrap" if wrap else "nearest"
    d = h - gaussian_filter(h, r, mode=m)
    return d / (np.abs(d).max() + 1e-6)


def paint(h, name, amp=1.0, base=.42, lit=.75, cav=.35, r=4, extra=0, wrap=True):
    """標準上色：高度 → 明暗＋暗溝 → 色階"""
    t = base + lit * (shade(h, amp, wrap) - .5) + cav * cavity(h, r, wrap) + extra
    return ramp(t, name)


def edge(h, w, px):
    """離四邊幾個像素，做倒角與接縫暗邊用"""
    y, x = np.mgrid[0:h, 0:w]
    return np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y)) / px


def save(rel, im, **kw):
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8)).save(p, **kw)
    return p
