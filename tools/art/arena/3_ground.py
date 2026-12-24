"""第三步：畫地面（沙、腳印、刮痕、場外的地），把牆和看台的影子一起畫進去。

用法：python 3_ground.py 16 20 24 28 -> assets/arena/arena_XX_ground.jpg
貼圖是圓形展開：圓心在圖中央，場內佔大部分像素，場外壓縮。半徑對應見 radial()，網格的貼圖座標用同一條。
"""
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import map_coordinates, gaussian_filter
from arena_common import *

SIZE = 2048


def breaks(d):
    """半徑（公尺）與貼圖半徑（0..0.5）的折線"""
    a, R = ARENAS[d], d / 2
    return np.array([0, R + .5, R + 9.0, a["rout"]]), np.array([0, a["tin"], a["tin"] + (.497 - a["tin"]) * .80, .497])


def st(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(t, cols):
    c = np.array(cols, np.float32) / 255
    p = np.linspace(0, 1, len(cols))
    t = np.clip(t, 0, 1)
    return np.stack([np.interp(t, p, c[:, i]).astype(np.float32) for i in range(3)], -1)


class World:
    """一張俯視的平面圖，half＝半邊長（公尺），ppm＝每公尺幾個像素"""

    def __init__(s, half, ppm):
        s.half, s.ppm, s.n = half, ppm, int(2 * half * ppm)
        a = (np.arange(s.n) + .5) / ppm - half
        s.X, s.Y = np.meshgrid(a.astype(np.float32), -a.astype(np.float32))
        s.R = np.hypot(s.X, s.Y)

    def px(s, x, y):
        return (x + s.half) * s.ppm, (s.half - y) * s.ppm

    def stamp(s, cx, cy, rad, fn):
        i, j = s.px(cx, cy)
        q = rad * s.ppm
        i0, i1, j0, j1 = max(int(i - q), 0), min(int(i + q) + 1, s.n), max(int(j - q), 0), min(int(j + q) + 1, s.n)
        if i0 < i1 and j0 < j1:
            sl = (slice(j0, j1), slice(i0, i1))
            fn(sl, s.X[sl] - cx, s.Y[sl] - cy)

    def sample(s, im, x, y):
        i, j = s.px(x, y)
        if im.ndim == 2:
            return map_coordinates(im, [j - .5, i - .5], order=1, mode="nearest")
        return np.stack([map_coordinates(im[..., c], [j - .5, i - .5], order=1, mode="nearest") for c in range(im.shape[2])], -1)


def shadow(d, w):
    """把所有三角形沿著陽光壓到地上"""
    z = np.load(WORK + "/arena_%d.npz" % d)
    im = Image.new("L", (w.n, w.n), 0)
    dr = ImageDraw.Draw(im)
    for key in z.files:
        n, t = key.split("|")
        if t != "P" or n.startswith("Fire"):
            continue
        P, I = z[key], z[n + "|I"]
        q = P[:, :2] - P[:, 2:3] * SUN[:2] / SUN[2]
        X, Y = w.px(q[:, 0], q[:, 1])
        S = np.stack([X, Y], 1)
        for t_ in I:
            dr.polygon([tuple(S[i]) for i in t_], fill=255)
    return np.asarray(im, np.float32) / 255


def paint(d):
    cfg, R = ARENAS[d], d / 2
    rng = np.random.default_rng(d * 7)
    LAT = rng.random((256, 256)).astype(np.float32)

    def noise(u, w):
        return map_coordinates(LAT, [(w % 256).ravel(), (u % 256).ravel()], order=1, mode="grid-wrap").reshape(u.shape)

    def fbm(u, w, o=4):
        s, a, t = 0, 1.0, 0
        for i in range(o):
            s = s + a * noise(u * 2 ** i + 17.3 * i, w * 2 ** i + 5.1 * i)
            t += a
            a *= .5
        return s / t

    # ---------- 場內 ----------
    w = World(R + .6, 84)
    X, Y, RR = w.X, w.Y, w.R
    big, mid = fbm(X * .30, Y * .30), fbm(X * 1.3 + 40, Y * 1.3)
    brush, grain = fbm(X * 3.0, Y * 4.6, 3), fbm(X * 15, Y * 15, 2)
    hgt = np.zeros_like(X)

    def foot(cx, cy, ang, dep):
        def f(sl, dx, dy):
            u, q = dx * np.cos(ang) + dy * np.sin(ang), -dx * np.sin(ang) + dy * np.cos(ang)
            e = np.minimum(np.sqrt(((u - .075) / .105) ** 2 + (q / .066) ** 2), np.sqrt(((u + .10) / .065) ** 2 + (q / .050) ** 2))
            hgt[sl] += dep * (-st(1.05, .75, e) + .45 * st(1.0, 1.15, e) * st(1.65, 1.25, e))
        w.stamp(cx, cy, .28, f)

    area = (R / 8) ** 2
    for _ in range(int(20 * area)):
        a, q, hd = rng.random() * 6.28, (R - 1) * np.sqrt(rng.random()), rng.random() * 6.28
        px, py = q * np.cos(a), q * np.sin(a)
        for k in range(rng.integers(7, 18)):
            hd += rng.normal(0, .16)
            px, py = px + .62 * np.cos(hd), py + .62 * np.sin(hd)
            if np.hypot(px, py) > R - .5:
                break
            sd = .13 if k % 2 else -.13
            foot(px - np.sin(hd) * sd, py + np.cos(hd) * sd, hd, .42 + .28 * rng.random())
    for _ in range(int(15 * area)):  # 劍拖過的刮痕
        q, a = (R - 1.2) * np.sqrt(rng.random()), rng.random() * 6.28
        cx, cy = q * np.cos(a), q * np.sin(a)
        rr, th, sp, wd = rng.uniform(1, 2.6), rng.random() * 6.28, rng.uniform(.35, .9), rng.uniform(.026, .046)
        ox, oy = cx - rr * np.cos(th), cy - rr * np.sin(th)

        def f(sl, dx, dy):
            gx, gy = dx + cx - ox, dy + cy - oy
            e = np.abs(np.hypot(gx, gy) - rr)
            an = (np.arctan2(gy, gx) - th + np.pi) % (2 * np.pi) - np.pi
            ww = wd * np.clip(1 - np.abs(an / sp) ** 2, 0, 1) ** .6 + 1e-4
            hgt[sl] += .95 * (-st(1, .3, e / ww) + .5 * st(1, 1.2, e / ww) * st(2.4, 1.4, e / ww)) * (np.abs(an) < sp)
        w.stamp(cx, cy, min(rr * 1.6, 2.4), f)
    for _ in range(int(3 * area)):  # 砸出來的淺坑
        q, a, rr = (R - 2) * np.sqrt(rng.random()), rng.random() * 6.28, rng.uniform(.6, .95)
        ph = rng.random() * 9

        def f(sl, dx, dy):
            a_ = np.arctan2(dy, dx)
            e = np.hypot(dx, dy) / rr * (1 + .18 * np.sin(a_ * 7 + ph) + .10 * np.sin(a_ * 13))
            hgt[sl] += 1.1 * (-st(.95, .2, e) + .7 * st(.85, 1.05, e) * st(1.5, 1.1, e))
            hgt[sl] -= .8 * np.abs(np.sin(a_ * 4.5 + ph)) ** 14 * st(2.1, .9, e) * st(.7, 1.0, e)
        w.stamp(q * np.cos(a), q * np.sin(a), rr * 2.2, f)
    rip = np.sin((Y * 5.2 + X * 1.1 + 5.0 * fbm(X * .55 + 9, Y * .55, 3)) * 1.7)
    hgt += .30 * rip * st(.42, .64, big) * st(R - .3, R - 1.6, RR) + 1.4 * (mid - .5)
    if d >= 24:  # 有人整理過的沙：外圈一道一道耙痕
        rake = np.sin(RR * 2 * np.pi / .30) * st(R - 2.6, R - 2.0, RR + .5 * (mid - .5)) * st(R - .15, R - .5, RR)
        hgt += .20 * rake * st(.62, .45, fbm(X * .5 + 30, Y * .5, 3))
    hgt = gaussian_filter(hgt, 1.1)
    gx, gy = np.gradient(hgt, axis=1), -np.gradient(hgt, axis=0)
    lit = np.clip((-gx * .75 - gy * .65) * -3.4, -1, 1) * -1
    t = .50 + .36 * (big - .5) + .20 * (brush - .5) + .16 * (grain - .5) + .23 * lit + .07 * st(R * .8, 0, RR) - .10 * st(R - 1.6, R, RR)
    sand = ramp(t, cfg["sand"])
    damp = st(.58, .74, fbm(X * .45 + 70, Y * .45 + 30))
    sand *= 1 - damp[..., None] * np.array([.10, .12, .10], np.float32)
    if d == 20:  # 木屑
        m = st(.735, .80, fbm(X * 9, Y * 9, 2)) * st(.45, .6, fbm(X * .8 + 5, Y * .8, 3))
        sand = sand * (1 - .5 * m[..., None]) + np.array((.74, .56, .38), np.float32) * .5 * m[..., None]
    peb = [tuple(np.clip(np.array(c) * k + g, 0, 255)) for c, k, g in ((cfg["sand"][1], .9, 6), (cfg["sand"][3], .92, 12), (cfg["sand"][5], .95, 14))]
    for q in range(int(150 * area)):
        a, r0, s_ = rng.random() * 6.28, R * (1 - .5 * rng.random() ** 2) if q % 2 else R * np.sqrt(rng.random()), rng.uniform(.016, .036)

        def f(sl, dx, dy):
            e = np.hypot(dx, dy * 1.25) / s_ * (1 + .15 * np.sin(np.arctan2(dy, dx) * 3 + q))
            im = sand[sl] * (1 - .40 * st(1.7, .9, np.hypot(dx + s_ * .5, dy * 1.2 - s_ * .35) / s_)[..., None])
            m = st(1.05, .88, e)[..., None]
            sand[sl] = im * (1 - m) + ramp(.45 + .22 * (dx - dy) / s_, peb) * m
        w.stamp(r0 * np.cos(a), r0 * np.sin(a), s_ * 2.6, f)

    # ---------- 場外 ----------
    v = World(cfg["rout"], 36)
    X, Y, RR = v.X, v.Y, v.R
    big, mid, brush = fbm(X * .30, Y * .30), fbm(X * 1.3 + 40, Y * 1.3), fbm(X * 3.2, Y * 9, 3)
    dirt = ramp(.46 + .5 * (mid - .5) + .4 * (brush - .5), [(56, 38, 32), (92, 64, 48), (122, 88, 64), (150, 112, 82), (180, 140, 104)])
    if d <= 20:
        g = .42 + .6 * (fbm(X * .8 + 3, Y * .8 + 7) - .5) + .6 * (fbm(X * 6, Y * 2.4, 3) - .5)
        grass = ramp(g, [(44, 50, 26), (76, 88, 36), (106, 119, 44), (138, 146, 58), (172, 172, 78)])
        path = np.abs(X - 1.6 * np.sin(Y * .35)) - 1.7
        e0 = R + (3.3 if d == 16 else 6.5)
        m = np.maximum(st(e0 + .9, e0 - .9, RR + 2.4 * (big - .5) + 1.6 * (mid - .5)), st(.9, -.4, path + 1.5 * (mid - .5)) * (Y > 0))[..., None]
        out = grass * (1 - m) + dirt * m
    else:  # 石板路加零星草
        cob = np.asarray(Image.open(OUT + "/arena_atlas.png").crop((1024, 1536, 1536, 2048)).convert("RGB"), np.float32) / 255
        P = 3.2
        i, j = (X / P % 1) * 511, (Y / P % 1) * 511
        cb = np.stack([map_coordinates(cob[..., c], [j, i], order=1, mode="grid-wrap") for c in range(3)], -1)
        cb = cb * (.62 + .4 * (big[..., None] - .5)) * np.array((1.0, .92, .84), np.float32)
        m = np.maximum(st(.50, .62, mid * .6 + big * .4) * .75, st(R + 6.5, R + 9.5, RR + 2 * (big - .5)))[..., None]
        out = cb * (1 - m) + dirt * m * .9
    out *= .92

    # ---------- 影子 ----------
    si, so = gaussian_filter(shadow(d, w), 2.2), gaussian_filter(shadow(d, v), 1.4)
    SH = np.array((.50, .45, .58), np.float32)
    sand *= 1 - si[..., None] * (1 - SH)
    sand *= (1 - .34 * st(R - .55, R + .05, w.R))[..., None]
    out *= 1 - so[..., None] * (1 - SH)

    # ---------- 收進圓形貼圖 ----------
    rb, tb = breaks(d)
    c = (np.arange(SIZE) + .5) / SIZE - .5
    U, V_ = np.meshgrid(c, -c)
    q = np.hypot(U, V_)
    r = np.interp(q, tb, rb)
    x, y = U / np.maximum(q, 1e-6) * r, V_ / np.maximum(q, 1e-6) * r
    a, b = w.sample(sand, x, y), v.sample(out, x, y)
    k = st(R + .42, R + .30, r)[..., None]
    im = a * k + b * (1 - k)
    p = OUT + "/arena_%d_ground.jpg" % d
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8)).save(p, quality=93, subsampling=0)
    print("GROUND", d, os.path.getsize(p) // 1024, "KB  sand", (sand[w.R < R * .7].mean(0) * 255).astype(int))


if __name__ == "__main__":
    for d in [int(a) for a in sys.argv[1:]] or [16, 20, 24, 28]:
        paint(d)
