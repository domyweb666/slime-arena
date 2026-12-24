"""四個場地的地面光影圖與 glb。用法：python a2_ground.py 16 20 24 28

ground_XX.png：RGB＝乘在地磚上的光與顏色（0.5＝不變），A＝第二張地磚露出多少（16、20 是草，24、28 是石板）。
會讓人看出重複的東西（裂紋、刮痕、色塊、濕泥、鑲在地上的石環）全部畫在這張，整個場地只出現一次。
"""
import importlib
import json
import struct
from s2 import *
os.environ["ARENA_WORK"] = WORK
sys.path.insert(0, os.path.join(HERE, "..", "arena"))
import arena_common as ac
ac.SUN = SUN
ac.OUT = os.path.join(OUT, "assets/arena/style2")
TIN = {16: .385, 20: .405, 24: .425, 28: .435}
for d_ in TIN:
    ac.ARENAS[d_]["tin"] = TIN[d_]
DS = [int(a) for a in sys.argv[1:]] or [16, 20, 24, 28]
sys.argv = ["x"]
G = importlib.import_module("3_ground")
SIZE = 2048
# 場內泥沙的色調與亮度：同一張泥磚乘上去。越高級越偏紅、越乾淨
TINT = {16: (1.10, 1.03, .92), 20: (1.16, 1.02, .80), 24: (.94, .97, 1.08), 28: (1.30, .88, .80)}


def field(X, Y, scale, seed, o=4):
    lat = np.random.default_rng(seed).random((256, 256)).astype(np.float32)
    s, a, t = 0, 1.0, 0
    for i in range(o):
        u, w = X * scale * 2 ** i + 17.3 * i, Y * scale * 2 ** i + 5.1 * i
        s = s + a * map_coordinates(lat, [(w % 256).ravel(), (u % 256).ravel()], order=1, mode="grid-wrap").reshape(X.shape)
        t += a
        a *= .5
    return s / t


def cells(X, Y, size, seed):
    """不重複的裂紋：每格一個種子，回傳最近兩個種子的距離差"""
    P = np.random.default_rng(seed).uniform(.08, .92, (128, 128, 2)).astype(np.float32)
    x, y = X / size + 64, Y / size + 64
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    d1, d2 = np.full(X.shape, 9e9, np.float32), np.full(X.shape, 9e9, np.float32)
    for j in (-1, 0, 1):
        for i in (-1, 0, 1):
            cx, cy = (ix + i) % 128, (iy + j) % 128
            d = np.hypot(P[cy, cx, 0] + ix + i - x, P[cy, cx, 1] + iy + j - y)
            d2 = np.where(d < d1, d1, np.minimum(d2, d))
            d1 = np.minimum(d1, d)
    return d2 - d1


