"""鐵牆、陀螺、網手的裝備（數字來自 design/第二段角色樣張-1228/，面數減到遊戲用的量）。
頭上、身上的零件用「靜止姿勢」的座標（頭已經放大 1.25 倍：頭中心約 (0,1.87,0)，下巴 1.64，眼睛高 1.87，鼻尖 z .33）；
手上的東西用掛點座標（+Y 是武器尖端；盾是 +Z 朝前、原點在拳頭）。
每個函式回傳 {網格名: [(跟著誰, 零件)]}：骨頭名＝整塊跟著；"skirt"、"braid"＝照位置分給裙子、辮子的骨頭；("cuff", 骨頭, 粗)＝沿著前臂套上去。"""
import numpy as np
from shape import *
IRON, STEEL, DARK, BRASS = rgb("727d8e", .5), rgb("dde4ee", .5), rgb("31353e", .5), rgb("f2b632", .5)
TEAM = rgb("ffffff", 0)                                                                # 隊伍色
MID = np.array([0, 1.87, 0]); X, Y, Z = np.eye(3)
def around(a, r, y=0, z=1.0): a = np.radians(a); return np.array([np.sin(a) * r, y, np.cos(a) * r * z])
def yaw(a): return spin(Y, a)
def solid(c): return np.r_[c[:3], .85]                                                 # 直接用這個顏色，不打光
def dot(r, color, flat=1.0): return ball(r, r, r * flat, color, 5, 3)                    # 鉚釘、珠子：20 面

def merlons(b, r, y, w, h, d, color, cap, many, start=0):
    for k in range(many): a = start + 360 * k / many; b.join(block(w, d, h, color, .16, cap).move(yaw(a) @ spin(X, -90), around(a, r, y)))

# ================= 鐵牆：整個人是一座碉堡（身體是 Tripo 素體，t 是 tripo.Skin） =================
STONE, SAND, GREY = rgb("e6d9c0"), rgb("cbbda4"), rgb("b3aca2")
def sleeve(t, mid, axis, bones, rows, seg=14, front=Z, least=.05):
    """順著身體的粗細包一圈：rows 是 [(沿 axis 幾公尺, 離皮膚多遠, 顏色)]。"""
    axis = unit(axis); f = unit(front - axis * (np.asarray(front) @ axis)); l = np.cross(axis, f); P, F, C = [], [], []; a = np.arange(seg) * 2 * np.pi / seg
    far = np.array([[max(t.radius(mid, axis, np.degrees(q), h, bones), least) for q in a] for h, _, _ in rows]); far = far * .5 + (np.roll(far, 1, 1) + np.roll(far, -1, 1)) * .25
    for (h, out, _), r in zip(rows, far): P += [mid + axis * h + (f * np.cos(q) + l * np.sin(q)) * (k + out) for q, k in zip(a, r)]
    for i in range(len(rows) - 1): F += [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for k in range(seg)]; C += [rows[i][2]] * seg
    return Bag().add(P, F, C)
def tower(b, r, low, high, seg, rows=2):
    """塔身的石磚：一排排錯開的方塊貼在圓筒外面。"""
    h = (high - low) / rows
    for k in range(rows):
        for i in range(seg): a = 360 * (i + k * .5) / seg; b.join(block(2 * np.pi * r / seg - .014, h - .012, .045, (STONE, SAND, GREY)[(i * 2 + k) % 3], .16).move(yaw(a), around(a, r - .02, low + h * (k + .5))))

