"""第八步：六件裝備和新手小肩甲的網格、權重、UV、環境遮蔽。

用法：blender --background --python 8_gear.py
輸入 WORK/model.blend（2_build.py 的骨架與身體），輸出 WORK/gear.blend、WORK/gear_tris.npz、WORK/gear_ao.png

座標：大劍用右手掛點自己的座標（原點＝握把中心，+Y 劍尖，+X 是揮出去那一側的刃，Z 是厚度）；
頭盔與護甲用身體的靜止姿勢座標，匯出時頭盔再換成頭骨座標。
"""
import os
import sys
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from bl_parts import *

bpy.ops.wm.open_mainfile(filepath=WORK + "/model.blend")
scene = bpy.context.scene
rig = bpy.data.objects["GladiatorRig"]
Part.rev = ()
sin, cos, pi, rad = math.sin, math.cos, math.pi, math.radians


def G(P, rows, mat, par=None, out=(0, 0, 0), closed=False, direction=None):
    """鋪一片格點，面朝外：out＝裡面的一點，或直接給 direction"""
    A = [[v(p) for p in r] for r in rows]
    s = 0.0
    for r in range(len(A) - 1):
        for c in range(len(A[0]) - 1):
            a, b, d, e = A[r][c], A[r][c + 1], A[r + 1][c + 1], A[r + 1][c]
            n = np.cross(d - a, e - b)
            o = v(direction) if direction is not None else (a + b + d + e) / 4 - v(out)
            s += n @ o
    P.grid(A, mat, par, closed=closed, flip=s < 0)


def box(P, a, b, w, h, mat, up=(0, 0, 1)):
    """兩點之間的方條"""
    a, b = v(a), v(b)
    d = unit(b - a)
    x = unit(np.cross(d, v(up)))
    y = np.cross(x, d)
    ring = lambda q, k: [q + x * w * sx * k + y * h * sy * k for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))]
    L = float(np.linalg.norm(b - a))
    G(P, [ring(a, 1), ring(b, 1)], mat, lambda r, c: (0, r * L, 1, L), (a + b) / 2)
    for q, s_ in ((a, -1), (b, 1)):
        r_ = ring(q, 1)
        G(P, [[r_[0], r_[1]], [r_[3], r_[2]]], mat, None, (a + b) / 2)


# ================= 大劍 =================
def blade(P, mat, rows, inner=0.62):
    """rows = (左刃 (x, y), 右刃 (x, y), 半厚)；只做正面，背面鏡射"""
    out = []
    for (xl, yl), (xr, yr), th in rows:
        l, r = v((xl, yl, 0)), v((xr, yr, 0))
        m = (l + r) / 2
        f = lambda k, z: m + (r - m) * k + v((0, 0, z))
        out.append([l, f(-inner, th * 0.94), f(0, th), f(inner, th * 0.94), r])
    ln = max(q[1][1] for q in rows)
    G(P, out, mat, lambda r, c: ((-1, -inner, 0, inner, 1)[c], out[r][c][1], 1, ln), direction=(0, 0, 1))


def hilt(name, group, gx, gy, gh, gz, gys, gr, prof, grip_mat, metal="trim"):
    """護手、握把、柄頭，四分之一做好再鏡射"""
    P = Part(name, group)
    rows = [[v((x, y - h, 0)), v((x, y - h * 0.7, z_)), v((x, y + h * 0.7, z_)), v((x, y + h, 0))] for x, y, h, z_ in zip(gx, gy, gh, gz)]
    G(P, rows, metal, lambda r, c: ((c - 1.5) / 1.5 * 0.05, gx[r], 0.05, gx[-1]), direction=(0, 0, 1))
    q = rows[-1]
    G(P, [[q[0], q[1]], [q[3], q[2]]], metal, None, direction=(1, 0, 0))
    rows = [[v((r * cos(a), y, r * sin(a))) for a in np.linspace(0, pi / 2, 3)] for y, r in zip(gys, gr)]
    G(P, rows, grip_mat, lambda r, c: (c * 0.024, -gys[r], 0.05, 0.45), out=(0, (gys[0] + gys[-1]) / 2, 0))
    rows = [[v((r * cos(a), y, r * sin(a))) for a in np.linspace(0, pi / 2, 4)] for y, r in prof]
    G(P, rows, metal, lambda r, c: (c * 0.03, r * 0.03, 0.06, 0.12), out=(0, (prof[0][0] + prof[-1][0]) / 2, 0))
    P.build(mirror="quad", density=1.0, angle=36)


