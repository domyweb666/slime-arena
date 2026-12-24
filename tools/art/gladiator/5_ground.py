"""第五步：畫鄉下沙坑的地面（沙、腳印、刮痕、外圈泥土和草）。

用法：python 5_ground.py  ->  WORK/ground.png，涵蓋 x ±26、y -12..+22 公尺
"""
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter
from common import *

X0, X1, Y0, Y1, PPM = -26.0, 26.0, -12.0, 22.0, 78
W, H = int((X1 - X0) * PPM), int((Y1 - Y0) * PPM)
xs = X0 + (np.arange(W) + 0.5) / PPM
ys = Y1 - (np.arange(H) + 0.5) / PPM
X, Y = np.meshgrid(xs.astype(np.float32), ys.astype(np.float32))
rng = np.random.default_rng(11)
LAT = rng.random((256, 256)).astype(np.float32)


def noise(u, w):
    return map_coordinates(LAT, [(w % 256).ravel(), (u % 256).ravel()], order=1, mode="grid-wrap").reshape(u.shape)


def fbm(u, w, o=4):
    s, a, t = 0, 1.0, 0
    for i in range(o):
        s = s + a * noise(u * 2 ** i + 17.3 * i, w * 2 ** i + 5.1 * i)
        t += a
        a *= 0.5
    return s / t