def wall(t):
    H = np.array([0, 0, .135]); head = Bag()                                             # 頭（放大後）的中線在 z .135；眉毛上緣 1.86、頭頂 2.14
    head.join(lathe([(.345, 1.895, BRASS), (.366, 1.905, BRASS), (.366, 1.965, IRON), (.338, 1.98, IRON), (.322, 2.13, IRON), (.395, 2.215, BRASS), (.412, 2.23, BRASS), (.405, 2.285, IRON), (.33, 2.29, IRON), (.32, 2.24, DARK), (.004, 2.25, DARK)], IRON, 18))
    head.join(lathe([(.330, 1.895), (.312, 2.10), (.004, 2.17)], DARK, 12))                  # 盔的裡面
    head.join(shell([(.345, 1.64), (.352, 1.75), (.350, 1.905)], .035, IRON, 82, 278, 12))
    for s in (-1, 1): head.join(block(.075, .37, .06, BRASS, .15).move(yaw(s * 80), around(s * 80, .315, 1.73)))
    merlons(head, .362, 2.275, .185, .15, .10, STONE, STONE, 8, 22.5)
    for a in (-30, 0, 30): head.join(block(.05, .085, .02, rgb("14161b"), .1).move(yaw(a) @ spin(X, -5), around(a, .322, 2.055)))
    for k in range(8): head.join(dot(.020, STEEL).move(t=around(k * 45 + 22.5, .366, 1.935)))
    head.move(t=H).warp(lambda p: H + [0, 1.9, 0] + (p - H - [0, 1.9, 0]) @ spin(X, -5).T)      # 往後仰一點，露出眉眼
    beard = Bag(); dark, lite = rgb("3a3d47"), rgb("595e6b"); C = np.array([0, 0, .20]); out = lambda a, y: t.radius(C, Y, a, y, ["head"])
    for row, (angles, y, w) in enumerate((((-62, -41, 41, 62), 1.468, .105), ((-50, -25, 0, 25, 50), 1.392, .115), ((-38, -13, 13, 38), 1.322, .115))):
        for k, a in enumerate(angles): r = out(a, max(y, 1.375)); beard.join(block(w, .066, .070, lite if (row + k) % 2 else dark, .14).move(yaw(a), C + around(a, r - .038, y)))
    w = t.W; arms = sum(w[b + q] for b in ("upperarm", "lowerarm") for q in (".l", ".r")); y = t.R[:, 1]; pick = (arms < .42) & (w["head"] < .22) & (y > .90) & (y < 1.55) & ~t.flap & (np.abs(t.R[:, 0]) < .56)
    plate_ = t.shell(pick, .030, IRON, BRASS, .045, rim_from=1.02); plate_["P"][:, 1] = np.maximum(plate_["P"][:, 1], .935); girdle = sleeve(t, (0, .86, -.01), Y, ["chest", "spine", "hips"], [(.035, .035, BRASS), (.095, .055, BRASS), (.105, .0, BRASS)], 16); emblem = Bag()
    for s in (-1, 1): emblem.join(ball(.062, .062, .035, BRASS, 10, 4).move(t=t.on((s * .235, 1.36), .045)))
    parts = {"Helmet": [("head", head)], "Outfit": [("head", beard), (None, plate_), ("chest", emblem), ("spine", girdle)], "Shield": [("handslot.l", gate())], "Sword": [("hold", mace())]}
    for side, s in (("l", 1), ("r", -1)):
        p = lathe([(.245, -.135, BRASS), (.245, -.085, IRON), (.222, -.075, SAND), (.222, .095, BRASS), (.250, .10, BRASS), (.250, .145, IRON), (.185, .15, DARK), (.12, .215, DARK), (.004, .245, DARK)], IRON, 12); tower(p, .218, -.075, .10, 8)
        merlons(p, .218, .135, .13, .095, .06, STONE, STONE, 6); parts["Pauldron_" + side.upper()] = [("pauldron." + side, p.move(spin(Z, -s * 24) @ spin(X, -6), (s * .60, 1.45, -.10), 1.08))]
        e, h = t.rest["lowerarm." + side][1], t.rest["wrist." + side][1]; L = np.linalg.norm(h - e)
        t.cover(e, h - e, "lowerarm." + side, L * .36, L * .94); parts["Outfit"].append(("lowerarm." + side, sleeve(t, e, h - e, ["lowerarm." + side, "wrist." + side], [(L * .30, .004, BRASS), (L * .30, .034, BRASS), (L * .44, .030, IRON), (L * .86, .020, BRASS), (L * 1.0, .026, BRASS), (L * 1.0, .002, BRASS)], 12)))
    return parts