# 重劍：一塊厚鐵板，頭是斜切的，刃上有崩口
P = Part("heavy_blade", "sword_heavy")
T = 0.066
R = []
for (xl, yl), (xr, yr), th in [
        ((-0.150, 0.150), (0.150, 0.150), T), ((-0.178, 0.190), (0.178, 0.190), T),
        ((-0.182, 0.47), (0.180, 0.47), T), ((-0.182, 0.50), (0.142, 0.515), T), ((-0.184, 0.57), (0.186, 0.555), T),
        ((-0.186, 0.72), (0.190, 0.72), T), ((-0.130, 0.765), (0.192, 0.765), T), ((-0.190, 0.80), (0.194, 0.80), T),
        ((-0.196, 1.00), (0.200, 1.02), T), ((-0.198, 1.04), (0.150, 1.075), T), ((-0.200, 1.09), (0.206, 1.105), T),
        ((-0.206, 1.27), (0.214, 1.35), T * 0.96), ((-0.196, 1.345), (0.206, 1.465), 0.0)]:
    R.append(((xl, yl), (xr, yr), th))
blade(P, "bladeH", R, 0.70)
P.build(mirror="z", density=1.0, angle=30)
hilt("heavy_hilt", "sword_heavy", [0, 0.09, 0.19, 0.215], [0.125, 0.125, 0.130, 0.130], [0.050, 0.044, 0.050, 0.034], [0.088, 0.078, 0.070, 0.040],
     [0.10, 0.02, -0.08, -0.18, -0.28, -0.335], [0.035, 0.032, 0.032, 0.032, 0.032, 0.035],
     [(-0.325, 0.034), (-0.340, 0.066), (-0.400, 0.074), (-0.425, 0.050), (-0.430, 0.0)], "wrapT", "steel")

# 快劍：窄、往後彎，刃在外側
P = Part("swift_blade", "sword_swift")
R = []
for y, hw, th in ((0.135, 0.060, 0.040), (0.24, 0.078, 0.042), (0.42, 0.076, 0.041), (0.62, 0.076, 0.040), (0.82, 0.080, 0.038),
                  (1.00, 0.086, 0.036), (1.16, 0.086, 0.033), (1.30, 0.070, 0.027), (1.42, 0.040, 0.017), (1.50, 0.0, 0.0)):
    u = (y - 0.135) / 1.365
    c = 0.115 * sin(pi * u * 0.92) - 0.20 * u ** 2.4
    sl = 0.115 * pi * 0.92 * cos(pi * u * 0.92) / 1.365 - 0.20 * 2.4 * u ** 1.4 / 1.365
    n = unit((1, -sl, 0))  # 垂直於彎曲方向
    R.append(((c - n[0] * hw, y - n[1] * hw), (c + n[0] * hw, y + n[1] * hw), th))
blade(P, "bladeS", R, 0.50)
P.build(mirror="z", density=1.05, angle=30)
hilt("swift_hilt", "sword_swift", [0, 0.045, 0.110, 0.150], [0.120, 0.118, 0.095, 0.060], [0.030, 0.026, 0.022, 0.012], [0.058, 0.050, 0.034, 0.014],
     [0.10, 0.02, -0.08, -0.18, -0.28, -0.335], [0.030, 0.028, 0.029, 0.028, 0.029, 0.031],
     [(-0.325, 0.028), (-0.340, 0.044), (-0.365, 0.050), (-0.395, 0.030), (-0.440, 0.0)], "wrapT", "trim")

# ================= 頭盔 =================
HC = v((0, 0.006, 1.862))
RX, RY, RZ = 0.130, 0.152, 0.148


def hpt(az, k, zz, front=1.0):
    a = rad(az)
    y = -RY * k * cos(a)
    return HC + v((RX * k * sin(a), y * (front if y < 0 else 1.0), zz))


