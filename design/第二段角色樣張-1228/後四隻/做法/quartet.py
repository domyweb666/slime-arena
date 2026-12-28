"""獵人、冠軍、裂地、三連跳的身材、臉、膚色。tool/build.py（正式工具的副本）在做模型的途中叫這裡：
bones/flesh＝改骨頭位置與身材，paint＝改貼圖，dress＝加粗、裝上臉與裝備（gear4.py）。座標是遊戲方向的公尺：+x 左手邊、+y 上、+z 前面。"""
import numpy as np, zlib
from PIL import Image, ImageFilter
from scipy import ndimage
import gear4
from shape import *
hx = lambda h: np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
ease = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
HIP, ANKLE = .839, .184
from cast4 import CAST      # 身材表
# 倒下時跟著哪根骨頭噴飛；沒寫的留在身上
BONES = {"Quiver": "chest", "Sword_L": "handslot.l", "Pauldron_R": "pauldron.r"}
WHO = C = None; UP = np.zeros(3)
def pick(who):
    global WHO, C, UP
    WHO, C = who, CAST[who]; UP = np.array([0, (HIP - ANKLE) * (C["leg"] - 1), 0])

LEG, ARM = ("UpLeg", "Leg", "Foot", "Toe"), ("Arm", "ForeArm", "Hand")
kind = lambda n: "leg" if any(k in n for k in LEG) else "arm" if any(k in n for k in ARM) else "body"
def longer(P):
    y = P[:, 1]; Q = P.copy(); Q[:, 1] = np.where(y > ANKLE, ANKLE + (y - ANKLE) * C["leg"], y); return Q
def bones(trip):
    out = {}; global SHO; SHO = {s: trip[S + "Arm"][1].copy() for S, s in (("Left", 1), ("Right", -1))}
    for n, (R, T) in trip.items():
        if kind(n) == "leg": T = longer(T[None])[0] if n.split("Leg")[0] not in ("LeftUp", "RightUp") else T + UP
        elif kind(n) == "arm": s = 1 if n.startswith("Left") else -1; T = SHO[s] + (T - SHO[s]) * C["arm"] + [s * C["wide"], 0, 0] + UP
        else: T = T + UP + ([np.sign(T[0]) * C["wide"] * .5, 0, 0] if "Shoulder" in n else [0, 0, 0])
        out[n] = (R, T)
    return out
def flesh(P, W, idx):
    """W 是舊骨頭名字的權重。腿拉長、肩膀推開、手臂放大，權重多少就動多少。"""
    g = lambda *names: sum(W[:, idx[b + s]] for b in names for s in (".l", ".r"))
    leg, arm = g("upperleg", "lowerleg", "foot", "toes")[:, None], g("upperarm", "lowerarm", "wrist", "hand")[:, None]; clav = g("shoulder")[:, None]
    side = np.where(P[:, :1] > 0, 1, -1); S = np.where(side > 0, SHO[1], SHO[-1]); out = side * [C["wide"], 0, 0]
    Q = (1 - leg - arm - clav) * (P + UP) + leg * longer(P) + arm * (S + (P - S) * C["arm"] + out + UP) + clav * (P + out * .5 + UP)
    head = ease(1.60, 1.70, P[:, 1]) * W[:, idx["head"]]; return Q + head[:, None] * (skull(P) - P)
def skull(P):
    """頭骨改形，每隻的臉型都不同（還沒放大 1.25 倍之前）。"""
    x, y, z = P.T.copy(); m = 1.78; low = ease(1.80, 1.66, y); top = ease(1.80, 2.02, y)
    if WHO == "hunter": x = x * (.90 - .10 * low); y = m + (y - m) * 1.07; z = z * (1 + .06 * low)                      # 瘦長、尖下巴
    if WHO == "champion": x = x * (1.0 + .04 * low); z = z + .015 * low                                                 # 方下巴
    if WHO == "crack": x = x * (1.06 + .10 * low - .10 * top); y = m + (y - m) * (1 - .10 * top); z = z + .03 * low       # 寬下巴、扁頭頂
    if WHO == "triple": x = x * (.92 - .14 * low); y = np.where(y < m, m + (y - m) * 1.06, m + (y - m) * 1.10); z = z + .02 * low
    return np.stack([x, y, z], 1)

# ================= 貼圖：抹掉原本的五官，換膚色、裙色，畫臉紅、刺青、裂紋 =================
def raster(uv, tri, size, vals):
    """把每個頂點的值鋪到貼圖上。"""
    out = np.zeros((size, size, vals.shape[1])); hit = np.zeros((size, size), bool); q = uv * size - .5
    for t in tri:
        a, b, c = q[t]; lo = np.floor(np.minimum(np.minimum(a, b), c)).astype(int); hi = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int); d = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(d) < 1e-9: continue
        X, Y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1)); u = ((X - a[0]) * (c[1] - a[1]) - (Y - a[1]) * (c[0] - a[0])) / d; v = ((b[0] - a[0]) * (Y - a[1]) - (b[1] - a[1]) * (X - a[0])) / d
        ok = (u >= -.02) & (v >= -.02) & (u + v <= 1.02); w = np.stack([1 - u - v, u, v], -1)[ok]; y, x = Y[ok] % size, X[ok] % size; out[y, x] = w @ vals[t]; hit[y, x] = True
    return out, hit