def gate():
    """城牆盾：鐵框裡一塊塊石磚，上緣是城垛，中間一顆帶尖的銅釘頭。寬 1.30、高 1.35。"""
    b = Bag(); w, h = 1.26, 1.22; b.join(block(w, h, .06, DARK, .02).move(t=(0, 0, -.05))); b.add(np.array([[-w / 2, -h / 2, -.05], [w / 2, -h / 2, -.05], [w / 2, h / 2, -.05], [-w / 2, h / 2, -.05]]), [(3, 2, 1, 0)], rgb("5a3a24"))
    for s in (-1, 1): b.join(block(.12, h + .04, .17, IRON, .16, back=True).move(t=(s * (w / 2 - .03), 0, -.085))); b.join(block(w - .06, .13, .16, IRON, .16, back=True).move(t=(0, s * (h / 2 - .03), -.085)))
    rows = 4; hh = (h - .20) / rows; shades = [STONE, SAND, rgb("efe6d3"), GREY]
    for r in range(rows):
        xs = np.linspace(-.51, .51, 5) if r % 2 == 0 else np.array([-.51, -.3825, -.1275, .1275, .3825, .51])
        for k in range(len(xs) - 1): b.join(block(xs[k + 1] - xs[k] - .018, hh - .018, .07 + .008 * ((r + k) % 3), shades[(r * 3 + k * 2) % 4], .14).move(t=((xs[k] + xs[k + 1]) / 2, -h / 2 + .10 + hh * (r + .5), 0)))
    for k in range(5): b.join(block(.195, .18, .25, IRON, .10, STEEL, back=True).move(spin(X, -90), ((k - 2) * .29, h / 2 + .02, 0)))
    for s in (-1, 1):
        for y in np.linspace(-.42, .42, 4): b.join(dot(.036, BRASS, .7).move(t=(s * (w / 2 - .03), y, .083)))
    b.join(lathe([(.27, 0, BRASS), (.27, .05, DARK), (.21, .07, BRASS), (.165, .15, BRASS), (.065, .20, STEEL), (.004, .36, STEEL)], BRASS, 12).move(spin(X, 90), (0, 0, .06)))
    for k in range(6): a = np.radians(k * 60 + 30); b.join(dot(.024, STEEL).move(t=(np.cos(a) * .245, np.sin(a) * .245, .118)))
    b.warp(lambda p: np.c_[p[:, 0], p[:, 1], p[:, 2] - .22 * p[:, 0] ** 2]); return b.move(t=(.04, -.10, .24), k=.92)      # 往兩側微彎；拳頭在盾的後面

def mace():
    """流星錘：木柄、銅箍、一顆帶尖的鐵球。球心在握把上方 .62，尖端 .87。"""
    b = tube([(0, -.17, 0), (0, .50, 0)], .034, rgb("6b4429"), 7).join(ball(.052, color=IRON, seg=8, rings=4).move(t=(0, -.19, 0)))
    b.join(lathe([(.034, -.10, TEAM), (.044, -.09, TEAM), (.044, -.05, TEAM), (.034, -.04, TEAM)], TEAM, 8)); b.join(lathe([(.034, .38, BRASS), (.060, .40, BRASS), (.052, .47, BRASS)], BRASS, 8)); c = np.array([0, .62, 0]); b.join(ball(.165, color=IRON, seg=12, rings=7).move(t=c))
    for d in [(0, 1, 0)] + [(np.cos(q) * np.cos(e), np.sin(e), np.sin(q) * np.cos(e)) for e, many, o in ((.62, 5, 0), (0, 6, .5), (-.62, 5, .3)) for q in (np.arange(many) + o) * 2 * np.pi / many]: b.join(spike(.043, .105, STEEL, 5).move(swing(Y, np.array(d) + [1e-6, 0, 1e-6]), c + np.array(d) * .148))
    return b

