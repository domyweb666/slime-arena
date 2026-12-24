"""第九步：畫裝備的貼圖，畫法跟本體同一套（paint_lib.py）。七件共用一張圖。

用法：python 9_gear_paint.py
輸出 assets/gladiator/gear/gear_base.png（隊伍色的地方是灰階）、gear_mask.png（白＝隊伍色）
"""
from paint_lib import *

cv = Canvas(WORK + "/gear_tris.npz", WORK + "/gear_ao.png")
P, N, M, ao, lt = cv.P, cv.N, cv.M, cv.ao, cv.lt
stroke, stroke2, blot, fine, dents, scr = cv.stroke, cv.stroke2, cv.blot, cv.fine, cv.dents, cv.scr
metal, leather = cv.metal, cv.leather
names = list(np.load(WORK + "/gear_tris.npz")["names"])
of = lambda n: cv.G == names.index(n)
s_, t_, hw, Ln = cv.PR[:, 0], cv.PR[:, 1], cv.PR2[:, 0], cv.PR2[:, 1]
col, team = np.zeros((len(P), 3)), np.zeros(len(P))
DARK = np.array([22, 16, 26]) / 255


def put(k, c, w=0.0):
    col[k] = c[k]
    team[k] = w[k] if isinstance(w, np.ndarray) else w


def line(c, d, w, dark=0.85):
    """一道凹痕：暗線底下跟一條亮邊"""
    c = mix(c, np.clip(c * 1.35 + 0.06, 0, 1), st(w * 1.6, w * 0.4, np.abs(d - w * 1.6)) * 0.6)
    return mix(c, DARK, st(w, w * 0.3, np.abs(d)) * dark)


def tcloth(extra=0.0):
    return np.clip(0.18 + 0.78 * lt * (0.5 + 0.5 * ao) + dents + extra, 0, 1)


e = np.minimum(np.minimum(hw - np.abs(s_), t_), Ln - t_)
steel = metal(N, 0.05 + dents * 1.1 - 0.10 * scr, STEEL)
gold = metal(N, 0.08 + dents * 0.7, GOLD)

# ---------------- 鋼板 ----------------
k = M == MATS["steel"]
rw = 0.017
c = steel
c = mix(c, c * 0.45, st(rw + 0.018, rw, e) * 0.8)
c = mix(c, gold, st(rw + 0.0015, rw - 0.0015, e))
c = mix(c, DARK, st(0.0022, 0.0008, np.abs(e - rw)))
pitch = 0.075
ss = (s_ + pitch / 2) % pitch - pitch / 2
arm = of("armor_plate") | of("armor_light")
yy = t_ - (Ln - 0.0095)
c = mix(c, studs(np.where(np.abs(s_) < hw - 0.02, ss, 1), yy, 0.0072, c), arm.astype(float))
# 翼盔的鋼殼打亮，跟全罩盔的暗鐵分開
br = metal(N, 0.17 + dents * 0.7, STEEL)
az = s_ / 0.42 * 180
w_ = of("helmet_wing") & (hw > 0.4)
b2 = br
for a0 in (30, 70, 110, 150):
    b2 = line(b2, np.abs(az - a0) * np.clip(t_, 0.02, 1) * 0.045, 0.0035, 0.5)
c = mix(c, b2, w_.astype(float))
put(k, c)

k = M == MATS["trim"]
put(k, gold)
k = M == MATS["crestM"]
put(k, line(metal(N, 0.16 + dents, STEEL), t_ % 0.07 - 0.035, 0.004, 0.6))

