"""第二步：低模、護甲、大劍、骨架、權重、UV、環境遮蔽。

用法：blender --background --python 2_build.py
輸入 WORK/body_half.npz，輸出 WORK/model.blend、WORK/tris.npz、WORK/ao.png
"""
import os
import sys
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *

BODY_HALF_TRIS = 1700
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
PARTS = []  # (obj, texel 倍率)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Part:
    """一塊零件：頂點、面、每面材質、每角參數（s 橫向公尺, t 縱向公尺, 半寬, 總長）。"""

    def __init__(self, name, group):
        self.name, self.group = name, group
        self.vs, self.fs, self.ms, self.ps = [], [], [], []

    def grid(self, pts, mat, par=None, closed=False, flip=False):
        """pts[row][col]；par[row][col] = (s, t, hw, L)"""
        base = len(self.vs)
        R, C = len(pts), len(pts[0])
        for row in pts:
            self.vs += [tuple(map(float, p)) for p in row]
        idx = lambda r, c: base + r * C + (c % C)
        for r in range(R - 1):
            for c in range(C if closed else C - 1):
                q = [(r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c)]
                if flip:
                    q = q[::-1]
                self.fs.append([idx(*k) for k in q])
                self.ms.append(MATS[mat] if isinstance(mat, str) else MATS[mat[r]])
                if par is None:
                    self.ps.append([(0, 0, 1, 1)] * 4)
                else:
                    self.ps.append([par(k[0], k[1]) for k in q])
        return base

    def fan(self, ring, center, mat, flip=False, par=None):
        base = len(self.vs)
        self.vs += [tuple(map(float, p)) for p in ring] + [tuple(map(float, center))]
        n = len(ring)
        for i in range(n - 1):
            q = [base + i, base + i + 1, base + n]
            pr = [par(i), par(i + 1), (0, 0, 1, 1)] if par else [(0, 0, 1, 1)] * 3
            if flip:
                q, pr = q[::-1], pr[::-1]
            self.fs.append(q)
            self.ms.append(MATS[mat])
            self.ps.append(pr)

    def build(self, mirror=True, density=1.0, angle=50, weld=0.0006):
        # 這幾種材質的格點順序是反的，翻回朝外
        rev = {MATS[k] for k in ("buckle", "strip", "cloth", "crest", "blade", "guard")}
        for i, mt in enumerate(self.ms):
            if mt in rev:
                self.fs[i] = self.fs[i][::-1]
                self.ps[i] = self.ps[i][::-1]
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.vs, [], self.fs)
        at = me.attributes.new("mat", "INT", "FACE")
        at.data.foreach_set("value", self.ms)
        a1 = me.attributes.new("par", "FLOAT_VECTOR", "CORNER")
        a2 = me.attributes.new("par2", "FLOAT_VECTOR", "CORNER")
        fl = [p for f in self.ps for p in f]
        a1.data.foreach_set("vector", [x for p in fl for x in (p[0], p[1], 0.0)])
        a2.data.foreach_set("vector", [x for p in fl for x in (p[2], p[3], 0.0)])
        o = bpy.data.objects.new(self.name, me)
        scene.collection.objects.link(o)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        o["group"] = self.group
        PARTS.append((o, density, mirror, angle))
        return o


# ================= 身體 =================
z = np.load(WORK + "/body_half.npz")
hv, hf = z["verts"], z["faces"]
me = bpy.data.meshes.new("skin")
me.vertices.add(len(hv))
me.vertices.foreach_set("co", hv.ravel())
me.loops.add(len(hf) * 3)
me.loops.foreach_set("vertex_index", hf.ravel().astype(np.int32))
me.polygons.add(len(hf))
me.polygons.foreach_set("loop_start", np.arange(0, len(hf) * 3, 3, dtype=np.int32))
me.update()
me.validate()
skin = bpy.data.objects.new("skin", me)
scene.collection.objects.link(skin)
bvh_body = BVHTree.FromPolygons([tuple(p) for p in hv.tolist()] + [(-p[0], p[1], p[2]) for p in hv.tolist()],
                                hf.tolist() + (hf[:, ::-1] + len(hv)).tolist())
# 裙子底下完全看不到的面先丟掉，再減面。二次誤差減面本來就會把面留給臉、手指、腳趾
bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if 0.86 < f.calc_center_median().z < 1.0 and f.calc_center_median().x < 0.4], context="FACES")
bm.to_mesh(me)
bm.free()
bpy.context.view_layer.objects.active = skin
m = skin.modifiers.new("d", "DECIMATE")
m.ratio = BODY_HALF_TRIS / len(me.polygons)
bpy.ops.object.modifier_apply(modifier="d")
skin.vertex_groups.clear()
me = skin.data
bm = bmesh.new()
bm.from_mesh(me)
for e in bm.edges:
    if e.is_boundary:
        for vv in e.verts:
            if vv.co.x < 0.03:
                vv.co.x = 0.0
