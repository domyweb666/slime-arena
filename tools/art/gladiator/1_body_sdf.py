"""第一步：用距離場堆出肌肉身體（左半邊），輸出高模與體積資料。

用法：python 1_body_sdf.py
輸出（WORK）：body_half.npz（verts, faces）、body_vol.npz（各材質的距離場，畫貼圖時取法線與凹凸）
"""
import numpy as np
from skimage import measure
from common import *

VOX = 0.005
XS = np.arange(0.0, 0.98, VOX)
YS = np.arange(-0.32, 0.27, VOX)
ZS = np.arange(-0.02, 2.06, VOX)
X, Y, Z = np.meshgrid(XS, YS, ZS, indexing="ij", sparse=False)
X = X.astype(np.float32)
Y = Y.astype(np.float32)
Z = Z.astype(np.float32)


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def ssub(a, b, k):
    return -smin(-a, b, k)


def cone(a, b, r1, r2):
    a, b = v(a), v(b)
    d = b - a
    l2 = d.dot(d)
    t = ((X - a[0]) * d[0] + (Y - a[1]) * d[1] + (Z - a[2]) * d[2]) / l2
    t = np.clip(t, 0, 1).astype(np.float32)
    dx = X - a[0] - t * d[0]
    dy = Y - a[1] - t * d[1]
    dz = Z - a[2] - t * d[2]
    return np.sqrt(dx * dx + dy * dy + dz * dz) - (r1 + (r2 - r1) * t)


def basis(ax, up=(0, -1, 0)):
    """第一軸 = ax，第二軸盡量朝 up。"""
    e1 = unit(ax)
    u = v(up)
    e2 = unit(u - e1 * u.dot(e1))
    return np.stack([e1, e2, np.cross(e1, e2)])


def ell(c, r, B=None):
    c = v(c)
    dx, dy, dz = X - c[0], Y - c[1], Z - c[2]
    if B is not None:
        dx, dy, dz = (B[i][0] * dx + B[i][1] * dy + B[i][2] * dz for i in range(3))
    k0 = np.sqrt((dx / r[0]) ** 2 + (dy / r[1]) ** 2 + (dz / r[2]) ** 2)
    k1 = np.sqrt((dx / r[0] ** 2) ** 2 + (dy / r[1] ** 2) ** 2 + (dz / r[2] ** 2) ** 2) + 1e-6
    return (k0 * (k0 - 1.0) / k1).astype(np.float32)


def lerp(a, b, t):
    return v(a) + (v(b) - v(a)) * t


# ---------------- 軀幹 ----------------
d = ell((0, 0.005, 1.385), (0.222, 0.150, 0.235))
d = smin(d, ell((0, 0.0, 1.13), (0.158, 0.116, 0.20)), 0.06)
d = smin(d, ell((0, 0.015, 0.97), (0.175, 0.135, 0.125)), 0.05)
d = smin(d, cone((0.205, 0.045, 1.46), (0.125, 0.045, 1.14), 0.080, 0.050), 0.07)  # 闊背
d = smin(d, ell((0.115, 0.105, 1.47), (0.125, 0.065, 0.14)), 0.05)  # 上背
d = smin(d, cone((0.05, 0.12, 1.02), (0.055, 0.125, 1.33), 0.042, 0.05), 0.03)  # 豎脊
d = smin(d, cone((0.03, 0.045, 1.69), (0.25, 0.03, 1.585), 0.062, 0.062), 0.05)  # 斜方
d = smin(d, cone((0, 0.02, 1.58), (0, 0.0, 1.76), 0.088, 0.080), 0.03)  # 頸
B = basis((1, 0.22, 0.10), (0, -1, 0.10))
pec = ell((0.108, -0.092, 1.455), (0.125, 0.062, 0.092), B)
pec = smin(pec, cone((0.06, -0.092, 1.50), (0.27, -0.035, 1.535), 0.052, 0.055), 0.05)
pec = smin(pec, cone((0.05, -0.108, 1.415), (0.165, -0.085, 1.425), 0.040, 0.042), 0.03)
d = smin(d, pec, 0.016)  # 胸大肌
for i, z in enumerate((1.292, 1.212, 1.132)):
    d = smin(d, ell((0.046, -0.112 + 0.004 * i, z), (0.050, 0.024, 0.039)), 0.014)  # 腹肌
