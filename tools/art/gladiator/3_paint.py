"""第三步：畫貼圖。每個貼圖點先換算回立體位置，再照材質、光向、凹凸、環境遮蔽上色，
所以 UV 接縫兩邊的顏色一定接得起來。

用法：python 3_paint.py
輸出 assets/gladiator/gladiator_base.png（隊伍色的地方是灰階）、gladiator_mask.png（白＝隊伍色）
"""
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter, distance_transform_edt
from common import *

S = 2048
T = np.load(WORK + "/tris.npz")
VOL = np.load(WORK + "/body_vol.npz")

# ---------------- 把三角形攤到貼圖上 ----------------
buf = {k: np.zeros((S, S, n), np.float32) for k, n in (("pos", 3), ("nrm", 3), ("par", 2), ("par2", 2))}
mid = -np.ones((S, S), np.int32)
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
on = mid >= 0
print("貼圖使用率 %.0f%%" % (on.mean() * 100))
P = buf["pos"][on].astype(np.float64)
N = buf["nrm"][on].astype(np.float64)
N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
PR, PR2, M = buf["par"][on], buf["par2"][on], mid[on].copy()
ao = np.array(Image.open(WORK + "/ao.png").convert("L").resize((S, S), Image.BICUBIC), np.float32) / 255
ao = gaussian_filter(ao, 1.5)[on]


# ---------------- 工具 ----------------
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


L = unit((0.10, -0.42, 0.90))
stroke = fbm(P * np.array([42, 42, 15]), 3)  # 直向筆觸
stroke2 = fbm(P * np.array([16, 60, 60]) + 5, 3)  # 橫向筆觸
blot = fbm(P * 11 + 3, 3)
fine = fbm(P * 95, 2)


def light(n):
    """手繪常見的畫法：上面亮、側面中間調、朝下的地方暗但有一點反光"""
    d = n @ L
    return np.clip(0.50 + 0.50 * d, 0, 1) ** 1.15 + 0.10 * np.clip(-n[:, 2], 0, 1)


col = np.zeros((len(P), 3))
team = np.zeros(len(P))

# ---------------- 身體：從距離場拿材質、法線、凹凸 ----------------
sk = M == MATS["skin"]
o, vx = VOL["origin"], float(VOL["vox"])
F = {k: VOL[k].astype(np.float32) for k in ("skin", "wrap", "sandal", "scarf", "hair")}
q = P[sk].copy()
q[:, 0] = np.abs(q[:, 0])


def samp(vol, p, order=1):
    return map_coordinates(vol, ((p - o) / vx).T, order=order, mode="nearest")


def pad_blur(vol, s):
    a = np.pad(vol, ((12, 0), (0, 0), (0, 0)), mode="reflect")
    return gaussian_filter(a, s)[12:]


names = list(F)
vals = np.stack([samp(F[k], q) for k in names], 1)
vals[:, 1] -= 0.002
vals[:, 2] -= 0.003
lab = vals.argmin(1)
lab[(lab == 1) & (q[:, 2] > 0.445)] = 0
# 涼鞋帶子直接用算式畫，邊緣才乾淨
ft = (q[:, 2] < 0.125) & (q[:, 0] < 0.4)
cx = 0.198 + np.clip(-q[:, 1], 0, 0.2) * 0.09
bd = np.full(len(q), 9.0)
for y0 in (-0.150, -0.085, -0.020):
    bd = np.minimum(bd, np.abs(q[:, 1] - y0 + (q[:, 2] - 0.05) * 0.35) - 0.0165)
bd = np.minimum(bd, np.maximum(np.abs(q[:, 0] - cx) - 0.013, np.maximum(-0.155 - q[:, 1], q[:, 1] - 0.03)))
bd = np.minimum(bd, np.maximum(0.045 - q[:, 1], q[:, 2] - 0.080))
bd = np.minimum(bd, q[:, 2] - 0.026)
lab[ft] = np.where(bd[ft] < 0, 2, 0)


def grad(vol, p, h):
    g = np.stack([samp(vol, p + np.eye(3)[i] * h) - samp(vol, p - np.eye(3)[i] * h) for i in range(3)], 1)
    return g / (np.linalg.norm(g, axis=1, keepdims=True) + 1e-9)


