"""冠軍的裝備：左右展開的紅羽冠、桂冠、金胸甲（貼著身體的肌肉長，不會噴飛）、金肩甲護腕護脛、紅披風、雙手大劍。照 design/七隻重畫-1228/設計圖_冠軍.png，貼著 Tripo 素體做（t 是 tripo.Skin）。"""
import numpy as np
from shape import *
from gear import STEEL, TEAM, X, Y, Z, around, yaw, dot, sleeve
from gear_spear import blade
GOLD, DGOLD, PALE = rgb("ffc53a", .5), rgb("c8841c", .5), rgb("ffe08a", .5); RED, RED2, WINE, HAIR, HAIR2, RUBY = rgb("ea2a34"), rgb("b01222"), rgb("7c101c"), rgb("e0a62c"), rgb("c98a1e"), rgb("ff2a3c", .5)


def sun(r, center=RUBY, rays=8):
    """太陽徽章：朝 +Y，中間一顆紅寶石。"""
    b = lathe([(r * .62, -.01, DGOLD), (r * .60, r * .20, GOLD), (r * .44, r * .30, center), (r * .30, r * .48, center), (r * .004, r * .56, center)], GOLD, 8); P, F, C = [], [], []
    for k in range(rays): a = 2 * np.pi * k / rays; d = np.pi / rays; i = len(P); P += [(np.sin(a - d) * r * .60, r * .10, np.cos(a - d) * r * .60), (np.sin(a) * r, r * .04, np.cos(a) * r), (np.sin(a + d) * r * .60, r * .10, np.cos(a + d) * r * .60), (np.sin(a) * r * .6, r * .22, np.cos(a) * r * .6)]; F += [(i, i + 1, i + 3), (i + 1, i + 2, i + 3)]; C += [PALE, DGOLD]
    return b.add(P, F, C)


def leaf(L, c):
    """月桂葉：圓胖的橢圓、葉尖鈍，中間一條葉脈；從原點往 +Y 長，正面朝 +Z。"""
    o = [(0, 0), (.17, .22), (.215, .50), (.13, .82), (0, 1.0), (-.13, .82), (-.215, .50), (-.17, .22)]; P = [(x * L, y * L, 0) for x, y in o] + [(0, L * .30, L * .10), (0, L * .74, L * .09), (0, L * .5, -L * .05)]; F, C = [], []
    for k, v in enumerate((8, 8, 9, 9, 9, 9, 8, 8)): F.append((k, (k + 1) % 8, v)); C.append(c if k < 4 else PALE)
    F += [(2, 9, 8), (6, 8, 9)]; C += [c, PALE]
    return Bag().add(P, F, C)


def crown():
    """金冠圈＋兩排桂葉＋羽冠。頭髮是素體的，冠飛掉以後頭還是完整的。"""
    h = Bag(); c = np.array([0, 0, .015]); sx, sz = .345, .425; at = lambda a, y, out=0.: c + [np.sin(np.radians(a)) * (sx + out), y, np.cos(np.radians(a)) * (sz + out)]
    h.join(lathe([(.99, 1.935, DGOLD), (1.03, 1.945, GOLD), (1.03, 2.045, GOLD), (.98, 2.06, DGOLD), (.93, 2.06, DGOLD)], GOLD, 20).warp(lambda p: p * [sx, 1, sz] + c))
    for s in (-1, 1):
        for k in range(9):                                                                  # 葉子從額頭正中往兩邊順著冠圈疊過去，貼著冠、不往外刺
            a = s * (12 + k * 17.5)
            for dy, tilt, L in ((.035, 62, .175), (-.020, 100, .165)): h.join(leaf(L, GOLD).move(yaw(a) @ spin(Z, -s * tilt) @ spin(X, 9), at(a, 1.995 + dy, .025)))
    h.join(sun(.115).move(spin(X, 84), at(0, 2.005, .030)))
    n = 13; P, F, C = [], [], []; y0, z0 = 2.02, .02; prof = ((.27, .045), (.44, .075), (.585, .040)); m = 6; ang = np.radians(np.linspace(-88, 88, n))      # 羽冠：左右展開的半圓刷子
    for i, a in enumerate(ang):
        for j, (r, w) in enumerate(prof): rr = r * (1 + (.045 if j == 2 and i % 2 else 0)); P += [(np.sin(a) * rr, y0 + np.cos(a) * rr, z0 + w), (np.sin(a) * rr, y0 + np.cos(a) * rr, z0 - w)]
    for i in range(n - 1):
        col = RED if i % 2 else RED2
        for j in (0, 2): F += [(i * m + j, i * m + j + 2, (i + 1) * m + j + 2, (i + 1) * m + j)[::-1], (i * m + j + 1, i * m + j + 3, (i + 1) * m + j + 3, (i + 1) * m + j + 1)]; C += [col, col]
        F.append((i * m + 4, i * m + 5, (i + 1) * m + 5, (i + 1) * m + 4)[::-1]); C.append(rgb("ff5a50"))
    for i, fl in ((0, 1), (n - 1, -1)): F.append((i * m, i * m + 1, i * m + 3, i * m + 5, i * m + 4, i * m + 2)[::fl]); C.append(RED2)
    h.add(P, F, C); a = np.radians(np.linspace(-92, 92, 13)); h.join(tube(np.c_[np.sin(a) * .300, y0 + np.cos(a) * .285, a * 0 + z0], .046, GOLD, 6)); return h


