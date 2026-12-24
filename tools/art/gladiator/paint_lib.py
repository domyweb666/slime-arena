"""畫貼圖共用：把三角形攤到貼圖上、筆觸雜訊、金屬與皮革的上色、存檔。3_paint.py（本體）和 9_gear_paint.py（裝備）都用這份。"""
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter, distance_transform_edt
from common import *

L = unit((0.10, -0.42, 0.90))
# 青銅偏深、偏紅棕，站在黃沙地上才分得開
BRONZE = [(0, (30, 13, 16)), (0.18, (68, 31, 24)), (0.38, (114, 58, 34)), (0.58, (158, 88, 44)),
          (0.76, (204, 136, 72)), (0.90, (238, 192, 122)), (1, (255, 236, 196))]
# 鑲邊用的亮銅，只出現在細線上
GOLD = [(0, (52, 24, 18)), (0.25, (116, 60, 28)), (0.5, (186, 114, 42)), (0.75, (238, 176, 76)), (0.9, (255, 220, 134)), (1, (255, 246, 208))]
STEEL = [(0, (20, 18, 32)), (0.18, (44, 44, 64)), (0.38, (78, 84, 108)), (0.58, (122, 132, 156)),
         (0.76, (174, 188, 206)), (0.90, (220, 230, 240)), (1, (250, 254, 255))]