nb = N[sk].copy()
cav = np.zeros(len(q))
cav2 = np.zeros(len(q))
for i, k in enumerate(names):
    vol = pad_blur(F[k], 0.8)
    wide = pad_blur(F[k], 2.6)
    wider = pad_blur(F[k], 5.0)
    s = lab == i
    pp = q[s].copy()
    for _ in range(2):  # 貼回高模表面
        g = grad(vol, pp, 0.004)
        pp -= g * np.clip(samp(vol, pp), -0.02, 0.02)[:, None]
    nb[s] = grad(vol, pp, 0.004)
    cav[s] = (samp(wide, pp) - samp(vol, pp)) / 0.0006
    cav2[s] = (samp(wider, pp) - samp(wide, pp)) / 0.0018
cav, cav2 = np.clip(cav, -2.5, 2.5), np.clip(cav2, -2.5, 2.5)
A = ao[sk]
lt = light(nb)
stk, bl, fi = stroke[sk], blot[sk], fine[sk]
# 皮膚
t = 0.10 + 0.62 * lt * (0.45 + 0.55 * A) + 0.10 * np.clip(cav, -2.2, 1.0) + 0.05 * cav2 + 0.15 * (stk - 0.5) + 0.10 * (bl - 0.5)
c = ramp(t, [(0, (52, 20, 24)), (0.20, (104, 46, 36)), (0.42, (166, 88, 54)), (0.62, (208, 130, 78)),
             (0.82, (238, 176, 112)), (1, (255, 222, 168))])
# 手肘、膝蓋、指節、臉頰偏紅
red = np.zeros(len(q))
for cc, r in ((ELBOW, 0.07), (KNEE, 0.07), (tuple(v(WRIST) + HAND_D * 0.15), 0.07), ((0.055, -0.09, 1.80), 0.04), ((0, -0.13, 1.80), 0.022)):
    red += np.exp(-((q - v(cc)) ** 2).sum(1) / r ** 2)
c = mix(c, c * np.array([1.10, 0.80, 0.74]), np.clip(red * 0.7, 0, 0.7))
c = mix(c, np.array([120, 92, 62]) / 255 * (0.5 + lt[:, None] * 0.6), 0.45 * st(0.55, 0.72, bl) * st(0.9, 0.3, q[:, 2]))  # 小腿沾沙土
# 疤
for a_, b_ in (((0.155, -0.2, 1.52), (0.185, -0.2, 1.40)),):
    a_, b_ = v(a_), v(b_)
    d_ = b_ - a_
    tt = np.clip(((q - a_)[:, [0, 2]] @ d_[[0, 2]]) / (d_[[0, 2]] @ d_[[0, 2]]), 0, 1)
    dd = np.hypot(q[:, 0] - a_[0] - tt * d_[0], q[:, 2] - a_[2] - tt * d_[2]) + (fi - 0.5) * 0.003
    k = (q[:, 1] < -0.05)
    c = mix(c, np.array([232, 150, 122]) / 255 * (0.55 + 0.5 * lt[:, None]), st(0.0045, 0.002, dd) * k * 0.55)
    c = mix(c, c * 0.6, st(0.004, 0.002, np.abs(dd - 0.0065)) * k * 0.35)
# 臉
HC = v((0, -0.005, 1.845))
h = (q - HC) / 1.08
face = (h[:, 1] < -0.03) & (np.abs(h[:, 2]) < 0.14)


def blob(x, zz, rx, rz, rot=0.0):
    dx, dz = h[:, 0] - x, h[:, 2] - zz
    ca, sa = np.cos(rot), np.sin(rot)
    return np.sqrt(((dx * ca + dz * sa) / rx) ** 2 + ((-dx * sa + dz * ca) / rz) ** 2)


