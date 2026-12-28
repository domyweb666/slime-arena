"""三隻的裝備。頭上的東西用「靜止姿勢」的座標（頭中心約 (0,1.87,0)，下巴 1.64，眼睛高 1.87，鼻尖 z .33，已含 1.25 倍）；
身上的也是；手上的武器用掛點座標（+Y 是尖端）；盾的正面朝 +z、中心在原點。回傳 {網格名: (跟哪根骨頭, 網格)}。"""
import numpy as np
from shape import *
IRON, STEEL, DARK, BRASS, STONE = rgb("727d8e", .5), rgb("dde4ee", .5), rgb("31353e", .5), rgb("f2b632", .5), rgb("c4c8cf")
MID = np.array([0, 1.87, 0])
def round_(a, r, y=0, z=1.0): a = np.radians(a); return np.array([np.sin(a) * r, y, np.cos(a) * r * z])
def yaw(a): return spin([0, 1, 0], a)

def merlons(b, r, y, w, h, d, color, many=8, start=0, cap=None):
    for k in range(many):
        a = start + 360 * k / many; b.join(box(w, h, d, color, .014).move(yaw(a), round_(a, r, y + h / 2)))
        if cap is not None: b.join(box(w * 1.12, h * .22, d * 1.18, cap, .010).move(yaw(a), round_(a, r, y + h)))

# ================= 鐵牆：整個人是一座碉堡 =================
def wall():
    head = Bag()
    head.join(shell([(.375, 1.97), (.385, 2.03), (.375, 2.16)], .05, IRON, 0, 360, 24))                                   # 盔的額圈
    head.join(lathe([(.392, 1.965, BRASS), (.405, 1.985, BRASS), (.405, 2.035, BRASS), (.392, 2.055, BRASS)], BRASS, 24))
    head.join(shell([(.36, 1.62), (.385, 1.70), (.385, 1.98)], .045, IRON, 76, 284, 18))                                 # 護頸連護頰
    for s in (-1, 1): head.join(box(.10, .35, .07, BRASS, .018).move(yaw(s * 74), round_(s * 74, .372, 1.80)))             # 護頰前緣的銅邊
    head.join(lathe([(.36, 2.14), (.35, 2.22), (.435, 2.30), (.435, 2.37), (.36, 2.37), (.36, 2.30), (.01, 2.30)], IRON, 24))  # 碉堡的塔身、往外挑的平台
    head.join(lathe([(.437, 2.285, BRASS), (.452, 2.30, BRASS), (.452, 2.34, BRASS), (.437, 2.355, BRASS)], BRASS, 24))
    merlons(head, .392, 2.36, .19, .15, .095, IRON, 8, 22.5, STEEL)
    for a in (-30, 0, 30): head.join(box(.045, .085, .03, rgb("14161b"), .004).move(yaw(a), round_(a, .358, 2.17)))         # 箭孔
    for k in range(12): head.join(ball(.018, color=STEEL, seg=6, rings=4).move(t=round_(k * 30 + 15, .405, 2.01)))
    # 磚頭鬍子：三排錯開，往前翹一點；一字濃眉
    head.warp(lambda p: MID + (p - MID) @ spin([1, 0, 0], -7).T + [0, .03, -.03])                            # 整頂往後推，露出眉眼
    beard = Bag(); dark, lite = rgb("3b3f49"), rgb("5d6370")
    for row, (many, y, r, w) in enumerate(((5, 1.622, .350, .128), (4, 1.538, .368, .128), (3, 1.454, .375, .124), (2, 1.372, .375, .112))):
        for k in range(many): a = (k - (many - 1) / 2) * 23.5; beard.join(box(w, .082, .095, lite if (row + k) % 2 else dark, .014).move(yaw(a) @ spin([1, 0, 0], -8), round_(a, r - .03, y, .98)))
    for s in (-1, 1):
        beard.join(box(.15, .05, .07, dark, .012).move(yaw(s * 20) @ spin([0, 0, 1], -s * 14), (s * .105, 1.708, .322)))   # 八字鬍也是磚
        beard.join(box(.185, .062, .08, dark, .014).move(yaw(s * 22) @ spin([0, 0, 1], s * 20), (s * .118, 1.930, .300)))   # 眉
    # 胸甲：上下兩圈鐵板，中間一塊銅面
    chest = lathe([(.335, .985, BRASS), (.35, 1.02, IRON), (.40, 1.18, IRON), (.43, 1.32, IRON), (.36, 1.44, IRON), (.25, 1.50, BRASS), (.22, 1.52, BRASS)], IRON, 22, sx=1.08, sz=.92).move(t=(0, 0, -.03))
    chest.join(box(.30, .24, .06, DARK, .03).move(spin([1, 0, 0], -10), (0, 1.20, .36))); chest.join(box(.22, .16, .06, BRASS, .03).move(spin([1, 0, 0], -10), (0, 1.20, .385)))
    for x in (-.07, 0, .07): chest.join(box(.035, .11, .06, DARK, .008).move(spin([1, 0, 0], -10), (x, 1.20, .402)))
    out = {"Helmet": ("head", head), "Beard": ("head", beard), "Chest": ("chest", chest)}
    for side, s in (("l", 1), ("r", -1)):                                                                                  # 肩甲：兩座小塔
        p = Bag().join(lathe([(.20, -.13, BRASS), (.215, -.10, IRON), (.20, .02, IRON), (.225, .06, BRASS), (.225, .10, IRON), (.17, .10, IRON), (.17, .098, DARK), (.01, .22, DARK)], IRON, 16))
        merlons(p, .197, .09, .10, .085, .06, IRON, 6, 0, STEEL); out["Pauldron_" + side.upper()] = ("pauldron." + side, p.move(spin([0, 0, 1], -s * 20), (s * .45, 1.43, -.07), 1.22))
        c = Bag().join(lathe([(.105, 0, BRASS), (.115, .03, IRON), (.135, .20, IRON), (.142, .24, BRASS), (.13, .265, BRASS)], IRON, 14)); out["Cuff_" + side.upper()] = ("lowerarm." + side, ("along", c))
        g = Bag().join(lathe([(.155, 0, BRASS), (.165, .04, IRON), (.185, .24, IRON), (.195, .28, BRASS), (.175, .30, BRASS)], IRON, 14)); out["Greave_" + side.upper()] = ("lowerleg." + side, g.move(t=(s * .215, .17, .012)))
    out["Shield"] = ("shield", gate()); out["Sword"] = ("hold", mace()); return out

