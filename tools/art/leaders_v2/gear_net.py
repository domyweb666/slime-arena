"""網手的裝備（照 design/七隻重畫-1228/設計圖_網手.png）：張大嘴的魚帽、斜背繩、腰間軟木浮標、手上的網。臉、鬍子、缺牙、皮裙都是素體的。
手上的網還是 gear.cast_net()：遊戲丟出去的就是這一張，深度寫在 gladiator_visual.gd。"""
import numpy as np
from shape import *
from gear import X, Y, Z, dot, cast_net
TEAL, SHADE, BELLY, FIN, FIN2, LEAD = rgb("22a9b8"), rgb("127d92"), rgb("f7f3e2"), rgb("f2b23c"), rgb("c98422"), rgb("8a94a4", .5)
ROPE, ROPE2, CORK, CORK2 = rgb("dcc089"), rgb("b08d55"), rgb("d29a62"), rgb("8a5a34")

def netter(t):
    # 魚嘴一圈：上唇在額頭前、兩側退到耳朵前、下唇收在下巴後面，臉整個露出來
    fish = Bag(); seg, rows = 26, 13; P, F, C = [], [], []
    for i in range(rows):
        u = i / (rows - 1); k = max(u - .22, 0) / .78; rx, ry = .525 * (1 - .90 * k ** 1.7), .455 * (1 - .84 * k ** 1.75); cz, cy = .10 - 1.12 * u, 1.835 + .05 * u + .32 * max(u - .35, 0) ** 1.3; more = max(1 - u * 3.4, 0)
        for q in range(seg): a = 2 * np.pi * q / seg; s, c = np.sin(a), np.cos(a); P.append((s * rx, cy + c * ry, cz + (.27 * max(c, 0) ** 1.3 - .14 * max(-c, 0)) * more))
    for i in range(rows - 1):
        for q in range(seg):
            j = (q + 1) % seg; F.append((i * seg + j, (i + 1) * seg + j, (i + 1) * seg + q, i * seg + q)); a = 360 * (q + .5) / seg; C.append(BELLY if 135 < a < 225 else SHADE if i > 2 and (i * 2 + q) % 4 == 0 else TEAL)
    fish.add(P, F, C); P = np.array(P); mid = np.array([0, 1.835, 0]); fish.add((mid + (P - mid) * [.95, .95, 1] - [0, 0, .012])[:seg * 5], [f[::-1] for f in F[:seg * 4]], rgb("a5304a"))
    lip = P[:seg]; fish.join(tube(np.r_[lip, lip[:1]] * [.985, 1, 1], .040, rgb("38c0cb"), 6, up=(0, 0, 1), cap=False))
    for q in (-3.4, -2.2, -1.1, 0, 1.1, 2.2, 3.4): a = np.radians(q * 17); s, c = np.sin(a), np.cos(a); fish.join(spike(.044, .105, BELLY, 5).move(swing(Y, [-.30 * s, -1, .10]), [s * .495, 1.835 + c * .43, .10 + .27 * c ** 1.3 - .005]))
    for s in (-1, 1):
        e = np.array([s * .385, 2.175, .115]); d = unit([s * .62, .30, .72]); fish.join(ball(.128, color=rgb("fbfbf2"), seg=14, rings=8).move(t=e)); fish.join(ball(.066, .066, .030, rgb("15151c"), 10, 5).move(swing(Z, d), e + d * .108)); fish.join(dot(.018, rgb("ffffff")).move(t=e + d * .135 + [0, .025, 0]))
        fish.join(tube(e + np.array([(np.cos(g) * .132, np.sin(g) * .110 + .012, -.035 + .02 * np.sin(g)) for g in np.linspace(-.3, 3.44, 9)]), .030, SHADE, 5))
        f = plate([(0, -.06), (.14, -.18), (.28, -.19), (.36, -.10), (.33, .02), (.24, .08), (0, .06)], .035, FIN, FIN2).warp(lambda p, s=s: p * [s, 1, 1]); fish.join(f.move(spin(Y, s * 40) @ spin(Z, s * -12), (s * .46, 1.66, -.14)))
    fish.join(plate([(-.30, -.04), (.20, -.04), (.17, .10), (.10, .24), (-.02, .31), (-.10, .24), (-.18, .22), (-.24, .12), (-.32, .10)], .045, FIN, FIN2).move(spin(Y, 90), (0, 2.27, -.10)))
    fish.join(plate([(0, -.05), (.16, -.22), (.42, -.42), (.36, -.14), (.30, 0), (.36, .14), (.42, .42), (.16, .22), (0, .05)], .045, FIN, FIN2).move(spin(Z, -38) @ spin(X, -25) @ spin(Z, 90), (0, 2.05, -.96)))
    out = {"Helmet": [("head", fish)], "Outfit": []}
    # 斜背繩：貼著身體繞三圈，左肩到右腰
    coil = Bag(); mid = np.array([.01, 1.11, -.05]); ax = unit([-.62, .78, 0]); l = np.cross(ax, Z); many = 26; bones = ["chest", "spine", "hips", "shoulder.l", "shoulder.r", "upperarm.l"]
    for h in (-.052, 0, .052):
        far = np.array([t.radius(mid, ax, 360 * k / many, h, bones) for k in range(many)]); far = np.maximum(far, np.median(far) * .75); far = far * .5 + (np.roll(far, 1) + np.roll(far, -1)) * .25 + .022; a = 2 * np.pi * np.arange(many + 1) / many
        coil.join(tube(np.array([mid + ax * h + (Z * np.cos(q) + l * np.sin(q)) * far[k % many] for k, q in enumerate(a)]), .030, [ROPE, ROPE2], 6, cap=False))
    out["Rope"] = [("chest", coil)]
    for x, z, y in ((.265, .13, .755), (.325, -.01, .735), (-.265, .13, .755), (-.325, -.01, .735)):
        g = Bag().join(lathe([(.004, -.035, CORK), (.066, -.035, CORK), (.080, -.018, CORK), (.080, .018, CORK), (.066, .035, CORK2), (.020, .036, CORK2), (.004, .030, CORK2)], CORK, 12).move(swing(Y, unit([x, 0, z * 1.4])))); g.join(tube([(0, .07, 0), (-x * .10, .13, -z * .1), (-x * .22, .17, -z * .2)], .016, ROPE, 4)); out["Outfit"].append(("hips", g.move(t=(x, y, z))))
    out["Net"] = [("hold", cast_net())]; return out