c = mix(c, np.array([70, 28, 26]) / 255, st(1.25, 0.5, blob(0.034, -0.008, 0.028, 0.016)) * face * 0.75)
c = mix(c, np.array([236, 222, 200]) / 255, st(1.08, 0.88, blob(0.034, -0.012, 0.0150, 0.0066, 0.10)) * face)
c = mix(c, np.array([58, 34, 22]) / 255, st(1.1, 0.9, blob(0.032, -0.0115, 0.0064, 0.0068)) * face)
c = mix(c, np.array([30, 14, 12]) / 255, st(1.1, 0.8, blob(0.034, -0.0045, 0.0185, 0.0026, 0.10)) * face)
c = mix(c, np.array([255, 250, 235]) / 255, st(1.2, 0.8, blob(0.0345, -0.0095, 0.0017, 0.0017)) * face)
c = mix(c, np.array([48, 26, 18]) / 255, st(1.15, 0.7, blob(0.033, 0.0135, 0.027, 0.0068, 0.26) + (fi - 0.5) * 0.5) * face * 0.95)
c = mix(c, np.array([140, 62, 50]) / 255 * (0.6 + 0.5 * lt[:, None]), st(1.1, 0.8, blob(0, -0.072, 0.025, 0.010)) * face * 0.85)
c = mix(c, np.array([44, 16, 16]) / 255, st(1.2, 0.6, blob(0, -0.0715, 0.024, 0.0022)) * face)
c = mix(c, c * 0.45, ft * st(0.010, 0.001, bd))
CB = c
# 繃帶
s = lab == 1
ph = (q[:, 2] + 0.10 * 0.35 * np.sin(np.arctan2(q[:, 1], q[:, 0] - 0.18))) / 0.040
edge = np.abs((ph % 1) - 0.0)
edge = np.minimum(edge, 1 - edge)
t = 0.10 + 0.72 * lt * (0.4 + 0.6 * A) + 0.12 * (stk - 0.5) + 0.12 * (fi - 0.5) + 0.12 * st(0.2, 0.5, (ph % 1)) - 0.30 * st(0.14, 0.02, edge)
c = ramp(t, [(0, (54, 34, 30)), (0.3, (120, 88, 62)), (0.55, (184, 150, 108)), (0.8, (226, 200, 156)), (1, (250, 236, 206))])
c = mix(c, np.array([132, 92, 58]) / 255 * (0.5 + 0.6 * lt[:, None]), 0.6 * st(0.48, 0.70, bl) + 0.35 * st(0.24, 0.12, q[:, 2]))
CB[s] = c[s]
# 涼鞋皮
s = lab == 2
t = 0.12 + 0.66 * lt * (0.45 + 0.55 * A) + 0.05 * cav + 0.18 * (stk - 0.5) - 0.34 * st(-0.006, -0.001, bd)
c = ramp(t, [(0, (30, 14, 12)), (0.35, (86, 44, 26)), (0.6, (136, 78, 42)), (0.85, (186, 122, 70)), (1, (226, 172, 112))])
CB[s] = c[s]
# 頭髮鬍子
s = lab == 4
hs = fbm(np.stack([np.arctan2(q[:, 0], q[:, 2] - 1.80) * 22, q[:, 1] * 10, q[:, 2] * 14], 1), 3)
t = 0.08 + 0.46 * lt * (0.5 + 0.5 * A) + 0.12 * cav + 0.62 * (hs - 0.5)
c = ramp(t, [(0, (18, 9, 10)), (0.35, (46, 26, 20)), (0.6, (84, 50, 32)), (0.85, (130, 84, 50)), (1, (170, 120, 76))])
CB[s] = c[s]
# 圍巾（隊伍色）
s = lab == 3
t = 0.10 + 0.72 * lt * (0.45 + 0.55 * A) + 0.16 * cav + 0.10 * cav2 + 0.22 * (stroke2[sk] - 0.5)
g = np.interp(t, [0, 0.25, 0.5, 0.75, 1], [0.16, 0.34, 0.60, 0.86, 1.0])
CB[s] = g[s, None]
tb = np.zeros(len(q))
tb[s] = 1
col[sk], team[sk] = CB, tb

# ---------------- 護甲 ----------------
s_, t_, hw, Ln = PR[:, 0], PR[:, 1], PR2[:, 0], PR2[:, 1]
lt = light(N)


def metal(n, extra, shadow=1.0):
    """青銅：上面亮、中間一條暗帶、下面有暖色反光"""
    nz = n @ L
    base = np.interp(nz, [-1, -0.45, -0.05, 0.25, 0.55, 0.82, 1.0], [0.24, 0.13, 0.20, 0.32, 0.44, 0.58, 0.68])
    t = base * (0.45 + 0.55 * ao) * shadow + extra
    return ramp(t, [(0, (36, 16, 18)), (0.18, (84, 40, 26)), (0.38, (146, 80, 32)), (0.58, (198, 126, 44)),
                    (0.76, (236, 182, 82)), (0.90, (252, 224, 140)), (1, (255, 246, 206))])