def paint_ground(D):
    R = D / 2
    rout = ac.ARENAS[D]["rout"]
    rb, tb = G.breaks(D)
    c = (np.arange(SIZE) + .5) / SIZE - .5
    U, V = np.meshgrid(c, -c)
    q = np.hypot(U, V)
    rr = np.interp(q, tb, rb)
    X, Y = U / np.maximum(q, 1e-6) * rr, V / np.maximum(q, 1e-6) * rr
    an = np.arctan2(X, -Y)
    big, mid, small = field(X, Y, .28, 1 + D), field(X, Y, .9, 2 + D), field(X, Y, 2.6, 3 + D)
    r = np.random.default_rng(D)
    inside = st(R + .3, R + .1, rr)

    # ---- 第二張地磚露出多少 ----
    ring = None
    if D <= 20:
        lush = 1.0 if D == 16 else .62
        inn = st(R - (1.75 if D == 16 else .85), R - .05, rr + 3.0 * (big - .5) + 1.7 * (mid - .5) + .5 * (small - .5))
        spots = st(.62, .76, mid * .55 + big * .45) * st(R * .35, R * .7, rr) * (.50 if D == 16 else .34)
        gin = np.maximum(inn * .92 * lush, spots)
        path = np.abs(X - 1.4 * np.sin(Y * .35)) - 1.5
        e0 = R + (4.3 if D == 16 else 6.4)
        worn = np.maximum(st(e0, e0 - 2, rr + 2.6 * (big - .5) + 2.2 * (mid - .5)), st(.9, -.4, path + 1.8 * (mid - .5)))
        gout = np.clip(1 - worn * (.62 + .5 * st(.35, .6, small)), 0, 1)
        second = gin * inside + gout * (1 - inside)
        second = np.clip(second + .10 * (small - .5), 0, 1) * st(.02, .08, second)
    else:
        # 場內：沙蓋在石板上，靠牆一圈跟幾塊地方磨到露出石板；場外：整片石板，縫裡有土
        edge_ = st(R - (2.6 if D == 24 else 1.9), R - .2, rr + 2.4 * (big - .5) + 1.4 * (mid - .5))
        bare = st(.60, .72, mid * .5 + big * .5) * st(R * .25, R * .6, rr)
        gin = np.maximum(edge_ * (.60 if D == 24 else .50), bare * (.52 if D == 24 else .24))
        if D == 28:                                                 # 羅馬：地上鑲兩道石環與中央的太陽，被沙蓋掉一部分
            rays = np.abs(((an / (2 * np.pi) * 16) % 1) - .5) * 2
            ring = np.maximum(st(.10, .04, np.abs(rr - R * .60) - .30), st(.06, .02, np.abs(rr - 2.9) - .16))
            ring = np.maximum(ring, st(.0, .10, rays - .30 - .55 * (rr - 3.3) / (R * .60 - .5 - 3.3)) * (rr > 3.25) * (rr < R * .60 - .5) * .72)
            ring = np.maximum(ring, st(1.25, 1.15, rr))
            ring = ring * (.45 + .55 * st(.66, .50, big * .55 + mid * .45)) * inside           # 沙蓋掉一部分，但輪廓一直看得出來
        gout = np.clip(1.0 - st(rout * .62, rout * .92, rr + 5 * (big - .5)) - .55 * st(.56, .70, mid * .6 + small * .4), 0, 1)
        second = gin * inside + gout * (1 - inside)
        second = np.clip(second + .10 * (small - .5), 0, .97) * st(.02, .08, second)

    # ---- 光 ----
    wi, wo = G.World(R + .6, 84 if D < 24 else 64), G.World(rout, 36)
    si, so = gaussian_filter(G.shadow(D, wi), 5.0), gaussian_filter(G.shadow(D, wo), 2.4)
    sh = np.where(rr < R + .4, wi.sample(si, X, Y), wo.sample(so, X, Y))
    wall_ao = st(R - 1.1, R + .1, rr) * st(R + 2.0, R + .3, rr)
    tin = np.array(TINT[D], np.float32)
    L = tin * inside[..., None] + (np.array((1.16, 1.08, .94), np.float32) if D <= 20 else np.array((1.0, .96, .90), np.float32) if D == 24 else np.array((1.34, 1.16, .92), np.float32)) * (1 - inside[..., None])
    pool = np.exp(-((X + 1.0) ** 2 + (Y - .4) ** 2) / (R * R * .72))
    L = L * (.84 + .42 * pool)[..., None]
    L *= (.80 + .40 * big)[..., None] * (.91 + .18 * mid)[..., None]
    # 大塊的色差：偏紅、偏橄欖，慢慢過去
    hue = field(X, Y, .17, 40 + D, 3)
    L = mix(L, L * (1.10, .95, .86), st(.52, .72, hue) * .8 * inside)
    L = mix(L, L * (.92, 1.02, .90), st(.46, .28, hue) * .8 * inside)
    if D == 20:                                                     # 木屑與乾草屑：一片一片偏黃
        L = mix(L, L * (1.16, 1.06, .80), st(.55, .68, field(X, Y, .6, 90)) * inside * .8)
    L = mix(L, L * (.42, .45, .66), sh * .90)
    L = mix(L, L * (.50, .48, .62), wall_ao * .8)
    far = st(R + 4, 24 if D < 24 else 30, rr)
    L = mix(L, L * (.44, .52, .66), far)
    z = np.load(WORK + "/arena_%d.npz" % D)
    for n in sorted({k.split("|")[0] for k in z.files if k.startswith("Fire")}):
        O = z[n + "|O"]
        reach = 1.5 + .35 * max(O[2] - 1, 0)
        d = np.hypot(X - O[0], Y - O[1])
        f = (np.exp(-(d / reach) ** 2) * .95 + np.exp(-(d / (reach * 2.1)) ** 2) * .30) / (1 + .35 * max(O[2] - .8, 0))
        L += f[..., None] * np.array((1.0, .42, .08), np.float32)
    damp = st(.56, .72, field(X, Y, .42, 8 + D)) * inside
    L = mix(L, L * (.70, .70, .78), damp * .6)

    # ---- 高低：裂紋、刮痕、淺坑 ----
    ppm = SIZE * tb[1] / rb[1]                                       # 場內一公尺幾個像素
    H = np.zeros_like(X)
    if D <= 24:
        crack = cells(X + .5 * (mid - .5), Y + .5 * (small - .5), .46, 5 + D)
        where = st(.66, .76, field(X, Y, .55, 60 + D, 3)) * inside * (1 - np.clip(second, 0, 1))
        H -= st(.09, .0, crack) * where * (.9 if D == 16 else .55)
    for _ in range(int(20 * (R / 8) ** 2)):                          # 劍劃的長弧
        a, qd = r.random() * 6.28, (R - 1.4) * np.sqrt(r.random())
        rad, th, sp, wd = r.uniform(1, 2.8), r.random() * 6.28, r.uniform(.3, .8), r.uniform(.03, .055)
        gx, gy = X - qd * np.cos(a) + rad * np.cos(th), Y - qd * np.sin(a) + rad * np.sin(th)
        e = np.abs(np.hypot(gx, gy) - rad)
        t = (np.arctan2(gy, gx) - th + np.pi) % (2 * np.pi) - np.pi
        w = wd * np.clip(1 - (t / sp) ** 2, 0, 1) ** .6 + 1e-4
        H += .8 * (-st(1, .2, e / w) + .6 * st(1, 1.3, e / w) * st(2.4, 1.4, e / w)) * (np.abs(t) < sp)
    for _ in range(int(5 * (R / 8) ** 2)):                           # 踩出來的淺坑，邊緣不規則
        a, qd, rad = r.random() * 6.28, (R - 2) * np.sqrt(r.random()), r.uniform(.4, .8)
        e = np.hypot(X - qd * np.cos(a), Y - qd * np.sin(a)) / rad + 1.3 * (small - .5) + .8 * (mid - .5)
        H += .55 * (-st(.95, .1, e) + .7 * st(.85, 1.05, e) * st(1.6, 1.1, e))
    if ring is not None:
        L = mix(L, L * (.74, .66, .74), ring * .80)
        rim = np.clip(np.abs(gaussian_filter(ring, 1.0) - gaussian_filter(ring, 3.0)) * 4, 0, 1)
        L = mix(L, L * (.60, .52, .60), rim * .7)                    # 石頭的邊一條暗線，才像鑲進去的不是髒污
        H += .8 * gaussian_filter(ring, 1.0)
    k = ppm / 93
    gx, gy = gaussian_filter(H, 1.0 * k + .2, order=(0, 1)), gaussian_filter(H, 1.0 * k + .2, order=(1, 0))
    L *= (1 + np.clip(gx * .55 + gy * .62, -.10, .12) * 3.0 + .14 * np.clip(H, -1, 0) * (D <= 24))[..., None]
    p = save("assets/arena/style2/ground_%d.png" % D, np.dstack([np.clip(L * .5, 0, 1), second]))
    print("ground", D, os.path.getsize(p) // 1024, "KB")


def glb(D):
    sys.argv = ["x", str(D)]
    sys.modules.pop("4_export", None)
    importlib.import_module("4_export")
    p = ac.OUT + "/arena_%d.glb" % D
    b = open(p, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, rest = json.loads(b[20:20 + n]), b[20 + n:]
    j["images"] = [dict(name="atlas", uri="atlas.png")]
    j["textures"] = [dict(source=0, sampler=0)]
    j["materials"][1]["pbrMetallicRoughness"]["baseColorTexture"]["index"] = 0
    s = json.dumps(j, separators=(",", ":")).encode()
    s += b" " * (-len(s) % 4)
    open(p, "wb").write(struct.pack("<4sII", b"glTF", 2, 20 + len(s) + len(rest)) + struct.pack("<I4s", len(s), b"JSON") + s + rest)


for D in DS:
    paint_ground(D)
    glb(D)