def gate():
    """城牆盾：鐵框裡一塊塊石磚，上緣是城垛，中間一顆帶尖的銅釘頭。寬 1.30、高 1.35。"""
    b = Bag(); w, h = 1.26, 1.22
    b.join(box(w, h, .09, DARK, .02).move(t=(0, 0, -.03)))
    for s in (-1, 1): b.join(box(.12, h + .04, .17, IRON, .025).move(t=(s * (w / 2 - .03), 0, 0)))
    for s in (-1, 1): b.join(box(w + .06, .13, .17, IRON, .025).move(t=(0, s * (h / 2 - .03), 0)))
    rows = 5; hh = (h - .20) / rows; shades = [rgb("e2e4e8"), rgb("c3c7cf"), rgb("f0eee8"), rgb("d3cbbd")]
    for r in range(rows):
        xs = np.linspace(-.51, .51, 5) if r % 2 == 0 else np.array([-.51, -.3825, -.1275, .1275, .3825, .51])
        for k in range(len(xs) - 1): L = xs[k + 1] - xs[k]; b.join(box(L - .018, hh - .018, .10, shades[(r * 3 + k * 2) % 4], .018).move(t=((xs[k] + xs[k + 1]) / 2, -h / 2 + .10 + hh * (r + .5), .02 + .008 * ((r + k) % 3))))
    for k in range(5): x = (k - 2) * .29; b.join(box(.185, .20, .17, IRON, .02).move(t=(x, h / 2 + .12, 0))); b.join(box(.205, .045, .19, STEEL, .012).move(t=(x, h / 2 + .225, 0)))
    for s in (-1, 1):
        for y in np.linspace(-.5, .5, 5): b.join(ball(.030, .030, .022, BRASS, 8, 4).move(t=(s * (w / 2 - .03), y, .088)))
    b.join(lathe([(.27, 0, BRASS), (.27, .05, BRASS), (.225, .075, DARK), (.21, .075, BRASS), (.165, .15, BRASS), (.07, .19, STEEL), (.055, .20, STEEL), (.004, .36, STEEL)], BRASS, 20).move(spin([1, 0, 0], 90), (0, 0, .06)))
    for k in range(8): a = np.radians(k * 45 + 22.5); b.join(ball(.022, color=STEEL, seg=6, rings=4).move(t=(np.cos(a) * .245, np.sin(a) * .245, .125)))
    cyl = lambda p: np.c_[p[:, 0], p[:, 1], p[:, 2] - .22 * p[:, 0] ** 2]; return b.warp(cyl)                               # 往兩側微彎