# ---- 全罩盔：寬帽簷、正面柵格、護頰大 ----
P = Part("wall", "helmet_wall")
AZ = [0, 22, 44, 66, 90, 114, 138, 160, 180]
rows = []
for f in (0.0, 0.34, 0.64, 0.86, 1.0):
    a = f * pi / 2
    rows.append([hpt(z_, 1.13 * sin(a), 0.004 + 1.12 * RZ * cos(a)) for z_ in AZ])
G(P, rows, "steelT", lambda r, c: (AZ[c] / 180 * 0.44, r * 0.055, 0.44, 0.22), HC)
KB = [1.66, 1.62, 1.54, 1.46, 1.44, 1.52, 1.70, 1.86, 1.92]
ZB = [0.012, 0.008, 0.0, -0.010, -0.020, -0.040, -0.066, -0.084, -0.090]
b0 = rows[-1]
b1 = [hpt(z_, k, zz) for z_, k, zz in zip(AZ, KB, ZB)]
b2 = [q + v((0, 0, -0.022)) for q in b1]
b3 = [hpt(z_, 1.10, zz * 0.5 - 0.030) for z_, zz in zip(AZ, ZB)]
bp = lambda r, c: (AZ[c] / 180 * 0.6, r * 0.05, 0.6, 0.10)
G(P, [b0, b1], "trim", bp, direction=(0, 0, 1))
G(P, [b1, b2], "trim", bp, HC)
G(P, [b2, b3], "hide", bp, direction=(0, 0, -1))
# 臉罩：中間一片黑，前面三根鐵條，兩邊大護頰往前包
zs = [-0.012, -0.075, -0.140, -0.200]
fk = [1.12, 1.15, 1.12, 0.98]
G(P, [[hpt(a, k * 0.985, z_, 1.06) for a in (0, 16, 32, 46)] for z_, k in zip(zs, fk)], "void", None, HC)
for a in (0, 17):
    for i in range(3):
        p, q = hpt(a, fk[i] * 1.03, zs[i], 1.06), hpt(a, fk[i + 1] * 1.03, zs[i + 1], 1.06)
        if a == 0:  # 中間那根跨過中線，只做左半
            w = v((0.010, 0, 0))
            G(P, [[p + v((0, -0.012, 0)), p + w + v((0, -0.006, 0)), p + w + v((0, 0.012, 0))],
                  [q + v((0, -0.012, 0)), q + w + v((0, -0.006, 0)), q + w + v((0, 0.012, 0))]], "grille", None, HC)
        else:
            t_ = v((cos(rad(a)), sin(rad(a)) * 1.1, 0)) * 0.009
            n_ = v((sin(rad(a)), -cos(rad(a)), 0)) * 0.012
            G(P, [[p - t_, p - t_ * 0.8 + n_, p + t_ * 0.8 + n_, p + t_], [q - t_, q - t_ * 0.8 + n_, q + t_ * 0.8 + n_, q + t_]], "grille", None, HC)
for z0, z1, k in ((-0.092, -0.112, 1.215),):  # 一道橫條
    G(P, [[hpt(a, k, z0, 1.06) for a in (0, 16, 32)], [hpt(a, k, z1, 1.06) for a in (0, 16, 32)]], "grille", None, HC)
az = [30, 46, 66, 88, 108]
zc = [0.0, -0.075, -0.150, -0.205]
rows = []
for j, z_ in enumerate(zc):
    k = (1.17, 1.28, 1.24, 1.06)[j]
    rows.append([hpt(a + (0, 3, 5, -3)[j] * (i == 0), k - 0.02 * i, z_ * (1.0, 1.0, 0.98, 0.90, 0.72)[i], 1.08) for i, a in enumerate(az)])
G(P, rows, "steel", lambda r, c: ((c / 4 - 0.5) * 0.20, r * 0.070, 0.10, 0.21), HC)
inn = [[HC + (q - HC) * v((0.90, 0.90, 0.99)) for q in r] for r in rows]
G(P, [rows[-1], inn[-1]], "trim", None, direction=(0, 0, -1))
G(P, [[r[0] for r in rows], [r[0] for r in inn]], "trim", None, direction=(-1, 0, 0))
G(P, [[r[-1] for r in rows], [r[-1] for r in inn]], "trim", None, direction=(0, 1, 0))
# 後頸
G(P, [[hpt(a, 1.12, 0.0) for a in (104, 130, 156, 180)], [hpt(a, 1.10, -0.120) for a in (104, 130, 156, 180)]], "steel",
  lambda r, c: (0, r * 0.1, 0.4, 0.5), HC)