def leather(extra, dark=1.0):
    t = (0.10 + 0.70 * lt * (0.40 + 0.60 * ao)) * dark + extra
    return ramp(t, [(0, (28, 12, 12)), (0.25, (72, 34, 22)), (0.5, (122, 66, 36)), (0.75, (170, 104, 56)), (1, (222, 162, 100))])


dents = 0.16 * (blot - 0.5) + 0.12 * (stroke - 0.5) + 0.08 * (fine - 0.5)
scr = st(0.80, 0.90, fbm(P * np.array([150, 30, 60]) + 9, 2))  # 刮痕


def studs(s, t, r, c, seed=0):
    """一排鉚釘：回傳加了鉚釘的顏色。s,t 是以鉚釘中心為原點的座標"""
    d = np.hypot(s, t)
    c = mix(c, np.array([26, 12, 12]) / 255, st(r * 1.55, r * 1.0, np.hypot(s, t - r * 0.35)) * 0.75)
    sh = np.clip(0.62 - t / r * 0.42 - np.abs(s) / r * 0.10, 0, 1)
    b = ramp(sh, [(0, (96, 48, 26)), (0.5, (208, 138, 54)), (0.85, (252, 218, 130)), (1, (255, 246, 210))])
    return mix(c, b, st(r * 1.08, r * 0.88, d))


# 肩甲
k = M == MATS["bronze"]
e = np.minimum(np.minimum(hw - np.abs(s_), t_), Ln - t_)
big = Ln > 0.25
low = Ln < 0.150
rimw = np.where(big, 0.026, 0.020)
c = metal(N, dents - 0.10 * scr)
pat = st(0.56, 0.74, fbm(P * 17 + 21, 3))
c = mix(c, np.array([66, 104, 78]) / 255 * (0.35 + 0.9 * lt[:, None]), pat * 0.42)  # 銅綠
rim = metal(N, 0.20 + dents * 0.6)
c = mix(c, c * 0.42, st(rimw + 0.020, rimw, e) * 0.9)
c = mix(c, rim, st(rimw + 0.0015, rimw - 0.0015, e))
c = mix(c, np.array([60, 28, 20]) / 255, st(0.0022, 0.0008, np.abs(e - rimw)))
# 大片上的兩道凸稜
for z0 in (0.118, 0.238):
    d_ = t_ - z0
    kk = big & (e > 0.03)
    c = mix(c, c * 0.45, st(0.008, 0.002, np.abs(d_ - 0.008)) * kk * 0.9)
    c = mix(c, np.clip(c * 1.35 + 0.08, 0, 1), st(0.006, 0.002, np.abs(d_)) * kk * 0.9)
# 最下片刷隊伍色
en = (low & (e > rimw)) | (big & (t_ > 0.133) & (t_ < 0.234) & (e > rimw + 0.004))
tv = np.clip(0.10 + 0.74 * lt * (0.5 + 0.5 * ao) + dents - 0.25 * st(rimw + 0.012, rimw, e) - 0.22 * big * st(0.018, 0.004, np.minimum(np.abs(t_ - 0.133), np.abs(t_ - 0.234))), 0, 1)
kk = k & en & (scr < 0.5)
c[kk] = np.interp(tv, [0, 0.3, 0.6, 1], [0.14, 0.38, 0.74, 1.0])[kk, None]
team[kk] = 1
pitch = np.where(big, 0.085, 0.075)
ss = (s_ + pitch / 2) % pitch - pitch / 2
yy = np.where(big, t_ - (Ln - 0.013), t_ - (Ln - 0.010))
near = np.abs(s_) < hw - 0.02
c2 = studs(np.where(near, ss, 1), yy, 0.0078, c)
col[k], team[k] = c2[k], (team * (np.hypot(ss, yy) > 0.012))[k]