def mace():
    b = Bag().join(tube([(0, -.16, 0), (0, .55, 0)], .032, rgb("5a3a24"))).join(ball(.05, color=BRASS, seg=10, rings=6).move(t=(0, -.18, 0)))
    b.join(lathe([(.05, .44, BRASS), (.06, .47, BRASS), (.05, .50, BRASS)], BRASS, 12, close=True)); b.join(box(.25, .25, .25, IRON, .05).move(t=(0, .64, 0))); b.join(box(.262, .06, .262, BRASS, .02).move(t=(0, .64, 0)))
    for d in ([1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1], [0, 1, 0]): b.join(cone(.055, .12, STEEL, 8).move(swing([0, 1, 0], np.array(d) + [1e-6, 0, 1e-6]), np.array([0, .64, 0]) + np.array(d) * .12))
    return b

# ================= 陀螺：一圈一圈的裙擺，兩手各一片鋸齒圓刃 =================
PINK, WHITE, DEEP = rgb("ff4fb4", .5), rgb("ffffff", .5), rgb("c21c80", .5); GOLD = BRASS
def spinner():
    skirt = Bag(); seg = 48; rows = [(.315, 1.02), (.42, .955), (.52, .86), (.60, .745), (.76, .69), (.86, .665)]; many = 8
    P, F, C = [], [], []
    for i, (r, y) in enumerate(rows):
        for k in range(seg): a = 2 * np.pi * k / seg + i * .17; t = a - i * .17; wave = .035 * (r / .86) ** 2 * np.sin(8 * t); P.append((np.sin(a) * r, y + wave, np.cos(a) * r))
    n = seg
    for i in range(len(rows) - 1):
        for k in range(seg):
            j = (k + 1) % seg; F.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k)[::-1]); C.append(PINK if (k // 3) % 2 == 0 else WHITE)
    skirt.add(P, F, C); top = np.array(P); inner = top - [0, .02, 0]; skirt.add(inner, [f[::-1] for f in F], DEEP)
    rim = top[-n:]; skirt.join(tube(np.r_[rim, rim[:1]], .024, GOLD, 6, cap=False))
    for k in range(0, seg, 3): skirt.join(ball(.034, color=GOLD, seg=8, rings=5).move(t=rim[k] + [0, -.045, 0]))
    sash = lathe([(.322, .98, DEEP), (.345, 1.01, DEEP), (.345, 1.07, DEEP), (.32, 1.10, DEEP), (.16, 1.09, DEEP)], DEEP, 20).join(lathe([(.10, 0, GOLD), (.085, .035, GOLD), (.04, .05, PINK), (.005, .055, PINK)], GOLD, 14).move(spin([1, 0, 0], 90), (0, 1.04, .335)))
    # 頭：螺旋條紋的包頭巾＋一條甩成圓的長辮子，尾巴綁一顆鐵球
    wrap = Bag(); rows = [(.300, 1.955), (.330, 2.00), (.335, 2.07), (.295, 2.16), (.20, 2.235), (.09, 2.27), (.05, 2.275)]; P, F, C = [], [], []; seg = 24
    for i, (r, y) in enumerate(rows):
        for k in range(seg): a = 2 * np.pi * k / seg + i * .26; P.append((np.sin(a) * r, y + .022 * np.cos(a), np.cos(a) * r * 1.03 - .015))
    for i in range(len(rows) - 1):
        for k in range(seg): j = (k + 1) % seg; F.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k)); C.append(DEEP if i == 0 else PINK if (k // 3) % 2 == 0 else WHITE)
    wrap.add(P, F, C); wrap.join(ball(.05, .04, .03, GOLD, 10, 6).move(t=(0, 2.02, .335))); wrap.join(ball(.026, .022, .02, PINK, 8, 5).move(t=(0, 2.02, .362)))
    hair = rgb("26140f"); wrap.join(lathe([(.07, 2.26, GOLD), (.085, 2.28, GOLD), (.075, 2.33, GOLD)], GOLD, 12))
    a = np.radians(np.linspace(165, 430, 34)); rad = np.linspace(.05, .74, 34) ** .8; path = np.c_[np.sin(a) * rad, 2.40 + .10 * np.sin(np.linspace(0, np.pi, 34)) - .10 * np.linspace(0, 1, 34) ** 2, np.cos(a) * rad]; path = np.r_[[(0, 2.30, 0)], path]
    beads = np.r_[.062, .078 * (1 + .30 * np.abs(np.sin(np.arange(34) * 1.05))) * np.linspace(1.1, .72, 34)]; wrap.join(tube(path, beads, hair, 8)); wrap.join(tube(path[-4:-1], .078, GOLD, 8)); end = path[-1]
    wrap.join(ball(.125, color=IRON, seg=12, rings=8).move(t=end))
    for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)): wrap.join(cone(.032, .07, STEEL, 6).move(swing([0, 1, 0], np.array(d) + [1e-6, 0, 1e-6]), end + np.array(d) * .11))
    out = {"Helmet": ("head", wrap), "Skirt": ("hips", skirt), "Sash": ("hips", sash), "Sword": ("hold", ring()), "Sword_L": ("hold_l", ring())}
    for side, s in (("l", 1), ("r", -1)):
        c = lathe([(.075, 0, GOLD), (.082, .03, PINK), (.095, .09, WHITE), (.10, .14, PINK), (.112, .20, GOLD), (.10, .225, GOLD)], PINK, 12); out["Cuff_" + side.upper()] = ("lowerarm." + side, ("along", c))
    return out