d = smin(d, ell((0.122, -0.030, 1.13), (0.055, 0.090, 0.17)), 0.04)  # 外斜肌
for i in range(3):  # 前鋸肌
    d = smin(d, ell((0.176 - 0.012 * i, -0.075 + 0.01 * i, 1.345 - 0.05 * i), (0.020, 0.045, 0.017)), 0.026)
d = smin(d, ell((0.095, 0.085, 0.93), (0.10, 0.095, 0.105)), 0.04)

# ---------------- 手臂 ----------------
sh, el, wr = v(UPPERARM), v(ELBOW), v(WRIST)
arm = ell(sh + v((0.022, 0, 0.008)), (0.145, 0.118, 0.118), basis(el - sh))  # 三角肌
arm = smin(arm, cone(sh, el, 0.082, 0.064), 0.03)
Bu = basis(el - sh)
arm = smin(arm, ell(lerp(sh, el, 0.62) + v((0, -0.036, 0.012)), (0.115, 0.062, 0.062), Bu), 0.014)  # 二頭
arm = smin(arm, ell(lerp(sh, el, 0.55) + v((-0.01, 0.042, -0.008)), (0.130, 0.060, 0.064), Bu), 0.016)  # 三頭
Bf = basis(wr - el)
arm = smin(arm, cone(el, wr, 0.068, 0.055), 0.03)
arm = smin(arm, ell(lerp(el, wr, 0.30) + v((0.012, -0.012, 0.012)), (0.130, 0.074, 0.072), Bf), 0.02)
arm = smin(arm, ell(lerp(el, wr, 0.30) + v((-0.014, 0.012, -0.012)), (0.120, 0.064, 0.066), Bf), 0.02)

# 手：握拳
D, H, P, K = HAND_D, HAND_H, HAND_P, HAND_K
hand = cone(wr - D * 0.01, wr + D * 0.05 * K, 0.054, 0.052)
palmB = np.stack([D, H, P])
hand = smin(hand, ell(wr + D * 0.072 * K - P * 0.006 * K, (0.062 * K, 0.058 * K, 0.034 * K), palmB), 0.02)
for i in range(4):
    off = H * (1.5 - i) * 0.0268 * K
    r = (0.0165, 0.0175, 0.017, 0.015)[i] * K
    k0 = wr + D * 0.108 * K - P * 0.012 * K + off
    k1 = GRIP + D * 0.052 * K + P * 0.000 * K + off
    k2 = GRIP + D * 0.030 * K + P * 0.040 * K + off
    k3 = GRIP - D * 0.012 * K + P * 0.040 * K + off
    f = smin(smin(cone(k0, k1, r * 1.08, r), cone(k1, k2, r, r), 0.004), cone(k2, k3, r, r * 0.9), 0.004)
    hand = smin(hand, f, 0.007)
t0 = wr + D * 0.035 * K + H * 0.045 * K + P * 0.012 * K
t1 = GRIP + H * 0.058 * K - D * 0.012 * K + P * 0.030 * K
t2 = GRIP + H * 0.040 * K + D * 0.018 * K + P * 0.058 * K
hand = smin(hand, smin(cone(t0, t1, 0.024 * K, 0.019 * K), cone(t1, t2, 0.019 * K, 0.017 * K), 0.006), 0.012)
arm = smin(arm, hand, 0.015)
d = smin(d, arm, 0.035)

# ---------------- 腿 ----------------
hp, kn, an = v(UPPERLEG), v(KNEE), v(ANKLE)
leg = cone(hp, kn, 0.115, 0.074)
Bt = basis(kn - hp)
leg = smin(leg, ell(lerp(hp, kn, 0.48) + v((0.02, -0.040, 0)), (0.19, 0.080, 0.085), Bt), 0.03)
leg = smin(leg, ell(lerp(hp, kn, 0.80) + v((-0.030, -0.035, 0)), (0.07, 0.040, 0.040), Bt), 0.02)
leg = smin(leg, ell(lerp(hp, kn, 0.80) + v((0.032, -0.030, 0.02)), (0.08, 0.040, 0.040), Bt), 0.02)
leg = smin(leg, ell(lerp(hp, kn, 0.5) + v((0, 0.05, 0)), (0.17, 0.055, 0.07), Bt), 0.03)
leg = smin(leg, ell(kn + v((0, -0.043, 0.0)), (0.042, 0.032, 0.042)), 0.015)  # 膝蓋
Bc = basis(an - kn)
leg = smin(leg, cone(kn, an, 0.066, 0.050), 0.03)
leg = smin(leg, ell(lerp(kn, an, 0.32) + v((0.002, 0.040, 0)), (0.150, 0.066, 0.076), Bc), 0.03)
# 腳（放大）
foot = cone((0.195, 0.062, 0.050), (0.212, -0.125, 0.048), 0.050, 0.056)
foot = smin(foot, cone(an, (0.208, -0.09, 0.055), 0.052, 0.045), 0.04)
foot = smin(foot, ell((0.214, -0.13, 0.035), (0.066, 0.075, 0.034)), 0.02)
for i, (tx, ty, tr) in enumerate(((0.175, -0.232, 0.026), (0.203, -0.236, 0.021), (0.227, -0.226, 0.0195),
                                  (0.248, -0.210, 0.018), (0.266, -0.190, 0.016))):
    foot = smin(foot, cone((tx * 0.6 + 0.085, -0.15, 0.036), (tx, ty, 0.030), tr, tr), 0.006)
