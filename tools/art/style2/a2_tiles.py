"""四個場地共用的地磚（1024，可接續，alpha＝高度）：dirt 泥地、pave 石板。草皮沿用 1_tiles.py 的 grass.png。
泥地故意畫得平：會讓人看出重複的東西（一團裂紋、大石頭、大塊色差）都不放在這裡，改畫在每個場地自己的 ground_XX.png。
用法：python a2_tiles.py"""
from s2 import *

S = 1024


def dirt():
    N = Noise(31)
    r = N.r
    big, mid, fine = N.fbm(S, S, 6, 6, 4), N.fbm(S, S, 18, 18, 4), N.fbm(S, S, 96, 96, 3)
    h = 3.0 * big + 5.0 * mid + 2.6 * fine
    im = paint(h, "dirt", 1.15, .42, .85, .28, 5, .10 * (big - .5) + .26 * (mid - .5) + .24 * (fine - .5))
    hue = N.fbm(S, S, 12, 12, 3)
    im = mix(im, im * (.94, 1.0, .92), st(.5, .7, hue) * .7)
    im = mix(im, im * (1.06, .96, .90), st(.48, .3, hue) * .7)
    H = h.copy()
    for n, lo, hi in ((520, 1.8, 3.2), (70, 3.4, 5.2)):              # 只留小碎石，亮度壓低
        for _ in range(n):
            cx, cy, a, rad = r.integers(S), r.integers(S), r.uniform(0, 3.14), r.uniform(lo, hi)
            q = int(rad * 2.4) + 2
            yy, xx = np.mgrid[-q:q + 1, -q:q + 1].astype(float)
            iy, ix = np.ix_((np.arange(cy - q, cy + q + 1)) % S, (np.arange(cx - q, cx + q + 1)) % S)
            sh = st(1.45, .7, np.hypot(xx - rad * .55, (yy - rad * .55) * 1.1) / rad)
            u, v = xx * np.cos(a) + yy * np.sin(a), (-xx * np.sin(a) + yy * np.cos(a)) * 1.35
            e = np.hypot(u, v) / rad * (1 + .10 * np.sin(np.arctan2(v, u) * 3 + cx))
            c = ramp(.42 + .34 * (-xx * .7 - yy * .75) / rad + .08 * r.normal(), "stone" if r.random() < .4 else "dirt") * (1.02, .97, .90)
            b = mix(im[iy, ix], im[iy, ix] * (.45, .42, .50), sh * .8)
            im[iy, ix] = mix(b, c, st(1.0, .80, e))
            H[iy, ix] += st(1, .6, e) * rad * .6
    H = (H - H.min()) / np.ptp(H)
    save("assets/arena/style2/dirt.png", np.dstack([im, H]))
    print("dirt", (im.mean((0, 1)) * 255).astype(int), "alpha", H.mean().round(3), H.std().round(3))


def pave():
    """不規則石板：大小混著、角磨圓、中間踩凹。縫的 alpha 低，沙會先從縫裡冒出來"""
    N = Noise(17)
    r = N.r
    K = 8                                                           # 8x8 的小格，隨機併成大塊
    own = -np.ones((K, K), int)
    rect = []
    for w, h_ in [(2, 2)] * 5 + [(2, 1)] * 9 + [(1, 2)] * 8 + [(1, 1)] * 64:
        for _ in range(60):
            x, y = r.integers(K, size=2)
            if (w, h_) == (1, 1):
                free = np.argwhere(own < 0)
                if len(free) == 0:
                    break
                y, x = free[0]
            cells = [((y + j) % K, (x + i) % K) for j in range(h_) for i in range(w)]
            if all(own[c] < 0 for c in cells):
                for c in cells:
                    own[c] = len(rect)
                rect.append((x, y, w, h_))
                break
    Y, X = np.mgrid[0:S, 0:S].astype(np.float32)
    wx, wy = (N.fbm(S, S, 7, 7, 4) - .5) * 46, (N.fbm(S, S, 7, 7, 4) - .5) * 46
    g = S / K
    E, H, T, hot = np.full((S, S), -9.0, np.float32), np.zeros((S, S), np.float32), np.zeros((S, S), np.float32), np.zeros((S, S), np.float32)
    for x, y, w, h_ in rect:
        u, v = (X + wx - x * g) % S, (Y + wy - y * g) % S
        W, G = w * g, h_ * g
        m = (u < W) & (v < G)
        e = np.minimum(np.minimum(u, W - u), np.minimum(v, G - v))
        corner = np.minimum(np.minimum(np.hypot(u, v), np.hypot(W - u, v)), np.minimum(np.hypot(u, G - v), np.hypot(W - u, G - v)))
        e = np.minimum(e, (corner - 10) * .9)
        E[m] = e[m]
        a, b = r.uniform(-1, 1, 2)
        H[m] = (a * (u / W - .5) * 8 + b * (v / G - .5) * 8)[m]
        T[m], hot[m] = r.normal(0, .06), r.random()
    d1, d2, _ = N.cells(S, S, 9)
    H += 13 * st(1, 17, E) ** .7 + 7 * N.fbm(S, S, 12, 12, 4) + 2.2 * N.fbm(S, S, 90, 90, 2) - 4 * st(.05, 0, d2 - d1) * st(.55, .65, N.fbm(S, S, 6, 6, 3))
    im = paint(H, "stone", .85, .50, .9, .4, 6, T + .14 * (N.fbm(S, S, 30, 30, 3) - .5))
    im = mix(im, im * (1.10, .99, .86), st(.5, .8, hot) * .6)
    im = mix(im, im * (.92, .97, 1.07), st(.4, .1, hot) * .6)
    im = mix(im, np.array((22, 17, 26)) / 255, st(5.5, .5, E) * .92)
    a = np.clip(.10 + .62 * st(0, 14, E) + 1.2 * T + .30 * (N.fbm(S, S, 16, 16, 4) - .5), 0, 1)
    save("assets/arena/style2/pave.png", np.dstack([im, a]))
    print("pave", (im.mean((0, 1)) * 255).astype(int))


dirt()
pave()
