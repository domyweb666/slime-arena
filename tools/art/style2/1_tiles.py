"""第一步：兩張地面磚（泥地、草皮，可接續，alpha＝高度）。用法：python 1_tiles.py"""
from PIL import ImageDraw
from s2 import *

S = 1024


def dirt():
    N = Noise(3)
    big, mid, fine = N.fbm(S, S, 4, 4, 4), N.fbm(S, S, 14, 14, 4), N.fbm(S, S, 90, 90, 3)
    warp = (N.fbm(S, S, 9, 9, 3) - .5) * 60
    y, x = np.mgrid[0:S, 0:S]
    h = 5.5 * big + 6 * mid + 3.2 * fine
    # 乾泥的龜裂：只在幾塊地方出現
    d1, d2, _ = N.cells(S, S, 11)
    crack = (d2 - d1)
    crack = map_coordinates(crack, [(y + warp) % S, (x + warp.T) % S], order=1, mode="grid-wrap")
    where = st(.56, .68, N.fbm(S, S, 5, 5, 3))
    h -= 2.3 * st(.07, .0, crack) * where
    # 踩硬的泥塊
    c1, c2, k = N.cells(S, S, 34)
    clod = st(.0, .32, c2 - c1) * st(.58, .72, N.fbm(S, S, 8, 8, 3))
    h += 2.6 * clod
    tone = .20 * (big - .5) + .34 * (mid - .5) + .30 * (fine - .5)
    im = paint(h, "dirt", 1.25, .40, .95, .30, 5, tone)
    # 顏色不要只有一種褐：偏橄欖、偏紅各一點
    hue = N.fbm(S, S, 6, 6, 3)
    im = mix(im, im * (.90, 1.02, .86), st(.5, .7, hue) * .8)
    im = mix(im, im * (1.10, .93, .84), st(.48, .3, hue) * .7)
    # 小石頭：三種大小，每顆都有亮面、暗面、影子
    r = N.r
    H = h.copy()
    for n, lo, hi in ((700, 2.0, 4.0), (150, 4.5, 8.0), (30, 9, 15)):
        for _ in range(n):
            cx, cy, a, rad = r.integers(S), r.integers(S), r.uniform(0, 3.14), r.uniform(lo, hi)
            q = int(rad * 2.4) + 2
            yy, xx = np.mgrid[-q:q + 1, -q:q + 1].astype(float)
            iy, ix = np.ix_((np.arange(cy - q, cy + q + 1)) % S, (np.arange(cx - q, cx + q + 1)) % S)
            sh = st(1.45, .7, np.hypot(xx - rad * .55, (yy - rad * .55) * 1.1) / rad)
            u, v = xx * np.cos(a) + yy * np.sin(a), (-xx * np.sin(a) + yy * np.cos(a)) * 1.35
            an = np.arctan2(v, u)
            e = np.hypot(u, v) / rad * (1 + .10 * np.sin(an * 3 + cx) + .07 * np.sin(an * 5 + cy))
            t = .52 + .42 * (-xx * .7 - yy * .75) / rad + .12 * r.normal() + .16 * (fine[iy, ix] - .5)
            c = ramp(t, "stone" if r.random() < .55 else "dirt") * (1.02, .97, .90)
            b = mix(im[iy, ix], im[iy, ix] * (.36, .34, .44), sh * .85)
            b = mix(b, np.array((20, 14, 22)) / 255, st(1.16, 1.0, e) * .8)
            im[iy, ix] = mix(b, c, st(1.0, .86, e))
            H[iy, ix] += st(1, .6, e) * rad * .8
    H = (H - H.min()) / np.ptp(H)
    save("assets/arena/style2/dirt.png", np.dstack([im, H]))
    print("dirt", (im.mean((0, 1)) * 255).astype(int))


def grass():
    """一葉一葉疊上去：先暗的底，再中間調，最後亮的葉尖"""
    N = Noise(9)
    r = N.r
    K = 2
    n = S * K
    big, mid = N.fbm(S, S, 4, 4, 3), N.fbm(S, S, 12, 12, 3)
    im = Image.fromarray((ramp(.06 + .12 * mid, "grass") * 255).astype(np.uint8)).resize((n, n))
    ht = Image.new("L", (n, n), 20)
    di, dh = ImageDraw.Draw(im), ImageDraw.Draw(ht)
    cnt = 17000
    lvl = np.sort(r.random(cnt) ** .9)
    # 葉子成撮：同一撮往外散開
    tx, ty = r.random(1500) * n, r.random(1500) * n
    for i in range(cnt):
        t = lvl[i]
        g = r.integers(1500)
        dx, dy = r.normal(0, 13 * K, 2)
        x, y = (tx[g] + dx) % n, (ty[g] + dy * .8) % n
        L = r.uniform(16, 34) * K * (.75 + .4 * t)
        a = np.arctan2(dy + 16 * K, dx * 1.5) + r.normal(0, .28)      # 大致往下垂、往兩側散
        c, s = np.cos(a), np.sin(a)
        w = r.uniform(1.5, 2.9) * K
        bend = r.normal(0, .22) * L
        P = [(x - s * w, y + c * w), (x + s * w, y - c * w)]
        mx, my = x + c * L * .55 - s * bend * .5, y + s * L * .55 + c * bend * .5
        ex, ey = x + c * L - s * bend, y + s * L + c * bend
        v = .12 + .56 * t + .30 * (big[int(y / K) % S, int(x / K) % S] - .5) + r.normal(0, .045)
        c0, c1, c2 = [tuple(int(q * 255) for q in ramp(np.array(v + o), "grass")) for o in (-.15, .02, .17)]
        hv = int(50 + 200 * t)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                if not (-80 * K < x + ox < n + 80 * K and -80 * K < y + oy < n + 80 * K):
                    continue
                o = lambda p: (p[0] + ox, p[1] + oy)
                m1, m2 = (mx - s * w * .8, my + c * w * .8), (mx + s * w * .8, my - c * w * .8)
                di.polygon([o(P[0]), o(P[1]), o(m2), o(m1)], fill=c0)
                di.polygon([o(((P[0][0] + mx) / 2, (P[0][1] + my) / 2)), o(m1), o((ex, ey)), o(m2)], fill=c1)
                di.polygon([o(m1), o((ex, ey)), o((mx, my))], fill=c2)
                dh.polygon([o(P[0]), o(P[1]), o(m2), o((ex, ey)), o(m1)], fill=hv)
    im = np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255
    h = np.asarray(ht.resize((S, S), Image.LANCZOS), np.float32) / 255
    im *= (.62 + .55 * st(.05, .8, h))[..., None]
    save("assets/arena/style2/grass.png", np.dstack([im, h]))
    print("grass", (im.mean((0, 1)) * 255).astype(int))


dirt()
grass()