# 低脊：一條厚鐵脊，不插羽毛
an = [-66, -40, -12, 16, 44, 72, 96]
ridge = []
for a, h, w in zip(an, (0.012, 0.050, 0.066, 0.070, 0.066, 0.052, 0.014), (0.018, 0.026, 0.030, 0.030, 0.030, 0.026, 0.018)):
    b = HC + v((0, 1.10 * RY * sin(rad(a)), 0.004 + 1.08 * RZ * cos(rad(a))))
    n = unit((0, sin(rad(a)) / RY, cos(rad(a)) / RZ))
    ridge.append([b + v((w, 0, 0)), b + n * h * 0.8 + v((w * 0.8, 0, 0)), b + n * h])
G(P, [[r[j] for r in ridge] for j in range(3)], "crestM", lambda r, c: (r * 0.03, c * 0.07, 0.06, 0.42), direction=(1, 0, 0.4))
P.build(density=1.1, angle=42)

# ---- 翼盔：開面、兩側翅膀 ----
P = Part("wing", "helmet_wing")
AZ = [0, 20, 40, 60, 80, 104, 130, 156, 180]
RIM = [0.060, 0.046, 0.034, 0.018, -0.022, -0.050, -0.074, -0.086, -0.090]
rows = []
for f in (0.0, 0.32, 0.62, 0.84, 1.0):
    r_ = []
    for a, zr in zip(AZ, RIM):
        top = math.acos(max(-0.15, min(1, zr / (1.06 * RZ)))) if zr > 0 else pi / 2
        z_ = 1.06 * RZ * cos(f * top) + (zr * f ** 3 if zr < 0 else 0)
        r_.append(hpt(a, 1.06 * sin(f * top), z_))
    rows.append(r_)
G(P, rows, "steel", lambda r, c: (AZ[c] / 180 * 0.42, r * 0.052, 0.42, 0.21), HC)
e1 = [HC + (q - HC) * v((1.13, 1.13 if i < 6 else 1.24, 1.0)) + v((0, 0, -0.004)) for i, q in enumerate(rows[-1])]
e2 = [q + v((0, 0, -0.024)) for q in e1]
e3 = [HC + (q - HC) * v((0.86, 0.86, 1.0)) for q in e2]
bp = lambda r, c: (AZ[c] / 180 * 0.5, r * 0.03, 0.5, 0.06)
G(P, [rows[-1], e1, e2, e3], "trim", bp, HC)
# 額前的尖飾
q = [HC + v((x, -RY * 1.10 * (1 - x * 2.2), z_)) for x, z_ in ((0, 0.060), (0.046, 0.050), (0.030, 0.100), (0, 0.178))]
q[0][1] -= 0.012
q[3][1] = HC[1] - RY * 0.78
G(P, [[q[0], q[1]], [q[3], q[2]]], "medal", lambda r, c: (c * 0.04, r * 0.11, 0.05, 0.12), HC)
# 小護頰
rows = [[hpt(a + d, 1.05 - 0.10 * t, 0.020 - (0.150, 0.150, 0.085)[i] * t) for i, a in enumerate((62, 80, 100))] for t, d in ((0, 0), (0.5, -5), (1, -8))]
G(P, rows, "steel", lambda r, c: ((c - 1) * 0.05, r * 0.07, 0.05, 0.145), HC)
# 翅膀：六根羽毛，從太陽穴往外、往後上方張開
root0 = HC + v((RX * 1.10, 0.004, 0.030))
for i in range(6):
    el = (84, 68, 52, 36, 20, 4)[i]
    ln = (0.260, 0.340, 0.370, 0.350, 0.290, 0.210)[i]
    d = unit((0.72 + 0.03 * i, cos(rad(el)) * 1.0, sin(rad(el)) * 0.92))
    side = unit(np.cross(d, unit((1, 0.0, -0.35))))  # 羽毛寬的方向
    nrm = unit(np.cross(side, d))
    if nrm[0] < 0:
        nrm = -nrm
    root = root0 + v((0.004 * i, 0.010 * i, -0.008 * i)) - d * 0.02
    rr = []
    for t, w in ((0, 0.018), (0.35, 0.042), (0.72, 0.050), (0.92, 0.032), (1.0, 0.0)):
        c = root + d * ln * t + v((0.05, 0, 0)) * t * t + side * 0.0
        th = 0.012 * (1 - 0.7 * t)
        rr.append([c - side * w, c + nrm * th, c + side * w, c - nrm * th, c - side * w])
    G(P, rr, "feather", lambda r, c, ln=ln: ((-1, 0, 1, 0, -1)[c], (0, .35, .72, .92, 1)[r], 1, ln), root + d * ln / 2)