bmesh.ops.triangulate(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
me.attributes.new("mat", "INT", "FACE")
me.attributes.new("par", "FLOAT_VECTOR", "CORNER")
me.attributes.new("par2", "FLOAT_VECTOR", "CORNER")
skin["group"] = "Body"
PARTS.append((skin, 1.0, True, 180))
print("skin half tris", len(me.polygons))

# ================= 肩甲 =================
P = Part("pauldron", "Pauldron")
O = v(UPPERARM) + v((-0.012, 0.0, 0.006))
PK = 1.08  # 肩甲整體放大


def lame(center, tilt_deg, prof, phis, squash=1.0):
    """prof = [(沿軸 a, 半徑 r)]，phis = 繞軸角度（0 是正上方，負往前）"""
    t = math.radians(tilt_deg)
    prof = [(a * PK, r * PK) for a, r in prof]
    A = v((math.cos(t), 0, math.sin(t)))
    U = v((-math.sin(t), 0, math.cos(t)))
    F = v((0, -1, 0))
    L = sum(math.dist(prof[i], prof[i + 1]) for i in range(len(prof) - 1))
    acc = [0]
    for i in range(len(prof) - 1):
        acc.append(acc[-1] + math.dist(prof[i], prof[i + 1]))
    rows = []
    for a, r in prof:
        rows.append([v(center) + A * a + (U * math.cos(f) + F * math.sin(f) * squash) * r for f in phis])
    hw = max(abs(p) for p in phis) * max(r for _, r in prof)

    def par(r, c):
        return (phis[c] * max(q for _, q in prof), acc[r], hw, L)
    # 邊緣往內折，做出厚度
    inn = []
    a0, r0 = prof[-1]
    P.grid(rows, "bronze", par)
    P.grid([rows[-1], [q + (v(center) + A * (a0 - 0.02) - q) * 0.10 for q in rows[-1]]], "bronze",
           lambda r, c: (phis[c], L, hw, L))
    P.grid([[rows[r][-1] for r in range(len(prof))],
            [rows[r][-1] * 0.93 + v(center) * 0.07 for r in range(len(prof))]], "bronze",
           lambda r, c: (hw, acc[c], hw, L))
    P.grid([[rows[r][0] for r in range(len(prof))],
            [rows[r][0] * 0.93 + v(center) * 0.07 for r in range(len(prof))]], "bronze",
           lambda r, c: (-hw, acc[c], hw, L), flip=True)


def arc(deg, n):
    return [math.radians(-deg + 2 * deg * i / (n - 1)) for i in range(n)]


# 從最裡面那片開始疊：下、中、上
lame(O + v((0.015, 0, -0.01)), -38, [(0.10, 0.150), (0.17, 0.152), (0.245, 0.140)], arc(100, 7))
lame(O + v((0.005, 0, 0.0)), -20, [(0.04, 0.172), (0.12, 0.182), (0.195, 0.168)], arc(105, 7))
lame(O, 8, [(-0.150, 0.262), (-0.118, 0.205), (-0.06, 0.212), (0.02, 0.216), (0.085, 0.202), (0.135, 0.172)], arc(108, 9))
P.build(density=1.0, angle=40)

# ================= 皮帶、扣環 =================
P = Part("belt", "Body")


def ellring(rx, ry, zz, n, a0=0.0, a1=180.0, cy=0.0):
    """從正前方（-Y）繞到正後方，只做左半邊"""
    out = []
    for i in range(n):
        a = math.radians(a0 + (a1 - a0) * i / (n - 1))
        out.append(v((rx * math.sin(a), cy - ry * math.cos(a), zz)))
    return out


def ringpar(L, hw):
    return lambda r, c: ((r - 1.5) / 1.5 * hw, c * 0.06, hw, L)


prof = [(0.190, 0.152, 1.098), (0.222, 0.182, 1.088), (0.228, 0.188, 0.975), (0.196, 0.156, 0.962)]
P.grid([ellring(a, b, zz, 9, cy=0.005) for a, b, zz in prof], "belt", ringpar(0.6, 0.06), flip=True)
# 圓扣環（半個圓盤，微凸）
bc = v((0, -0.190, 1.036))
rr = [[bc + v((R * math.sin(math.radians(a)), dy, R * math.cos(math.radians(a)))) for a in range(0, 181, 30)]
      for R, dy in ((0.078, 0.01), (0.078, -0.022), (0.060, -0.030), (0.052, -0.020))]
P.grid(rr, "buckle", lambda r, c: ((0.08, 0.078, 0.060, 0.052)[r], c * 0.04, 0.08, 0.25), flip=False)
P.fan(rr[-1], bc + v((0, -0.040, 0)), "buckle", par=lambda i: (0.052, i * 0.03, 0.08, 0.25))
P.build(density=1.15, angle=35)

# ================= 皮條裙 =================
P = Part("skirt", "Body")
SK = []
for k in range(7):
    a = math.radians(18 + 24.2 * k)
    a += 0.0
    n = v((math.sin(a) / 0.21, -math.cos(a) / 0.17, 0))
    n = n / np.linalg.norm(n)
    tan = v((-n[1], n[0], 0))
    ln = 0.33 + 0.02 * ((k * 7) % 3 - 1)
    rows = []
    zs = [0.0, 0.33, 0.70, 0.90, 1.0]
    ws = [0.046, 0.054, 0.060, 0.056, 0.022]
    for t, hw in zip(zs, ws):
        c = v((0.196 * math.sin(a), 0.005 - 0.158 * math.cos(a), 1.0)) + n * (0.012 + 0.085 * t ** 0.85 + (0.012 if k % 2 else 0)) \
            + v((0, 0, -ln * t))
        rows.append([c - tan * hw, c + n * 0.010, c + tan * hw])
    P.grid(rows, "strip", lambda r, c, ws=ws, zs=zs, ln=ln: ((c - 1) * ws[r], zs[r] * ln, ws[min(r, 3)], ln), flip=False)
P.build(density=0.95, angle=60)

P = Part("under", "Body")
rows = []
for zz, g in ((1.0, 0.0), (0.86, 0.022), (0.715, 0.045)):
    ring = ellring(0.178 + g, 0.142 + g, zz, 9, cy=0.005)
    rows.append(ring)
P.grid(rows, "under", lambda r, c: (0, r * 0.14, 1, 0.28), flip=True)
P.build(density=0.45, angle=80)


# ================= 前後布片 =================
def cloth(name, sign):
    P = Part(name, "Body")
    y0 = -0.176 if sign < 0 else 0.182
    rows = []
    ts = [0, 0.18, 0.40, 0.62, 0.82, 1.0]
    ln = 0.52 if sign < 0 else 0.50
    for i, t in enumerate(ts):
        hw = 0.070 + 0.030 * t
        yy = y0 + sign * (0.030 + 0.075 * t ** 0.7)
        rows.append([v((hw * s, yy + sign * (0.018 * math.cos(s * 3.6) * (0.4 + t)) + sign * 0.006,
                        1.0 - ln * t - (0.02 if s > 0.9 and i == 5 else 0) + (0.03 * abs(s) if i == 5 else 0)))
                     for s in (0, 0.5, 1.0)])
    P.grid(rows, "cloth", lambda r, c: ((0, 0.5, 1.0)[c] * (0.07 + 0.03 * ts[r]), ts[r] * ln, 0.07 + 0.03 * ts[r], ln),
           flip=sign > 0)
    return P.build(density=1.0, angle=70)


cloth("cloth_f", -1)
cloth("cloth_b", 1)

# ================= 護腕 =================
P = Part("bracer", "Body")
el, wr = v(ELBOW), v(WRIST)
Dd = unit(wr - el)
Up = unit(np.cross(Dd, (0, 1, 0)))
if Up[2] < 0:
    Up = -Up
Fw = np.cross(Up, Dd)
flen = np.linalg.norm(wr - el)
rows, br = [], [(0.20, 0.094), (0.24, 0.106), (0.34, 0.100), (0.74, 0.084), (0.86, 0.088), (0.93, 0.076)]
N = 10
for t, r in br:
    rows.append([el + Dd * flen * t + (Up * math.cos(2 * math.pi * c / N) + Fw * math.sin(2 * math.pi * c / N)) * r for c in range(N)])
P.grid(rows, "bracer", lambda r, c: ((c if c <= N / 2 else c - N) * 0.06, br[r][0] * flen, 0.3, flen), closed=True)
o = P.build(density=0.95, angle=45)
bm = bmesh.new()
bm.from_mesh(o.data)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(o.data)
bm.free()

# ================= 斜背帶（不鏡射） =================
P = Part("strap", "Body")
S0, H0 = v((-0.235, 0, 1.60)), v((0.20, 0, 1.05))
C = (S0 + H0) / 2
ex = unit(S0 - H0)
ey = v((0, -1, 0))
nn = np.cross(ex, ey)
rad = []
M = 26
for i in range(M):
    a = 2 * math.pi * i / M
    dr = ex * math.cos(a) + ey * math.sin(a)
    hit = bvh_body.ray_cast(Vector(C + dr * 0.42), Vector(-dr))
    rad.append(0.42 - hit[3] if hit[0] else 0.2)
rad = np.array(rad)
for _ in range(2):  # 帶子是繃緊的，凹的地方拉直
    rad = np.maximum(rad, (np.roll(rad, 1) + np.roll(rad, -1)) / 2 * 0.995)
rows = []
for off, dr_ in ((-0.036, -0.004), (-0.032, 0.016), (0.032, 0.016), (0.036, -0.004)):
    row = []
    for i in range(M):
        a = 2 * math.pi * i / M
        dr = ex * math.cos(a) + ey * math.sin(a)
        row.append(C + dr * (rad[i] + dr_) + nn * off)
    rows.append(row)
P.grid(rows, "strap", lambda r, c: ((-0.036, -0.030, 0.030, 0.036)[r], c * 0.07, 0.036, 1.8), closed=True)
o = P.build(mirror=False, density=0.8, angle=40)
bm = bmesh.new()
bm.from_mesh(o.data)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(o.data)
bm.free()

# ================= 頭盔 =================
P = Part("helmet", "Helmet")
HC = v((0, 0.006, 1.862))
RX, RY, RZ = 0.130, 0.152, 0.148
AZ = [0, 18, 36, 52, 70, 92, 116, 140, 162, 180]
RIM = [0.030, 0.030, 0.026, 0.010, -0.030, -0.040, -0.070, -0.095, -0.105, -0.108]
FL = [1.20, 1.18, 1.10, 1.02, 1.01, 1.03, 1.08, 1.18, 1.24, 1.26]
rows = []
for j, f in enumerate((0.0, 0.30, 0.58, 0.82, 1.0)):
    row = []
    for a, zr in zip(AZ, RIM):
        zz = RZ * math.cos(f * math.pi / 2) if True else 0
        if zr < 0:  # 赤道以下繼續往下
            zz = RZ * math.cos(f * math.pi / 2) + zr * f ** 3
            k = math.sin(min(1, f) * math.pi / 2)
        else:
            top = math.acos(zr / RZ)
            zz = RZ * math.cos(f * top)
            k = math.sin(f * top)
        aa = math.radians(a)
        row.append(HC + v((RX * k * math.sin(aa), -RY * k * math.cos(aa), zz)))
    rows.append(row)
rim = [HC + v((RX * FL[i] * math.sin(math.radians(a)), -RY * FL[i] * math.cos(math.radians(a)), RIM[i] - (0.006 if RIM[i] > 0 else 0.022)))
       for i, a in enumerate(AZ)]
rim2 = [q + v((0, 0, -0.014)) for q in rim]
rim3 = [HC + (q - HC) * v((0.9, 0.9, 1.0)) for q in rim2]
hp = lambda r, c: (AZ[c] / 180.0 * 0.4, (0, .3, .58, .82, 1, 1.12, 1.18, 1.25)[r] * 0.2, 0.4, 0.236)
P.grid(rows + [rim, rim2, rim3], "helmet", hp, flip=True)
# 頰甲
az2 = [36, 56, 78, 98]
rows = []
for t in (0, 0.35, 0.7, 1.0):
    row = []
    for i, a in enumerate(az2):
        a2 = a + (0, 6, 2, -14)[i] * t + (0, -7, -5, 0)[i] * math.sin(t * math.pi) * (1 if i == 0 else 0.4)
        aa = math.radians(a2)
        k = 1.03 - 0.13 * t ** 1.5
        zz = 0.022 - 0.022 * (i / 3) - (0.172, 0.185, 0.165, 0.110)[i] * t
        row.append(HC + v((RX * k * math.sin(aa), -RY * k * math.cos(aa) * (1.0 - 0.02 * t), zz)))
    rows.append(row)
P.grid(rows, "helmet", lambda r, c: ((c / 3 - 0.5) * 0.10, 0.5 + r * 0.05, 0.05, 1.0), flip=True)
inner = [[HC + (q - HC) * 0.93 for q in row] for row in rows]
P.grid([rows[-1], inner[-1]], "helmet", lambda r, c: (0.05, 0.65, 0.05, 1.0), flip=True)
P.grid([[r[0] for r in rows], [r[0] for r in inner]], "helmet", lambda r, c: (0.05, 0.55, 0.05, 1.0))
# 羽冠座＋刷毛冠
cr = []
angs = [-58, -36, -14, 8, 30, 52, 74, 96, 114]
for i, a in enumerate(angs):
    aa = math.radians(a)
    base = HC + v((0, RY * 1.0 * math.sin(aa), RZ * 1.0 * math.cos(aa)))
    nrm = unit(v((0, math.sin(aa) / RY, math.cos(aa) / RZ)))
    h = 1.22 * (0.070, 0.112, 0.130, 0.136, 0.136, 0.130, 0.122, 0.112, 0.080)[i]
    fw = v((0, math.cos(aa), -math.sin(aa)))
    lean = 0.028
    cr.append((base, nrm, h, fw * lean))
rows = [[b - n * 0.01 + v((0.030, 0, 0)) for b, n, h, l in cr],
        [b + n * 0.026 + v((0.030, 0, 0)) for b, n, h, l in cr],
        [b + n * 0.028 + v((0.022, 0, 0)) for b, n, h, l in cr]]
cl = lambda r, c: (0, c * 0.055, 0.03, 0.44)
P.grid(rows, "helmet", lambda r, c: ((0.0, 0.03, 0.03)[r], 2 + c * 0.05, 0.03, 9), flip=True)
hts = [0.18, 0.62, 0.92, 1.0]
wd = [0.028, 0.047, 0.044, 0.0]
rows = [[b + n * h * t + l * t + v((wd[j], 0, 0)) for b, n, h, l in cr] for j, t in enumerate(hts)]
P.grid(rows, "crest", lambda r, c: (hts[r], c * 0.055, 1, 0.44), flip=True)
for e, fl in ((0, False), (-1, True)):
    P.grid([[rows[j][e] for j in range(4)], [rows[j][e] * v((0, 1, 1)) for j in range(4)]], "crest",
           lambda r, c: (hts[c], 0, 1, 0.44), flip=fl)
P.build(density=1.15, angle=48)

# ================= 大劍（原點＝右手握把中心，劍尖朝 +Y，X 是刃寬，Z 是厚度） =================
P = Part("sword", "Sword")
ST = [(0.150, 0.118, 0.036), (0.30, 0.112, 0.035), (0.62, 0.106, 0.033), (0.94, 0.116, 0.031),
      (1.16, 0.138, 0.029), (1.27, 0.128, 0.024), (1.50, 0.0, 0.003)]
Lb = ST[-1][0] - ST[0][0]
for sgn in (1,):
    rows = []
    for y, hw, th in ST:
        inner_w = hw * 0.62 if hw > 0 else 0
        rows.append([v((0, y if hw else y - 0.05, th)), v((inner_w, y if hw else y - 0.05, th * 0.92)), v((hw, y, 0.0))])
    P.grid(rows, "blade", lambda r, c: ((0, 0.62, 1.0)[c], ST[r][0] - ST[0][0], 1, Lb), flip=True)
# 護手：往前翹的粗橫條
gx = [0, 0.055, 0.135, 0.205, 0.228]
gy = [0.125, 0.125, 0.135, 0.165, 0.178]
gh = [0.044, 0.034, 0.028, 0.036, 0.020]
gz = [0.046, 0.040, 0.030, 0.034, 0.018]
rows = []
for x, y, h, zt in zip(gx, gy, gh, gz):
    rows.append([v((x, y - h, 0)), v((x, y - h * 0.7, zt)), v((x, y + h * 0.7, zt)), v((x, y + h, 0))])
P.grid(rows, "guard", lambda r, c: ((c - 1.5) / 1.5, gx[r], 1, 0.2), flip=False)
P.fan(rows[-1], v((0.236, 0.182, 0)), "guard", flip=True)
# 握把
GR = 0.031
rows = []
gys = [0.10, 0.02, -0.08, -0.18, -0.28, -0.335]
for i, y in enumerate(gys):
    r = GR * (1.08 if i in (0, 5) else 1.0)
    rows.append([v((r * math.cos(a), y, r * math.sin(a))) for a in np.linspace(0, math.pi / 2, 3)])
P.grid(rows, "grip", lambda r, c: (c * 0.024, -gys[r], 0.05, 0.45), flip=False)
# 柄頭
py = [-0.325, -0.340, -0.375, -0.410, -0.428]
pr = [0.030, 0.050, 0.060, 0.046, 0.0]
rows = [[v((r * math.cos(a), y, r * math.sin(a))) for a in np.linspace(0, math.pi / 2, 4)] for y, r in zip(py, pr)]
P.grid(rows, "pommel", lambda r, c: (c * 0.03, r * 0.03, 0.06, 0.12), flip=False)
sword = P.build(mirror="quad", density=1.0, angle=32)

# ================= UV =================


def select_only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


for o, dens, mir, ang in PARTS:
    select_only(o)
    if not o.data.uv_layers:
        o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(72 if o is skin else 66), island_margin=0.0, area_weight=0.6)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    # 換算成固定密度：UV 面積／實際面積
    me = o.data
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    tri = uv.reshape(-1, 3, 2)
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    au = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum() / 2
    ar = sum(p.area for p in me.polygons)
    uv *= math.sqrt(ar / au) * dens * 0.3
    if o is skin:  # 臉要清楚，手臂內側腿內側不用
        cz = np.array([p.center[:] for p in me.polygons])
        # 以 UV 島為單位放大：用連通的面找島
    me.uv_layers[0].data.foreach_set("uv", uv.ravel())