def cracks(P, seeds, wide):
    """平面 Voronoi 的邊＝裂紋；回傳每個點離最近的裂紋多近（0～1）。"""
    d = np.sort(np.linalg.norm(P[..., None, :] - seeds, axis=-1), -1); return np.clip(1 - (d[..., 1] - d[..., 0]) / wide, 0, 1)
def paint(img, uv, P, N, tri, W, idx):
    """P 是改過身材、還沒放大頭的站姿。"""
    size = 1024; im = np.asarray(img.resize((size, size), Image.LANCZOS)).astype(float) / 255; P = P - UP
    _, key = np.unique(P.round(5), axis=0, return_inverse=True); key = key.reshape(-1); n = key.max() + 1; E = np.r_[tri[:, :2], tri[:, 1:], tri[:, [2, 0]]]; E = key[np.r_[E, E[:, ::-1]]]
    mean = np.zeros((n, 3)); np.add.at(mean, E[:, 0], np.array([P[key == i][0] for i in range(n)])[E[:, 1]]); cnt = np.bincount(E[:, 0], minlength=n)[:, None]; hollow = (((mean / np.maximum(cnt, 1))[key] - P) * N).sum(1)      # 凹的地方畫暗一點
    v = np.c_[P, N, hollow, W[:, idx["head"]], sum(W[:, idx[b + s]] for b in ("hips",) for s in ("",)), sum(W[:, idx[b + s]] for b in ("upperarm", "lowerarm", "shoulder", "hand", "wrist") for s in (".l", ".r"))]
    T, hit = raster(uv, tri, size, v); p, nn, hol, head, hips, arm = T[..., :3], T[..., 3:6], T[..., 6], T[..., 7], T[..., 8], T[..., 9]; x, y, z = p[..., 0], p[..., 1], p[..., 2]
    val = im.max(-1); sat = 1 - im.min(-1) / np.maximum(val, .01); skin = ease(.42, .62, val) * ease(.15, .3, sat) * (im[..., 0] > im[..., 2] * 1.15); gold = (im[..., 1] > im[..., 0] * .72) & (im[..., 2] < im[..., 0] * .45); skin = skin * ~gold
    flat_ = hit & (y > 1.1) & (y < 1.4) & (skin > .9); ref = np.median(im[flat_], 0); want = hx(C["skin"])
    lum = im @ [.3, .59, .11] / (ref @ [.3, .59, .11]); toned = want * np.clip(lum, 0, 1.25)[..., None] ** np.array([.9, 1.05, 1.15]); im = im * (1 - skin[..., None]) + toned * skin[..., None]
    leather = (1 - skin) * ((y > .55) & (y < 1.04) & (np.abs(x) < .42)) * (1 - ease(.45, .6, arm)) * ~gold; k = np.clip(val / .36, 0, 1.6)[..., None]; im = im * (1 - leather[..., None]) + np.clip(hx(C["skirt"]) * k, 0, 1) * leather[..., None]
    # 頭：整顆重塗，凹處暗、鼻頭與臉頰紅
    face = ease(.3, .6, head) * ease(1.46, 1.50, y); base = want * (np.clip(1.0 - hol * 26, .72, 1.08) * (.94 + .07 * nn[..., 1]))[..., None]
    blush = np.exp(-((np.abs(x) - .13) ** 2 + (y - 1.715) ** 2) / .0022) * .30 + np.exp(-(x ** 2 + (y - 1.735) ** 2) / .0011) * (z > .17) * .38 + (np.abs(x) > .20) * .18; base = base * (1 - blush[..., None] * [0.0, .42, .40])
    im = im * (1 - face[..., None]) + base * face[..., None]; lay = lambda m, c: im * (1 - np.clip(m, 0, 1)[..., None]) + hx(c) * np.clip(m, 0, 1)[..., None]; skin2 = np.maximum(skin, face)
    rng = np.random.default_rng(5)
    if WHO == "hunter":                                                                                                 # 藍色戰紋：兩頰各兩道；下巴鬍渣
        for off in (0, .034): im = lay(face * (z > .02) * ease(.0105, .007, np.abs(y - 1.712 + off - .22 * (np.abs(x) - .10))) * (np.abs(x) > .078) * (np.abs(x) < .20), "2d6fb5")
        im = lay(face * (z > .0) * ease(1.70, 1.66, y) * .45, "5a4334")
        for off in (0, .05): im = lay(skin * (arm > .5) * ease(.012, .008, np.abs(y - 1.20 - off)), "2d6fb5")
    if WHO == "crack":                                                                                                  # 皮膚像燒過的石頭，裂紋發亮
        seeds = np.c_[rng.uniform(-1.0, 1.0, 150), rng.uniform(.1, 2.1, 150), rng.uniform(-.35, .35, 150)]; c = cracks(p, seeds, .016); some = ease(.0, .25, np.sin(x * 9 + 1) + np.sin(y * 8) + np.sin(z * 11) + .15) * skin2 * (arm < .5) * (1 - face * (np.abs(x) < .13) * (z > .05))
        im = lay(ease(.0, .5, c) * some * .85, "5b2a18"); im = lay(ease(.45, .8, c) * some, "ff9a2e")
    if WHO == "triple": im = lay(hit * ease(.30, .27, y) * (np.abs(x) < .5), "f0781c")                                    # 腳塗成靴子的顏色，腳趾頂出來也看不到
    if WHO == "triple":                                                                                                 # 剃到剩頭頂一片短髮；手臂三道橘線
        im = lay(face * ease(1.90, 1.93, y + .05 * (z < 0)) * .92, "2a1a16")
        for off in (0, .045, .09): im = lay(skin * (arm > .5) * ease(.015, .011, np.abs(y - 1.20 - off)), "ff8a2a")
    bleed = ndimage.distance_transform_edt(~hit, return_distances=False, return_indices=True); im = np.where(hit[..., None], im, im[tuple(bleed)])
    return Image.fromarray((np.clip(im, 0, 1) * 255).round().astype("u1"))