# ---------------- 鋼底、中間刷隊伍色 ----------------
k = (M == MATS["steelT"]) & of("helmet_wall")
az = s_ / 0.44 * 180
d = np.minimum(np.minimum(az - 24, 156 - az) * np.clip(t_, 0.05, 1) * 0.0125 / 0.8, np.minimum(t_ - 0.045, 0.196 - t_))
c = mix(steel, gold, st(-0.013, -0.011, d))
c = mix(c, DARK, st(0.0025, 0.0010, np.abs(d + 0.012)) * 0.9)
c = mix(c, DARK, st(0.0025, 0.0010, np.abs(d)) * 0.9)
c = mix(c, gray(tcloth() - 0.25 * st(0.012, 0, d)), st(0, 0.0015, d))
put(k, c, st(0, 0.0015, d))
k = (M == MATS["steelT"]) & of("armor_plate")
x_, z_ = np.abs(P[:, 0]), P[:, 2]
front = P[:, 1] < 0
c = steel
# 胸肌與腹肌的壓痕
c = line(c, (z_ - 1.335 - 0.9 * (x_ - 0.10) ** 2 / 0.1) * np.where(front & (x_ < 0.21), 1, 9), 0.006, 0.7)
c = line(c, np.where(front & (x_ < 0.16), z_ - 1.225, 1), 0.005, 0.6)
c = line(c, np.where(~front, np.abs(x_ - 0.115 - 0.25 * (z_ - 1.3)), 1), 0.005, 0.6)
# 中央直條：前窄後寬
half_w = np.where(front, 0.052, 0.082) + 0.22 * np.clip(z_ - 1.36, 0, 1)
d = np.minimum(half_w - x_, np.minimum(z_ - 1.125, 1.62 - z_))
c = mix(c, c * 0.5, st(-0.034, -0.014, d) * 0.7)
c = mix(c, gold, st(-0.0145, -0.0130, d))
c = mix(c, DARK, (st(0.0025, 0.0010, np.abs(d + 0.0140)) + st(0.0025, 0.0010, np.abs(d))).clip(0, 1) * 0.9)
w = st(0, 0.0015, d)
c = mix(c, gray(tcloth(0.04) - 0.22 * st(0.014, 0, d)), w)
e2 = np.minimum(t_, Ln - t_)
rim = st(0.020, 0.018, e2)
c = mix(c, gold, rim)
c = mix(c, DARK, st(0.0025, 0.001, np.abs(e2 - 0.0195)) * 0.9)
c = studs((s_ + 0.03) % 0.06 - 0.03, z_ - 1.105, 0.0075, c)
put(k, c, w * (1 - rim))

# ---------------- 肩甲：鑲邊裡整片隊伍色 ----------------
k = (M == MATS["bronzeT"]) | (M == MATS["leatherT"])
soft = M == MATS["leatherT"]
rw = np.where(soft, 0.020, 0.026)
under = np.where(soft[:, None], leather(dents * 1.2 + 0.10), gold)
c = mix(under, under * 0.42, st(rw - 0.006, rw, e) * 0.5)
ridge = (~soft) & (np.abs(t_ - Ln * 0.60) < 0.014) & (e > rw)
w = ((e > rw + 0.002) & ~ridge & ((scr < 0.5) | (blot < 0.45))).astype(float)
c = mix(c, gray(tcloth() - 0.26 * st(rw + 0.014, rw, e) - 0.20 * (~soft) * st(0.030, 0.014, np.abs(t_ - Ln * 0.60))), w)
c = mix(c, DARK, st(0.0024, 0.0008, np.abs(e - rw)))
c = mix(c, DARK, (~soft) * (e > rw) * st(0.0024, 0.0008, np.abs(np.abs(t_ - Ln * 0.60) - 0.014)) * 0.9)
pitch = np.where(soft, 0.062, 0.085)
ss = (s_ + pitch / 2) % pitch - pitch / 2
yy = t_ - (Ln - rw / 2)
near = np.abs(s_) < hw - 0.02
c = studs(np.where(near, ss, 1), yy, 0.0085, c)
put(k, c, w)

# ---------------- 皮、黑洞、柵格、圓牌 ----------------
k = M == MATS["hide"]
c = leather(dents * 1.2 + 0.05)
ed = hw - np.abs(s_)
l_ = of("armor_light")
c2 = mix(c, c * 0.4, st(0.004, 0.001, np.abs(ed - 0.013)))
c2 = mix(c2, np.clip(c2 * 1.6 + 0.08, 0, 1), st(0.0026, 0.001, np.abs(ed - 0.007)) * ((t_ * 45) % 1 > 0.4))
c2 = studs(t_ % 0.12 - 0.06, np.abs(s_) - 0.022, 0.009, c2)
put(k, mix(c * 0.7, c2, l_.astype(float)))
k = M == MATS["void"]
put(k, np.repeat((0.035 + 0.05 * stroke)[:, None], 3, 1) * np.array([1.0, 0.75, 0.9]))
k = M == MATS["grille"]
put(k, metal(N, 0.20 + dents, STEEL))
k = M == MATS["medal"]
c = metal(N, 0.12 + dents, GOLD)
r = s_
a_ = t_ / 0.05 / 10 * 2 * np.pi  # 圓牌上的太陽放射線，跟皮帶扣同一個圖樣
c = mix(c, c * 0.45, of("armor_light") * st(0.2, 0.5, np.cos(a_ * 10)) * st(0.050, 0.045, r) * st(0.014, 0.020, r) * 0.8)
c = mix(c, DARK, of("armor_light") * st(0.005, 0.002, np.abs(r - 0.056)) * 0.8)
put(k, c)

