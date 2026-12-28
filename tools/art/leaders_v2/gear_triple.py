"""三連跳的裝備：橘頭帶與三根長羽毛、胸前皮帶和三顆金牌、橘靴、腳下的彈簧、兩把彎刀。收到的 t 是 tripo.Skin。寫法看 gear.py。"""
import cv2, numpy as np
from shape import *
from gear import around as round_, yaw, sleeve
flat = lambda h: rgb(h, .85); Y = np.array([0, 1., 0])
ORANGE, ORANGE2, BLUE, CREAM = rgb("f47a22"), rgb("cc5410"), rgb("3f7fd0"), flat("f6ecd8"); GOLD, STEEL, DARK, HIDE = rgb("f2b632", .5), rgb("c3ccd8", .5), rgb("3a3d46", .5), rgb("7a4a2c"); PLATE = -.45      # 彈簧底盤在鞋底下面多少
def blade2(outline, thick, color, edge=None):
    """有稜線的刀片：中間厚、邊緣薄。outline 逆時針 (x, y)。"""
    o = np.asarray(outline, float); n = len(o); lo, hi = o[:, 1].min(), o[:, 1].max(); r = np.c_[o[:, 0] * .30, lo + (o[:, 1] - lo) * .90 + (hi - lo) * .03]; P = np.r_[np.c_[o, np.zeros(n)], np.c_[r, np.full(n, thick / 2)], np.c_[r, np.full(n, -thick / 2)]]; F, C = [], []; e = edge if edge is not None else color
    for k in range(n): j = (k + 1) % n; F += [(k, j, n + j, n + k), (j, k, 2 * n + k, 2 * n + j)]; C += [e, e]
    F += [tuple(range(n, 2 * n)), tuple(range(2 * n, 3 * n))[::-1]]; C += [color, color]; return Bag().add(P, F, C)

def feather(L, w):
    """長羽毛：根部白、中間橘、藍、尖端白，往後彎。"""
    n = 10; u = np.linspace(0, 1, n); wide = np.interp(u, [0, .10, .40, .75, .92, 1], [.02, .075, .115, .110, .070, .01]) * w; y = L * np.sin(u * 1.2) / np.sin(1.2); z = -.26 * L * u ** 2.2; P, F, C = [], [], []
    for i in range(n): P += [(-wide[i], y[i], z[i] - .012), (0, y[i], z[i] + .026), (wide[i], y[i], z[i] - .012), (0, y[i], z[i] - .030)]
    for i in range(n - 1):
        c = CREAM if i >= 7 or i < 2 else flat("3f7fd0") if i >= 5 else flat("ee7420")
        for k in range(4): F.append((i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k)); C.append(c)
    return Bag().add(P, F, C).join(tube([(0, y[i], z[i] + .026) for i in range(0, n - 1, 2)], .011, CREAM, 4))
def ribbon(P, N, w, h, color):
    """貼著身體的皮帶：P 是路線、N 是往外的方向。"""
    P, N = np.array(P), np.array(N); d = np.gradient(P, axis=0); s = np.cross(N, d); s /= np.linalg.norm(s, axis=1)[:, None]; n = len(P); V = np.concatenate([P + s * w - N * .02, P + s * w * .9 + N * h, P - s * w * .9 + N * h, P - s * w - N * .02]); return Bag().add(V, [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(3) for i in range(n - 1)], color)