def st(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


rng = np.random.default_rng(7)
LAT = rng.random((64, 64, 64)).astype(np.float32)


def noise(q):
    return map_coordinates(LAT, (q % 64).T, order=1, mode="grid-wrap")


def fbm(q, o=4):
    s, a, t = 0, 1, 0
    for i in range(o):
        s = s + a * noise(q * 2 ** i + i * 11.3)
        t += a
        a *= 0.5
    return s / t


def ramp(t, stops):
    t = np.clip(t, 0, 1)
    xs = [s[0] for s in stops]
    cs = np.array([s[1] for s in stops], float) / 255
    return np.stack([np.interp(t, xs, cs[:, i]) for i in range(3)], 1)


def mix(a, b, w):
    w = np.asarray(w)[:, None]
    return a * (1 - w) + np.asarray(b) * w


def light(n):
    """手繪常見的畫法：上面亮、側面中間調、朝下的地方暗但有一點反光"""
    d = n @ L
    return np.clip(0.50 + 0.50 * d, 0, 1) ** 1.15 + 0.10 * np.clip(-n[:, 2], 0, 1)


def gray(t):
    """隊伍色的地方只畫明暗，顏色在遊戲裡乘上去"""
    return np.repeat(np.interp(t, [0, 0.25, 0.5, 0.75, 1], [0.14, 0.34, 0.62, 0.90, 1.0])[:, None], 3, 1)


class Canvas:
    def __init__(self, tris, ao_png, S=2048):
        T = np.load(tris)
        self.S = S
        buf = {k: np.zeros((S, S, n), np.float32) for k, n in (("pos", 3), ("nrm", 3), ("par", 2), ("par2", 2))}
        mid = -np.ones((S, S), np.int32)
        grp = -np.ones((S, S), np.int32)
        uv = T["uv"].copy()
        uv[..., 1] = 1 - uv[..., 1]
        uv *= S
        for i in range(len(uv)):
            a, b, c = uv[i]
            lo = np.floor(np.minimum(np.minimum(a, b), c) - 1.5).astype(int).clip(0, S - 1)
            hi = np.ceil(np.maximum(np.maximum(a, b), c) + 1.5).astype(int).clip(0, S - 1)
            xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
            det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
            if abs(det) < 1e-9:
                continue
            w1 = ((xs - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (ys - a[1])) / det
            w2 = ((b[0] - a[0]) * (ys - a[1]) - (xs - a[0]) * (b[1] - a[1])) / det
            w0 = 1 - w1 - w2
            k = (w0 >= -1e-3) & (w1 >= -1e-3) & (w2 >= -1e-3)
            if not k.any():
                continue
            yy, xx = (ys[k] - 0.5).astype(int), (xs[k] - 0.5).astype(int)
            W = np.stack([w0[k], w1[k], w2[k]], 1)
            for n in ("pos", "nrm", "par", "par2"):
                buf[n][yy, xx] = W @ T[n][i]
            mid[yy, xx] = T["mat"][i]
            grp[yy, xx] = T["grp"][i]
        self.on = on = mid >= 0
        print("貼圖使用率 %.0f%%" % (on.mean() * 100))
        self.P = P = buf["pos"][on].astype(np.float64)
        N = buf["nrm"][on].astype(np.float64)
        self.N = N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9)
        self.PR, self.PR2, self.M, self.G = buf["par"][on], buf["par2"][on], mid[on].copy(), grp[on].copy()
        ao = np.array(Image.open(ao_png).convert("L").resize((S, S), Image.BICUBIC), np.float32) / 255
        self.ao = gaussian_filter(ao, 1.5)[on]
        self.stroke = fbm(P * np.array([42, 42, 15]), 3)  # 直向筆觸
        self.stroke2 = fbm(P * np.array([16, 60, 60]) + 5, 3)  # 橫向筆觸
        self.blot = fbm(P * 11 + 3, 3)
        self.fine = fbm(P * 95, 2)
        self.lt = light(self.N)
        self.dents = 0.16 * (self.blot - 0.5) + 0.12 * (self.stroke - 0.5) + 0.08 * (self.fine - 0.5)
        self.scr = st(0.80, 0.90, fbm(P * np.array([150, 30, 60]) + 9, 2))  # 刮痕

    def metal(self, n, extra, stops=None):
        """上面亮、中間一條暗帶、下面有反光"""
        base = np.interp(n @ L, [-1, -0.45, -0.05, 0.25, 0.55, 0.82, 1.0], [0.24, 0.13, 0.20, 0.32, 0.44, 0.58, 0.68])
        return ramp(base * (0.45 + 0.55 * self.ao) + extra, stops or BRONZE)

    def leather(self, extra, dark=1.0):
        t = (0.10 + 0.70 * self.lt * (0.40 + 0.60 * self.ao)) * dark + extra
        return ramp(t, [(0, (28, 12, 12)), (0.25, (72, 34, 22)), (0.5, (122, 66, 36)), (0.75, (170, 104, 56)), (1, (222, 162, 100))])

    def save(self, col, team, base_png, mask_png, size=1024):
        """稍微提高飽和、填滿縫隙、寫檔"""
        S, on = self.S, self.on
        nt = team < 0.5
        lum = col @ np.array([0.3, 0.59, 0.11])
        col[nt] = np.clip(lum[nt, None] + (col[nt] - lum[nt, None]) * 1.12, 0, 1)
        img = np.zeros((S, S, 3))
        img[on] = col
        msk = np.zeros((S, S))
        msk[on] = team
        _, (iy, ix) = distance_transform_edt(~on, return_indices=True)
        img, msk = img[iy, ix], msk[iy, ix]
        Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).resize((size, size), Image.LANCZOS).save(base_png)
        Image.fromarray((np.clip(msk, 0, 1) * 255 + 0.5).astype(np.uint8)).resize((size, size), Image.BOX).save(mask_png)


def studs(s, t, r, c, seed=0):
    """一排鉚釘：回傳加了鉚釘的顏色。s,t 是以鉚釘中心為原點的座標"""
    d = np.hypot(s, t)
    c = mix(c, np.array([26, 12, 12]) / 255, st(r * 1.55, r * 1.0, np.hypot(s, t - r * 0.35)) * 0.75)
    sh = np.clip(0.62 - t / r * 0.42 - np.abs(s) / r * 0.10, 0, 1)
    b = ramp(sh, [(0, (96, 48, 26)), (0.5, (208, 138, 54)), (0.85, (252, 218, 130)), (1, (255, 246, 210))])
    return mix(c, b, st(r * 1.08, r * 0.88, d))