def ring():
    """鋸齒圓刃：握在正中間的橫把，外圈一輪朝同一個方向歪的尖齒。圓面跟 +Y、+X 同一面。"""
    b = Bag(); n = 12; r0, r1, r2 = .235, .34, .435; P, F, C = [], [], []
    for z in (.02, -.02):
        for k in range(n * 2): a = 2 * np.pi * k / (n * 2); P.append((np.cos(a) * r0, np.sin(a) * r0, z))
        for k in range(n * 2): a = 2 * np.pi * k / (n * 2); P.append((np.cos(a) * r1, np.sin(a) * r1, z * .7))
    m = n * 2
    for s, o in ((1, 0), (-1, m * 2)):
        for k in range(m): j = (k + 1) % m; f = (o + k, o + m + k, o + m + j, o + j); F.append(f if s > 0 else f[::-1]); C.append(STEEL)
    for k in range(m): j = (k + 1) % m; F.append((k, j, m * 2 + j, m * 2 + k)); C.append(STEEL)
    for t in range(n):
        a0, a1, a2 = [2 * np.pi * (t + x) / n for x in (0, 1, 1.12)]; i = len(P); P += [(np.cos(a0) * r1, np.sin(a0) * r1, .014), (np.cos(a1) * r1, np.sin(a1) * r1, .014), (np.cos(a2) * r2, np.sin(a2) * r2, 0), (np.cos(a0) * r1, np.sin(a0) * r1, -.014), (np.cos(a1) * r1, np.sin(a1) * r1, -.014)]
        F += [(i, i + 1, i + 2), (i + 4, i + 3, i + 2), (i + 3, i, i + 2), (i + 1, i + 4, i + 2)]; C += [STEEL] * 4
    b.add(P, F, C); a = np.linspace(0, 2 * np.pi, 25); b.join(tube(np.c_[np.cos(a) * .235, np.sin(a) * .235, a * 0], .032, GOLD, 8, up=(0, 0, 1), cap=False)); b.join(tube([(-.23, 0, 0), (.23, 0, 0)], .030, DEEP, 8)); return b