def curls(t):
    """頭頂與後腦的捲髮，一球一球貼著素體的頭；冠飛掉也留著。"""
    b = Bag(); c = np.array([0, 1.88, -.02]); V = t.R[t.W["head"] > .8] - c; far = np.linalg.norm(V, axis=1); U = V / far[:, None]
    for r, (up, turns) in enumerate(((78, (20, 200)), (54, (0, 52, 104, 156, 208, 260, 312)), (30, (120, 150, 180, 210, 240)), (2, (118, 142, 166, 194, 218, 242)))):
        for k, a in enumerate(turns): e, a = np.radians(up), np.radians(a); n = np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)]); on = U @ n > .985; size = .092 + .012 * ((k + r) % 2); b.join(ball(size, size * .62, size, (HAIR, HAIR2)[(k + r) % 2], 7, 4).move(swing(Y, n), c + n * (far[on].max() if on.any() else .3)))
    return b


def cloak(t):
    b = Bag(); nx, ny = 10, 7
    for lay in (0, 1):
        P, F, C = [], [], []
        for i in range(ny):
            u = i / (ny - 1)
            for k in range(nx + 1): v = k / nx * 2 - 1; P.append((v * (.33 + .24 * u ** .7), 1.44 - 1.16 * u + .03 * v * v * (1 - u), -.410 - .115 * u - .06 * np.sin(np.pi * u) + .12 * v * v * (.25 + .75 * u) + .026 * lay + .032 * np.cos(v * 9.4) * u))
        for i in range(ny - 1):
            for k in range(nx): q = (i * (nx + 1) + k, (i + 1) * (nx + 1) + k, (i + 1) * (nx + 1) + k + 1, i * (nx + 1) + k + 1); F.append(q[::-1] if lay == 0 else q); C.append(GOLD if i == ny - 2 else RED if lay == 0 else WINE)
        b.add(P, F, C)
    return b
def collar():
    """披風領口：從背後繞到兩邊鎖骨，用金扣別住。"""
    b = Bag()
    for s in (-1, 1): b.join(tube(curve([(0, 1.44, -.36), (s * .20, 1.47, -.31), (s * .285, 1.455, -.12), (s * .235, 1.37, .085)], 6), [.055, .062, .062, .055, .048, .03], RED, 7))
    return b


def sword():
    """雙手大劍：握把從 -.42 到 .12，尖端 1.95。右手在原點、左手在 -.25。"""
    w = tube([(0, -.42, 0), (0, .10, 0)], .040, RED2, 8).join(ball(.072, color=GOLD, seg=8, rings=5).move(t=(0, -.47, 0))).join(tube([(0, -.44, 0), (0, -.385, 0)], .056, GOLD, 8)).join(tube([(0, -.145, 0), (0, -.105, 0)], .048, GOLD, 8))
    for s in (-1, 1): w.join(tube(curve([(0, .15, 0), (s * .20, .17, 0), (s * .33, .10, 0), (s * .39, -.02, 0)], 6), [.075, .072, .064, .056, .046, .012], GOLD, 7))
    for a in (90, -90): w.join(sun(.115).move(spin(X, a), (0, .16, .045 * np.sign(a))))
    w.join(blade([(.135, .18), (.165, .30), (.125, .44), (.165, 1.42), (.180, 1.58), (0, 1.95), (-.180, 1.58), (-.165, 1.42), (-.125, .44), (-.165, .30), (-.135, .18)], .10, rgb("e4ebf5", .5), rgb("c9d4e4", .5)))
    for s in (1, -1): w.join(Bag().add([(-.050, .24, .030), (.050, .24, .030), (.050, 1.20, .056), (0, 1.40, .052), (-.050, 1.20, .056), (0, .24, .062), (0, 1.25, .070)], [(0, 5, 6, 4), (5, 1, 2, 6), (6, 2, 3), (4, 6, 3)], [GOLD, PALE, PALE, GOLD]).move(yaw(0 if s > 0 else 180)))
    return w