# ================= 陀螺：一圈一圈的裙擺，兩手各一片鋸齒圓刃 =================
PINK, DEEP, GOLD = rgb("ff4fb4", .5), rgb("c21c80", .5), BRASS
SKIRT = [(.315, 1.02), (.42, .955), (.52, .86), (.60, .745), (.76, .69), (.86, .665)]      # 裙子的（半徑, 高）
def white(shade): return solid(rgb("ffffff") * [shade, shade, shade * 1.02, 1])            # 白條紋不打光：打了光最多只到六成六亮，會變灰；自己畫一點明暗
def stripes(rows, seg, turn_, wave=lambda t, r: 0, squash=1.0, shift=0.0, first=None, shades=None):
    P, F, C = [], [], []
    for i, (r, y) in enumerate(rows):
        for k in range(seg): t = 2 * np.pi * k / seg; a = t + i * turn_; P.append((np.sin(a) * r, y + wave(t, r), np.cos(a) * r * squash + shift))
    for i in range(len(rows) - 1):
        for k in range(seg): j = (k + 1) % seg; F.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k)); C.append(first if i == 0 and first is not None else PINK if (k // 3) % 2 == 0 else white(shades[i]))
    return np.array(P), F, C
def spinner(face):
    seg = 48; P, F, C = stripes(SKIRT, seg, .17, lambda t, r: .035 * (r / .86) ** 2 * np.sin(8 * t), shades=(.70, .76, .74, .90, .96)); skirt = Bag().add(P, [f[::-1] for f in F], C)
    inner = P.reshape(len(SKIRT), seg, 3)[[0, 1, 3, 5]][:, ::2].reshape(-1, 3) - [0, .055, 0]; n = seg // 2; skirt.add(inner, [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(3) for k in range(n)], DEEP)
    rim = P[-seg:]; skirt.join(tube(np.r_[rim, rim[:1]], .026, GOLD, 3, cap=False))
    for k in range(0, seg, 4): skirt.join(dot(.038, GOLD).move(t=rim[k] + [0, -.045, 0]))
    sash = lathe([(.322, .98), (.345, 1.01), (.345, 1.07), (.32, 1.10), (.16, 1.09)], DEEP, 18).join(lathe([(.10, 0, GOLD), (.085, .035, GOLD), (.04, .05, TEAM), (.004, .055, TEAM)], GOLD, 10).move(spin(X, 90), (0, 1.04, .335)))
    P, F, C = stripes([(.300, 1.955), (.330, 2.00), (.335, 2.07), (.295, 2.16), (.20, 2.235), (.09, 2.27), (.05, 2.275)], 24, .26, lambda t, r: .022 * np.cos(t), 1.03, -.015, DEEP, (0, .90, .97, 1, 1, 1)); wrap = Bag().add(P, F, C)
    wrap.join(ball(.05, .04, .03, GOLD, 8, 4).move(t=(0, 2.02, .335))); wrap.join(dot(.028, PINK).move(t=(0, 2.02, .362))); wrap.join(lathe([(.07, 2.24, GOLD), (.085, 2.27, GOLD), (.07, 2.32, GOLD)], GOLD, 8))
    # 辮子：從頭頂出來從腦後繞半圈甩到左邊（不經過臉前面），尾巴綁鐵球。比樣張壓低 14 公分，名牌才不用跟著推高（名牌照綁在 head 上的東西量，辮子不算）。
    path = braid_path(20); beads = np.r_[.058, .078 * (1 + .30 * np.abs(np.sin(np.arange(19) * 1.55))) * np.linspace(1.1, .74, 19)]; tail = tube(path, beads, rgb("26140f"), 6).join(tube(path[-4:-1], .080, GOLD, 6)); end = path[-1]; tail.join(ball(.125, color=IRON, seg=8, rings=5).move(t=end))
    for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)): tail.join(spike(.036, .075, STEEL, 4).move(swing(Y, np.array(d) + [1e-6, 0, 1e-6]), end + np.array(d) * .11))
    out = {"Helmet": [("head", wrap), ("braid", tail)], "Skirt": [("skirt", skirt), ("hips", sash)], "Sword": [("hold", ring())], "Sword_L": [("hold_l", ring())]}
    for side in "lr": out["Cuff_" + side.upper()] = [(("cuff", "lowerarm." + side, 1.36), lathe([(.075, 0, GOLD), (.082, .03, PINK), (.095, .09, white(.92)), (.10, .14, PINK), (.112, .20, GOLD), (.10, .225, GOLD)], PINK, 12))]
    return out

def braid_path(n):
    a = np.radians(np.linspace(330, 80, n - 1)); u = np.linspace(0, 1, n - 1); r = np.linspace(.05, .76, n - 1) ** .8; return np.r_[[(0, 2.27, 0)], np.c_[np.sin(a) * r, 2.325 + .05 * np.sin(np.pi * u) - .24 * u ** 2, np.cos(a) * r]]

def ring():
    """鋸齒圓刃：握在正中間的橫把，外圈一輪朝同一個方向歪的尖齒。圓面跟 +Y、+X 同一面。"""
    b = Bag(); n = 12; r0, r1, r2 = .235, .34, .435; P, F, C = [], [], []; steel = rgb("f2f6fc", .5)
    for z in (.016, -.016):
        for r in (r0, r1):
            for k in range(n): a = 2 * np.pi * k / n; P.append((np.cos(a) * r, np.sin(a) * r, z))
    for s, o in ((1, 0), (-1, n * 2)):
        for k in range(n):
            j = (k + 1) % n; F.append((o + k, o + n + k, o + n + j, o + j)[::s]); C.append(steel); a = 2 * np.pi * (k + 1.12) / n; P.append((np.cos(a) * r2, np.sin(a) * r2, 0)); F.append((o + n + k, len(P) - 1, o + n + j)[::s]); C.append(STEEL)
    b.add(P, F, C); a = np.linspace(0, 2 * np.pi, 17); b.join(tube(np.c_[np.cos(a) * .235, np.sin(a) * .235, a * 0], .034, GOLD, 5, up=(0, 0, 1), cap=False)); b.join(tube([(-.23, 0, 0), (.23, 0, 0)], .032, DEEP, 6)); return b