def st(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(t, stops):
    t = np.clip(t, 0, 1)
    c = np.array([s[1] for s in stops], np.float32) / 255
    return np.stack([np.interp(t, [s[0] for s in stops], c[:, i]).astype(np.float32) for i in range(3)], -1)


R = np.hypot(X, Y)
A = np.arctan2(Y, X)
big = fbm(X * 0.30, Y * 0.30, 4)
midn = fbm(X * 1.3 + 40, Y * 1.3, 4)
wx = X + 0.5 * big
rip = np.sin((Y * 5.2 + X * 1.1 + 5.0 * fbm(X * 0.55 + 9, Y * 0.55, 3)) * 1.7)  # 風吹出的波紋
brush = fbm(X * 3.2, Y * 11, 3)
hgt = np.zeros_like(X)  # 小起伏，最後統一打光

# ---- 腳印 ----


def stamp(cx, cy, rad, fn):
    i0, i1 = int((cx - rad - X0) * PPM), int((cx + rad - X0) * PPM) + 1
    j0, j1 = int((Y1 - cy - rad) * PPM), int((Y1 - cy + rad) * PPM) + 1
    i0, j0, i1, j1 = max(i0, 0), max(j0, 0), min(i1, W), min(j1, H)
    if i0 >= i1 or j0 >= j1:
        return
    fn(slice(j0, j1), slice(i0, i1), X[j0:j1, i0:i1] - cx, Y[j0:j1, i0:i1] - cy)


def footprint(cx, cy, ang, depth):
    def f(sj, si, dx, dy):
        u = dx * np.cos(ang) + dy * np.sin(ang)
        w = -dx * np.sin(ang) + dy * np.cos(ang)
        ball = np.sqrt(((u - 0.075) / 0.105) ** 2 + (w / 0.066) ** 2)
        heel = np.sqrt(((u + 0.10) / 0.065) ** 2 + (w / 0.050) ** 2)
        d = np.minimum(ball, heel)
        hgt[sj, si] += depth * (-st(1.05, 0.75, d) + 0.45 * st(1.0, 1.15, d) * st(1.65, 1.25, d))
    stamp(cx, cy, 0.28, f)


for tr in range(21):
    a0, r0 = rng.random() * 6.28, 7.0 * np.sqrt(rng.random())
    px, py, hd = r0 * np.cos(a0), r0 * np.sin(a0), rng.random() * 6.28
    for k in range(rng.integers(7, 18)):
        hd += rng.normal(0, 0.16)
        px += 0.62 * np.cos(hd)
        py += 0.62 * np.sin(hd)
        if np.hypot(px, py) > 7.4:
            break
        sd = 0.13 if k % 2 else -0.13
        footprint(px - np.sin(hd) * sd, py + np.cos(hd) * sd, hd, 0.50 + 0.30 * rng.random())

# ---- 劍拖過的刮痕 ----
for k in range(17):
    r0, a0 = 6.8 * np.sqrt(rng.random()), rng.random() * 6.28
    cx, cy = r0 * np.cos(a0), r0 * np.sin(a0)
    rr, th, span = rng.uniform(1.0, 2.6), rng.random() * 6.28, rng.uniform(0.35, 0.9)
    ox, oy = cx - rr * np.cos(th), cy - rr * np.sin(th)
    wd = rng.uniform(0.030, 0.052)

    def f(sj, si, dx, dy):
        gx, gy = dx + cx - ox, dy + cy - oy
        d = np.abs(np.hypot(gx, gy) - rr)
        an = (np.arctan2(gy, gx) - th + np.pi) % (2 * np.pi) - np.pi
        w = wd * np.clip(1 - np.abs(an / span) ** 2, 0, 1) ** 0.6 + 1e-4
        hgt[sj, si] += 1.1 * (-st(1.0, 0.3, d / w) + 0.5 * st(1.0, 1.2, d / w) * st(2.4, 1.4, d / w)) * (np.abs(an) < span)
    stamp(cx, cy, min(rr * 1.6, 2.4), f)

# 砸出來的淺坑
for cx, cy, rr in ((2.6, 0.9, 0.95), (-4.6, 2.9, 0.75), (-1.2, -4.6, 0.7)):
    def f(sj, si, dx, dy):
        a = np.arctan2(dy, dx)
        d = np.hypot(dx, dy) / rr * (1 + 0.18 * np.sin(a * 7 + cx) + 0.10 * np.sin(a * 13))
        hgt[sj, si] += 1.5 * (-st(0.95, 0.2, d) + 0.7 * st(0.85, 1.05, d) * st(1.5, 1.1, d))
        ray = np.abs(np.sin(a * 4.5 + cx * 3)) ** 14 * st(2.1, 0.9, d) * st(0.7, 1.0, d)
        hgt[sj, si] -= 1.0 * ray
    stamp(cx, cy, rr * 2.2, f)

hgt += 0.34 * rip * st(0.40, 0.62, big) * st(8.3, 7.0, R) + 1.5 * (midn - 0.5)
hgt = gaussian_filter(hgt, 1.1)
gx, gy = np.gradient(hgt, axis=1), -np.gradient(hgt, axis=0)
lit = np.clip((-gx * 0.75 + gy * -0.65) * -3.4, -1, 1) * -1  # 光從右前方來

t = 0.56 + 0.34 * (big - 0.5) + 0.22 * (brush - 0.5) + 0.20 * lit
t += 0.10 * st(6.0, 0.0, R) - 0.30 * st(6.9, 8.3, R)
sand = ramp(t, [(0, (104, 68, 46)), (0.22, (156, 106, 62)), (0.42, (192, 136, 76)), (0.60, (222, 172, 102)),
                (0.80, (242, 206, 138)), (1, (255, 236, 184))])
damp = st(0.60, 0.74, fbm(X * 0.45 + 70, Y * 0.45 + 30, 4))
sand = sand * (1 - damp[..., None] * np.array([0.09, 0.12, 0.13], np.float32))

# ---- 外圈 ----
gt = 0.42 + 0.55 * (fbm(X * 0.8 + 3, Y * 0.8 + 7, 4) - 0.5) + 0.55 * (fbm(X * 7, Y * 2.6, 3) - 0.5)
grass = ramp(gt, [(0, (38, 44, 22)), (0.3, (78, 88, 34)), (0.55, (124, 130, 48)), (0.8, (172, 168, 72)), (1, (212, 200, 104))])
dt = 0.44 + 0.5 * (midn - 0.5) + 0.35 * (brush - 0.5) + 0.10 * lit
dirt = ramp(dt, [(0, (58, 34, 28)), (0.35, (112, 72, 46)), (0.6, (152, 106, 66)), (1, (200, 156, 104))])
path = np.abs(X - 1.6 * np.sin(Y * 0.35)) - 1.7
dm = np.maximum(st(11.6, 9.6, R + 2.2 * (big - 0.5) + 1.2 * (midn - 0.5)), st(0.9, -0.4, path + 1.5 * (midn - 0.5)) * (Y > 0))
out = grass * (1 - dm[..., None]) + dirt * dm[..., None]
# 草叢筆觸
bl = np.zeros_like(X)
br = np.zeros_like(X)
for k in range(5200):
    cx, cy = rng.uniform(X0, X1), rng.uniform(Y0, Y1)
    rc = np.hypot(cx, cy)
    j, i = int((Y1 - cy) * PPM) % H, int((cx - X0) * PPM) % W
    if rc < 8.9 or dm[j, i] > 0.75:
        continue
    n = rng.integers(4, 8)
    ph = rng.random() * 9

    def f(sj, si, dx, dy):
        for q in range(n):
            lean = (q - n / 2) * 0.16 + 0.05 * np.sin(ph + q)
            hh = 0.20 + 0.10 * np.sin(ph * 3 + q * 2)
            v_ = np.clip(dy / hh, 0, 1)
            d = np.abs(dx - lean * dy - (q - n / 2) * 0.022) - 0.016 * (1 - v_)
            m = (d < 0) & (dy > 0) & (dy < hh)
            bl[sj, si] = np.where(m, 1, bl[sj, si])
            br[sj, si] = np.where(m, v_ * 0.8 + 0.12 * (q % 3), br[sj, si])
        sh = st(1.0, 0.2, np.hypot(dx / 0.17, dy / 0.06))
        bl[sj, si] = np.maximum(bl[sj, si], sh * 0.35 * (bl[sj, si] < 0.5))
    stamp(cx, cy, 0.34, f)
tuft = ramp(br, [(0, (44, 50, 22)), (0.4, (98, 108, 38)), (0.75, (162, 164, 62)), (1, (220, 212, 110))])
full = (bl > 0.9)[..., None]
out = np.where(full, tuft, out * (1 - 0.8 * (bl * (bl < 0.9))[..., None]))

k = st(8.25, 8.05, R + 0.25 * (midn - 0.5))[..., None]
img = sand * k + out * (1 - k)
# 小石子
for q in range(300):
    a0 = rng.random() * 6.28
    r0 = rng.choice([rng.uniform(6.6, 8.0), rng.uniform(8.5, 13), rng.uniform(8.5, 13), 7 * np.sqrt(rng.random())])
    cx, cy, s = r0 * np.cos(a0), r0 * np.sin(a0), rng.uniform(0.025, 0.065)

    def f(sj, si, dx, dy):
        d = np.hypot(dx, dy * 1.25) / s * (1 + 0.15 * np.sin(np.arctan2(dy, dx) * 3 + q))
        sh = st(1.7, 0.9, np.hypot(dx + s * 0.5, dy * 1.2 - s * 0.35) / s)
        im = img[sj, si]
        im = im * (1 - 0.45 * sh[..., None])
        c = ramp(0.45 + 0.35 * (dx - dy * -1) / s * 0.6, [(0, (120, 86, 62)), (0.5, (188, 152, 108)), (1, (240, 216, 168))])
        m = st(1.05, 0.88, d)[..., None]
        img[sj, si] = im * (1 - m) + c * m
    stamp(cx, cy, s * 2.6, f)
Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(WORK + "/ground.png")
print("GROUND", W, H)