# ---------------- 羽毛：根部隊伍色，尖端象牙白 ----------------
k = M == MATS["feather"]
barb = np.sin((t_ * 60 - np.abs(s_) * 5)) * 0.5 + 0.5
v_ = 0.46 + 0.34 * lt + 0.20 * (barb - 0.5) + 0.10 * (stroke - 0.5)
ivory = ramp(v_, [(0, (96, 74, 70)), (0.35, (178, 154, 128)), (0.65, (236, 220, 190)), (1, (255, 252, 238))])
w = st(0.66, 0.60, t_ + 0.07 * np.abs(s_))
c = mix(ivory, gray(v_ + 0.08), w)
c = mix(c, c * 0.55, st(0.10, 0.03, np.abs(s_)) * 0.8)
c = mix(c, c * 0.5, st(0.80, 1.0, np.abs(s_)) * 0.6)
put(k, c, w)

# ---------------- 短披風 ----------------
k = M == MATS["cape"]
fold = np.cos((s_ + 0.265) / 0.53 * 7 * 2.4 + 0.5)
v_ = 0.36 + 0.40 * lt * (0.5 + 0.5 * ao) + 0.15 * fold * (0.35 + 0.65 * st(0, 0.3, t_)) + 0.24 * (stroke - 0.5) - 0.10 * st(0.08, 0, t_)
c = gray(v_)
ed = np.minimum(hw - np.abs(s_), Ln - t_)
tr = st(0.024, 0.022, Ln - t_)
g2 = ramp(np.clip(v_ + 0.10, 0, 1), GOLD)
c = mix(c, c * 0.45, st(0.036, 0.024, Ln - t_) * 0.7)
c = mix(c, g2, tr)
c = mix(c, c * np.array([0.82, 0.74, 0.62]), 0.45 * st(0.34, 0.48, t_) * st(0.4, 0.6, blot))
put(k, c, 1 - tr)

# ---------------- 劍 ----------------
xf, y = np.abs(s_), t_
nz = lambda a, b, off=0, o=3: fbm(np.stack([s_ * a, y * b, y * 0 + off], 1), o)
Ls = unit((0.25, 0.55, 0.80))
# 重劍：鍛打過的黑鐵，刃口磨白，靠護手一段包隊伍色的布
k = M == MATS["bladeH"]
ham = nz(9, 26, 3) * 0.5 + nz(22, 60, 8, 2) * 0.5
core = 0.20 + 0.62 * (ham - 0.25) + 0.10 * st(0.5, 0.0, xf) + 0.08 * st(0.2, 1.3, y)
c = ramp(core, [(0, (16, 16, 26)), (0.3, (42, 44, 60)), (0.55, (78, 82, 100)), (0.8, (128, 134, 150)), (1, (182, 188, 198))])
bnd = 0.70 + 0.05 * (nz(0, 22, 2) - 0.5)
cb = ramp(0.52 + 0.55 * (nz(6, 34, 4) - 0.5), [(0, (62, 66, 86)), (0.4, (122, 132, 152)), (0.7, (188, 198, 210)), (1, (246, 250, 250))])
c = mix(c, cb, st(bnd - 0.01, bnd + 0.01, xf))
c = mix(c, DARK, st(0.045, 0.012, np.abs(xf - bnd + 0.03)) * 0.9)
c = mix(c, np.array([250, 252, 252]) / 255, st(0.92, 0.985, xf) * 0.75)
rust = st(0.56, 0.74, nz(7, 10, 30))
c = mix(c, np.array([132, 68, 38]) / 255, rust * 0.45 * st(0.98, 0.5, xf))
for y0 in (0.42, 1.18):  # 兩道鉚上去的鐵箍
    d = np.abs(y - y0)
    kk = st(0.036, 0.034, d) * st(0.70, 0.68, xf)
    band = ramp(0.62 - (y - y0) * 7 + 0.4 * (nz(12, 40, 12) - 0.5), BRONZE)
    c = mix(c, DARK, st(0.052, 0.036, d) * st(0.72, 0.70, xf) * 0.8)
    c = mix(c, band, kk)
    for x0 in (-0.5, 0.0, 0.5):
        c = mix(c, studs((s_ - x0) * 0.19, -(y - y0), 0.014, c), kk)
