"""獵人的裝備：狼頭皮、狼毛披肩、獸牙項鍊、背後一排矛（Quiver）、纏鐵鍊的倒鉤魚叉。照 design/七隻重畫-1228/設計圖_獵人.png，貼著 Tripo 素體做（t 是 tripo.Skin，座標是靜止姿勢、頭已放大）。
python gear_spear.py：把手上這支魚叉另存成丟出去飛的那一支 assets/foes/spear_flying_v2.glb（尖端朝 +Z、原點在握把，長度跟舊的一樣，判定不受影響）。"""
import os, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)) + "/../motion")                   # 單獨跑的時候找得到 rig
import numpy as np
from shape import *
from gear import IRON, STEEL, DARK, BRASS, TEAM, X, Y, Z, around, yaw, dot, sleeve
FUR, FUR2, CREAM, NIGHT = rgb("b9b6b2"), rgb("817d7c"), rgb("efe6d6"), rgb("4a4444"); WOOD, RED, BONE_ = rgb("8a5a34"), rgb("d8402c"), rgb("f4e8c8")
FLY = 2.08 / 1.90                                                                      # 舊的飛矛尖端離握把 2.08 公尺


def blade(outline, thick, color, edge=None):
    """菱形剖面的刀片：中間一條稜線最厚，邊緣是尖的。"""
    o = np.asarray(outline, float); n = len(o); lo, hi = o[:, 1].min(), o[:, 1].max(); ridge = [(0, lo + (hi - lo) * u) for u in (.15, .72)]; P = [(*p, 0) for p in o] + [(*ridge[0], thick / 2), (*ridge[1], thick / 2), (*ridge[0], -thick / 2), (*ridge[1], -thick / 2)]; F, C = [], []
    for k in range(n):
        j = (k + 1) % n; near = lambda p: 0 if abs(p[1] - ridge[0][1]) < abs(p[1] - ridge[1][1]) else 1; a, b = near(o[k]), near(o[j]); c = color if k % 2 else (edge if edge is not None else color)
        for s, fl in ((0, 1), (2, -1)):
            f = [k, j, n + s + b] if a == b else [k, j, n + s + b, n + s + a]; F.append(tuple(f[::fl])); C.append(c)
    return Bag().add(P, F, C)


def harpoon():
    """+Y 是尖端，握把在原點：尖端 1.90、尾端 -0.88。"""
    p = tube([(0, -.82, 0), (0, 1.18, 0)], .036, WOOD, 7).join(tube([(0, -.13, 0), (0, .13, 0)], .045, TEAM, 7)).join(tube([(0, 1.02, 0), (0, 1.36, 0)], [.050, .058], IRON, 7)).join(tube([(0, -.90, 0), (0, -.78, 0)], [.026, .054], IRON, 7))
    p.join(blade([(0, 0), (.075, .03), (.125, .16), (.075, .30), (0, .60), (-.075, .30), (-.125, .16), (-.075, .03)], .11, STEEL, rgb("c4cedd", .5)).move(t=(0, 1.30, 0)))
    for s in (-1, 1):
        for y, w, h in ((1.36, .27, .20), (1.12, .23, .20)): p.join(tube(curve([(s * .03, y, 0), (s * w * .72, y + .03, 0), (s * w, y - h, 0)], 5), [.040, .040, .034, .022, .003], STEEL, 5))
    t = np.linspace(0, 1, 11)
    for i, a in enumerate(t): q = a * 13; at = np.array([np.cos(q) * .056, .96 - a * .70, np.sin(q) * .056]); p.join(ring(.044, .014, IRON).move(yaw(np.degrees(-q)) @ spin(X, 60 if i % 2 else -30), at))
    return p
def ring(r, w, color):
    a = np.linspace(0, 2 * np.pi, 7); return tube(np.c_[np.cos(a) * r, np.sin(a) * r * 1.35, a * 0], w, color, 4, up=(0, 0, 1), cap=False)