# ================= 網手：一條大魚把頭吞進去，手上甩一張大網 =================
TEAL, SHADE, BELLY, FIN, ROPE, LEAD = rgb("19c8d6", .5), rgb("0d93a8", .5), rgb("f4fff2", .5), rgb("ffbe3a", .5), rgb("fff0c4", .5), rgb("8a94a4", .5)
def netter(face):
    fish = Bag(); seg = 20; rows = 11; P, F, C = [], [], []
    for i in range(rows):
        u = i / (rows - 1); rx = .415 * (1 - .93 * max(u - .12, 0) ** 1.35 / .88 ** 1.35); ry = .385 * (1 - .86 * max(u - .10, 0) ** 1.4 / .90 ** 1.4); cz = .16 - 1.02 * u; cy = 1.885 + .05 * u + .30 * max(u - .30, 0) ** 1.3
        for k in range(seg): a = 2 * np.pi * k / seg; s, c = np.sin(a), np.cos(a); more = max(1 - u * 3.2, 0); P.append((s * rx, cy + c * ry, cz + (.20 * max(c, 0) - .02 * max(-c, 0)) * more - .10 * abs(s) ** 3 * more))
    for i in range(rows - 1):
        for k in range(seg): j = (k + 1) % seg; F.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + j, i * seg + j)); a = 360 * (k + .5) / seg; C.append(BELLY if 125 < a < 235 else SHADE if (i + k // 2) % 4 == 0 and 2 < i < 9 else TEAL)
    fish.add(P, F, C); P = np.array(P); fish.add((np.c_[P[:, 0] * .93, 1.885 + (P[:, 1] - 1.885) * .93, P[:, 2] - .01])[:seg * 4], [f[::-1] for f in F[:seg * 3]], rgb("c5304a"))
    lip = P[:seg]; fish.join(tube(np.r_[lip, lip[:1]] * [.975, 1, 1], .038, SHADE, 5, up=(0, 0, 1), cap=False))
    for k in range(-4, 5): a = np.radians(k * 13); fish.join(spike(.036, .085, BELLY, 4).move(swing(Y, [-.2 * np.sin(a), -1, .12]), [np.sin(a) * .385, 1.895 + np.cos(a) * .355, .355 - .11 * (1 - np.cos(a)) - .10 * abs(np.sin(a)) ** 3]))
    for s in (-1, 1):
        e = np.array([s * .345, 2.215, .04]); d = unit([s * .8, .25, .55]); fish.join(ball(.115, color=rgb("fbfbf2"), seg=10, rings=6).move(t=e)); fish.join(ball(.068, color=rgb("15151c"), seg=8, rings=5).move(t=e + d * .066)); fish.join(dot(.022, rgb("ffffff")).move(t=e + d * .125 + [0, .03, 0]))
        fish.join(tube(e + np.array([(np.cos(t) * .118 * s, np.sin(t) * .10 + .02, np.sin(t) * -.05 + .02) for t in np.linspace(.2, 2.9, 7)]), .026, SHADE, 4))
        f = plate([(0, -.06), (.16, -.17), (.30, -.16), (.36, -.05), (.30, .07), (.15, .08), (0, .06)], .035, FIN, rgb("d98414")).warp(lambda p, s=s: p * [s, 1, 1]); fish.join(f.move(spin(Y, s * 48) @ spin(Z, s * -14), (s * .35, 1.80, -.16)))
    fish.join(plate([(-.30, 0), (.30, 0), (.20, .13), (.05, .24), (-.12, .27), (-.30, .16)], .04, FIN, rgb("d98414")).move(spin(Y, -90), (0, 2.26, -.27)))
    fish.join(plate([(0, -.05), (.16, -.24), (.42, -.44), (.36, -.14), (.31, 0), (.36, .14), (.42, .44), (.16, .24), (0, .05)], .045, FIN, rgb("d98414")).move(spin(X, -28) @ spin(Z, 90), (0, 2.08, -.80), 1.1))
    # 臉：八字鬍兩撇翹在鼻子下，海草鬍子從下巴才開始，中間露出一張歪嘴壞笑（以前鬍子從鼻子下面蓋下來，看不到嘴）
    weed = Bag(); WA, WB = rgb("a8862c"), rgb("c9a63a"); on = face["at"]; my = face["mouth"]
    for k in range(7):
        x = (k - 3) * .072; y = my - .098 + .016 * abs(k - 3) ** 1.4; top = on(x, y, -.012); far = .21 - .018 * abs(k - 3); curl = .045 * (-1) ** k
        weed.join(tube(curve([top, top + [x * .1, -far * .5, .05], top + [x * .25 + curl, -far, .05 + .02 * (k % 2)]], 5), [.046, .048, .042, .030, .006], WA if k % 2 else WB, 5))
    for s in (-1, 1):
        weed.join(tube(np.array([on(s * x, my + dy, .012) for x, dy in ((.012, .072), (.075, .078), (.140, .062), (.190, .085), (.205, .125))]), [.016, .022, .022, .016, .004], WB, 5))
        weed.join(tube([(s * .035, 1.985, .272), (s * .10, 2.015, .262), (s * .175, 2.035, .215)], [.018, .025, .010], WA, 5))
    out = {"Eyes_On": [("head", grin(face))], "Helmet": [("head", fish)], "Outfit": [("head", weed)]}
    coil = Bag()
    for off in (0, .055, .11): a = np.linspace(0, 2 * np.pi, 19); q = np.c_[np.cos(a) * .36, np.zeros(19), np.sin(a) * .30]; coil.join(tube(q @ spin(Z, 52).T + [off * .75, 1.20 - off * .55, -.02], .037, [ROPE, rgb("c9ac6a")], 5, cap=False))
    out["Rope"] = [("chest", coil)]
    for x, z, c in ((.27, .16, "e8472f"), (.36, .02, None), (-.30, .10, "e8472f")): out["Outfit"].append(("hips", lathe([(.004, -.10), (.075, -.05), (.085, 0), (.075, .05), (.004, .10)], TEAM if c is None else rgb(c), 8).move(t=(x, .87, z))))
    for side in "lr": out["Outfit"].append((("cuff", "lowerarm." + side, 1.22), lathe([(.07, 0), (.088, .03), (.082, .07), (.098, .10), (.092, .14), (.108, .17), (.10, .20)], ROPE, 10)))
    net = cast_net(); out["Net"] = [("hold", net)]; return out

def grin(face):
    """歪嘴壞笑：一片暗紅的嘴、上排一條白牙，貼在臉上。右嘴角翹得比較高。"""
    b = Bag(); on = face["at"]; my = face["mouth"]; n = 9; x = np.linspace(-.105, .118, n); u = np.linspace(-1, 1, n); mid = my + .030 * u ** 2 + .016 * u; fat = .036 * np.sqrt(np.maximum(1 - np.abs(u) ** 2.6, 0))
    def strip(lo, hi, color, out): P = np.array([on(a, y, out) for a, y in zip(x, lo)] + [on(a, y, out) for a, y in zip(x, hi)]); b.add(P, [(k, k + 1, n + k + 1, n + k) for k in range(n - 1)], solid(rgb(color)))
    strip(mid - fat - .010, mid + fat + .010, "2a0f10", .010); strip(mid - fat, mid + fat, "8e2430", .014); strip(mid + fat * .05, mid + fat, "fffaf0", .018); return b

def cast_net(r=.80, drop=.55, many=14):
    """甩開的網：從手上張開成鐘形，菱形網眼，邊緣掛一圈鉛墜。掛點座標：手在原點，網口朝 +Y。遊戲丟出去的也是這一張。"""
    b = Bag(); tilt = lambda q: np.c_[q[:, 0], q[:, 2], -q[:, 1]]
    def at(a, u): w = np.sin(min(u, 1) * np.pi / 2) ** 1.15; return np.array([np.cos(a) * r * w, np.sin(a) * r * w, drop * u ** 1.5 + .05 * np.sin(4 * a + .6) * u * u])
    for k in range(many):
        for s in (-1, 1): b.join(tube([at(2 * np.pi * k / many + s * 1.18 * u, u) for u in np.linspace(.06, 1, 8)], .0175, ROPE, 3, cap=False))
    a = np.linspace(0, 2 * np.pi, 29); b.join(tube([at(x, 1) for x in a], .036, rgb("d9b660", .5), 4, cap=False)); b.join(ball(.11, color=ROPE, seg=7, rings=4))
    for k in range(many // 2): b.join(ball(.070, color=LEAD, seg=6, rings=4).move(t=at(4 * np.pi * k / many, 1)))
    return b.warp(tilt)