foot = np.maximum(foot, 0.014 - Z)
leg = smin(leg, foot, 0.025)
d = smin(d, leg, 0.03)

# ---------------- 頭 ----------------
HC = v((0, -0.005, 1.845))


def hp_(x, y, z):  # 頭部座標：以頭中心為原點，整顆放大 1.08
    return HC + v((x, y, z)) * 1.08


s = 1.08
head = ell(hp_(0, 0.012, 0.02), (0.082 * s, 0.103 * s, 0.108 * s))
head = smin(head, ell(hp_(0, -0.035, -0.065), (0.068 * s, 0.070 * s, 0.062 * s)), 0.03)
head = smin(head, cone(hp_(0, -0.075, -0.108), hp_(0.022, -0.070, -0.106), 0.026, 0.024), 0.02)  # 下巴
head = smin(head, cone(hp_(0.055, 0.0, -0.055), hp_(0.046, -0.045, -0.090), 0.024, 0.024), 0.02)  # 下頜角
head = smin(head, cone(hp_(0.0, -0.097, 0.012), hp_(0.052, -0.078, 0.020), 0.017, 0.015), 0.012)  # 眉骨
head = smin(head, cone(hp_(0.050, -0.070, -0.028), hp_(0.068, -0.030, -0.018), 0.017, 0.014), 0.014)  # 顴骨
head = ssub(head, ell(hp_(0.034, -0.103, -0.010), (0.021, 0.017, 0.013)), 0.010)  # 眼窩
head = smin(head, ell(hp_(0.033, -0.082, -0.011), (0.017, 0.015, 0.012)), 0.003)  # 眼球
head = smin(head, cone(hp_(0, -0.098, 0.005), hp_(0, -0.124, -0.038), 0.010, 0.015), 0.008)  # 鼻
head = smin(head, ell(hp_(0.013, -0.108, -0.042), (0.010, 0.012, 0.009)), 0.006)
head = smin(head, ell(hp_(0, -0.099, -0.066), (0.026, 0.012, 0.007)), 0.005)  # 上唇
head = smin(head, ell(hp_(0, -0.098, -0.077), (0.021, 0.012, 0.007)), 0.004)
head = smin(head, ell(hp_(0.084, 0.012, -0.012), (0.012, 0.022, 0.032)), 0.006)  # 耳
d = smin(d, head, 0.022)

# ---------------- 頭髮鬍子 ----------------
hair = ell(hp_(0, 0.020, 0.032), (0.089 * s, 0.109 * s, 0.112 * s))
hair = hair - 0.004 * np.sin(np.arctan2(X, Z - HC[2]) * 15 + 6 * np.sin(Y * 30)) ** 2
front = -(Y - (HC[1] - 0.084)) * 0.8 + (HC[2] + 0.044 - Z) * 0.75  # 髮際線
hair = np.maximum(hair, front * 0.7)
hair = np.maximum(hair, (HC[2] - 0.075 - Z))
side = np.maximum(-(Y - (HC[1] - 0.018)), (HC[2] - 0.0 - Z))
hair = np.maximum(hair, side * 0.7)
beard = smin(ell(hp_(0, -0.052, -0.095), (0.064 * s, 0.062 * s, 0.050 * s)),
             cone(hp_(0.060, -0.006, -0.03), hp_(0.045, -0.055, -0.092), 0.020, 0.026), 0.02)