def tuft(at, way, size, color):
    """一撮毛：根部收小、三成的地方最寬，毛尖往外翹一點，顏色淡一點。"""
    r, tip = size * .30, np.r_[color[:3] * .72 + CREAM[:3] * .28, color[3]]; P = [(0, -.06 * size, 0), (r, .30 * size, 0), (0, .30 * size, r * .62), (-r, .30 * size, 0), (0, .30 * size, -r * .62), (0, size, size * .10)]
    return Bag().add(P, [f for k in range(4) for f in ((0, 1 + k, 1 + (k + 1) % 4), (5, 1 + (k + 1) % 4, 1 + k))], [color, tip] * 4).move(swing(Y, np.asarray(way, float) + [1e-6, 0, 1e-6]), at)


def wolf(t):
    """狼頭皮：罩在頭頂，上顎停在額頭，臉和戰紋整個露出來。"""
    h = Bag(); C0 = np.array([0, 1.93, -.005]); R = np.array([.345, .305, .375]); b = ball(1, color=FUR, seg=18, rings=10); U = b.P[0]
    keep = lambda m: not (m[2] > .10 and m[1] < .16) and m[1] > -.92; F = [f for f, _ in b.F if keep(U[list(f)].mean(0))]; tone = [FUR2 if U[list(f)].mean(0)[1] > .55 and abs(U[list(f)].mean(0)[0]) < .34 else FUR for f in F]
    h.add(U * R + C0, F, tone); h.add(U * (R - .024) + C0, [f[::-1] for f in F], NIGHT)
    rows = [(.205, .105, 2.125, .24), (.165, .088, 2.120, .36), (.118, .068, 2.110, .46), (.088, .050, 2.105, .525)]; P, Fm, Cm = [], [], []; n = 10       # 吻部
    for rx, ry, cy, z in rows: P += [(np.cos(q) * rx, cy + np.sin(q) * ry, z) for q in np.arange(n) * 2 * np.pi / n + np.pi / n]
    for i in range(3): Fm += [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for k in range(n)]; Cm += [CREAM if 5 <= k <= 8 or k in (0, 4) else FUR2 for k in range(n)]
    Fm.append(tuple(range(3 * n, 4 * n))); Cm.append(CREAM); h.add(P, Fm, Cm); h.join(ball(.056, .042, .040, rgb("201c1e", .5), 8, 5).move(t=(0, 2.145, .540)))
    for s in (-1, 1):
        for z, x, l in ((.500, .060, .062), (.440, .100, .090), (.370, .135, .058), (.300, .165, .050)): h.join(spike(.022, l, BONE_, 5).move(spin(X, 180), (s * x, 2.075, z)))
        h.join(ball(.050, .034, .030, np.r_[rgb("ffc21a")[:3], .85], 8, 5).move(spin(Z, s * 22), (s * .138, 2.200, .272))); h.join(ball(.015, .028, .014, rgb("120e0e"), 6, 4).move(t=(s * .134, 2.200, .298)))
        h.join(tube([(s * .05, 2.205, .345), (s * .14, 2.245, .290), (s * .235, 2.280, .185)], [.016, .030, .010], FUR2, 5))
        ear = blade([(-.105, 0), (.105, 0), (.075, .17), (0, .36), (-.075, .17)], .10, FUR, FUR2); ear.join(Bag().add([(-.055, .03, .054), (.055, .03, .054), (.036, .16, .050), (0, .26, .030), (-.036, .16, .050)], [tuple(range(5))], rgb("d9a08c"))); h.join(ear.move(spin(Z, -s * 26) @ yaw(s * 14) @ spin(X, -8), (s * .200, 2.150, .02)))
        for k, (a, y, l) in enumerate(((52, 2.055, .13), (60, 1.965, .16), (66, 1.865, .18), (72, 1.765, .20), (80, 1.665, .22), (100, 1.600, .24), (124, 1.62, .24), (150, 1.62, .24))): h.join(tuft(around(s * a, .335, y, 1.02) + C0 * [0, 0, 1], (s * .45, -1, .10 if a < 90 else -.25), l * 1.15, (FUR, FUR2, CREAM)[k % 3]))
    for r, (up, turns) in enumerate(((48, (110, 145, 180, 215, 250)), (22, (92, 122, 152, 180, 208, 238, 268)), (-6, (100, 130, 160, 200, 230, 260)), (-30, (96, 122, 150, 180, 210, 238, 264)))):       # 後腦與兩側：順著頭往下鋪的毛
        for k, a in enumerate(turns): e, a = np.radians(up), np.radians(a); n = np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)]); down = unit(np.array([0, -1., 0]) + n * n[1]); h.join(tuft(C0 + n * R * 1.005, down + n * .22, .20 + .03 * ((k + r) % 2), (FUR, FUR2, FUR, CREAM)[(k * 3 + r) % 4]))
    h.hard = 62; return h


