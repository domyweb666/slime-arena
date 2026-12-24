"""第二步：畫八個菁英共用的貼圖。畫法與色票照 ../style2/README.md：先分大塊明暗，再加筆觸、凹痕、描亮的邊。

用法：python 2_paint.py
輸出 elite_base.png（隊伍色的地方是灰階）、elite_mask.png（R＝隊伍色，G＝會反光的金屬）、elite_glow.png（自發光），都是 2048
"""
import os
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, distance_transform_edt, map_coordinates
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elite_common import *
from paint_lib import st, fbm, mix, unit

hx = lambda s: [(i / 6, tuple(int(c[j:j + 2], 16) for j in (1, 3, 5))) for i, c in enumerate(s.split())]
RAMP = dict(
    stone=hx("#12121e #282836 #42424c #605e60 #827e76 #aca490 #ded4b4"), wood=hx("#160c14 #321b1a #543020 #7a4a2a #a0683a #c89256 #eec888"),
    iron=hx("#0c0c18 #1e2030 #363a4e #545c72 #7e8aa0 #b8c6d4 #f0f8fc"), gold=hx("#220e14 #522616 #8a4c18 #be7a22 #e4ac3e #fcdc7a #fff8ce"),
    bronze=hx("#20101a #46241e #724222 #9e662c #c89246 #ecc474 #ffeeba"), skin=hx("#301220 #622a2a #964e3c #c27652 #e09e70 #f6c494 #ffe6c2"),
    leather=hx("#180b12 #341918 #542b1e #764228 #9a5e38 #c28654 #e8b880"), bone=hx("#281c24 #58443e #8a725c #b8a07e #dac6a0 #f2e4c4 #fffae6"),
    skinD=hx("#260e22 #4e2028 #7c3e34 #a45e42 #c4825a #e2aa7c #fad8b0"), black=hx("#08070f #12111f #201f33 #34354f #565a78 #98a2c0 #e6f0ff"),
    fur=hx("#120a14 #2a1719 #45261f #633a26 #8a5834 #b98350 #e6bd86"), pelt=hx("#2a1420 #5e3220 #96582a #c88636 #e8b254 #fcd98a #fff4cc"),
    rope=hx("#1e1218 #46302a #745540 #a07e56 #c8a878 #e8d2a4 #fff4d4"),
)
team_gray = [(0, (28, 28, 34)), (.2, (62, 62, 70)), (.45, (128, 128, 130)), (.7, (200, 200, 198)), (.88, (244, 244, 240)), (1, (255, 255, 255))]
INK = np.array([18, 10, 20]) / 255
S = int(os.environ.get("PAINT_S", 4096))  # 試畫用 2048 比較快