# 臉部另切一塊放大
me = skin.data
face_sel = [p.index for p in me.polygons if p.center.z > 1.735 and p.center.y < -0.035 and p.normal.y < -0.25 and p.center.x < 0.12]
uv = np.empty(len(me.loops) * 2)
me.uv_layers[0].data.foreach_get("uv", uv)
uv = uv.reshape(-1, 2)
for pi in face_sel:
    p = me.polygons[pi]
    for li in p.loop_indices:
        c = me.vertices[me.loops[li].vertex_index].co
        ang_ = math.atan2(c.x, -(c.y - 0.02))
        uv[li] = (5 + ang_ * 0.12 * 0.3 * 2.1, (c.z - 1.7) * 0.3 * 2.1)
me.uv_layers[0].data.foreach_set("uv", uv.ravel())

# 全部零件一起排進一張圖
bpy.ops.object.select_all(action="DESELECT")
for o, *_ in PARTS:
    o.select_set(True)
bpy.context.view_layer.objects.active = skin
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="ADD", margin=0.0028, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")

# ================= 鏡射（共用 UV） =================


def add_mirrored(o, axes):
    for ax in axes:
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        geo = bmesh.ops.duplicate(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces))["geom"]
        vs = [g for g in geo if isinstance(g, bmesh.types.BMVert)]
        fs = [g for g in geo if isinstance(g, bmesh.types.BMFace)]
        for q in vs:
            q.co[ax] = -q.co[ax]
        bmesh.ops.reverse_faces(bm, faces=fs)
        seam = [q for q in bm.verts if abs(q.co[ax]) < 1e-5]
        bmesh.ops.remove_doubles(bm, verts=seam, dist=1e-5)
        bm.to_mesh(me)
        bm.free()