def triple(t):
    H = np.array([0, 0, -.045]); band = sleeve(t, H, Y, ["head"], [(1.985, .004, ORANGE2), (1.99, .030, ORANGE), (2.085, .028, ORANGE2), (2.09, -.02, ORANGE2)], 18)
    for s, l in ((-1, .24), (1, .30)): band.join(tube(curve([(s * .02, 2.03, -.36), (s * .10, 1.99, -.46), (s * .16, 2.03 - l, -.51)], 5), [.03, .045, .05, .045, .012], ORANGE, 5))
    for a in (-32, 0, 32):
        L = .80 if a else .94; r = t.radius(H, Y, a, 2.03, ["head"]) + .02; at = H + round_(a, r, 2.075); band.join(feather(L, 1).move(spin([0, 0, 1], -a * 1.05) @ spin([1, 0, 0], -10), at)); band.join(ball(.048, .050, .034, GOLD, 8, 4).move(t=at + [0, .015, .012]))
    B = ["chest", "spine", "hips", "shoulder.l", "shoulder.r"]; mid = np.array([0, 0, -.04]); wear = Bag(); r_ = lambda a, y: t.radius(mid, Y, a, y, B)
    for s in (-1, 1):
        for a0, a1 in ((40, -62), (140, 242)):                                              # 前後各兩條，交叉
            A = np.linspace(a0, a1, 14) * s; y = np.linspace(1.36, 1.055, 14); N = [round_(a, 1) for a in A]; wear.join(ribbon([mid + round_(a, max(r_(a + d, h + e) for d in (-9, 0, 9) for e in (-.03, 0, .03)) + .008, h) for a, h in zip(A, y)], N, -.034, .016, HIDE))
    for x, y in ((-.115, 1.30), (.115, 1.30), (0, 1.185)): wear.join(lathe([(.066, 0, GOLD), (.066, .022, GOLD), (.052, .034, GOLD), (.046, .026, GOLD), (.003, .036, GOLD)], GOLD, 12).move(spin([1, 0, 0], 86), t.on((x, y), .012)))
    outfit = []; low = t.R[:, 1] < .30; t.gone |= low[t.I].all(1)
    for side, s in (("l", 1), ("r", -1)):
        a = t.rest["foot." + side][1]; f = np.array([a[0], 0, a[2]]); R = yaw(s * 14); boot = ball(1, color=ORANGE, seg=12, rings=7).warp(lambda p: np.c_[p[:, 0] * .165, np.maximum(p[:, 1], -.50) * .185 + .100, p[:, 2] * .265 + .085])
        boot.join(lathe([(.02, -.03, ORANGE2), (.160, -.03, ORANGE2), (.170, .0, ORANGE2), (.165, .035, ORANGE2), (.15, .045, ORANGE2)], ORANGE2, 14, sz=1.55).move(t=(0, 0, .085)))
        for k in (-1, 0, 1): boot.join(ball(.052, .045, .055, ORANGE, 7, 4).move(t=(k * .078, .055, .325 - abs(k) * .022)))
        boot.join(lathe([(.105, .10, ORANGE), (.110, .24, ORANGE), (.132, .27, ORANGE), (.134, .325, ORANGE), (.115, .34, ORANGE2), (.09, .30, ORANGE2)], ORANGE, 12)); outfit.append(("foot." + side, boot.move(R, f)))
        q = np.linspace(0, 3, 28); r = .150; coil = tube(np.c_[np.cos(q * 2 * np.pi) * r, -.045 - q / 3 * (-PLATE - .10), np.sin(q * 2 * np.pi) * r + .04], .030, rgb("8d97a5", .5), 5); outfit.append(("coil." + side, coil.move(R, f)))
        outfit.append(("spring." + side, lathe([(.10, PLATE + .055, DARK), (.180, PLATE + .055, ORANGE), (.192, PLATE + .035, ORANGE), (.186, PLATE, ORANGE2), (.01, PLATE, ORANGE2)], ORANGE, 14).move(t=(0, 0, .04)).move(R, f)))
    return {"Helmet": [("head", band)], "Straps": [("chest", wear)], "Outfit": outfit, "Sword": [("hold", knife(-1))], "Sword_L": [("hold_l", knife(1))]}


def knife(s):
    """彎刀：刀尖在握把上方 .98。"""
    w = tube([(0, -.13, 0), (0, .12, 0)], .034, HIDE, 7).join(ball(.05, color=GOLD, seg=8, rings=5).move(t=(0, -.16, 0))).join(box(.24, .055, .085, GOLD, .02).move(t=(0, .13, 0)))
    b = blade2([(.055, .15), (.12, .40), (.16, .62), (.12, .82), (-.06, .98), (-.045, .76), (-.065, .52), (-.055, .15)], .055, STEEL, rgb("ffffff", .5)); return w.join(b).move(yaw(0 if s > 0 else 180))


def paint(tex, t):
    """頭髮加深、皮裙染成藍色：裙片那幾塊貼圖，銅釘不動。"""
    n = tex.shape[0]; m = np.zeros((n, n), "uint8"); f = t.I[t.flap[t.I].all(1)]; cv2.fillPoly(m, [np.round(q).astype("int32") for q in t.b.UV[f] * n - .5], 1); m = cv2.dilate(m, np.ones((5, 5), "uint8")) * 1.
    h = np.zeros((n, n), "uint8"); f = t.I[(t.W["head"][t.I].min(1) > .9) & (t.b.W[:, t.b.id["Eye"]][t.I].max(1) < .5)]; cv2.fillPoly(h, [np.round(q).astype("int32") for q in t.b.UV[f] * n - .5], 1); top, low = tex.max(-1), tex.min(-1); k = (h * (1 - np.clip(((top - low) / np.maximum(top, .01) - .22) / .12, 0, 1)) * (1 - np.clip((top - .60) / .1, 0, 1)))[..., None]; tex = tex * (1 - k * .55)      # 頭髮、眉毛畫深一點
    l = tex @ [.299, .587, .114]; r, g, b = np.moveaxis(tex, -1, 0); brass = np.clip((g - b - .22) / .08, 0, 1) * np.clip((l - .38) / .08, 0, 1); k = (m * (1 - brass))[..., None]; blue = np.clip(np.array([.42, .92, 1.55]) * (l[..., None] * 1.25 + .06), 0, 1); return tex + (blue - tex) * k