T = np.load(EW + "/tris.npz")
names = [str(n) for n in T["names"]]
KEYS = (("pos", 3), ("nrm", 3), ("par", 2), ("par2", 2))
buf = {k: np.zeros((S, S, n), np.float32) for k, n in KEYS}
mid, grp = -np.ones((S, S), np.int16), -np.ones((S, S), np.int16)
edg = np.full((S, S), 9.0, np.float32)
uv = T["uv"].copy()
uv[..., 1] = 1 - uv[..., 1]
uv *= S
for i in range(len(uv)):
    a, b, c = uv[i]
    lo = np.floor(np.minimum(np.minimum(a, b), c) - 1.5).astype(int).clip(0, S - 1)
    hi = np.ceil(np.maximum(np.maximum(a, b), c) + 1.5).astype(int).clip(0, S - 1)
    xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1) + .5, np.arange(lo[1], hi[1] + 1) + .5)
    det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
    if abs(det) < 1e-9:
        continue
    w1 = ((xs - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (ys - a[1])) / det
    w2 = ((b[0] - a[0]) * (ys - a[1]) - (xs - a[0]) * (b[1] - a[1])) / det
    w0 = 1 - w1 - w2
    k = (w0 >= -1e-3) & (w1 >= -1e-3) & (w2 >= -1e-3)
    if not k.any():
        continue
    yy, xx = (ys[k] - .5).astype(int), (xs[k] - .5).astype(int)
    W = np.stack([w0[k], w1[k], w2[k]], 1)
    for n, _ in KEYS:
        buf[n][yy, xx] = W @ T[n][i]
    mid[yy, xx], grp[yy, xx] = T["mat"][i], T["grp"][i]
    p = T["pos"][i]
    ar2 = np.linalg.norm(np.cross(p[1] - p[0], p[2] - p[0]))
    d = np.full(len(W), 9.0)
    for j in range(3):
        if T["edge"][i][j]:
            h = ar2 / (np.linalg.norm(p[(j + 1) % 3] - p[(j + 2) % 3]) + 1e-9)
            d = np.minimum(d, W[:, j] * h)
    edg[yy, xx] = d
on = mid >= 0
print("貼圖使用率 %.0f%%" % (on.mean() * 100))
P, N = buf["pos"][on].astype(float), buf["nrm"][on].astype(float)
N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
s_, t_, hw, Ln = buf["par"][on][:, 0], buf["par"][on][:, 1], buf["par2"][on][:, 0], buf["par2"][on][:, 1]
M, GR, eg = mid[on], grp[on], edg[on]
del buf
ao = np.array(Image.open(EW + "/ao.png").convert("L").resize((S, S), Image.BICUBIC), np.float32) / 255
ao = gaussian_filter(ao, 1.5)[on]
elite = np.array([n.split("/")[0] for n in names])[GR]
node = np.array([n.split("/")[1] for n in names])[GR]
wpn = np.isin(node, ["Sword", "Sword_L", "Shield"])
ao[elite == "skin"] = 1
# 武器平放著畫：正面（+Z）朝光，刃緣稍暗
Lw, Lb = unit((-.25, .45, .85)), unit((-.30, -.42, .86))
ND = np.where(wpn, N @ Lw, N @ Lb)
UP = np.where(wpn, N[:, 2], N[:, 2])
stroke = fbm(P * np.array([42, 42, 15]), 3)
stroke2 = fbm(P * np.array([16, 60, 60]) + 5, 3)
blot = fbm(P * 11 + 3, 3)
fine = fbm(P * 95, 2)
nzst = lambda a, b, off=0, o=3: fbm(np.stack([s_ * a, t_ * b, 0 * s_ + off], 1), o)
scr = st(.74, .84, fbm(np.stack([(s_ + t_) * 120, (s_ - t_) * 14, 0 * s_ + 9], 1), 2))  # 斜的長刮痕
LT = np.clip(.5 + .5 * ND, 0, 1)
big = np.interp(ND, [-1, -.35, .10, .45, .80, 1], [.10, .15, .30, .52, .70, .80])  # 大塊明暗：暗面壓低，中間陡一點
var = .22 * (blot - .5) + .16 * (stroke - .5) + .08 * (fine - .5)
aom = np.clip(.30 + .78 * ao, 0, 1)


def ramp(t, stops):
    t = np.clip(t, 0, 1)
    xs = [q[0] for q in stops]
    cs = np.array([q[1] for q in stops], float) / 255
    return np.stack([np.interp(t, xs, cs[:, i]) for i in range(3)], 1)


def edges(c, w, col, amt=.8):
    """凸稜一條亮邊，斷斷續續才像手畫"""
    k = st(w * 1.25, w * .55, eg + .006 * (stroke2 - .5)) * (.55 + .45 * st(.32, .55, fbm(P * 26 + 40, 2)))
    k2 = st(w * 3.2, w * 1.5, eg) * .28
    c = mix(c, INK, k2 * (1 - k))
    return mix(c, np.array(col) / 255, k * amt)


def line(c, d, w, amt=.9):
    """凹縫：一條近黑的線，下緣跟一條細亮邊"""
    c = mix(c, np.clip(c * 1.5 + .07, 0, 1), st(w * 1.5, w * .5, np.abs(d - w * 1.7)) * .55)
    return mix(c, INK, st(w * 1.1, w * .5, np.abs(d)) * amt)


def shine(v, lo=.62, amt=.35):
    """亮面上的高光筆觸"""
    return v + amt * st(lo, lo + .18, big) * st(.52, .66, stroke2) * st(.40, .55, blot)


def metal(name, extra=0.0, w=.011, col=(250, 252, 255)):
    v = big * aom + .10 + extra + var * 1.1
    v = v - .16 * np.exp(-((ND - .12) / .16) ** 2) + .10 * st(-.3, -.8, ND)  # 中間暗帶、底部冷反光
    v = shine(v) + .16 * scr * st(.3, .6, big)
    v = v - .22 * st(.60, .78, blot) * .5
    return edges(ramp(v, RAMP[name]), w, col)


def studs(c, a, b, r):
    d = np.hypot(a, b)
    c = mix(c, INK, st(r * 1.7, r * 1.0, np.hypot(a, b - r * .4)) * .85)
    sh = np.clip(.60 - b / r * .45 - np.abs(a) / r * .12, 0, 1)
    c = mix(c, ramp(sh, RAMP["gold"]), st(r * 1.08, r * .88, d))
    return mix(c, np.ones(3), st(r * .42, r * .15, np.hypot(a + r * .25, b + r * .3)) * .8)


col, team, gloss, glow = np.zeros((len(P), 3)), np.zeros(len(P)), np.zeros(len(P)), np.zeros((len(P), 3))
GLOW = dict(bull=(255, 110, 20), net=(40, 235, 215), spin=(190, 90, 255), wall=(90, 190, 255), triple=(120, 255, 60), crack=(255, 60, 20), spear=(255, 215, 50), champion=(255, 205, 80), item=(0, 0, 0), skin=(0, 0, 0))
gc = np.array([GLOW[e] for e in GLOW], float)[[list(GLOW).index(e) for e in np.unique(elite)]][np.unique(elite, return_inverse=True)[1]] / 255


def put(m, c, w=None, g=0.0, gl=None):
    k = M == MATS[m]
    col[k] = c[k]
    if w is not None:
        team[k] = w[k]
    gloss[k] = g if np.isscalar(g) else g[k]
    if gl is not None:
        glow[k] = (gc * gl[:, None])[k]
        # 發光的地方貼圖本身也是亮的，中心偏白
        col[k] = mix(col, np.clip(gc * .75 + .35, 0, 1), np.clip(gl * 1.1, 0, 1))[k]


gold = metal("gold", .10, .010, (255, 250, 214))
iron = metal("iron", .02)
black = metal("black", -.02, .012, (196, 214, 255))
bronze = metal("bronze", .04, .010, (255, 238, 186))
e = np.minimum(np.minimum(hw - np.abs(s_), t_), Ln - t_)  # 離片邊多遠


def rimmed(c, rw=.026, stud=.10):
    """板子外圍包一圈金邊，釘一排鉚釘"""
    c = mix(c, c * .40 + np.array([.02, .0, .04]), st(rw + .030, rw, e) * .8)
    c = mix(c, gold, st(rw + .002, rw - .002, e))
    c = mix(c, INK, st(.0045, .0015, np.abs(e - rw)) * .95)
    c = mix(c, np.array([255, 248, 210]) / 255, st(.0045, .0015, np.abs(e - rw * .72)) * .55 * st(.4, .55, stroke))
    if stud:
        ss = (s_ + stud / 2) % stud - stud / 2
        c = np.where((np.abs(s_) < hw - .035)[:, None], studs(c, ss, t_ - (Ln - rw * .55), .0115), c)
    return c


# ---- 鐵板、黑甲 ----
c = rimmed(iron)
c = line(c, np.where(e > .035, np.abs(s_) - hw * .52, 1), .005, .8)
ch = np.isin(elite, ["wall"]) & (node == "Chest")
c = np.where(ch[:, None], studs(line(iron, t_ - .012, .006), (s_ + .06) % .12 - .06, t_ - .072, .011), c)
c = np.where((np.isin(node, ["Helmet"]))[:, None], line(iron, (P[:, 2] - 1.955 - .03 * np.cos(P[:, 0] * 30)), .005, .7), c)
c = np.where(wpn[:, None], iron, c)
put("iron", c, g=.5)
c = rimmed(black, .028)
# 黑甲上的金線渦紋
vv = np.abs(np.sin(t_ * 34 + 1.6 * np.sin(s_ * 22))) - .06
fil = st(.10, .03, np.abs(vv)) * st(.045, .06, e) * st(.42, .50, blot)
cu = (elite == "champion") & (node == "Chest")
x_, z_ = np.abs(P[:, 0]), P[:, 2]
fr = P[:, 1] < 0
c2 = black
c2 = line(c2, np.where(fr & (x_ < .24), z_ - 1.325 - 1.1 * (x_ - .11) ** 2, 1), .008)
for z0 in (1.17, 1.245):
    c2 = line(c2, np.where(fr & (x_ < .15), z_ - z0, 1), .006, .8)
c2 = line(c2, np.where(fr & (z_ < 1.33) | ~fr, x_, 1), .006, .8)
gl_ = np.minimum(np.abs(x_ - .185 - .10 * np.sin((z_ - 1.1) * 9)), np.where(~fr, np.abs(x_ - .07 - .25 * (z_ - 1.2)), 1))
c2 = mix(mix(c2, INK, st(.022, .013, gl_)), gold, st(.013, .010, gl_))
c2 = mix(c2, gold, st(1.125, 1.120, z_))
he = (elite == "champion") & (node == "Helmet")
c3 = line(black, np.where(z_ > 1.93, np.abs(np.arctan2(P[:, 0], -P[:, 1])) - 1.2, 1) * .13, .005)
c = np.where(cu[:, None], c2, np.where(he[:, None], c3, mix(c, gold, fil * .85)))
put("blackP", c, g=.6)
put("goldP", mix(gold, INK, .28 * st(.62, .72, fbm(P * 20 + 7, 3)) * st(.5, .2, big)), g=.8)
put("goldR", gold, g=.8)
c = rimmed(bronze, .020, .09)
put("bronzeE", np.where((hw < .02)[:, None], bronze, c), g=.5)

# ---- 隊伍色的板子與布：灰階，明暗差拉大 ----
tv = .12 + 1.0 * big * aom + .9 * var
tv = shine(tv, .55, .30) + .10 * scr
tg = edges(ramp(tv, team_gray), .010, (255, 255, 255), .7)
rw = np.minimum(.030, hw * .4)
helm = node == "Helmet"
rw = np.where(helm, .012, rw)
c = mix(tg, tg * .45, st(rw + .035, rw, e) * .8)
mark = np.abs(e - rw - .038)  # 內圈一道深線，讓大片隊伍色有層次
c = mix(c, INK + .06, st(.0065, .003, mark) * .75 * ~helm)
c = mix(c, np.ones(3), st(.005, .002, np.abs(mark - .008)) * .45 * ~helm)
w = st(rw - .001, rw + .001, e)
rim = rimmed(gold * 1.0, .001, 0)
c = mix(gold, c, w)
c = mix(c, INK, st(.0055, .002, np.abs(e - rw)) * .95)
pp = .105
c = np.where(((np.abs(s_) < hw - .035) & ~helm & (Ln > .12))[:, None], studs(c, (s_ + pp / 2) % pp - pp / 2, t_ - (Ln - rw * .5), .0125), c)
sd = np.hypot((s_ + pp / 2) % pp - pp / 2, t_ - (Ln - rw * .5)) < .02
put("teamP", c, w * ~(sd & ~helm & (e < rw + .002)), g=.35)
fold = np.cos(s_ / np.maximum(hw, .02) * 7.5 + .8 * np.sin(t_ * 9))
v = .16 + .74 * big * (.4 + .6 * ao) + .24 * fold * (.4 + .6 * st(0, .3, t_)) + .20 * (stroke - .5) - .16 * st(.08, 0, t_) + .12
c = ramp(v, team_gray)
plume = (elite == "champion") & helm
barb = np.sin(s_ * 150 + t_ * 20) * .5 + .5
c = np.where(plume[:, None], ramp(.20 + .60 * t_ / .32 + .30 * (barb - .5) + .25 * (stroke2 - .5), team_gray), c)
hem = (~plume) & (Ln > .3)
hr = np.where(hem, st(.050, .046, Ln - t_), 0) * (Ln > .3)
c = mix(c, c * .4, hem * st(.075, .050, Ln - t_) * .8)
c = mix(c, ramp(np.clip(v + .12, 0, 1), RAMP["gold"]), hr)
c = mix(c, INK, hem * st(.006, .002, np.abs(Ln - t_ - .050)) * .9)
c = edges(c, .009, (255, 255, 255), .45)
put("teamC", c, 1 - hr)

# ---- 皮革、纏帶、木、繩、毛 ----
lv = .06 + .86 * big * aom + var * 1.5
c = edges(ramp(shine(lv, .6, .2), RAMP["leather"]), .009, (248, 206, 150), .6)
c = mix(c, INK, st(.60, .68, fbm(P * 38 + 2, 3)) * .45)  # 皮的裂紋
c = np.where((Ln > .05)[:, None], line(c, np.minimum(hw - np.abs(s_), Ln - t_) - .022, .004, .8), c)
put("leatherE", c)
ax = np.where(np.isin(node, ["Shield"]), P[:, 0], P[:, 1])
ph = ((ax + .012 * np.arctan2(P[:, 2], P[:, 0])) / .040) % 1
c = ramp(.20 + .52 * np.sin(ph * np.pi) * (.45 + .55 * LT) + .30 * (fine - .5) + .10, RAMP["leather"])
put("wrapE", mix(c, INK, st(.16, .04, np.minimum(ph, 1 - ph)) * .9))
gr = nzst(70, 5, 3) * .6 + nzst(150, 8, 7, 2) * .4
v = .10 + .72 * big * aom + .55 * (gr - .5) + .22 * (node == "Shield")
c = edges(ramp(v, RAMP["wood"]), .007, (240, 204, 140), .6)
c = mix(c, INK, st(.60, .66, gr) * .6)
sh_ = node == "Shield"
c = np.where(sh_[:, None], line(c, np.abs(s_) % .15 - .075, .006), c)
put("wood", c)
tw = ((t_ * 14 + s_ * 9)) % 1
c = ramp(.22 + .50 * np.sin(tw * np.pi) * (.4 + .6 * LT) + .3 * (fine - .5) + .08, RAMP["rope"])
put("ropeE", mix(c, INK, st(.18, .04, np.minimum(tw, 1 - tw)) * .85))
hair = nzst(95, 7, 3) * .6 + nzst(210, 12, 8, 2) * .4
tipk = np.clip(t_ / np.maximum(Ln, .01), 0, 1)
v = .10 + .42 * big * aom + .62 * (hair - .5) + .34 * tipk ** 1.5 + .08
c = ramp(v, RAMP["fur"])
c = mix(c, INK, st(.36, .28, hair) * .75)
c = edges(c, .007, (232, 184, 124), .6)
put("fur", c)
hair = fbm(P * np.array([40, 16, 14]), 3)
v = .30 + .46 * big * aom + .30 * (hair - .5)
c = ramp(v, RAMP["pelt"])
q = np.stack([P[:, 0], P[:, 1] * .9 + P[:, 2] * .1, P[:, 2]], 1) * 8.5  # 豹紋：深色圈、中間淺
cell = np.floor(q)
best = np.full(len(q), 9.0)
for dx in (-1, 0, 1):
    for dy in (-1, 0, 1):
        for dz in (-1, 0, 1):
            cc = cell + (dx, dy, dz)
            j = np.modf(np.sin(cc @ np.array([[12.98, 39.3, 7.1], [78.2, 11.1, 51.7], [37.7, 83.1, 23.3]])) * 43758.5)[0] * .32
            best = np.minimum(best, np.linalg.norm(q - (cc + .5 + j), axis=1))
ring = st(.42, .34, best + .22 * (blot - .5)) * (1 - .75 * st(.20, .12, best + .15 * (blot - .5)))
c = mix(c, np.array([52, 22, 26]) / 255, ring * .92)
c = mix(c, np.array([255, 236, 190]) / 255, st(.045, .0, .53 - np.abs(s_)) * .0)
c = edges(c, .010, (255, 240, 196), .6)
put("pelt", c)

# ---- 角、石頭 ----
rg = np.sin(t_ * 95 + 3 * (blot - .5)) * .5 + .5
v = .18 + .52 * big + .20 * (rg - .5) + .22 * (stroke - .5) + .10
c = ramp(v, RAMP["bone"])
tk = np.clip(t_ / np.maximum(Ln, .01), 0, 1)
c = mix(c, np.array([40, 20, 32]) / 255, st(.72, .97, tk) * .92)  # 角尖焦黑
c = mix(c, INK, st(.10, .02, rg) * .55 * st(.8, .5, tk))
put("horn", edges(c, .006, (255, 250, 226), .6))
crk = np.abs(fbm(P * 7 + 21, 3) - .5)
v = .12 + .66 * big * aom + .60 * (fbm(P * 14 + 1, 4) - .5) + .10 * (fine - .5)
c = edges(ramp(shine(v, .6, .2), RAMP["stone"]), .016, (236, 226, 196), .85)
c = mix(c, INK, st(.040, .018, crk) * .9)
hot = st(.017, .007, crk) * (elite == "crack")
put("stone", c, gl=hot * st(.35, .6, fbm(P * 4 + 3, 2) + .12 * (node == "Sword") + .06))
v = .20 + .62 * big * aom + .5 * var
lk = (t_ / .104) % 1  # 鐵鍊：一節正面橢圓、一節側面細條
band_ = node == "Chains"
a_ = np.abs(lk - .5) * 2
yy_ = np.abs(s_) / .04
o1 = np.hypot((lk - .25) / .27, yy_ / .95)
o2 = np.hypot((np.where(lk > .5, lk, lk + 1) - .75) / .30, yy_ / .34)
ringw = st(1.0, .93, o1) * st(.46, .54, o1)
m1 = np.clip(1.15 - np.abs(o1 - .74) * 2.4, 0, 1)
c = np.repeat((INK * 1.0)[None], len(P), 0)
c = mix(c, ramp(.30 + .55 * m1 * (.4 + .6 * LT) + var, RAMP["iron"]), ringw)
c = mix(c, ramp(.36 + .55 * (1 - o2) + var, RAMP["iron"]), st(1.0, .9, o2))
put("chainE", np.where(band_[:, None], c, iron), g=.5)

# ---- 網：斜格粗繩，格子裡是暗色 ----
gs = .105
u1, u2 = ((s_ + t_) / gs) % 1, ((s_ - t_) / gs) % 1
d1, d2 = np.minimum(u1, 1 - u1), np.minimum(u2, 1 - u2)
dm = np.minimum(d1, d2)
kn = np.hypot(d1, d2)
v = .30 + .50 * LT + .9 * (.17 - dm) + .25 * (np.sin((s_ * 60 + t_ * 90)) * .5) + .1 * (fine - .5)
c = mix(np.repeat((np.array([44, 34, 48]) / 255)[None], len(P), 0) * (.6 + .8 * big[:, None]), INK, st(.24, .17, dm) * .8)
c = mix(c, ramp(v, RAMP["rope"]), st(.175, .15, dm))
c = mix(c, ramp(v + .22, RAMP["rope"]), st(.27, .22, kn))
NETK = np.maximum(st(.175, .15, dm), st(.27, .22, kn))
put("netE", c)

# ---- 刃 ----
xf = np.abs(s_)
# 每把劍的長度方向：t 是 0～1 或公尺，統一成公尺看筆觸
ty = P[:, 1]
base = .30 + .22 * (nzst(1.2, 3, 2) - .5) + .30 * st(.0, .5, xf) * .5 + .10 * np.sign(s_) * st(.03, .1, xf)
v = base + .24 * (fbm(np.stack([P[:, 0] * 14, ty * 60, 0 * ty], 1), 3) - .5)
c = ramp(v, RAMP["iron"])
c = mix(c, ramp(v - .16, RAMP["iron"]), st(.60, .10, xf) * .7)
eb = st(.60, .68, xf)
c = mix(c, ramp(.72 + .5 * (fbm(np.stack([P[:, 0] * 20, ty * 34, 0 * ty + 4], 1), 3) - .5) + .10, RAMP["iron"]), eb)
c = mix(c, INK, st(.07, .02, np.abs(xf - .60)) * .75)
c = mix(c, np.ones(3), st(.90, .985, xf) * .9)
c = mix(c, np.array([200, 214, 230]) / 255, scr * .35)
nick = st(.70, .78, fbm(np.stack([0 * ty, ty * 30, s_ * 2], 1), 2)) * st(.75, .95, xf)
c = mix(c, INK, nick * .55)
# 發亮的符紋：各人不同
g_ = np.zeros(len(P))
yy_ = ty
zig = np.abs(((yy_ / .16) % 1) * 2 - 1)
g_ = np.where((elite == "champion"), st(.09, .04, np.abs(xf - .26 * zig)) * st(.36, .42, yy_) * st(1.38, 1.28, yy_), g_)
dia = np.abs((yy_ % .17) - .085) / .05 + xf / .20
g_ = np.maximum(g_, (elite == "champion") * st(.75, .5, dia) * st(.36, .42, yy_) * st(1.35, 1.25, yy_))
g_ = np.where(elite == "spin", st(.10, .03, np.abs(xf - .14 - .10 * np.sin(np.abs(yy_) * 26))) * st(.60, .68, np.abs(yy_)) * st(1.28, 1.15, np.abs(yy_)), g_)
g_ = np.where(elite == "net", st(.42, .18, xf) * st(1.14, 1.20, yy_) * st(1.50, 1.36, yy_), g_)
g_ = np.where(elite == "triple", st(.09, .03, np.abs(s_ + .30)) * st(.20, .30, yy_) * st(1.0, .9, yy_), g_)
g_ = np.where(elite == "spear", st(.22, .10, np.hypot(xf * .45, (yy_ - 1.34) * 1.6) - .05) * 1.0 * (xf < .55), g_)
c = mix(c, INK, st(0, .35, np.clip(g_ * 1.0, 0, 1)) * .3)
put("bladeE", c, g=.8, gl=np.clip(g_, 0, 1))
v = .26 + .30 * (fbm(P * np.array([18, 40, 10]) + 2, 4) - .5) + .10 * st(.3, .0, xf)
c = ramp(v, RAMP["iron"])
c = mix(c, ramp(.74 + .5 * (fbm(P * np.array([40, 18, 10]), 3) - .5), RAMP["iron"]), st(.70, .76, xf))
c = mix(c, INK, st(.05, .015, np.abs(xf - .70)) * .9)
c = mix(c, np.ones(3), st(.92, .99, xf) * .9)
c = mix(c, INK, st(.64, .72, fbm(P * 24 + 11, 3)) * .4 * st(.75, .6, xf))
c = mix(c, np.array([210, 222, 236]) / 255, scr * .4)
put("bladeC", c, g=.8)
# 斧頭、石槌中間的發亮符紋：直線加兩個折角
a_, b_ = np.abs(P[:, 0]), P[:, 1] - np.where(elite == "bull", .81, 1.13)
hz = np.where(elite == "bull", .165, .20)
gl_ = np.maximum(st(.013, .007, a_) * st(hz, hz - .03, np.abs(b_)), st(.013, .007, np.abs(np.abs(b_) - .075 + a_ * .9)) * st(.075, .06, a_))
c = mix(iron, INK, st(.030, .010, np.where(gl_ > .01, 0, np.minimum(a_, np.abs(np.abs(b_) - .075 + a_ * .9))) - .004) * .7)
put("rune", c, g=.4, gl=gl_)
v = .45 + .3 * (blot - .5)
put("glowE", ramp(v, RAMP["gold"]), gl=np.where(elite == "wall", st(.9, .5, np.abs(P[:, 0]) / .10) * (P[:, 1] < -.08), .9))

# ---- 桂葉、羽毛 ----
v = .34 + .40 * LT + .24 * np.sign(s_) * .5 + .3 * (stroke - .5) + .16 * tk
c = ramp(v, RAMP["gold"])
c = mix(c, INK, st(.10, .03, xf) * .8)
c = mix(c, INK, st(.10, .02, np.abs(((t_ * 5 - xf * .8) % 1) - .5) * 2) * .35)
put("laurel", mix(c, np.array([255, 250, 214]) / 255, st(.82, .96, xf) * .85), g=.8)
brb = np.sin(t_ * 70 - xf * 6) * .5 + .5
v = .42 + .42 * LT + .26 * (brb - .5) + .15 * (stroke - .5) + .10 * np.sign(s_)
split = st(.72, .80, fbm(np.stack([t_ * 6, s_ * .6, 0 * s_ + GR], 1), 2)) * st(.25, .6, xf)
iv = ramp(v, RAMP["bone"])
w = np.where(elite == "spin", st(.70, .64, t_ + .06 * xf) , st(.74, .68, t_ + .06 * xf))
w = w * ~((elite == "triple") & (node == "Greave"))
c = mix(iv, ramp(v - .02, team_gray), w)
bandw = st(.045, .02, np.abs(t_ - .74 + .06 * xf))
c = mix(c, INK, bandw * .8)
c = mix(c, INK, st(.12, .03, xf) * .75)
c = mix(c, INK, split * .6)
put("featherE", c, w * (1 - bandw))
v2 = v + .06
c = ramp(v2, RAMP["bone"])
dk = st(.60, .66, t_ + .05 * np.sin(s_ * 9))
c = mix(c, ramp(v * .42, RAMP["fur"]), dk)
c = mix(c, ramp(v * .5, RAMP["fur"]), st(.05, .03, np.abs(t_ - .42)) * .9)
c = mix(c, INK, st(.12, .03, xf) * .7)
put("eagle", mix(c, INK, split * .6))

# ---- 臉甲 ----
az, zz_ = s_, t_
ch_ = elite == "champion"
eye = np.hypot((np.abs(az) - 24) / 13, (zz_ - .004 - .0010 * (np.abs(az) - 24)) / .016)
slit = np.maximum(st(1.35, 1.1, eye), np.where(ch_, st(4.5, 3, np.abs(az)) * st(-.06, -.075, zz_), 0))
c = np.where(ch_[:, None], gold, iron)
c = line(c, np.where(ch_, np.abs(az) * .0024 - .11 - .25 * (zz_ + .10), np.abs(az) * .0024 - .02), .006, .8)
c = np.where(~ch_[:, None], studs(c, (zz_ + .20) % .065 - .0325, np.abs(az) * .0024 - .035, .011), c)
c = mix(c, INK, slit)
eg_ = st(.85, .45, eye)
put("faceE", c, g=.6, gl=eg_)

# ---- 盾面與護肩板：隊伍色底、金邊、金色圖樣 ----
is_s = node == "Shield"
x_, y_ = np.abs(s_), np.where(is_s, t_ - .66, t_ - .23)
H2 = np.where(is_s, .66, .23)
e2 = np.where(is_s, np.minimum(.44 - x_, H2 - np.abs(y_) + .02), np.minimum(hw - x_, Ln - t_))
c = tg
rw = np.where(is_s, .052, .030)
# 盾：中央往四角射出的金箭與兩道彎翼；護肩板：兩道波浪
ang = np.degrees(np.arctan2(np.abs(y_), x_))
rr = np.hypot(x_, y_)
bolt = np.minimum(np.abs(x_ - .40 * np.abs(y_) ** .8 - .02 * np.sign(np.sin(np.abs(y_) * 40))), 9)
wing = np.abs(np.hypot((x_ - .02) / .36, (np.abs(y_) - .06) / .48) - 1) * .3
pat = np.where(is_s, np.minimum(bolt + 9 * (rr < .2) + 9 * (np.abs(y_) > .56), np.minimum(wing + 9 * (np.abs(y_) < .12), np.abs(wing - .045) + 9 * (np.abs(y_) < .22))),
               np.minimum(np.abs(y_ - .035 * np.sin(s_ * 28) + .02), np.abs(y_ - .035 * np.sin(s_ * 28) - .07)))
pw = np.where(is_s, .015, .011)
c = mix(c, c * .35, st(pw * 2.4, pw, pat) * .85)
gk = st(pw, pw * .75, pat) * (e2 > rw + .01)
c = mix(c, gold, gk)
c = mix(c, c * .4, st(rw + .04, rw, e2) * .75)
rk = st(rw + .001, rw - .001, e2)
c = mix(c, gold, rk)
c = mix(c, INK, st(.006, .002, np.abs(e2 - rw)) * .95)
c = mix(c, INK, st(.62, .70, fbm(P * np.array([9, 40, 9]) + 3, 3)) * .30)
put("shieldF", c, (1 - rk) * (1 - gk), g=.3 + .4 * np.maximum(rk, gk))

# ---- 身體：拿原本那張貼圖重新調色 ----
k = M == MATS["bodyS"]
src = np.array(Image.open(OUT + "/gladiator_base.png").convert("RGB"), float) / 255
msk = np.array(Image.open(OUT + "/gladiator_mask.png").convert("L"), float) / 255
H = src.shape[0]
xy = [(1 - t_[k]) * H - .5, s_[k] * H - .5]
smp = lambda im: map_coordinates(im, xy, order=1, mode="nearest")
b0 = np.stack([smp(src[..., i]) for i in range(3)], 1)
tm = smp(msk)
lum = b0 @ np.array([.3, .59, .11])
mt = np.round(hw[k]).astype(int)
lt = big[k]
vr = var[k]
sk_d = np.array([n == "skin/dark" for n in names])[GR][k]
det = lum - np.interp(ND[k], [-1, 0, 1], [.20, .34, .52])
out = np.clip((b0 - .5) * 1.25 + .48, 0, 1)
is_ = lambda *n: np.isin(mt, [MATS[q] for q in n])
v = .08 + .86 * lt + .95 * det + .7 * vr + .05
face = is_("skin") & (P[k][:, 2] > 1.70)
sk_ = np.where(sk_d[:, None], ramp(v, RAMP["skinD"]), ramp(v, RAMP["skin"]))
sat = b0.max(1) - b0.min(1)
facec = mix(sk_, out, np.where(face, .55, 0) * 1.0)
out = np.where(is_("skin")[:, None], facec, out)
for m_, rp, ad in (("wrap", "rope", -.06), ("sandal", "leather", .0), ("hair", "fur", -.12), ("belt", "leather", .0), ("strip", "leather", .0), ("under", "leather", -.15), ("bracer", "bronze", -.02)):
    j = is_(m_)
    vv_ = .06 + .60 * lt + 1.15 * (lum - .34) + .5 * vr + .16 + ad
    cc = ramp(vv_, RAMP[rp])
    hot_ = np.clip((b0[:, 0] - b0[:, 2] - .42) * 5, 0, 1) * (lum > .5) if m_ != "bracer" else np.zeros(len(lum))  # 金色釘子保留金色
    out = np.where(j[:, None], mix(cc, ramp(.25 + lum * .75, RAMP["gold"]), hot_), out)
tk_ = tm > .5
out = np.where(tk_[:, None], ramp(np.clip((lum - .5) * 1.5 + .52, .02, 1), team_gray), out)
# 全身由上往下稍微變暗變冷，腳邊最深
fd = st(.75, .0, P[k][:, 2]) * .30
out = out * (1 - fd[:, None] * np.array([1.0, .95, .70]))
col[k], team[k], gloss[k] = out, tm, 0

# ---- 收尾：暗處偏冷紫、飽和拉高、存檔 ----
nt = team < .5
lum = col @ np.array([.3, .59, .11])
col[nt] = np.clip(lum[nt, None] + (col[nt] - lum[nt, None]) * 1.16, 0, 1)
cool = st(.30, .04, lum)[:, None] * .5
col = np.where(nt[:, None], col * (1 - cool) + (lum[:, None] * np.array([.92, .82, 1.40])) * cool, col)
_, (iy, ix) = distance_transform_edt(~on, return_indices=True)


def save(arr, name, mode=Image.LANCZOS):
    im = np.zeros((S, S, 3), np.float32)
    im[on] = arr
    im = im[iy, ix]
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8)).resize((2048, 2048), mode).save(ELITE_OUT + "/" + name)


save(col, "elite_base.png")
hole = (M == MATS["netE"]) & (elite == "item")  # 獨立的網：格子裡是洞（B 色版），給 elite_net.gdshader 挖掉
save(np.stack([team, gloss * (1 - team), hole * (1 - NETK)], 1), "elite_mask.png", Image.BOX)
save(glow, "elite_glow.png", Image.BOX)
print("PAINT DONE")