def tunic(tex, t):
    """胸甲底下露出來的肚皮畫成紅布衣，跳起來伸展時才不會露一截肉。"""
    from PIL import Image, ImageDraw
    size = tex.shape[0]; w = t.W; arms = sum(w[b + q] for b in ("upperarm", "lowerarm", "wrist", "hand") for q in (".l", ".r")); y = t.R[:, 1]; on = (arms < .3) & (y > .80) & (y < 1.05) & ~t.flap; m = Image.new("L", (size, size)); d = ImageDraw.Draw(m)
    for f in t.I[on[t.I].all(1)]: d.polygon([tuple(u * size) for u in t.b.UV[f]], fill=255, outline=255)
    skin = (tex[..., 0] > .45) & (tex[..., 2] > .36 * tex[..., 0]); on = (np.asarray(m) > 0) & skin; tex = tex.copy(); tex[on] = tex[on].mean(-1, keepdims=True) * [1.05, .16, .20]; return tex


def champion(t):
    w = t.W; arms = sum(w[b + q] for b in ("upperarm", "lowerarm") for q in (".l", ".r")); y = t.R[:, 1]
    pick = (arms < .42) & (w["head"] < .12) & (y > .925) & (y < 1.46) & ~t.flap & (np.abs(t.R[:, 0]) < .42); chest = t.shell(pick, .026, GOLD, PALE, .040, rim_from=1.00); badge = Bag()
    badge.join(sun(.105).move(spin(X, 78), t.on((0, 1.235), .030)))
    for s in (-1, 1): badge.join(lathe([(.075, 0, DGOLD), (.072, .025, GOLD), (.045, .035, PALE), (.004, .045, PALE)], GOLD, 10).move(spin(X, 62), t.on((s * .235, 1.335), .030)))
    out = {"Helmet": [("head", crown())], "Outfit": [(None, chest), ("chest", badge), ("cape", cloak(t)), ("chest", collar()), ("head", curls(t))], "Sword": [("hold", sword())]}
    for side, s in (("l", 1), ("r", -1)):
        p = Bag()
        for r, yy in ((.235, -.115), (.222, -.030), (.196, .050)): p.join(lathe([(r + .012, yy, DGOLD), (r + .018, yy + .022, GOLD), (r * .96, yy + .070, GOLD), (r * .80, yy + .125, GOLD)], GOLD, 12))
        p.join(ball(.158, .10, .158, GOLD, 10, 5).move(t=(0, .135, 0))).join(sun(.085).move(spin(X, 50), (0, .185, .115))); out["Pauldron_" + side.upper()] = [("pauldron." + side, p.move(spin(Z, -s * 26) @ spin(X, -4), (s * .485, 1.325, -.125), 1.0))]
        e, h = t.rest["lowerarm." + side][1], t.rest["wrist." + side][1]; L = np.linalg.norm(h - e); t.cover(e, h - e, "lowerarm." + side, L * .34, L * .94)
        out["Outfit"].append(("lowerarm." + side, sleeve(t, e, h - e, ["lowerarm." + side, "wrist." + side], [(L * .26, .004, DGOLD), (L * .26, .036, PALE), (L * .40, .034, GOLD), (L * .86, .020, PALE), (L * 1.0, .030, PALE), (L * 1.0, .002, PALE)], 12)))
        k, f = t.rest["lowerleg." + side][1], t.rest["foot." + side][1]; d = f - k; L = np.linalg.norm(d); t.cover(k, d, "lowerleg." + side, L * .12, L * .72)
        g = sleeve(t, k, d, ["lowerleg." + side], [(L * .02, .004, DGOLD), (L * .02, .036, PALE), (L * .16, .030, GOLD), (L * .66, .028, PALE), (L * .80, .036, PALE), (L * .80, .002, PALE)], 12); g.join(ball(.085, .095, .055, GOLD, 8, 5).move(t=k + [0, -.015, .120])); out["Outfit"].append(("lowerleg." + side, g))
    return out