# 皮帶
k = M == MATS["belt"]
c = leather(dents * 1.1 + 0.02)
e = 0.06 - np.abs(s_)
c = mix(c, c * 0.45, st(0.004, 0.001, np.abs(e - 0.016)))
c = mix(c, np.clip(c * 1.5 + 0.05, 0, 1), st(0.005, 0.001, np.abs(e - 0.006)) * 0.7)
ss = (t_ + 0.03) % 0.075 - 0.0375
c = studs(np.where(t_ > 0.06, ss, 1), s_, 0.0135, c)
col[k] = c[k]
k = M == MATS["buckle"]
r = s_
c = metal(N, 0.10 + dents)
c = mix(c, np.array([44, 18, 18]) / 255, st(0.006, 0.002, np.abs(r - 0.055)) * 0.9)
x_, z_ = P[:, 0], P[:, 2] - 1.036  # 扣環上的原創圖樣：太陽放射線
a_ = np.arctan2(x_, z_)
ray = st(0.25, 0.55, np.cos(a_ * 10)) * st(0.050, 0.045, r) * st(0.016, 0.021, r)
c = mix(c, c * 0.5, ray * 0.85)
c = studs(np.hypot(x_, z_), -z_ * 0 + 0.0, 0.015, c) if False else mix(c, np.clip(c * 1.4 + 0.1, 0, 1), st(0.016, 0.012, r))
col[k] = c[k]

# 皮條裙
k = M == MATS["strip"]
e = np.minimum(hw - np.abs(s_), Ln - t_)
c = leather(dents * 1.2 + 0.05 - 0.12 * st(0.10, 0.0, t_))
c = mix(c, c * 0.38, st(0.005, 0.001, np.abs(e - 0.012)) * 0.9)
c = mix(c, np.clip(c * 1.6 + 0.06, 0, 1), st(0.006, 0.0015, np.abs(e - 0.005)) * 0.85)
ss = (t_ - 0.035) % 0.075 - 0.0375
c = studs(s_, np.where((t_ > 0.03) & (t_ < 0.27), ss, 1), 0.0135, c)
tip = st(Ln - 0.056, Ln - 0.050, t_)
c = mix(c, metal(N, 0.10 + dents), tip)
c = mix(c, np.array([40, 18, 16]) / 255, st(0.003, 0.001, np.abs(t_ - (Ln - 0.054))))
col[k] = c[k]

k = M == MATS["under"]
t = 0.04 + 0.42 * lt * ao + 0.3 * (stroke - 0.5)
col[k] = ramp(t, [(0, (22, 10, 14)), (0.4, (70, 36, 32)), (1, (130, 84, 62))])[k]

# 前後布
k = M == MATS["cloth"]
fold = np.cos(np.abs(s_) / hw * 7.5 + 0.6 * np.sin(t_ * 9)) * (0.35 + 0.65 * st(0, 0.3, t_))
t = 0.34 + 0.36 * lt * (0.45 + 0.55 * ao) + 0.16 * fold + 0.26 * (stroke - 0.5) - 0.16 * st(0.10, 0, t_)
g = np.interp(t, [0, 0.25, 0.5, 0.75, 1], [0.14, 0.32, 0.60, 0.88, 1.0])
c = np.repeat(g[:, None], 3, 1)
e = np.minimum(hw - np.abs(s_), Ln + 0.005 - t_)
trim = st(0.0165, 0.0150, e)
gold = ramp(np.clip(t + 0.12, 0, 1), [(0, (70, 34, 22)), (0.4, (168, 104, 38)), (0.75, (238, 188, 86)), (1, (255, 240, 180))])
c = mix(c, c * 0.5, st(0.026, 0.016, e) * 0.7)
c = mix(c, gold, trim)
c = mix(c, c * np.array([0.8, 0.72, 0.6]), 0.4 * st(0.36, 0.5, t_) * st(0.4, 0.6, blot))
col[k], team[k] = c[k], (1 - trim)[k]

# 護腕：皮底，外側一片青銅
k = M == MATS["bracer"]
flen = float(np.linalg.norm(v(WRIST) - v(ELBOW)))
tt = t_ / flen
c = leather(dents * 1.2)
for z0 in (0.36, 0.55, 0.74):
    c = mix(c, c * 0.40, st(0.020, 0.006, np.abs(tt - z0 - 0.030)) * 0.8)
    c = mix(c, np.clip(c * 1.5 + 0.05, 0, 1), st(0.022, 0.006, np.abs(tt - z0)) * 0.7)