for o, dens, mir, ang in PARTS:
    me = o.data
    at = me.attributes.new("srchalf", "INT", "FACE")
    at.data.foreach_set("value", [1] * len(me.polygons))
    if mir is True:
        bm = bmesh.new()
        bm.from_mesh(me)
        lay = bm.faces.layers.int["srchalf"]
        geo = bmesh.ops.duplicate(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces))["geom"]
        fs = [g for g in geo if isinstance(g, bmesh.types.BMFace)]
        for q in geo:
            if isinstance(q, bmesh.types.BMVert):
                q.co.x = -q.co.x
        for f in fs:
            f[lay] = 0
        bmesh.ops.reverse_faces(bm, faces=fs)
        bmesh.ops.remove_doubles(bm, verts=[q for q in bm.verts if abs(q.co.x) < 1e-5], dist=1e-5)
        bm.to_mesh(me)
        bm.free()
    elif mir == "quad":
        add_mirrored(o, (2, 0))
        me = o.data
        for p, a in zip(me.polygons, me.attributes["srchalf"].data):
            c = p.center
            a.value = 1 if c.x >= 0 and c.z >= 0 else 0
    select_only(o)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(ang)) if False else None
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(ang))

# ================= 骨架 =================
arm_data = bpy.data.armatures.new("GladiatorRig")
rig = bpy.data.objects.new("GladiatorRig", arm_data)
scene.collection.objects.link(rig)
select_only(rig)
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones


def bone(name, a, b, parent, zaxis=None):
    e = eb.new(name)
    e.head, e.tail = Vector(a), Vector(b)
    if parent:
        e.parent = eb[parent]
    if zaxis is not None:
        e.align_roll(Vector(zaxis))
    return e


R = lambda p: (-p[0], p[1], p[2])
bone("root", (0, 0, 0), (0, 0.25, 0), None, (0, 0, 1))
bone("hips", HIPS, SPINE, "root", (0, -1, 0))
bone("spine", SPINE, CHEST, "hips", (0, -1, 0))
bone("chest", CHEST, NECK, "spine", (0, -1, 0))
bone("head", NECK, HEADTOP, "chest", (0, -1, 0))
bone("cloth_f", (0, -0.19, 0.985), (0, -0.27, 0.50), "hips", (0, -1, 0))
bone("cloth_b", (0, 0.195, 0.985), (0, 0.27, 0.50), "hips", (0, 1, 0))
for sd, f in ((".l", lambda p: tuple(p)), (".r", R)):
    bone("shoulder" + sd, f(SHOULDER_IN), f(UPPERARM), "chest", (0, -1, 0))
    bone("pauldron" + sd, f(UPPERARM), f(tuple(v(UPPERARM) + v((0.18, 0, 0.02)))), "shoulder" + sd, (0, -1, 0))
    bone("upperarm" + sd, f(UPPERARM), f(ELBOW), "shoulder" + sd, (0, -1, 0))
    bone("lowerarm" + sd, f(ELBOW), f(WRIST), "upperarm" + sd, (0, -1, 0))
    hk = tuple(v(WRIST) + HAND_D * 0.06)
    bone("wrist" + sd, f(WRIST), f(hk), "lowerarm" + sd, (0, -1, 0))
    bone("hand" + sd, f(hk), f(tuple(v(hk) + HAND_D * 0.10)), "wrist" + sd, (0, -1, 0))
    # 武器掛點：頭在握把中心，+Y 指向劍尖
    bone("handslot" + sd, f(tuple(GRIP)), f(tuple(GRIP + HAND_H * 0.12)), "hand" + sd, f(tuple(HAND_P)))
    bone("upperleg" + sd, f(UPPERLEG), f(KNEE), "hips", (0, -1, 0))
    bone("lowerleg" + sd, f(KNEE), f(ANKLE), "upperleg" + sd, (0, -1, 0))
    bone("foot" + sd, f(ANKLE), f(BALL), "lowerleg" + sd, (0, 0, 1))
    bone("toes" + sd, f(BALL), f(TOE), "foot" + sd, (0, 0, 1))