# 翅膀根部的圓盤
c0 = HC + v((RX * 1.10, 0.0, 0.026))
ringp = [[c0 + v((dx, R_ * cos(a), R_ * sin(a))) for a in np.linspace(0, 2 * pi, 9)] for R_, dx in ((0.050, -0.010), (0.046, 0.020), (0.020, 0.032), (0.0, 0.034))]
G(P, ringp, "trim", lambda r, c: (c * 0.03, r * 0.02, 0.3, 0.06), c0 - v((0.03, 0, 0)))
P.build(density=1.1, angle=42)

# ================= 護甲 =================
body = bpy.data.objects["Body"].data
mt = np.array([a.value for a in body.attributes["mat"].data])
keep = np.isin(mt, [MATS["skin"], MATS["strap"]])
bvh = BVHTree.FromPolygons([q.co[:] for q in body.vertices], [tuple(p.vertices) for p, k in zip(body.polygons, keep) if k])
O = v(UPPERARM) + v((-0.012, 0.0, 0.006))


def arc(deg, n, sh=0.0):
    return [rad(sh - deg + 2 * deg * i / (n - 1)) for i in range(n)]


def lame(P, center, tilt, prof, phis, mat, thick=0.10, rim="trim"):
    """繞著上臂的一片肩甲。prof＝(沿軸, 半徑)，phis 0 是正上方，負往前"""
    t = rad(tilt)
    A, U, F = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t))), v((0, -1, 0))
    acc = [0]
    for i in range(len(prof) - 1):
        acc.append(acc[-1] + math.dist(prof[i], prof[i + 1]))
    L, rm = acc[-1], max(r for _, r in prof)
    hw = max(abs(p) for p in phis) * rm
    rows = [[v(center) + A * a + (U * cos(f) - F * sin(f)) * r for f in phis] for a, r in prof]
    cen = v(center) + A * (prof[0][0] + prof[-1][0]) / 2
    G(P, rows, mat, lambda r, c: (phis[c] * rm, acc[r], hw, L), cen)
    inn = [[cen + (q - cen) * (1 - thick) for q in r] for r in rows]
    G(P, [rows[-1], inn[-1]], rim, None, direction=A)
    G(P, [[r[-1] for r in rows], [r[-1] for r in inn]], rim, None, direction=-U)
    G(P, [[r[0] for r in rows], [r[0] for r in inn]], rim, None, direction=-U)
    return rows


# ---- 厚甲：胸甲包整圈，肩甲更大、有豎起來的護頸 ----
P = Part("cuirass", "armor_plate")
ZR = [1.095, 1.16, 1.24, 1.32, 1.40, 1.47, 1.53]
AZ = [0, 20, 42, 66, 90, 114, 138, 160, 180]
RR = np.zeros((len(ZR), len(AZ)))
for i, z_ in enumerate(ZR):
    for j, a in enumerate(AZ):
        d = Vector((sin(rad(a)), -cos(rad(a)), 0))
        best = 0
        for dz in (-0.03, 0, 0.03):
            for sx in (1, -1):
                h = bvh.ray_cast(Vector((0, 0.0, min(z_ + dz, 1.54))), Vector((d.x * sx, d.y, 0)))
                if h[0]:
                    best = max(best, h[3])
        RR[i, j] = min(best, 0.262)
for _ in range(2):
    pad = np.pad(RR, 1, mode="edge")
    RR = np.maximum(RR, (pad[2:, 1:-1] + pad[:-2, 1:-1] + pad[1:-1, 2:] + pad[1:-1, :-2]) / 4)