def mantle(t):
    """披在肩上的狼毛：一圈一圈往下疊的毛撮，胸口空著。"""
    b = Bag(); c = np.array([0, 0, -.07])
    for row, (y, rx, rz, l, many) in enumerate(((1.300, .47, .27, .24, 15), (1.385, .39, .24, .23, 13), (1.455, .29, .20, .20, 11))):
        for k in range(many):
            a = (k + .5 * (row % 2)) * 360 / many + 180; a = (a + 180) % 360 - 180
            if abs(a) < (46, 44, 40)[row]: continue
            q = np.radians(a); b.join(tuft(c + [np.sin(q) * rx, y - .02 * abs(np.sin(q)), np.cos(q) * rz], (np.sin(q) * .75, -.85, np.cos(q) * .55), l, (FUR, FUR2, FUR, CREAM)[(k * 3 + row) % 4]))
    P, F = [], []; n = 18                                                                     # 毛底下的皮，蓋住脖子到肩膀
    for y, rx, rz in ((1.29, .455, .255), (1.40, .38, .23), (1.50, .22, .17)): P += [c + [np.sin(q) * rx, y - .05 * abs(np.sin(q)), np.cos(q) * rz] for q in np.radians(np.linspace(48, 312, n))]
    for i in range(2): F += [(i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k) for k in range(n - 1)]
    b.add(P, F, FUR2); b.hard = 62; return b
def pelt():
    """背後垂下來的狼皮，下緣一撮一撮，加一條尾巴。"""
    b = Bag(); nx, ny = 8, 5
    for lay in (0, 1):
        P, F, C = [], [], []
        for i in range(ny):
            u = i / (ny - 1)
            for k in range(nx + 1): v = k / nx * 2 - 1; P.append((v * (.30 + .13 * u), 1.36 - .72 * u - (.10 if k % 2 else -.02) * (u > .99), -.335 - .10 * u + .10 * v * v + .026 * lay))
        for i in range(ny - 1):
            for k in range(nx): q = (i * (nx + 1) + k, (i + 1) * (nx + 1) + k, (i + 1) * (nx + 1) + k + 1, i * (nx + 1) + k + 1); F.append(q[::-1] if lay == 0 else q); C.append(NIGHT if lay else FUR2 if k in (3, 4) else FUR)
        b.add(P, F, C)
    for i, y in enumerate((1.18, .98, .78)):
        for k in range(5): x = (k - 2 + .5 * (i % 2)) * .15; b.join(tuft((x, y, -.36 - .03 * i + x * x), (x * .3, -1, -.35), .20, (FUR, CREAM, FUR2)[(k + i) % 3]))
    b.hard = 62; return b.join(tube(curve([(0, .84, -.42), (0, .66, -.50), (0, .47, -.54), (0, .32, -.50)], 6), [.045, .075, .095, .09, .06, .010], [FUR2, FUR, FUR2, CREAM, CREAM], 7))


def quiver():
    b = box(.30, .32, .13, rgb("6a4226"), .03).move(t=(0, 1.12, -.415)).join(box(.33, .05, .16, BRASS, .015).move(t=(0, 1.23, -.415)))
    for k, a in enumerate((-46, -22, 22, 46)):
        L = 1.12 if abs(a) > 30 else 1.36; s = tube([(0, -.30, 0), (0, L - .22, 0)], .024, WOOD, 5).join(tube([(0, L - .32, 0), (0, L - .20, 0)], .040, RED, 6)).join(blade([(0, 0), (.075, .11), (0, .32), (-.075, .11)], .06, STEEL, IRON).move(t=(0, L - .22, 0))); b.join(s.move(spin(Z, -a) @ spin(X, -5), (a * .0016, 1.10, -.43 - .02 * (k % 2))))
    return b