pe = np.minimum(0.115 - np.abs(s_), np.minimum(tt - 0.20, 0.90 - tt) * flen)
plate = metal(N, 0.02 + dents - 0.08 * scr)
plate = mix(plate, metal(N, 0.20), st(0.014, 0.012, pe))
plate = mix(plate, plate * 0.4, st(0.0035, 0.001, np.abs(pe - 0.0155)))
c = mix(c, c * 0.35, st(-0.010, 0.0, pe))
c = mix(c, plate, st(-0.001, 0.001, pe))
ends = np.maximum(st(0.245, 0.235, tt), st(0.865, 0.875, tt))
c = mix(c, metal(N, 0.14 + dents), ends)
c = mix(c, c * 0.4, st(0.012, 0.004, np.minimum(np.abs(tt - 0.25), np.abs(tt - 0.86))) * 0.8)
col[k] = c[k]

# 斜背帶
k = M == MATS["strap"]
c = leather(dents * 1.2 + 0.04)
e = 0.034 - np.abs(s_)
c = mix(c, c * 0.4, st(0.0035, 0.001, np.abs(e - 0.009)))
c = mix(c, np.clip(c * 1.6 + 0.08, 0, 1), st(0.0022, 0.001, np.abs(e - 0.005)) * ((t_ * 55) % 1 > 0.4))
ss = t_ % 0.14 - 0.07
c = studs(ss, s_, 0.012, c)
col[k] = c[k]

# 頭盔
k = M == MATS["helmet"]
c = metal(N, dents + 0.02 - 0.10 * scr)
c = mix(c, np.array([66, 104, 78]) / 255 * (0.35 + 0.9 * lt[:, None]), pat * 0.30)
dome, cheek, hold = t_ < 0.3, (t_ >= 0.3) & (t_ < 0.8), t_ > 1.5
c = mix(c, metal(N, 0.20 + dents * 0.5), st(0.168, 0.174, t_) * dome)
c = mix(c, np.array([44, 20, 18]) / 255, st(0.006, 0.002, np.abs(t_ - 0.166)) * dome)
az = s_ / 0.4 * 180
for a0 in (28, 62, 98, 134):  # 盔頂的稜線
    dd = np.abs(az - a0) * np.clip(t_, 0.02, 1) * 0.045
    c = mix(c, c * 0.5, st(0.010, 0.003, np.abs(dd - 0.0)) * dome * (t_ < 0.16) * 0.55)
ss = (s_ + 0.025) % 0.05 - 0.025
c = studs(ss, np.where(dome, t_ - 0.187, 1), 0.0062, c)
e = np.minimum(0.05 - np.abs(s_), 0.652 - t_)
c = mix(c, metal(N, 0.22), st(0.013, 0.011, e) * cheek)
c = mix(c, c * 0.4, st(0.004, 0.001, np.abs(e - 0.014)) * cheek)
c = mix(c, metal(N, 0.05), hold.astype(float))
col[k] = c[k]

# 刷毛冠
k = M == MATS["crest"]
br = fbm(np.stack([t_ * 170, s_ * 3.0, P[:, 0] * 40], 1), 2)
t = 0.26 + 0.42 * s_ * (0.5 + 0.5 * lt) + 0.62 * (br - 0.5) + 0.10 * lt
g = np.interp(t, [0, 0.25, 0.5, 0.75, 1], [0.12, 0.32, 0.60, 0.88, 1.0])
col[k], team[k] = np.repeat(g[:, None], 3, 1)[k], 1.0