RR = RR + 0.030 + np.array([0, 0, 0.004, 0.012, 0.014, 0.018, 0.012, 0, 0])  # 手臂往後拉時背肌會鼓出來，旁邊多留一點
RR[-1] -= 0.012
ARM = [1, 1, 0.98, 0.84, 0.66, 0.70, 0.94, 1, 1]  # 腋下挖低，手臂才有地方動
rows = [[v((RR[i, j] * sin(rad(a)), -RR[i, j] * cos(rad(a)), ZR[0] + (z_ - ZR[0]) * ARM[j])) for j, a in enumerate(AZ)] for i, z_ in enumerate(ZR)]
cp = lambda r, c: (AZ[c] / 180 * 0.72, ZR[r] - ZR[0], 0.72, ZR[-1] - ZR[0])
for r in range(len(ZR) - 1):
    ax = v((0, 0, (ZR[r] + ZR[r + 1]) / 2))
    G(P, rows[r:r + 2], "steelT", lambda q, c, r=r: cp(r + q, c), ax)
G(P, [rows[0], [q * v((0.90, 0.90, 1)) for q in rows[0]]], "trim", None, direction=(0, 0, -1))
G(P, [rows[-1], [q * v((0.80, 0.80, 1)) + v((0, 0, 0.012)) for q in rows[-1]]], "trim", None, direction=(0, 0, 1))
P.build(density=0.9, angle=40)
P = Part("bigpauldron", "armor_plate")
O2 = O + v((0.030, 0, 0.0))
lame(P, O + v((0.030, 0, -0.03)), -44, [(0.12, 0.184), (0.19, 0.196), (0.265, 0.190)], arc(100, 7), "steel")
lame(P, O2, -24, [(0.05, 0.216), (0.14, 0.224), (0.225, 0.200)], arc(106, 7), "steel")
lame(P, O2, 6, [(-0.128, 0.250), (-0.095, 0.262), (-0.01, 0.272), (0.075, 0.262), (0.145, 0.222), (0.185, 0.170)], arc(110, 9), "bronzeT", 0.08)
# 護頸：肩甲內緣豎起來的一片板
t = rad(6)
A, U = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t)))
ph = arc(66, 7, 14)
hh = [0.02, 0.060, 0.082, 0.090, 0.086, 0.066, 0.02]
a_ = [O2 + A * -0.112 + (U * cos(f) + v((0, 1, 0)) * sin(f)) * 0.252 for f in ph]
b_ = [q + (U * cos(f) + v((0, 1, 0)) * sin(f)) * h - A * 0.020 for q, f, h in zip(a_, ph, hh)]
c_ = [q + A * 0.026 for q in b_]
d_ = [q + A * 0.030 for q in a_]
np_ = lambda r, c: ((c / 6 - 0.5) * 0.5, (0, 0.11)[r % 2], 0.25, 0.11)
G(P, [a_, b_], "steel", np_, direction=-A)
G(P, [b_, c_], "trim", None, direction=U)
G(P, [c_, d_], "steel", np_, direction=A)
# 三顆鈍錐
for f, ax_ in ((rad(-38), 0.045), (rad(8), 0.055), (rad(54), 0.045)):
    n = U * cos(f) + v((0, 1, 0)) * sin(f)
    c = O2 + A * ax_ + n * 0.262
    s1, s2 = A, np.cross(n, A)
    G(P, [[c + (s1 * cos(k) + s2 * sin(k)) * r + n * h for k in np.linspace(0, 2 * pi, 6)] for r, h in ((0.044, -0.004), (0.030, 0.034), (0.0, 0.072))],
      "trim", lambda r, c: (0, 0, 1, 1), c - n * 0.02)
P.build(density=1.0, angle=40)

# ---- 輕甲：左肩一大片、短披風、斜皮帶 ----
P = Part("lightpauldron", "armor_light")
O3 = O + v((0.022, 0, 0.0))
lame(P, O + v((0.02, 0, -0.012)), -42, [(0.10, 0.176), (0.18, 0.190), (0.265, 0.184)], arc(98, 7), "leatherT")
lame(P, O3, -18, [(0.03, 0.206), (0.13, 0.214), (0.225, 0.186)], arc(104, 7), "steel")
lame(P, O3, 10, [(-0.150, 0.262), (-0.118, 0.232), (-0.03, 0.248), (0.06, 0.240), (0.130, 0.206), (0.165, 0.160)], arc(108, 9), "bronzeT")
P.build(mirror=False, density=1.0, angle=40)

