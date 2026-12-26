"""羅馬第二版的地面圖與 glb。用法：python rome_ground.py（要先跑 rome_build.py）
ground.png：RGB＝乘在地磚上的光與顏色（0.5＝不變），A＝石板露出多少（0＝全是沙）。平面展開，場內一公尺約 60 像素。"""
import importlib
import json
import struct
from scipy.spatial import cKDTree
from s2 import *
import rome_shape as E
os.environ["ARENA_WORK"] = WORK
sys.path.insert(0, os.path.join(HERE, "..", "arena"))
import arena_common as ac
SUN = np.array((.50, -.46, -.73))
SUN /= np.linalg.norm(SUN)
ac.SUN = SUN
sys.argv = ["x"]
G = importlib.import_module("3_ground")
NX, NY = 2560, 1664
# 公尺對貼圖位置：場內平均分，場外壓縮。網格的接點也在這幾個位置
BX, BY, BT = np.array([0, 18.8, 27, 40]), np.array([0, 11.5, 20, 40]), np.array([0, .44, .485, .498])
MEDAL = 3.5
uv = lambda x, y: (.5 + np.sign(x) * np.interp(np.abs(x), BX, BT), .5 - np.sign(y) * np.interp(np.abs(y), BY, BT))


def field(X, Y, scale, seed, o=4):
    lat = np.random.default_rng(seed).random((256, 256)).astype(np.float32)
    s, a, t = 0, 1.0, 0
    for i in range(o):
        s = s + a * map_coordinates(lat, [((Y * scale * 2 ** i + 5.1 * i) % 256).ravel(), ((X * scale * 2 ** i + 17.3 * i) % 256).ravel()], order=1, mode="grid-wrap").reshape(X.shape)
        t += a
        a *= .5
    return s / t


def shadow(w):
    from PIL import ImageDraw
    z = np.load(WORK + "/arena_rome.npz")
    im = Image.new("L", (w.n, w.n), 0)
    dr = ImageDraw.Draw(im)
    for key in z.files:
        n, t = key.split("|")
        if t != "P" or n.startswith("Fire"):
            continue
        P, I = z[key], z[n + "|I"]
        if n == "Pit":                                               # 平貼地面的東西不投影
            I = I[P[I][:, :, 2].max(1) > .10]
        q = P[:, :2] - P[:, 2:3] * SUN[:2] / SUN[2]
        S = np.stack(w.px(q[:, 0], q[:, 1]), 1)
        for t_ in I:
            dr.polygon([tuple(S[i]) for i in t_], fill=255)
    return np.asarray(im, np.float32) / 255