# ================= 網手：一條大魚把頭吞進去，手上甩一張大網 =================
TEAL, BELLY, FIN, ROPE, LEAD = rgb("19c8d6", .5), rgb("f4fff2", .5), rgb("ffbe3a", .5), rgb("fff0c4", .5), rgb("8a94a4", .5)
def netter():
    fish = Bag(); seg = 24; rows = 13; P, F, C = [], [], []
    # 魚身：沿著 z 往後的橢圓管，前面的口是斜的（上唇蓋在額頭上，下唇在下巴），越往後越細、往上翹
    for i in range(rows):
        u = i / (rows - 1); rx = .415 * (1 - .93 * max(u - .12, 0) ** 1.35 / .88 ** 1.35) ; ry = .385 * (1 - .86 * max(u - .10, 0) ** 1.4 / .90 ** 1.4); cz = .16 - 1.02 * u; cy = 1.885 + .05 * u + .30 * max(u - .30, 0) ** 1.3
        for k in range(seg):
            a = 2 * np.pi * k / seg; s, c = np.sin(a), np.cos(a); tilt = (.20 * max(c, 0) - .02 * max(-c, 0)) * max(1 - u * 3.2, 0); back = -.10 * abs(s) ** 3 * max(1 - u * 3.2, 0); P.append((s * rx, cy + c * ry, cz + tilt + back))
    for i in range(rows - 1):
        for k in range(seg): j = (k + 1) % seg; F.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + j, i * seg + j)); a = 360 * (k + .5) / seg; low = 125 < a < 235; C.append(BELLY if low else rgb("0d93a8", .5) if (i + (k // 2)) % 4 == 0 and 2 < i < 11 else TEAL)
    fish.add(P, F, C); inside = np.array(P); mid = np.array([0, 1.885, 0]); fish.add(np.c_[inside[:, 0] * .93, mid[1] + (inside[:, 1] - mid[1]) * .93, inside[:, 2] - .01][:seg * 6], [f[::-1] for f in F[:seg * 5]], rgb("c5304a"))
    lip = inside[:seg]; fish.join(tube(np.r_[lip, lip[:1]] * [.975, 1, 1] + [0, 0, 0], .036, rgb("0d93a8", .5), 8, up=(0, 0, 1), cap=False))
    for k in list(range(-4, 5)): a = np.radians(k * 13); p = np.array([np.sin(a) * .385, 1.885 + np.cos(a) * .355, .355 - .11 * (1 - np.cos(a)) - .10 * abs(np.sin(a)) ** 3]); fish.join(cone(.034, .085, BELLY, 6).move(swing([0, 1, 0], [-.2 * np.sin(a), -1, .12]), p + [0, .01, 0]))
    for s in (-1, 1):                                                                                                       # 凸眼、胸鰭
        e = np.array([s * .345, 2.215, .04]); d = unit([s * .8, .25, .55]); fish.join(ball(.115, color=rgb("fbfbf2"), seg=14, rings=10).move(t=e)); fish.join(ball(.066, color=rgb("15151c"), seg=12, rings=8).move(t=e + d * .066)); fish.join(ball(.02, color=rgb("ffffff"), seg=6, rings=4).move(t=e + d * .125 + [0, .03, 0]))
        fish.join(tube(e + np.array([(np.cos(t) * .118 * s, np.sin(t) * .10 + .02, np.sin(t) * -.05 + .02) for t in np.linspace(.2, 2.9, 9)]), .024, rgb("0d93a8", .5), 6))
        f = plate([(0, -.06), (.16, -.17), (.30, -.16), (.36, -.05), (.30, .07), (.15, .08), (0, .06)], .035, FIN, rgb("d98414")).warp(lambda p, s=s: p * [s, 1, 1]); fish.join(f.move(spin([0, 1, 0], s * 48) @ spin([0, 0, 1], s * -14), (s * .35, 1.80, -.16)))
    ridge = [(-.30, 0), (.30, 0), (.20, .13), (.05, .24), (-.12, .27), (-.30, .16)]; fish.join(plate(ridge, .04, FIN, rgb("d98414")).move(spin([0, 1, 0], -90) @ spin([0, 0, 1], 0), (0, 2.26, -.27)))
    tail = [(0, -.05), (.16, -.24), (.42, -.44), (.36, -.14), (.31, 0), (.36, .14), (.42, .44), (.16, .24), (0, .05)]; fish.join(plate(tail, .045, FIN, rgb("d98414")).move(spin([1, 0, 0], -28) @ spin([0, 0, 1], 90), (0, 2.08, -.80), 1.1))
    # 臉：海草鬍子一條一條垂下來，加一對斜眉（同一顆頭的新兵是一臉害怕，他要像壞主意很多的漁夫）
    weed = Bag(); WA, WB = rgb("a8862c"), rgb("c9a63a")
    for k in range(9):
        a = (k - 4) * 15; top = round_(a, .272, 1.715 + .012 * abs(k - 4), 1.05); far = .23 - .022 * abs(k - 4); side = np.sin(np.radians(a)); curl = .05 * (-1) ** k
        weed.join(tube(curve([top, top + [side * .03, -far * .5, .045], top + [side * .06 + curl, -far, .05 + .02 * (k % 2)]], 7), [.052, .050, .046, .040, .032, .022, .008], WA if k % 2 else WB, 7))
    for s in (-1, 1):
        weed.join(tube(curve([(s * .012, 1.742, .315), (s * .09, 1.738, .312), (s * .17, 1.695, .275), (s * .225, 1.715, .245)], 8), [.022, .029, .031, .030, .027, .021, .014, .005], WB, 7))
        weed.join(tube([(s * .035, 1.985, .272), (s * .10, 2.015, .262), (s * .175, 2.035, .215)], [.018, .025, .010], WA, 7))
    # 身上：斜背一捆粗繩、腰間兩顆浮球
    coil = Bag()
    for off in (0, .055, .11): a = np.linspace(0, 2 * np.pi, 29); q = np.c_[np.cos(a) * .36, np.zeros(29), np.sin(a) * .30]; coil.join(tube(q @ spin([0, 0, 1], 52).T + [.0 + off * .75, 1.20 - off * .55, -.02], .036, [ROPE, rgb("c9ac6a")], 8, cap=False))
    belt = Bag()
    for x, z, c in ((.27, .16, "e8472f"), (.36, .02, "fbf3e4"), (-.30, .10, "e8472f")): belt.join(lathe([(.02, -.10), (.075, -.05), (.085, 0), (.075, .05), (.02, .10)], rgb(c), 12, close=True).move(t=(x, .87, z)))
    out = {"Helmet": ("head", fish), "Beard": ("head", weed), "Rope": ("chest", coil), "Floats": ("hips", belt)}
    for side in "lr": out["Cuff_" + side.upper()] = ("lowerarm." + side, ("along", lathe([(.07, 0), (.088, .03), (.082, .07), (.098, .10), (.092, .14), (.108, .17), (.10, .20)], ROPE, 12)))
    return out

def cast_net(hand, tilt, r=.80, drop=.55, many=16):
    """甩開的網：從手上張開成鐘形，菱形網眼，邊緣掛一圈鉛墜。hand＝手的位置，tilt＝網口朝哪。座標是角色的世界。"""
    b, lead = Bag(), Bag(); R = swing([0, 0, 1], tilt)
    def at(a, u):
        w = np.sin(min(u, 1) * np.pi / 2) ** 1.15; sag = .05 * np.sin(4 * a + .6) * u * u; return hand + R @ np.array([np.cos(a) * r * w, np.sin(a) * r * w, drop * u ** 1.5 + sag]) + np.array([0, -.10 * u * u, 0])
    for k in range(many):
        for s in (-1, 1): b.join(tube([at(2 * np.pi * k / many + s * 1.18 * u, u) for u in np.linspace(.06, 1, 13)], .0165, ROPE, 5))      # 兩個方向的斜線交叉成菱形
    a = np.linspace(0, 2 * np.pi, 41); b.join(tube([at(x, 1) for x in a], .034, rgb("d9b660", .5), 6, cap=False)); b.join(ball(.12, color=ROPE, seg=10, rings=6).move(t=at(0, 0)))
    for k in range(many // 2): lead.join(ball(.068, color=LEAD, seg=10, rings=6).move(t=at(4 * np.pi * k / many, 1)))
    return b, lead