P = Part("lightstrap", "armor_light")  # 左肩到右腰的寬皮帶，正面有一塊圓牌
S0, H0 = v((0.215, 0, 1.585)), v((-0.21, 0, 1.075))
C = (S0 + H0) / 2
ex, ey = unit(S0 - H0), v((0, -1, 0))
nn = np.cross(ex, ey)
M_ = 24
rd = []
for i in range(M_):
    a = 2 * pi * i / M_
    d = ex * cos(a) + ey * sin(a)
    h = bvh.ray_cast(Vector(C), Vector(d))
    rd.append(min(h[3], 0.36) if h[0] else 0.2)
rd = np.array(rd)
for _ in range(3):
    rd = np.maximum(rd, (np.roll(rd, 1) + np.roll(rd, -1)) / 2 * 0.995)
rows = []
for off, dr in ((-0.052, 0.004), (-0.046, 0.026), (0.046, 0.026), (0.052, 0.004)):
    rows.append([C + (ex * cos(a) + ey * sin(a)) * (rd[i % M_] + dr) + nn * off for i, a in ((i, 2 * pi * i / M_) for i in range(M_ + 1))])
G(P, rows, "hide", lambda r, c: ((-0.052, -0.046, 0.046, 0.052)[r], c * 0.07, 0.052, 1.8), C)
k = M_ // 4
md = C + ey * (rd[k] + 0.028)
G(P, [[md + (ex * cos(a) + nn * sin(a)) * r + ey * h for a in np.linspace(0, 2 * pi, 11)] for r, h in ((0.078, -0.02), (0.078, 0.008), (0.058, 0.018), (0.0, 0.026))],
  "medal", lambda r, c: ((0.078, 0.078, 0.058, 0)[r], c * 0.05, 0.08, 0.5), md - ey * 0.05)
P.build(mirror=False, density=0.8, angle=40)

P = Part("cape", "armor_light")  # 短披風：只到腰上面，離背一個手掌
xs = np.linspace(-0.215, 0.315, 8)
ts = [0, 0.10, 0.28, 0.50, 0.75, 1.0]
rows = []
for j, t in enumerate(ts):
    r_ = []
    for i, x in enumerate(xs):
        z_ = 1.605 - 0.030 * abs(i / 7 - 0.45) * 2 - 0.50 * t - (0.035 if (j == 5 and i % 2) else 0)
        xx = 0.05 + (x - 0.05) * (1 + 0.16 * t)
        h = bvh.ray_cast(Vector((max(-0.17, min(0.17, xx)), 0.6, min(z_, 1.50))), Vector((0, -1, 0)))
        by = h[0].y if h[0] else 0.10
        fold = 0.016 * cos(i * 2.4 + 0.5) * (0.3 + t)
        r_.append(v((xx, max(by, 0.105) + 0.036 + 0.055 * t + fold - 0.10 * max(0, abs(xx - 0.05) - 0.19) * (1 - t), z_)))
    rows.append(r_)
cpar = lambda r, c: (xs[c] - 0.05, ts[r] * 0.50, 0.265, 0.50)
G(P, rows, "cape", cpar, direction=(0, 1, 0))
P.build(mirror=False, density=0.95, angle=75)

# ---- 新手：左肩一小片皮甲 ----
P = Part("rookie", "pauldron_rookie")
lame(P, O + v((0.004, 0, -0.014)), -14, [(-0.075, 0.176), (0.01, 0.190), (0.10, 0.180), (0.165, 0.146)], arc(92, 7), "leatherT")
P.build(mirror=False, density=1.0, angle=45)

# ================= UV =================
for o in bpy.data.objects:
    o.hide_render = True
for o, dens, mir, ang in PARTS:
    select_only(o)
    o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=rad(66), island_margin=0.0, area_weight=0.6)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    me = o.data
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    tri = uv.reshape(-1, 3, 2)
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    au = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum() / 2
    ar = sum(p.area for p in me.polygons)
    me.uv_layers[0].data.foreach_set("uv", uv * math.sqrt(ar / au) * dens * 0.3)