bpy.ops.object.mode_set(mode="OBJECT")

# 劍從自己的座標搬到右手掛點
slot = rig.data.bones["handslot.r"].matrix_local.copy()
sword.data.transform(slot)
sword.data.update()

# ================= 權重 =================


def seg_s(p, a, b):
    d_ = unit(v(b) - v(a))
    return (p - v(a)) @ d_


def body_weights(p):
    """p (N,3)，回傳 {骨頭: (N,)}"""
    side = p[:, 0] >= 0
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    W = {}
    n = len(p)
    # 手臂
    ad = unit(v(ELBOW) - v(UPPERARM))
    s_arm = (q - v(UPPERARM)) @ ad
    arm_w = smooth(-0.085, 0.055, s_arm) * smooth(0.19, 0.27, q[:, 0]) * (q[:, 2] > 0.8)
    near = np.linalg.norm(q - v(UPPERARM) - np.outer(s_arm, ad), axis=1)
    arm_w = arm_w * np.where((s_arm > 0.04) & (q[:, 0] < 0.42), smooth(0.25, 0.09, near), 1.0)
    s_el = (q - v(ELBOW)) @ unit(v(WRIST) - v(UPPERARM))
    lo = smooth(-0.055, 0.055, s_el)
    ha = smooth(-0.018, 0.022, (q - v(WRIST)) @ HAND_D)
    # 腿
    ld = unit(v(KNEE) - v(UPPERLEG))
    leg_w = smooth(-0.06, 0.07, (q - v(UPPERLEG)) @ ld) * (1 - arm_w) * (q[:, 2] < 1.02)
    kn = smooth(0.065, -0.065, q[:, 2] - KNEE[2])
    an = smooth(0.03, -0.035, q[:, 2] - ANKLE[2] - 0.01)
    to = smooth(0.02, -0.03, q[:, 1] - BALL[1]) * (q[:, 2] < 0.12)
    tor = np.clip(1 - arm_w - leg_w, 0, 1)
    hd = smooth(1.655, 1.725, q[:, 2]) * (np.hypot(q[:, 0], q[:, 1]) < 0.16)
    sp = smooth(1.00, 1.12, q[:, 2])
    ch = smooth(1.17, 1.33, q[:, 2])
    W["head"] = tor * hd
    W["chest"] = tor * (1 - hd) * ch
    W["spine"] = tor * (1 - hd) * (1 - ch) * sp
    W["hips"] = tor * (1 - hd) * (1 - ch) * (1 - sp)
    sh = smooth(0.12, 0.26, q[:, 0]) * smooth(1.40, 1.52, q[:, 2]) * 0.55  # 鎖骨帶一點
    for sd, mk in ((".l", side), (".r", ~side)):
        mk = mk.astype(float)
        W["shoulder" + sd] = W["chest"] * sh * mk
        W["upperarm" + sd] = arm_w * (1 - lo) * mk
        W["lowerarm" + sd] = arm_w * lo * (1 - ha) * mk
        W["hand" + sd] = arm_w * lo * ha * mk
        W["upperleg" + sd] = leg_w * (1 - kn) * mk
        W["lowerleg" + sd] = leg_w * kn * (1 - an) * mk
        W["foot" + sd] = leg_w * kn * an * (1 - to) * mk
        W["toes" + sd] = leg_w * kn * an * to * mk
    W["chest"] = W["chest"] * (1 - sh)
    return W


