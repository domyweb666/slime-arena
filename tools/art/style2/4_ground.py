"""第四步：地面的光影圖，再把網格寫成 glb。用法：python 4_ground.py

ground_16.png：RGB＝乘在地磚上的光與顏色（0.5＝不變），A＝草長多高（0 沒草、1 全草）。
細節全部來自兩張可接續的地磚（dirt、grass），草的邊緣由 grass 的高度決定，所以自然參差。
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
ac.ARENAS[16]["tin"] = .385
sys.argv = ["x"]
G = importlib.import_module("3_ground")

R, D = 8.0, 16
SIZE = 2048
N = Noise(5)


def field(X, Y, scale, seed, o=4):
    r = np.random.default_rng(seed)
    lat = r.random((256, 256)).astype(np.float32)
    s, a, t = 0, 1.0, 0
    for i in range(o):
        u, w = X * scale * 2 ** i + 17.3 * i, Y * scale * 2 ** i + 5.1 * i
        s = s + a * map_coordinates(lat, [(w % 256).ravel(), (u % 256).ravel()], order=1, mode="grid-wrap").reshape(X.shape)
        t += a
        a *= .5
    return s / t


rb, tb = G.breaks(D)
c = (np.arange(SIZE) + .5) / SIZE - .5
U, V = np.meshgrid(c, -c)
q = np.hypot(U, V)
rr = np.interp(q, tb, rb)
X, Y = U / np.maximum(q, 1e-6) * rr, V / np.maximum(q, 1e-6) * rr
big, mid, small = field(X, Y, .28, 1), field(X, Y, .9, 2), field(X, Y, 2.6, 3)

# ---- 草 ----
inn = st(R - 1.75, R - .05, rr + 3.0 * (big - .5) + 1.7 * (mid - .5) + .5 * (small - .5))      # 從牆腳往場內長
spots = st(.60, .74, mid * .55 + big * .45) * st(2.6, 5.4, rr) * .52                            # 場內稀疏的草點
gin = np.maximum(inn * .92, spots)
path = np.abs(X - 1.4 * np.sin(Y * .35)) - 1.5
worn = np.maximum(st(R + 4.3, R + 2.3, rr + 2.6 * (big - .5) + 2.2 * (mid - .5)), st(.9, -.4, path + 1.8 * (mid - .5)))
gout = 1 - worn * (.62 + .5 * st(.35, .6, small))
grass = np.where(rr < R + .3, gin, np.clip(gout, 0, 1))
grass = np.clip(grass + .10 * (small - .5), 0, 1) * st(.02, .08, grass)

# ---- 光 ----
wi, wo = G.World(R + .6, 84), G.World(34.0, 36)
si, so = gaussian_filter(G.shadow(D, wi), 5.0), gaussian_filter(G.shadow(D, wo), 2.4)      # 影子邊緣是柔的
sh = np.where(rr < R + .4, wi.sample(si, X, Y), wo.sample(so, X, Y))
wall_ao = st(R - 1.0, R + .1, rr) * st(R + 2.0, R + .3, rr)
L = np.ones((SIZE, SIZE, 3), np.float32) * (1.16, 1.08, .94)                                # 太陽下：暖
pool = np.exp(-((X + 1.0) ** 2 + (Y - .4) ** 2) / 46)                                      # 場中央一塊亮光
L *= (.84 + .56 * pool)[..., None]
L *= (.78 + .44 * big)[..., None] * (.90 + .20 * mid)[..., None]
L = mix(L, L * (.42, .45, .66), sh * .92)                                                   # 影子裡：冷
L = mix(L, L * (.50, .48, .62), wall_ao * .8)
far = st(R + 4, 24, rr)
L = mix(L, L * (.44, .52, .66), far)                                                        # 場外越遠越暗越冷，眼睛留在場內
z = np.load(WORK + "/arena_16.npz")
for n in sorted({k.split("|")[0] for k in z.files if k.startswith("Fire")}):                # 火盆旁一圈暖光
    O = z[n + "|O"]
    d = np.hypot(X - O[0], Y - O[1])
    f = np.exp(-(d / 1.5) ** 2) * .95 + np.exp(-(d / 3.2) ** 2) * .30
    L += f[..., None] * np.array((1.0, .42, .08), np.float32)
# 濕泥、磨平的走道
damp = st(.56, .72, field(X, Y, .42, 8)) * (rr < R)
L = mix(L, L * (.66, .66, .74), damp * .75)
# 舊的打鬥痕跡：幾道長弧與淺坑，只加深淺不加顏色
r = np.random.default_rng(4)
H = np.zeros_like(X)
for _ in range(26):
    a, qd = r.random() * 6.28, 6.6 * np.sqrt(r.random())
    cx, cy, rad, th, sp, wd = qd * np.cos(a), qd * np.sin(a), r.uniform(1, 2.8), r.random() * 6.28, r.uniform(.3, .8), r.uniform(.03, .06)
    gx, gy = X - cx + rad * np.cos(th), Y - cy + rad * np.sin(th)
    e = np.abs(np.hypot(gx, gy) - rad)
    an = (np.arctan2(gy, gx) - th + np.pi) % (2 * np.pi) - np.pi
    w = wd * np.clip(1 - (an / sp) ** 2, 0, 1) ** .6 + 1e-4
    H += (-st(1, .2, e / w) + .6 * st(1, 1.3, e / w) * st(2.4, 1.4, e / w)) * (np.abs(an) < sp)
for _ in range(9):
    a, qd, rad, ph = r.random() * 6.28, 6 * np.sqrt(r.random()), r.uniform(.5, .9), r.random() * 9
    dx, dy = X - qd * np.cos(a), Y - qd * np.sin(a)
    an = np.arctan2(dy, dx)
    e = np.hypot(dx, dy) / rad * (1 + .16 * np.sin(an * 7 + ph) + .1 * np.sin(an * 13))
    H += -st(.95, .2, e) + .8 * st(.85, 1.05, e) * st(1.5, 1.1, e)
gx, gy = gaussian_filter(H, 1.0, order=(0, 1)), gaussian_filter(H, 1.0, order=(1, 0))
L *= (1 + np.clip(gx * .55 + gy * .62, -.10, .12) * 3.2 + .10 * np.clip(H, -1, 0))[..., None]

im = np.dstack([np.clip(L * .5, 0, 1), grass])
p = save("assets/arena/style2/ground_16.png", im)
print("ground", os.path.getsize(p) // 1024, "KB")

# ---- glb ----
sys.argv = ["x", "16"]
importlib.import_module("4_export")
p = ac.OUT + "/arena_16.glb"
b = open(p, "rb").read()
n = struct.unpack("<I", b[12:16])[0]
j, rest = json.loads(b[20:20 + n]), b[20 + n:]
j["images"] = [dict(name="atlas", uri="atlas.png")]
j["textures"] = [dict(source=0, sampler=0)]
j["materials"][1]["pbrMetallicRoughness"]["baseColorTexture"]["index"] = 0
s = json.dumps(j, separators=(",", ":")).encode()
s += b" " * (-len(s) % 4)
open(p, "wb").write(struct.pack("<4sII", b"glTF", 2, 20 + len(s) + len(rest)) + struct.pack("<I4s", len(s), b"JSON") + s + rest)