ph = ((y - 0.19) + 0.10 * s_ * 0.19) / 0.040
wr = st(0.312, 0.308, y + 0.10 * s_ * 0.19) * st(0.176, 0.180, y)
g = gray(0.42 + 0.34 * np.sin((ph % 1) * np.pi) + 0.24 * (stroke2 - 0.5) - 0.30 * st(0.14, 0.02, np.minimum(ph % 1, 1 - ph % 1)))
c = mix(c, DARK, st(0.330, 0.310, y) * 0.7)
c = mix(c, g, wr)
put(k, c, wr)
# 快劍：磨到發亮，刃那側一道白光，背側一條暗槽
k = M == MATS["bladeS"]
c = ramp(0.58 + 0.42 * (nz(10, 8, 1) - 0.5) + 0.22 * np.sin(y * 8 + s_ * 2.5), [(0, (74, 88, 120)), (0.35, (132, 152, 184)), (0.65, (196, 214, 232)), (1, (250, 254, 255))])
c = mix(c, np.array([255, 255, 255]) / 255, st(0.36, 0.50, s_) * 0.85)
c = mix(c, np.array([120, 206, 236]) / 255, st(0.10, 0.02, np.abs(s_ - 0.38)) * 0.8)
c = mix(c, np.array([58, 68, 100]) / 255, st(-0.44, -0.54, s_) * 0.85)
c = mix(c, DARK, st(0.05, 0.012, np.abs(s_ + 0.20)) * st(0.20, 0.24, y) * st(1.12, 1.0, y) * 0.85)
c = mix(c, np.array([250, 252, 255]) / 255, st(0.05, 0.012, np.abs(s_ + 0.13)) * st(0.20, 0.24, y) * st(1.12, 1.0, y) * 0.6)
bd = st(0.262, 0.258, y)
c = mix(c, DARK, st(0.275, 0.262, y) * 0.7)
c = mix(c, gray(0.62 + 0.3 * (stroke - 0.5) + 0.2 * np.sin(y * 60)), bd)
gl = st(0.0085, 0.007, np.abs(y - 0.262))
c = mix(c, ramp(0.75 + 0.3 * (stroke - 0.5), GOLD), gl)
put(k, c, bd * (1 - gl))
k = M == MATS["wrapT"]
w = ((P[:, 1] + 0.35 * np.arctan2(P[:, 2], P[:, 0]) * 0.045) / 0.036) % 1
put(k, gray(0.34 + 0.38 * np.sin(w * np.pi) + 0.24 * (fine - 0.5) + 0.12 * (N @ Ls) - 0.45 * st(0.10, 0.02, np.minimum(w, 1 - w))), 1.0)
# 劍的金屬件是躺著畫的，光從劍的正面來
nzs = np.interp(N @ Ls, [-1, 0, 0.4, 0.8, 1], [0.15, 0.32, 0.52, 0.78, 0.9])
sw = of("sword_heavy") | of("sword_swift")
k = sw & (M == MATS["steel"])
c = ramp(nzs - 0.12 + dents, STEEL)
d = np.abs(np.abs(t_) - 0.155) + (P[:, 1] < 0)
c = mix(c, ramp(nzs + dents, GOLD), st(0.014, 0.012, d))
c = mix(c, DARK, st(0.004, 0.001, np.abs(d - 0.014)))
put(k, c)
k = sw & (M == MATS["trim"])
put(k, ramp(nzs + 0.04 + dents, GOLD))

os.makedirs(OUT + "/gear", exist_ok=True)
cv.save(col, team, OUT + "/gear/gear_base.png", OUT + "/gear/gear_mask.png")
print("GEAR PAINT DONE")