# ================= 裝上去 =================
def dress(meshes, rest, order, idx, skin, bind, facing):
    body = meshes["Body"]; here = {b: np.linalg.inv(skin[i])[:3, 3] for b, i in idx.items()}; P = body["P"].astype(float); add = np.zeros_like(P); kids = {"upperarm": "lowerarm", "lowerarm": "wrist", "upperleg": "lowerleg", "lowerleg": "foot"}
    for k in range(4):                                                                                                  # 照骨頭加粗，頭不變
        for j in np.unique(body["J"][:, k]):
            n = order[j]; base, _, side = n.partition("."); f = C["bulk"].get(base)
            if not f: continue
            on = body["J"][:, k] == j; d = P[on] - here[n]
            if base in kids: ax = unit(here[kids[base] + "." + side] - here[n]); d = d - np.outer(d @ ax, ax)
            elif base in ("chest", "spine", "hips"): d = d * [1, 0, 1]
            elif base in ("foot", "toes"): d = d * [1, .3, 1]
            add[on] += d * (f - 1) * body["W"][on, k][:, None]
    P = P + add; body["P"] = P.astype("<f4"); M = np.array([np.linalg.inv(bind[i]) @ skin[i] for i in range(len(order))])
    calm = np.einsum("nk,nkij,nj->ni", body["W"], M[body["J"]], np.c_[P, np.ones(len(P))])[:, :3]; at = {b: rest[b][1].copy() for b in order}
    tri = body["I"].reshape(-1, 3); own = body["W"][np.arange(len(P)), 0] > .5; headv = np.isin(body["J"][:, 0], [idx["head"]]) & own
    hide = getattr(gear4, "UNDER_" + WHO, None)                                                                          # 胸甲底下永遠看不到的皮膚拿掉，省面數
    if hide: gone = np.isin(body["J"][:, 0], [idx["chest"], idx["spine"]]) & hide(calm - UP); body["I"] = tri[~gone[tri].all(1)].reshape(-1); print("胸甲底下拿掉", int(gone[tri].all(1).sum()), "面")
    gear4.start(calm - UP, tri[headv[tri].all(1)], {b: v - UP for b, v in at.items()}, C); out = getattr(gear4, WHO)()
    for name, (how, bag, *more) in out.items():
        g = bag.done(*more); n = len(g["P"]); J = np.zeros((n, 4), "<u2"); W = np.zeros((n, 4), "<f4"); W[:, 0] = 1; Q, N = g["P"], g["N"]
        if how == "hold": R, T = rest["handslot.r"]; Q, N = Q @ R.T + T, N @ R.T; bone = "handslot.r"
        elif how == "hold_l": R, T = rest["handslot.l"]; Q, N = Q @ R.T + T, N @ R.T; bone = "handslot.l"
        else: Q = Q if how.startswith("foot") else Q + UP; bone = "chest" if how == "cape" else how
        J[:, 0] = idx[bone]
        if how == "cape": k = ease(0, .28, 1.5606 + UP[1] - Q[:, 1]); J[:, 1] = idx["cloth_b"]; W[:, 0], W[:, 1] = 1 - k, k
        if name.startswith("Boot"):                                                                                     # 彈簧靴併進身體：腳底貼地才會算到彈簧
            K = np.linalg.inv(skin[idx[bone]]) @ bind[idx[bone]]; g = dict(P=(Q @ K[:3, :3].T + K[:3, 3]), N=N @ K[:3, :3].T, C=g["C"], U=g["U"], I=g["I"]); first = len(body["P"])
            for a, b in (("P", g["P"]), ("N", g["N"]), ("C", g["C"]), ("U", g["U"]), ("J", J), ("W", W)): body[a] = np.concatenate([body[a], b.astype(body[a].dtype)])
            body["I"] = np.r_[body["I"], g["I"].reshape(-1) + first]; continue
        meshes[name] = dict(P=Q.astype("<f4"), N=N.astype("<f4"), U=g["U"].astype("<f4"), C=g["C"].astype("<f4"), J=J, W=W, I=g["I"].reshape(-1))