# ---------------- 大劍 ----------------
k = M == MATS["blade"]
xf, y = np.abs(s_), t_
wob = 0.05 * (fbm(np.stack([y * 26, y * 0 + 2, y * 0], 1), 3) - 0.5)
nick = st(0.80, 0.86, fbm(np.stack([y * 38, y * 0 + 7, y * 0], 1), 2))
core = 0.34 + 0.24 * (fbm(np.stack([xf * 14, y * 7, y * 0], 1), 3) - 0.3) + 0.20 * (fbm(np.stack([xf * 40, y * 70, y * 0], 1), 2) - 0.5)
core += 0.10 * st(0.35, 0.0, xf) + 0.10 * st(0.2, 1.2, y)
c = ramp(core, [(0, (26, 26, 40)), (0.35, (66, 72, 94)), (0.6, (112, 122, 144)), (0.85, (172, 184, 200)), (1, (226, 234, 240))])
bev = 0.70 + 0.35 * (fbm(np.stack([xf * 8, y * 30, y * 0 + 4], 1), 3) - 0.5) + 0.16 * np.sin(y * 9 + 1.0)
cb = ramp(bev, [(0, (70, 78, 104)), (0.4, (142, 156, 180)), (0.7, (206, 218, 228)), (1, (255, 255, 250))])
bnd = 0.62 + wob
c = mix(c, cb, st(bnd - 0.012, bnd + 0.012, xf))
c = mix(c, np.array([22, 20, 34]) / 255, st(0.05, 0.012, np.abs(xf - bnd + 0.035)) * 0.85)
c = mix(c, np.array([255, 255, 255]) / 255, st(0.030, 0.008, np.abs(xf - bnd - 0.025)) * 0.55)
c = mix(c, np.array([255, 255, 252]) / 255, st(0.90, 0.97, xf) * 0.85)
c = mix(c, np.array([54, 58, 80]) / 255, nick * st(0.80, 0.94, xf) * 0.9)
# 血槽
fu = st(0.17, 0.13, xf) * st(1.02, 0.94, y) * st(0.02, 0.05, y)
c = mix(c, np.array([24, 22, 38]) / 255, fu * 0.80)
c = mix(c, np.array([190, 200, 214]) / 255, st(0.030, 0.008, np.abs(xf - 0.175)) * st(1.02, 0.94, y) * 0.75)
rust = st(0.60, 0.78, fbm(np.stack([xf * 9, y * 12, y * 0 + 30], 1), 3))
c = mix(c, np.array([128, 74, 44]) / 255, rust * 0.40 * st(0.95, 0.5, xf))
c = c * (0.62 + 0.38 * st(0.0, 0.12, y))[:, None]
col[k] = c[k]

Ls = unit((0.25, 0.55, 0.80))


def metal_s(extra):
    nz = N @ Ls
    t = np.interp(nz, [-1, 0, 0.4, 0.8, 1], [0.15, 0.32, 0.52, 0.78, 0.9]) + extra
    return ramp(t, [(0, (36, 16, 18)), (0.18, (84, 40, 26)), (0.38, (146, 80, 32)), (0.58, (198, 126, 44)),
                    (0.76, (236, 182, 82)), (0.90, (252, 224, 140)), (1, (255, 246, 206))])


k = M == MATS["guard"]
c = metal_s(dents)
c = mix(c, c * 0.4, st(0.006, 0.002, np.abs(t_ - 0.050)) + st(0.006, 0.002, np.abs(t_ - 0.150)))
c = mix(c, np.clip(c * 1.3 + 0.08, 0, 1), st(0.006, 0.002, np.abs(t_ - 0.058)) + st(0.006, 0.002, np.abs(t_ - 0.158)))
col[k] = c[k]
k = M == MATS["grip"]
w = ((P[:, 1] + 0.35 * np.arctan2(P[:, 2], P[:, 0]) * 0.045) / 0.034) % 1
t = 0.30 + 0.34 * np.sin(w * np.pi) + 0.24 * (fine - 0.5) + 0.12 * (N @ Ls) - 0.45 * st(0.10, 0.02, np.minimum(w, 1 - w))
col[k] = ramp(t, [(0, (24, 10, 12)), (0.3, (76, 32, 24)), (0.6, (136, 66, 38)), (0.85, (190, 114, 64)), (1, (230, 168, 108))])[k]
k = M == MATS["pommel"]
c = metal_s(dents + 0.04)
c = mix(c, c * 0.4, st(0.006, 0.002, np.abs(P[:, 1] + 0.350)))
col[k] = c[k]

# ---------------- 收尾：稍微提高飽和、寫檔、填滿縫隙 ----------------
nt = team < 0.5
lum = col @ np.array([0.3, 0.59, 0.11])
col[nt] = np.clip(lum[nt, None] + (col[nt] - lum[nt, None]) * 1.12, 0, 1)
img = np.zeros((S, S, 3))
img[on] = col
msk = np.zeros((S, S))
msk[on] = team
_, (iy, ix) = distance_transform_edt(~on, return_indices=True)
img, msk = img[iy, ix], msk[iy, ix]
os.makedirs(OUT, exist_ok=True)
im = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS)
im.save(OUT + "/gladiator_base.png")
mk = Image.fromarray((np.clip(msk, 0, 1) * 255 + 0.5).astype(np.uint8)).resize((1024, 1024), Image.BOX)
mk.save(OUT + "/gladiator_mask.png")
print("PAINT DONE")