def apply_w(o, W):
    n = len(o.data.vertices)
    names = list(W)
    M_ = np.stack([np.broadcast_to(W[k], (n,)) for k in names], 1).astype(float)
    # 每點最多 4 根
    idx = np.argsort(-M_, axis=1)[:, 4:]
    np.put_along_axis(M_, idx, 0, axis=1)
    M_ /= M_.sum(1, keepdims=True)
    for j, k in enumerate(names):
        nz = np.nonzero(M_[:, j] > 0.004)[0]
        if len(nz):
            g = o.vertex_groups.new(name=k)
            for i in nz:
                g.add([int(i)], float(M_[i, j]), "REPLACE")


byname = {o.name: o for o, *_ in PARTS}
for o, *_ in PARTS:
    p = np.array([q.co[:] for q in o.data.vertices])
    side = (p[:, 0] >= 0).astype(float)
    nm = o.name
    if nm in ("skin", "strap"):
        W = body_weights(p)
        if nm == "skin":  # 圍巾那圈跟著胸口
            pass
    elif nm == "belt":
        W = {"hips": np.full(len(p), 0.75), "spine": np.full(len(p), 0.25)}
    elif nm in ("skirt", "under"):
        t = smooth(1.02, 0.74, p[:, 2]) * 0.84
        lr = smooth(-0.09, 0.09, p[:, 0])
        W = {"hips": 1 - t, "upperleg.l": t * lr, "upperleg.r": t * (1 - lr)}
    elif nm.startswith("cloth"):
        t = smooth(1.0, 0.86, p[:, 2])
        W = {"hips": 1 - t, nm: t}
    elif nm == "bracer":
        W = {"lowerarm.l": side, "lowerarm.r": 1 - side}
    elif nm == "pauldron":
        W = {"pauldron.l": side, "pauldron.r": 1 - side}
    elif nm == "helmet":
        W = {"head": np.ones(len(p))}
    elif nm == "sword":
        W = {"handslot.r": np.ones(len(p))}
    apply_w(o, W)

# ================= 併成部件 =================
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
    objs[0].name = g
    objs[0].data.name = g
    final[g] = objs[0]