def paint_ground():
    cx, cy = (np.arange(NX) + .5) / NX - .5, .5 - (np.arange(NY) + .5) / NY
    X, Y = np.meshgrid(np.sign(cx) * np.interp(np.abs(cx), BT, BX), np.sign(cy) * np.interp(np.abs(cy), BT, BY))
    X, Y = X.astype(np.float32), Y.astype(np.float32)                # 像素中心不會剛好落在 0，除法安全
    deg = np.linspace(0, 360, 14401)[:-1]
    p, nr = E.edge(deg)
    dist, idx = cKDTree(p).query(np.stack([X.ravel(), Y.ravel()], 1), workers=-1)
    inside = (X / E.A) ** 2 + (Y / E.B) ** 2 < 1
    D = np.where(inside, dist.reshape(X.shape), -dist.reshape(X.shape)).astype(np.float32)      # 離牆往場內幾公尺
    S = (deg[idx].reshape(X.shape) / 360 * 2 * np.pi * E.R).astype(np.float32)                   # 沿著牆走了幾公尺
    LEN = 2 * np.pi * E.R
    Q, AN = np.hypot(X, Y), np.arctan2(X, -Y)
    big, mid, small = field(X, Y, .28, 31), field(X, Y, .9, 32), field(X, Y, 2.6, 33)
    r = np.random.default_rng(28)
    one = np.ones_like(X)

    tone = one[..., None] * np.array((1, 1, 1), np.float32)          # 石頭的顏色
    joint = np.zeros_like(X)                                         # 縫
    stone = np.zeros_like(X)                                         # 石板露出多少

    def slab(m, u, n, per, wid, seed, cols=((1, 1, 1),), a=.92, spread=.10):
        """把遮罩 m 的範圍切成一格一格：u 每 per 公尺一塊（n＝繞一圈幾塊），每塊深淺不同、有縫"""
        nonlocal tone, joint, stone
        i = np.floor(u / per).astype(int) % max(n, 1)
        c = np.random.default_rng(seed)
        v = (1 + c.normal(0, spread, n))[i][..., None] * np.array(cols, np.float32)[i % len(cols)]
        tone = np.where(m[..., None], v, tone)
        f = u / per % 1
        joint = np.where(m, np.maximum(joint, st(wid, wid * .3, np.minimum(f, 1 - f) * per)), joint)
        stone = np.where(m, a, stone)

    def rim(d0, wid=.045):
        nonlocal joint
        joint = np.maximum(joint, st(wid, wid * .3, np.abs(D - d0)) * inside)
    RED, DARK, CREAM = (.80, .50, .42), (.52, .50, .54), (1.06, 1.03, .98)
    # 1. 牆腳一圈大石板鑲邊：大塊、一條紅白相間的窄帶、收邊
    n1, n2, n3 = 68, 184, 76
    slab((D > -.6) & (D <= .95), S, n1, LEN / n1, .045, 1, a=1.0)
    slab((D > .95) & (D <= 1.42), S, n2, LEN / n2, .035, 2, (RED, CREAM, DARK, CREAM), 1.0, .07)
    slab((D > 1.42) & (D <= 1.80), S + .3, n3, LEN / n3, .04, 3, a=.95)
    for q in (.95, 1.42, 1.80):
        rim(q)
    # 2. 十六條放射的石條，從中央通到鑲邊；中間一道橢圓石環
    ring0, ring1 = 4.35, 5.25
    K = 16
    ra = np.arctan2(X / E.A, -Y / E.B)                               # 橢圓的角度，條與條才分得平均
    sec = ra / (2 * np.pi) * K
    off = (sec - np.round(sec)) * 2 * np.pi / K
    # 換算成離中線幾公尺
    gx, gy = np.gradient(ra, axis=1), np.gradient(ra, axis=0)
    px, py = np.maximum(np.gradient(X, axis=1), 1e-6), np.minimum(np.gradient(Y, axis=0), -1e-6)
    gx = np.where(np.abs(gx) > 1, 0, gx)
    side = np.abs(off) / np.maximum(np.hypot(gx / px, gy / py), 1e-4)
    along = np.where(D > 0, D, 0)
    spoke = (side < .40) & (D > 1.80) & (Q > MEDAL + .62) & ((np.round(sec).astype(int) % 2 == 0) | (D < ring0))
    slab(spoke, along, 40, .82, .04, 4, (CREAM, (.92, .90, .90)), .80)
    joint = np.maximum(joint, st(.05, .015, np.abs(side - .40)) * (D > 1.8) * (Q > MEDAL + .62) * ((np.round(sec).astype(int) % 2 == 0) | (D < ring0)))
    mring = (D > ring0) & (D <= ring1) & (Q > MEDAL + .5)
    n5 = 96
    arc = np.arctan2(X / (E.A - 4.8), -Y / (E.B - 4.8)) / (2 * np.pi) * n5
    slab(mring, arc, n5, 1.0, .05, 5, a=.90)
    mid_band = mring & (np.abs(D - 4.8) < .24)                       # 石環中間一條回紋
    u, v = (arc * 1.0 % 1) * 64, (D - 4.56) / .48 * 64
    key = np.zeros(X.shape, bool)
    for x0, y0, x1, y1 in ((2, 4, 62, 14), (2, 4, 12, 60), (2, 50, 48, 60), (38, 24, 48, 60), (22, 24, 48, 34)):
        key |= (u >= x0) & (u < x1) & (v >= y0) & (v < y1)
    tone = np.where((mid_band & key)[..., None], np.array(RED, np.float32) * .92, tone)
    joint = np.where(mid_band, joint * .4, joint)
    for q in (ring0, ring1, 4.54, 5.06):
        joint = np.maximum(joint, st(.045, .014, np.abs(D - q)) * (Q > MEDAL + .5))
    # 3. 中央：馬賽克外面再一圈放射石板
    b0 = (Q > MEDAL) & (Q <= MEDAL + .62)
    slab(b0, AN / (2 * np.pi) * 32, 32, 1.0, .05, 6, (CREAM, (.80, .77, .76)), .95)
    for q in (MEDAL, MEDAL + .62):
        joint = np.maximum(joint, st(.06, .02, np.abs(Q - q)))
    stone = np.where(Q <= MEDAL, 1.0, stone)
    # 4. 地門周圍一塊石板地
    for x, y in ((0, 7.35), (0, -7.35), (-13.6, 0), (13.6, 0)):
        m = np.maximum(np.abs(X - x), np.abs(Y - y)) < 1.42
        slab(m, (X - x) + 9.94, 40, .71, .04, 7, a=.86)
        joint = np.maximum(joint, m * st(.04, .012, np.abs(((Y - y) / .71 + 50) % 1 - .5) * 0 + np.minimum(((Y - y) / .71 + 50) % 1, 1 - ((Y - y) / .71 + 50) % 1) * .71))
        joint = np.maximum(joint, st(.05, .015, np.abs(np.maximum(np.abs(X - x), np.abs(Y - y)) - 1.42)))

    # ---- 沙蓋上去：一陣一陣掃過的，大塊、有方向 ----
    sweepn = field(X * .8 + .5 * Y, Y * 1.6 - .3 * X, .34, 41)
    drift = st(.50, .66, sweepn * .62 + mid * .28 + small * .10)
    keep = np.where(D < 1.85, .30, np.where(Q < MEDAL + .62, .42, .78))  # 鑲邊與中央大圖案露得多
    cover = np.clip(stone * (1 - drift * keep) - .10 * (small - .5) * (stone > 0), 0, 1)
    # 磨到露出底下石板的零星幾塊
    bare = st(.70, .78, field(X, Y, .45, 42) * .7 + small * .3) * (stone == 0) * inside
    cover = np.maximum(cover, bare * .55)
    out = np.clip(1.0 - .5 * st(.55, .7, mid * .6 + small * .4), 0, 1)
    slab_out = np.minimum(np.minimum(X / 2.2 % 1, 1 - X / 2.2 % 1), np.minimum(Y / 2.2 % 1, 1 - Y / 2.2 % 1)) * 2.2
    cover = np.where(D < -.6, out, cover)
    joint = np.where(D < -.6, st(.16, .05, slab_out) * st(-13, -7, D) * .7, joint)

    # ---- 光 ----
    L = np.repeat(one[..., None], 3, -1) * np.array((1.08, 1.02, .91), np.float32)
    w = np.clip(cover * 1.15, 0, 1)
    L = mix(L, L * tone, w)
    # 沙的大塊深淺：場中央亮、踩多的地方深
    L *= (.80 + .40 * big)[..., None] * (.90 + .20 * mid)[..., None]
    path = np.exp(-((D - 3.1) / .75) ** 2) + .8 * np.exp(-((D - 6.7) / .8) ** 2)                 # 常走的兩圈，沙被踩深
    L = mix(L, L * (.84, .78, .74), np.clip(path, 0, 1) * st(.38, .58, field(X, Y, .5, 44)) * (1 - w) * .85)
    L = mix(L, L * (1.07, 1.03, .95), st(.52, .68, field(X, Y, .2, 45)) * (1 - w) * .8)
    L = mix(L, L * (.94, .87, .82), st(.48, .32, field(X, Y, .2, 45)) * (1 - w) * .8)
    # 耙痕：鑲邊與石環之間一道一道
    rake = np.sin(D * 2 * np.pi / .26 + 2.5 * (mid - .5)) * st(1.9, 2.2, D) * st(4.2, 3.9, D) * st(.62, .48, field(X, Y, .42, 46))
    H = .26 * rake
    for _ in range(46):                                              # 掃過的長弧痕
        a, qd = r.random() * 6.28, np.sqrt(r.random())
        x0, y0 = (E.A - 2) * qd * np.cos(a), (E.B - 2) * qd * np.sin(a)
        rad, th, sp, wd = r.uniform(1.2, 3.2), r.random() * 6.28, r.uniform(.35, .85), r.uniform(.035, .06)
        ox, oy = X - x0 + rad * np.cos(th), Y - y0 + rad * np.sin(th)
        rr = np.hypot(ox, oy)
        t = (np.arctan2(oy, ox) - th + np.pi) % (2 * np.pi) - np.pi
        env = np.clip(1 - (t / sp) ** 2, 0, 1) ** .6 * (np.abs(t) < sp)
        for j in range(r.integers(1, 5)):
            e = np.abs(rr - rad - j * .17)
            ww = wd * env + 1e-4
            H += .8 * (-st(1, .2, e / ww) + .6 * st(1, 1.3, e / ww) * st(2.4, 1.4, e / ww)) * (env > 0) * (1 - .7 * w)
    H += 1.1 * gaussian_filter(w, 1.4)                               # 石板比沙高一點，邊緣有亮暗
    gx, gy = gaussian_filter(H, 1.0, order=(0, 1)), gaussian_filter(H, 1.0, order=(1, 0))
    L *= (1 + np.clip(gx * .55 + gy * .62, -.12, .14) * 2.8)[..., None]
    L = mix(L, L * (.36, .30, .34), joint * np.clip(w * 1.3 - .15, 0, 1) * .85)
    wi = G.World(19.4, 60)
    sh = wi.sample(gaussian_filter(shadow(wi), 3.0), X, Y)
    wo = G.World(40, 30)
    sh = np.where(np.maximum(np.abs(X), np.abs(Y)) < 19, sh, wo.sample(gaussian_filter(shadow(wo), 1.6), X, Y))
    # 高處拱廊的影子斜斜落在左上半圈的沙上，拱洞是亮的
    hgt = 5.4
    sx, sy = X - SUN[0] / -SUN[2] * hgt, Y - SUN[1] / -SUN[2] * hgt
    d2, i2 = cKDTree(p).query(np.stack([sx.ravel(), sy.ravel()], 1), workers=-1)
    d2 = np.where((sx / E.A) ** 2 + (sy / E.B) ** 2 < 1, -1, 1).ravel() * d2
    d2, s2_ = d2.reshape(X.shape), (deg[i2] / 360 * 2 * np.pi * E.R).reshape(X.shape)
    pitch = LEN / 40
    au = (s2_ / pitch % 1 - .5) * pitch
    hole = np.where(d2 < 1.35, np.hypot(au, d2 - 1.35), np.abs(au)) < .72
    hole &= (d2 < 3.2) & (d2 > .55)
    arc_sh = (d2 > 0) & ~hole
    arc_sh = gaussian_filter((arc_sh & (D > -.7)).astype(np.float32), 3.2)
    sh = np.maximum(sh, arc_sh * .74)
    L = mix(L, L * (.50, .47, .62), sh * .88)
    ao = st(.9, -.05, D) * (D > -1.5)
    L = mix(L, L * (.56, .52, .62), ao * .7)
    pool = np.exp(-((X - 1) / 13) ** 2 - ((Y + .5) / 8) ** 2)
    L *= (.86 + .24 * pool)[..., None]
    L = np.where((D < -.6)[..., None], L * (.72, .70, .74), L)
    L = mix(L, L * (.42, .42, .56), st(-7, -26, D))
    z = np.load(WORK + "/arena_rome.npz")
    for n in sorted({k.split("|")[0] for k in z.files if k.startswith("Fire")}):
        O = z[n + "|O"]
        d = np.hypot(X - O[0], Y - O[1])
        L += (np.exp(-(d / 2.0) ** 2) * .45 / (1 + .35 * max(O[2] - .8, 0)))[..., None] * np.array((1.0, .45, .10), np.float32)
    P = save("assets/arena/rome/ground.png", np.dstack([np.clip(L * .5, 0, 1), cover]))
    m = (Q > 5) & inside & (w < .2)
    print("ground", os.path.getsize(P) // 1024, "KB 沙平均", (L[m].mean(0) * (206, 172, 122)).astype(int))


def glb():
    code = open(os.path.join(HERE, "../arena/4_export.py"), encoding="utf8").read()
    ns = {"__name__": "export_defs"}
    exec(code[:code.rindex("\nfor d in [")], ns)

    def ground(_):
        gx, gy = (np.r_[-q[::-1], q[1:]] for q in (np.r_[BX, 90.0], np.r_[BY, 90.0]))
        P = np.array([(x, y, 0) for y in gy for x in gx], float)
        U = np.stack(uv(P[:, 0], P[:, 1]), 1)
        n = len(gx)
        I = [t for j in range(len(gy) - 1) for i in range(n - 1) for a in [j * n + i] for t in ((a, a + 1, a + n + 1), (a, a + n + 1, a + n))]
        return P, U, np.ones((len(P), 4)), np.array(I)
    ns["ground"] = ground
    ns["OUT"] = os.path.join(OUT, "assets/arena/rome")
    load = np.load
    ns["np"] = type("NP", (), {"__getattr__": lambda s, a: (lambda p, *q: load(WORK + "/arena_rome.npz")) if a == "load" else getattr(np, a)})()
    ns["export"](28)
    p = ns["OUT"] + "/arena_28.glb"
    b = open(p, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, rest = json.loads(b[20:20 + n]), b[20 + n:]
    j["images"], j["textures"] = [dict(name="atlas", uri="atlas.png")], [dict(source=0, sampler=0)]
    j["materials"][1]["pbrMetallicRoughness"]["baseColorTexture"]["index"] = 0
    s = json.dumps(j, separators=(",", ":")).encode()
    s += b" " * (-len(s) % 4)
    open(ns["OUT"] + "/arena_28_v2.glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 20 + len(s) + len(rest)) + struct.pack("<I4s", len(s), b"JSON") + s + rest)
    os.remove(p)


if "glb" not in sys.argv:
    paint_ground()
glb()