beard = np.maximum(beard, Z - (HC[2] - 0.055 + 0.9 * np.maximum(0, X - 0.034)))
mouth = ell(hp_(0, -0.118, -0.072), (0.027, 0.03, 0.012))
beard = ssub(beard, mouth, 0.004)
must = cone(hp_(0.004, -0.110, -0.055), hp_(0.034, -0.090, -0.076), 0.010, 0.009)
hair = np.minimum(hair, np.minimum(beard, must))

# ---------------- 布圍巾 ----------------
ang = np.arctan2(Y - 0.015, X)
rr = np.sqrt((X / 1.06) ** 2 + ((Y - 0.015) / 0.95) ** 2)
scarf = None
for i, (R, zc, r, ph) in enumerate(((0.118, 1.665, 0.040, 0.4), (0.146, 1.628, 0.046, 1.7), (0.120, 1.612, 0.05, 2.6))):
    zz = zc - 0.030 * np.clip(-np.sin(ang), -1, 1) + 0.008 * np.sin(ang * 3 + ph)
    RR = R + 0.006 * np.sin(ang * 5 + ph * 2)
    t = np.sqrt((rr - RR) ** 2 + (Z - zz) ** 2) - r * (1 + 0.10 * np.sin(ang * 4 + ph))
    scarf = t if scarf is None else smin(scarf, t, 0.010)
scarf = scarf.astype(np.float32)

# ---------------- 綁腿、涼鞋 ----------------
ax = (Z - kn[2]) / (an[2] - kn[2])
wob = 0.0035 * np.abs(np.sin((Z + 0.10 * np.sin(np.arctan2(Y, X - 0.18)) * 0.35) * np.pi / 0.040))
wrap = leg - 0.009 - wob
wrap = np.maximum(wrap, Z - (0.435 + 0.010 * np.sin(np.arctan2(Y, X - 0.18) + 1)))
wrap = np.maximum(wrap, 0.115 - Z)
sole = np.maximum(foot - 0.013, Z - 0.030)
sole = np.maximum(sole, -Z)
sandal = np.maximum(sole, -0.155 - 0.0 * Y - 1)
for y0, w in ((-0.155, 0.017), (-0.085, 0.016), (-0.015, 0.016)):
    band = np.abs(Y - y0 + (Z - 0.05) * 0.35) - w
    sandal = np.minimum(sandal, np.maximum(foot - 0.009, band))
sandal = np.minimum(sandal, np.maximum(foot - 0.009, np.maximum(np.abs(Z - 0.112 - 0.1 * (Y - 0.03)) - 0.016, 0.0 * Z - 1)))
sandal = np.minimum(sandal, np.maximum(foot - 0.009, 0.040 - Y))  # 腳跟

fields = dict(skin=d, wrap=wrap, sandal=sandal, scarf=scarf, hair=hair)
total = np.minimum.reduce(list(fields.values()))
# 給低模用的形狀：涼鞋帶子、繃帶紋路太細會變成一堆小洞，減面減不掉，改用包厚一點的光滑外形
from scipy.ndimage import gaussian_filter
smooth_wrap = np.maximum(np.maximum(leg - 0.011, Z - 0.435), 0.09 - Z)
smooth_foot = np.maximum(np.maximum(smin(foot, leg, 0.02) - 0.005, Z - 0.13), -Z)
geo = np.minimum.reduce([d, scarf, hair, smooth_wrap, smooth_foot])
geo = np.pad(geo, ((6, 0), (0, 0), (0, 0)), mode="reflect")
geo = gaussian_filter(geo, 1.1)[6:]
verts, faces, _, _ = measure.marching_cubes(geo, 0.0, spacing=(VOX,) * 3)
verts += np.array([XS[0], YS[0], ZS[0]])
# 只留最大的一塊
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components
n = len(verts)
g = sp.coo_matrix((np.ones(len(faces)), (faces[:, 0], faces[:, 1])), shape=(n, n)) + \
    sp.coo_matrix((np.ones(len(faces)), (faces[:, 1], faces[:, 2])), shape=(n, n))
_, lab = connected_components(g, directed=False)
big = np.bincount(lab).argmax()
faces = faces[lab[faces[:, 0]] == big]
used = np.unique(faces)
rm = -np.ones(n, int)
rm[used] = np.arange(len(used))
verts, faces = verts[used], rm[faces]
np.savez(WORK + "/body_half.npz", verts=verts.astype(np.float32), faces=faces.astype(np.int32))
np.savez(WORK + "/body_vol.npz", origin=(XS[0], YS[0], ZS[0]), vox=VOX,
         **{k: a.astype(np.float16) for k, a in fields.items()})
print("body half", len(verts), len(faces))