def green(t):
    """皮裙染成墨綠，腰帶留咖啡。"""
    from PIL import Image, ImageDraw
    tex = t.b.tex; size = tex.shape[0]; m = Image.new("L", (size, size)); d = ImageDraw.Draw(m)
    for f in t.I[t.flap[t.I].all(1)]: d.polygon([tuple(u * size) for u in t.b.UV[f]], fill=255, outline=255)
    on = np.asarray(m)[..., None] / 255.; c = tex / 255.; g = c.mean(-1, keepdims=True); gold = np.clip((c[..., :1] - c[..., 2:] - .28) / .10, 0, 1); t.b.tex = (np.clip(c + (g * [.95, 1.30, .72] * 1.05 - c) * on * (1 - gold), 0, 1) * 255).astype("uint8")


def hunter(t):
    green(t); neck = Bag(); C = np.array([0, 0, -.05]); r = lambda a, y: t.radius(C, Y, a, y, ["chest", "spine", "head"])
    path = [t.on((x, 1.375 - .16 * np.cos(x / .24 * np.pi / 2)), .022) for x in np.linspace(-.235, .235, 11)]; neck.join(tube(path, .017, rgb("5a3620"), 5))
    for k, (i, l) in enumerate(((1, .10), (3, .13), (5, .18), (7, .13), (9, .10))): x, y, z = path[i]; neck.join(tube(curve([(x, y + .01, z + .012), (x, y - l * .5, z + .040), (x * 1.06, y - l, z + .020)], 4), [l * .22, l * .22, l * .14, .003], BONE_, 6)).join(ball(.028, .022, .024, rgb("5a3620"), 6, 4).move(t=(x, y, z + .014)))
    coil = Bag()
    for k in range(8): a = 2 * np.pi * k / 8; coil.join(ring(.050, .015, IRON).move(yaw(52) @ spin(Z, np.degrees(np.arctan2(.10 * np.sin(a), .16 * np.cos(a)))) @ yaw(80 if k % 2 else 12), np.array([.325, .765, .125]) + yaw(52) @ np.array([np.cos(a) * .10, np.sin(a) * .16, 0])))      # 一圈鐵鍊掛在左腰，一節一節看得出來
    out = {"Helmet": [("head", wolf(t))], "Outfit": [("chest", mantle(t)), ("chest", neck), ("hips", coil), ("cape", pelt())], "Quiver": [("chest", quiver())], "Sword": [("hold", harpoon())]}
    return out


if __name__ == "__main__":
    import json, struct
    g = harpoon().move(spin(X, 90), k=FLY).done(38); buf = b""; views, accs = [], []
    for x, typ, comp in ((g["P"].astype("<f4"), "VEC3", 5126), (g["N"].astype("<f4"), "VEC3", 5126), (g["U"].astype("<f4"), "VEC2", 5126), (g["C"].astype("<f4"), "VEC4", 5126), (g["I"].reshape(-1).astype("<u4"), "SCALAR", 5125)):
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)); buf += x.tobytes(); accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=len(x), type=typ, **(dict(min=x.min(0).tolist(), max=x.max(0).tolist()) if len(accs) == 0 else {})))
    j = dict(asset=dict(version="2.0", generator="tools/art/leaders_v2/gear_spear.py"), scene=0, scenes=[dict(nodes=[0])], nodes=[dict(name="Spear", mesh=0)], meshes=[dict(name="Spear", primitives=[dict(attributes=dict(POSITION=0, NORMAL=1, TEXCOORD_0=2, COLOR_0=3), indices=4, material=0)])], materials=[dict(name="skin", pbrMetallicRoughness=dict(metallicFactor=0))], accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(buf))]); js = json.dumps(j).encode(); js += b" " * (-len(js) % 4)
    path = os.path.dirname(os.path.abspath(__file__)) + "/../../../assets/foes/spear_flying_v2.glb"; open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + buf); print("飛的魚叉", len(g["I"]), "面，z", g["P"][:, 2].min().round(2), g["P"][:, 2].max().round(2))