# 肩甲拆成左右兩件
pa = final.pop("Pauldron")
for nm, sgn in (("Pauldron_L", 1), ("Pauldron_R", -1)):
    o = pa.copy()
    o.data = pa.data.copy()
    o.name = o.data.name = nm
    scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[q for q in bm.verts if q.co.x * sgn < 0], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    final[nm] = o
bpy.data.objects.remove(pa)
tot = 0
for g, o in final.items():
    n = len(o.data.polygons)
    tot += n
    print("TRIS", g, n)
print("TRIS total", tot)

# ================= 烘環境遮蔽 =================
mat = bpy.data.materials.new("Gladiator")
mat.use_nodes = True
img = bpy.data.images.new("ao", 1024, 1024, float_buffer=False)
nt = mat.node_tree
tn = nt.nodes.new("ShaderNodeTexImage")
tn.image = img
nt.nodes.active = tn
for o in final.values():
    o.data.materials.clear()
    o.data.materials.append(mat)
bpy.ops.mesh.primitive_plane_add(size=6)
gnd = bpy.context.object
scene.render.engine = "CYCLES"
scene.cycles.samples = 96
try:
    pr_ = bpy.context.preferences.addons["cycles"].preferences
    pr_.compute_device_type = "OPTIX"
    pr_.get_devices()
    for d_ in pr_.devices:
        d_.use = True
    scene.cycles.device = "GPU"
except Exception as ex:
    print("cpu bake", ex)
scene.world = bpy.data.worlds.new("w")
scene.world.light_settings.distance = 0.45
# 只烘左半邊那份；右半邊共用同一塊 UV，會蓋掉，所以先拆出來
tmp = []
for o in final.values():
    c = o.copy()
    c.data = o.data.copy()
    scene.collection.objects.link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    lay = bm.faces.layers.int["srchalf"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] == 0], context="FACES")
    bm.to_mesh(c.data)
    bm.free()
    tmp.append(c)
    # 原物件也拿掉左半邊，免得重疊面互相遮黑
    k = o.copy()
    k.data = o.data.copy()
    scene.collection.objects.link(k)
    bm = bmesh.new()
    bm.from_mesh(k.data)
    lay = bm.faces.layers.int["srchalf"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] == 1], context="FACES")
    bm.to_mesh(k.data)
    bm.free()
    tmp.append(k)
    o.hide_render = True
sw_objs = [t for t in tmp if t.name.startswith("Sword")]
for i, c in enumerate(tmp):
    if i % 2:
        continue
    for s_ in sw_objs:  # 劍不要遮到身體，身體也不要遮到劍
        s_.hide_render = c not in sw_objs
    for t in tmp:
        if c in sw_objs and t not in sw_objs:
            t.hide_render = True
        elif t not in sw_objs:
            t.hide_render = False
    if not len(c.data.polygons):
        continue
    select_only(c)
    bpy.ops.object.bake(type="AO", use_clear=(i == 0), margin=6)
img.filepath_raw = WORK + "/ao.png"
img.file_format = "PNG"
img.save()
for t in tmp:
    bpy.data.objects.remove(t)
bpy.data.objects.remove(gnd)
for o in final.values():
    o.hide_render = False
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = rig
    o.parent = rig

# ================= 三角形資料給畫貼圖那一步 =================
rec = dict(uv=[], pos=[], nrm=[], mat=[], par=[], par2=[], grp=[])
inv = slot.inverted()
for gi, (g, o) in enumerate(final.items()):
    me = o.data
    src = np.array([a.value for a in me.attributes["srchalf"].data])
    cn = np.array([c.vector[:] for c in me.corner_normals]).reshape(-1, 3, 3)
    li = np.array([l.vertex_index for l in me.loops]).reshape(-1, 3)
    co = np.array([q.co[:] for q in me.vertices])
    if g == "Sword":  # 劍用自己的座標畫
        im = np.array(inv)
        co = co @ im[:3, :3].T + im[:3, 3]
        cn = cn @ im[:3, :3].T
    uvs = np.array([d_.uv[:] for d_ in me.uv_layers[0].data]).reshape(-1, 3, 2)
    p1 = np.array([d_.vector[:] for d_ in me.attributes["par"].data]).reshape(-1, 3, 3)[..., :2]
    p2 = np.array([d_.vector[:] for d_ in me.attributes["par2"].data]).reshape(-1, 3, 3)[..., :2]
    mt = np.array([a.value for a in me.attributes["mat"].data])
    k = src == 1
    rec["uv"].append(uvs[k]); rec["pos"].append(co[li][k]); rec["nrm"].append(cn[k])
    rec["mat"].append(mt[k]); rec["par"].append(p1[k]); rec["par2"].append(p2[k])
    rec["grp"].append(np.full(k.sum(), gi))
np.savez(WORK + "/tris.npz", **{k: np.concatenate(a) for k, a in rec.items()})
bpy.ops.wm.save_as_mainfile(filepath=WORK + "/model.blend")
print("BUILD DONE")