bpy.ops.object.select_all(action="DESELECT")
for o, *_ in PARTS:
    o.select_set(True)
bpy.context.view_layer.objects.active = PARTS[0][0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="ADD", margin=0.0028, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")
mirror_all()


# ================= 權重 =================
def torso(p):
    sp, ch = smooth(1.00, 1.12, p[:, 2]), smooth(1.17, 1.33, p[:, 2])
    return {"chest": ch, "spine": (1 - ch) * sp, "hips": (1 - ch) * (1 - sp)}


for o, *_ in PARTS:
    p = np.array([q.co[:] for q in o.data.vertices])
    side = (p[:, 0] >= 0).astype(float)
    nm = o.name
    one = np.ones(len(p))
    if nm in ("bigpauldron", "lightpauldron", "rookie"):
        W = {"pauldron.l": side, "pauldron.r": 1 - side}
    elif nm in ("cuirass", "lightstrap", "cape"):
        W = torso(p)
    elif nm in ("wall", "wing"):
        W = {"head": one}
    else:
        W = {"handslot.r": one}
    apply_w(o, W)

groups = {}
for o, *_ in PARTS:
    groups.setdefault(o["group"], []).append(o)
final = {}
for g, objs in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = objs[0].data.name = g
    final[g] = objs[0]
    print("TRIS", g, len(objs[0].data.polygons))

# ================= 環境遮蔽：每件各烘各的 =================
mat = bpy.data.materials.new("Gear")
mat.use_nodes = True
img = bpy.data.images.new("gear_ao", 1024, 1024)
tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
tn.image = img
mat.node_tree.nodes.active = tn
scene.render.engine = "CYCLES"
scene.cycles.samples = 96
if scene.world is None:
    scene.world = bpy.data.worlds.new("w")
scene.world.light_settings.distance = 0.35


def half(o, want):
    c = o.copy()
    c.data = o.data.copy()
    scene.collection.objects.link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    lay = bm.faces.layers.int["srchalf"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] != want], context="FACES")
    bm.to_mesh(c.data)
    bm.free()
    c.hide_render = False
    return c


first = True
for o in final.values():
    o.data.materials.clear()
    o.data.materials.append(mat)
    a, b = half(o, 1), half(o, 0)
    select_only(a)
    bpy.ops.object.bake(type="AO", use_clear=first, margin=6)
    first = False
    bpy.data.objects.remove(a)
    bpy.data.objects.remove(b)
img.filepath_raw = WORK + "/gear_ao.png"
img.file_format = "PNG"
img.save()

rec = {k: [] for k in ("uv", "pos", "nrm", "mat", "par", "par2", "grp")}
for gi, (g, o) in enumerate(final.items()):
    me = o.data
    k = np.array([a.value for a in me.attributes["srchalf"].data]) == 1
    li = np.array([l.vertex_index for l in me.loops]).reshape(-1, 3)
    co = np.array([q.co[:] for q in me.vertices])
    rec["uv"].append(np.array([d.uv[:] for d in me.uv_layers[0].data]).reshape(-1, 3, 2)[k])
    rec["pos"].append(co[li][k])
    rec["nrm"].append(np.array([c.vector[:] for c in me.corner_normals]).reshape(-1, 3, 3)[k])
    rec["mat"].append(np.array([a.value for a in me.attributes["mat"].data])[k])
    for n in ("par", "par2"):
        rec[n].append(np.array([d.vector[:] for d in me.attributes[n].data]).reshape(-1, 3, 3)[..., :2][k])
    rec["grp"].append(np.full(k.sum(), gi))
np.savez(WORK + "/gear_tris.npz", names=list(final), **{k: np.concatenate(a) for k, a in rec.items()})

# 大劍從自己的座標搬到右手掛點，全部綁上骨架
slot = rig.data.bones["handslot.r"].matrix_local.copy()
for g, o in final.items():
    if g.startswith("sword"):
        o.data.transform(slot)
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = rig
    o.parent = rig
bpy.ops.wm.save_as_mainfile(filepath=WORK + "/gear.blend")
print("GEAR DONE")
