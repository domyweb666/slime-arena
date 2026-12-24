"""第一步：八個菁英的零件網格、UV、環境遮蔽、權重。

用法：blender --background --python 1_parts.py
輸入 WORK/model.blend，輸出 WORK/elite/parts.blend、tris.npz、ao.png
左手是 +X。武器用掛點座標（原點＝握把中心，+Y 尖端，X 是刃寬，Z 是厚度）；盾牌 +Y 朝上、+Z 朝外。
"""
import os
import sys
import json
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapes import *

bpy.ops.wm.open_mainfile(filepath=WORK + "/model.blend")
scene = bpy.context.scene
rig = bpy.data.objects["GladiatorRig"]
SRC = bpy.data.objects["Body"]
REST = {b.name: np.array(b.matrix_local) for b in rig.data.bones}

# ================= 身體變形 =================
VG = {g.index: g.name for g in SRC.vertex_groups}
CO0 = np.array([q.co[:] for q in SRC.data.vertices])
WG = [{VG[g.group]: g.weight for g in q.groups} for q in SRC.data.vertices]


def deform_pts(co, wg, E):
    """每根骨頭把點沿著骨頭軸往外推，照權重混起來"""
    AX = {}
    for sd, sx in ((".l", 1), (".r", -1)):
        f = lambda a, sx=sx: v((a[0] * sx, a[1], a[2]))
        AX["upperarm" + sd] = (f(UPPERARM), unit(f(ELBOW) - f(UPPERARM)), E["arm"], 0)
        AX["lowerarm" + sd] = (f(ELBOW), unit(f(WRIST) - f(ELBOW)), E["fore"], 0)
        AX["upperleg" + sd] = (f(UPPERLEG), unit(f(KNEE) - f(UPPERLEG)), E["leg"], 0)
        AX["lowerleg" + sd] = (f(KNEE), unit(f(ANKLE) - f(KNEE)), E["shin"], 0)
        for h in ("hand", "wrist"):
            AX[h + sd] = (f(GRIP), None, E["hand"], 1)
        for h in ("foot", "toes"):
            AX[h + sd] = (v((f(ANKLE)[0], 0.0, 0.0)), None, E["foot"], 1)
    AX["head"] = (v(NECK), None, E["head"], 1)
    tx, ty = E["torso"]
    out = co.copy()
    for i, (p, w) in enumerate(zip(co, wg)):
        q, t = np.zeros(3), 0.0
        for b, k in w.items():
            if b in AX:
                c, d, s, uni = AX[b]
                r = p - c
                if uni:
                    x = c + r * s
                else:
                    a = d * (r @ d)
                    x = c + a + (r - a) * s
            else:
                x = p * v((tx, ty, 1))
            q += x * k
            t += k
        out[i] = q / t
    return out


SKINW = {}
old_mat = np.array([a.value for a in SRC.data.attributes["mat"].data])
FACES = [tuple(p.vertices) for p in SRC.data.polygons]
CTX = {}
for e, E in ELITES.items():
    co = deform_pts(CO0, WG, E)
    keep = np.isin(old_mat, [MATS["skin"]])
    CTX[e] = dict(co=co, bvh=BVHTree.FromPolygons([tuple(q) for q in co], [f for f, k in zip(FACES, keep) if k]))

META = {}  # 部件 -> 掛在哪根骨頭、能不能噴飛


def new(name, node, bone, space=None):
    P = Part(CUR + "_" + name, CUR + "/" + node)
    P.bone, P.space = bone, space
    _b = P.build

    def build(**k):
        o = _b(**k)
        o["bone"], o["space"] = bone, space or ""
        return o
    P.build = build
    return P


def radius(z_, a, cap=0.40, y0=0.0):
    """身體在高度 z、方位 a（0 正前、90 左）的半徑"""
    d = Vector((sin(rad(a)), -cos(rad(a)), 0))
    best = 0
    for dz in (-0.03, 0, 0.03):
        for sx in (1, -1):
            h = CTX[CUR]["bvh"].ray_cast(Vector((0, y0, min(z_ + dz, 1.55))), Vector((d.x * sx, d.y, 0)))
            if h[0]:
                best = max(best, h[3])
    return min(best, cap)


AZT = [0, 20, 42, 66, 90, 114, 138, 160, 180]


def torso_grid(ZR, off, cap=0.27, armhole=True):
    RR = np.array([[radius(z_, a, cap) for a in AZT] for z_ in ZR])
    for _ in range(2):
        pad = np.pad(RR, 1, mode="edge")
        RR = np.maximum(RR, (pad[2:, 1:-1] + pad[:-2, 1:-1] + pad[1:-1, 2:] + pad[1:-1, :-2]) / 4)
    RR = RR + off + np.array([0, 0, .004, .012, .014, .018, .012, 0, 0])
    arm = [1, 1, .98, .84, .66, .70, .94, 1, 1] if armhole else [1] * 9
    return [[v((RR[i, j] * sin(rad(a)), -RR[i, j] * cos(rad(a)), ZR[0] + (z_ - ZR[0]) * arm[j])) for j, a in enumerate(AZT)] for i, z_ in enumerate(ZR)]


def cuirass(P, mat, ZR, off, cap=0.27, rim="goldR"):
    rows = torso_grid(ZR, off, cap)
    G(P, rows, mat, lambda r, c: (AZT[c] / 180 * 0.72, ZR[r] - ZR[0], 0.72, ZR[-1] - ZR[0]), v((0, 0, (ZR[0] + ZR[-1]) / 2)))
    G(P, [rows[0], [q * v((.90, .90, 1)) for q in rows[0]]], rim, None, direction=(0, 0, -1))
    G(P, [rows[-1], [q * v((.80, .80, 1)) + v((0, 0, .012)) for q in rows[-1]]], rim, None, direction=(0, 0, 1))
    return rows


def shin_axis(t):
    """小腿軸上的點，t 0＝膝、1＝踝"""
    return v(KNEE) + (v(ANKLE) - v(KNEE)) * t


def greave(P, mat, k, flare=0.10, up=0.0, rim="goldR"):
    """護脛：前面大半圈，膝蓋上面一片尖的往外翹"""
    az = [-118, -80, -40, 0, 40, 80, 118]
    prof = [(1.0, .072), (0.72, .080), (0.38, .098), (0.10, .092), (-0.02, .090)]
    rows = []
    for t, r in prof:
        c = shin_axis(t) + v((0, 0.012 if t > .3 else 0, 0))
        rows.append([c + v((sin(rad(a)), -cos(rad(a)), 0)) * r * k for a in az])
    c = shin_axis(-0.02)
    top = []
    for j, a in enumerate(az):
        u = 1 - abs(j - 3) / 3
        top.append(c + v((sin(rad(a)), -cos(rad(a)), 0)) * (.092 + flare * u) * k + v((0, 0, .02 + (0.12 + up) * u ** 1.4)))
    rows.append(top)
    L_ = [0, .12, .26, .38, .43, .56]
    G(P, rows, mat, lambda r, j: ((j - 3) / 3 * .20, L_[r], .20, .56), shin_axis(.5))
    return rows


CUR = ""

# ================================================================ 瘋牛
CUR = "bull"
P = new("cap", "Helmet", "head")
rows = dome(P, "iron", lambda a: (0.030 if a < 50 else -0.03 if a < 100 else -0.10), k=1.16, top=1.16)
band(P, rows[-1], "goldR", 0.040, 1.13)
# 額頭到鼻梁的金板，兩側大護頰
G(P, [[hpt(0, 1.30, .13), hpt(16, 1.26, .12)], [hpt(0, 1.40, .04), hpt(24, 1.32, .04)], [hpt(0, 1.42, -.05), hpt(10, 1.36, -.05)], [hpt(0, 1.52, -.12), hpt(7, 1.44, -.115)]],
  "goldP", lambda r, c: (c * .05, r * .08, .05, .25), HC)
G(P, [[hpt(a + d, 1.20 - .05 * t, .01 - (.19, .23, .15)[i] * t) for i, a in enumerate((44, 68, 98))] for t, d in ((0, 0), (.5, -4), (1, -16))],
  "iron", lambda r, c: ((c - 1) * .07, r * .10, .07, .21), HC)
# 牛角：往外、往前、往上彎，根部兩道金箍
hp_ = [(0.10, .010, 1.915), (0.19, .018, 1.935), (0.215, .018, 1.940), (0.32, .010, 1.965), (0.345, .006, 1.972), (0.45, -.045, 2.02), (0.525, -.13, 2.10), (0.545, -.22, 2.20), (0.50, -.31, 2.31)]
tube(P, hp_, [.078, .078, .072, .070, .064, .056, .042, .024, 0], ["goldP", "goldR", "horn", "goldR", "horn", "horn", "horn", "horn"], 7)
# 頭頂一道鬃毛
for i, a in enumerate((-30, 0, 30, 62, 92)):
    q = HC + v((0, 1.12 * RY * sin(rad(a)), 1.10 * RZ * cos(rad(a))))
    n_ = v((0, sin(rad(a)), cos(rad(a))))
    for sx in (.0, .045):
        tuft(P, q + v((sx, 0, -sx * .4)), n_ * .7 + v((sx * 5, .75, 0)), n_ + v((sx * 8, 0, 0)), .16, .050, "fur")
P.build(density=1.1, angle=42)
P = new("pauld", "Pauldron", "pauldron")
O = SH + v((.055, 0, .012))
lame(P, O, 4, [(-.14, .235), (-.10, .262), (0, .278), (.09, .262), (.15, .222)], arc(96, 9), "teamP", tip=.05, lip=.02)
for (a_, r_, ln, n_, tl) in ((.10, .215, .24, 12, -30), (.05, .230, .20, 11, -40), (.0, .235, .20, 10, -52)):  # 甲片底下整圈毛
    t = rad(4)
    A, U, F = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t))), v((0, -1, 0))
    for i, f in enumerate(arc(108, n_, 4 if a_ > .05 else -6)):
        n__ = U * cos(f) - F * sin(f)
        tuft(P, O + A * a_ + n__ * r_ * .93, A * (1.0 if a_ > .05 else .45) + n__ * (.10 if a_ > .05 else -.35) + v((0, 0, -.55)), n__, ln, .092, "fur", bend=-.03)
for f, ax_ in ((rad(-34), .02), (rad(6), .05), (rad(46), .02)):
    t = rad(4)
    n_ = v((-sin(t), 0, cos(t))) * cos(f) + v((0, 1, 0)) * sin(f)
    spike(P, O + v((ax_, 0, 0)) + n_ * .262, n_ + v((.35, 0, 0)), .046, .15, "horn", 5, bend=(.0, 0, .03))
P.build(density=.95, angle=42)
P = new("mantle", "Mantle", "torso")  # 脖子一圈毛領，前面兩顆金扣
for i, a in enumerate(range(0, 181, 20)):
    for lay in (0, 1):
        d = v((sin(rad(a)), -cos(rad(a)), 0))
        q = d * v((.185, .150, 0)) * (1 - .12 * lay) + v((0, .02, 1.60 + .035 * lay + (.03 if a > 90 else -.02)))
        tuft(P, q, d + v((0, 0, -.55 + .3 * lay)), v((0, 0, 1)) + d * .5, (.30 if a > 100 else .21) * (1 - .2 * lay), .115, "fur")
lathe(P, (.085, -.215, 1.50), (.2, -1, .15), [(-.02, .05), (.012, .05), (.026, .028), (.030, 0)], "goldP", 7)
P.build(density=.9, angle=50)
P = new("axe", "Sword", "handslot.r", "R")
for sx in (1,):
    G(P, [[(0.055, .70, .052), (.055, .92, .052)], [(.20, .655, .040), (.20, .965, .040)], [(.335, .555, .024), (.335, 1.065, .024)], [(.435, .43, .010), (.435, 1.19, .010)]] , "bladeC",
      lambda r, c: ((0, .35, .72, 1)[r], c * .5, 1, .5), direction=(0, 0, 1))
    G(P, [[(.335, .555, .024), (.435, .43, .010)], [(.375, .81, .026), (.475, .81, .008)], [(.335, 1.065, .024), (.435, 1.19, .010)]], "bladeC", lambda r, c: ((.78, 1)[c], r * .25, 1, .5), direction=(0, 0, 1))
    G(P, [[(.435, .43, .010), (.448, .46, 0)], [(.475, .81, .008), (.505, .81, 0)], [(.435, 1.19, .010), (.448, 1.16, 0)]], "bladeC", lambda r, c: (1, r * .25, 1, .5), direction=(.6, 0, 1))
    G(P, [[(.055, .70, .052), (.055, .70, 0)], [(.20, .655, .04), (.20, .655, 0)], [(.335, .555, .024), (.335, .555, 0)], [(.435, .43, .01), (.448, .46, 0)]], "iron", None, direction=(0, -1, 0))
    G(P, [[(.055, .92, .052), (.055, .92, 0)], [(.20, .965, .04), (.20, .965, 0)], [(.335, 1.065, .024), (.335, 1.065, 0)], [(.435, 1.19, .01), (.448, 1.16, 0)]], "iron", None, direction=(0, 1, 0))
    # 中間的鐵塊，嵌一塊發亮的符紋
    G(P, [[(0, .64, .085), (.075, .64, .062)], [(0, .81, .100), (.080, .81, .072)], [(0, .98, .085), (.075, .98, .062)]], "rune", lambda r, c: (c * .075, r * .17, .075, .34), direction=(0, 0, 1))
    G(P, [[(.075, .64, .062), (.075, .64, 0)], [(.080, .81, .072), (.080, .81, 0)], [(.075, .98, .062), (.075, .98, 0)]], "goldR", None, direction=(1, 0, 0))
    G(P, [[(0, .64, .085), (.075, .64, .062)], [(0, .64, 0), (.075, .64, 0)]], "goldR", None, direction=(0, -1, 0))
    G(P, [[(0, .98, .085), (.075, .98, .062)], [(0, 1.02, 0), (.055, 1.0, 0)]], "goldR", None, direction=(0, 1, 0))
P.build(mirror="quad", density=1.05, angle=30)
P = new("axeshaft", "Sword", "handslot.r", "R")
tube(P, [(0, -.42, 0), (0, -.34, 0), (0, .16, 0), (0, .20, 0), (0, .66, 0)], [.040, .038, .036, .044, .040], ["wrapE", "wrapE", "goldR", "wood"], 6)
lathe(P, (0, -.40, 0), (0, -1, 0), [(-.01, .040), (.01, .064), (.055, .060), (.16, 0)], "goldP", 6)
lathe(P, (0, .98, 0), (0, 1, 0), [(0, .045), (.05, .040), (.20, 0)], "goldP", 5)
P.build(mirror=False, density=.9, angle=40)

# ================================================================ 漁夫（網鬥士）
CUR = "net"
P = new("band", "Helmet", "head")
AZ = (0, 30, 60, 90, 120, 150, 180)
r0 = [hpt(a, 1.10, .065 - .02 * a / 180) for a in AZ]
r1 = [hpt(a, 1.17, .045 - .02 * a / 180) for a in AZ]
r2 = [hpt(a, 1.12, .005 - .02 * a / 180) for a in AZ]
G(P, [r0, r1, r2], "teamP", lambda r, c: (AZ[c] / 180 * .4, r * .03, .45, .06), HC)
# 額頭正中一片金色魚鰭，往後長到頭頂
fin = [(-.172, .03), (-.185, .10), (-.13, .25), (-.03, .285), (.08, .23), (.155, .12), (.165, .02)]
G(P, [[HC + v((.022, y, .10 if abs(y) < .1 else .02)) for y, z_ in fin], [HC + v((.004, y * 1.04, z_)) for y, z_ in fin]], "goldP",
  lambda r, c: ((c - 3) * .05, r * .12, .16, .13), direction=(1, 0, .2))
P.build(density=1.1, angle=40)
P = new("ties", "Helmet", "head")
for sx, dz in ((.03, 0), (-.03, -.03)):
    a = HC + v((sx * .6, .178, .0))
    G(P, [[a + v((-.028, 0, .02)), a + v((.028, 0, .02))], [a + v((sx * 1.2 - .034, .10, -.05)), a + v((sx * 1.2 + .034, .10, -.05))], [a + v((sx * 2.4 - .040, .17, -.20 + dz)), a + v((sx * 2.4 + .040, .17, -.20 + dz))],
          [a + v((sx * 3 - .02, .21, -.36 + dz)), a + v((sx * 3 + .05, .21, -.33 + dz))]], "teamC", lambda r, c: ((c * 2 - 1) * .035, r * .12, .035, .36), direction=(0, 1, .3))
P.build(mirror=False, density=.8, angle=60)
P = new("galerus", "Pauldron_L", "pauldron.l")  # 單邊高肩甲：一片比頭還高的彎板，朝外翹
O = SH + v((.012, 0, -.004))
lame(P, O + v((.02, 0, -.02)), -34, [(.03, .182), (.12, .200), (.21, .186)], arc(100, 7), "bronzeE", tip=.05)
lame(P, O + v((.0, 0, 0)), -8, [(-.08, .200), (0, .222), (.10, .205), (.15, .180)], arc(102, 7), "teamP", tip=.05, lip=.02)
yy = [-.235, -.165, -.085, 0, .085, .165, .235]
Hh = [.30, .40, .45, .47, .45, .40, .30]
rows = []
for t in (0, .35, .7, 1.0):
    rows.append([O + v((-.105 + .035 * cos(y * 6) * (1 - t) + .02 * t - .20 * (t ** 2) * .0 + (.10 * t * t), y * (1.0 + .16 * t), .10 - abs(y) * .55 * (1 - t) + h * t)) for y, h in zip(yy, Hh)])
rows[-1][0] += v((.05, -.04, .05))
rows[-1][-1] += v((.05, .04, .05))
rows[-1][3] += v((.03, 0, .05))
gp = lambda r, c: (yy[c] * 1.1, (0, .35, .7, 1)[r] * .46, .27, .46)
G(P, rows, "shieldF", gp, direction=(1, 0, .1))
bk = [[q + v((-.022, 0, 0)) for q in r] for r in rows]
G(P, bk, "bronzeE", gp, direction=(-1, 0, 0))
G(P, [rows[-1], bk[-1]], "goldR", None, direction=(0, 0, 1))
for j in (0, -1):
    G(P, [[r[j] for r in rows], [r[j] for r in bk]], "goldR", None, direction=(0, 1 if j else -1, 0))
P.build(mirror=False, density=1.0, angle=42)
P = new("manica", "Body", "arm")  # 左手臂的一節一節護臂
ad = unit(v(ELBOW) - v(UPPERARM))
fd = unit(v(WRIST) - v(ELBOW))
for c, d, r0_, r1_ in ((v(UPPERARM) + ad * .20, ad, .100, .088), (v(UPPERARM) + ad * .265, ad, .096, .084), (v(ELBOW) + fd * .04, fd, .090, .082), (v(ELBOW) + fd * .105, fd, .092, .078), (v(ELBOW) + fd * .17, fd, .088, .070)):
    lathe(P, c, d, [(-.035, r0_), (.035, r1_ + .012), (.035, r1_ - .01)], ["bronzeE", "goldR"], 8, ref=(0, -1, 0))
P.build(mirror=False, density=.8, angle=40)
P = new("hipnet", "NetHip", "hips")  # 掛在右腰後面的網：三圈鼓起來的布團，下緣一排鉛墜
rows = []
az = np.linspace(-190, -40, 9)
for t, r_, z_ in ((0, .225, 1.02), (.2, .285, .97), (.45, .315, .84), (.7, .305, .70), (1.0, .275, .58)):
    rows.append([v((sin(rad(a)) * r_ * (1 + .06 * cos(i * 2.5)), -cos(rad(a)) * r_ * (1 + .06 * cos(i * 2.5)), z_ - .07 * sin(i * pi / 4) * t - (.035 if i % 2 else 0) * t)) for i, a in enumerate(az)])
G(P, rows, "netE", lambda r, c: ((c / 8 - .5) * .80, (0, .09, .22, .36, .48)[r], .40, .48), (0, 0, .85))
for i in range(0, 9, 1):
    lathe(P, rows[-1][i] + v((0, 0, -.02)), (0, 0, -1), [(-.035, 0), (0, .030), (.04, 0)], "goldP", 4)
P.build(mirror=False, density=.75, angle=60)
P = new("trident", "Sword", "handslot.r", "R")
G(P, [[(0, .98, .030), (.045, 1.0, .024), (.045, 1.0, 0)], [(0, 1.05, .034), (.16, 1.035, .026), (.17, 1.015, 0)], [(0, 1.12, .034), (.235, 1.10, .024), (.265, 1.09, 0)]], "goldP", lambda r, c: (c * .05, r * .05, .1, .12), direction=(0, 0, 1))
for x0, x1, y0, y1, w in ((0, 0, 1.08, 1.66, .040), (.235, .275, 1.08, 1.52, .034)):  # 刺：中間長、兩邊往外彎，尖端帶倒鉤
    f = lambda t: v((x0 + (x1 - x0) * sin(t * pi * .5), y0 + (y1 - y0) * t, 0))
    rr = []
    for t, k, th in ((0, .62, .024), (.55, .55, .022), (.66, .60, .020), (.68, 1.7, .016), (1, 0, 0)):
        c = f(t)
        rr.append([c + v((-w * k * (x0 > 0), 0, 0)), c + v((0, 0, th)), c + v((w * k, 0, 0))])
    G(P, rr, "bladeE", lambda r, c: ((-1, 0, 1)[c], (0, .55, .66, .68, 1)[r], 1, 1), direction=(0, 0, 1))
P.build(mirror="quad", density=1.1, angle=30)
P = new("tshaft", "Sword", "handslot.r", "R")
tube(P, [(0, -.62, 0), (0, -.16, 0), (0, -.13, 0), (0, .46, 0), (0, .49, 0), (0, .96, 0), (0, 1.02, 0)], [.028, .028, .034, .031, .034, .028, .036], ["wood", "goldR", "wrapE", "goldR", "wood", "goldR"], 6)
lathe(P, (0, -.62, 0), (0, -1, 0), [(-.02, .028), (.0, .046), (.05, .040), (.15, 0)], "goldP", 5)
P.build(mirror=False, density=.8, angle=40)

# ================================================================ 陀螺
CUR = "spin"
P = new("cap", "Helmet", "head")
rows = dome(P, "goldP", lambda a: .050 if a < 60 else -.02, k=1.12, top=1.14, sections=(0, .4, .75, 1))
band(P, rows[-1], "goldR", .034, 1.12)
G(P, [[hpt(a + d, 1.12 - .06 * t, .03 - (.16, .18, .12)[i] * t) for i, a in enumerate((58, 78, 102))] for t, d in ((0, 0), (.5, -4), (1, -10))], "goldP", lambda r, c: ((c - 1) * .05, r * .08, .05, .17), HC)
P.build(density=1.0, angle=42)
P = new("disc", "Helmet", "head")  # 一圈平放的羽毛，從上面看是個圓盤
N_ = 16
for i in range(N_):
    a = 2 * pi * i / N_
    d = v((sin(a), -cos(a), .10 if i % 2 else .20))
    feather(P, HC + v((sin(a) * .115, -cos(a) * .135, .065)), d, (0, 0, 1), .40 if i % 2 else .33, .070, "featherE", curve=(0, 0, -.045 if i % 2 else .02), sh=((0, .45), (.45, .95), (.8, 1.0), (1, 0)))
lathe(P, HC + v((0, 0, .06)), (0, 0, 1), [(-.02, .20), (.022, .205), (.05, .16), (.09, .10), (.14, .058), (.30, 0)], ["goldR", "teamP", "goldP", "goldP", "goldP"], 10)
P.build(mirror=False, density=.95, angle=40)
P = new("pauld", "Pauldron", "pauldron")  # 圓盤肩甲，中間金色尖頭
c = SH + v((.075, 0, .115))
ax = unit((.62, 0, .80))
lathe(P, c, ax, [(-.075, .250), (-.055, .262), (-.02, .215), (.030, .125), (.045, .118), (.075, .070), (.20, 0)], ["goldR", "teamP", "teamP", "goldR", "goldP", "goldP"], 12)
lathe(P, c, ax, [(-.075, .250), (-.055, .13)], "bronzeE", 12)
lame(P, SH + v((.02, 0, -.02)), -38, [(.06, .165), (.14, .182), (.22, .172)], arc(96, 6), "bronzeE", tip=.05)
P.build(density=.95, angle=36)
P = new("belt", "Body", "hips")  # 寬腰帶，蓋住布條的根
AZ = (0, 30, 60, 90, 120, 150, 180)
rr = [[v((sin(rad(a)) * r_, -cos(rad(a)) * r_ * .98, z_)) for a in AZ] for r_, z_ in ((.205, 1.085), (.235, 1.07), (.240, .985), (.21, .965))]
G(P, rr, ["goldR", "teamP", "goldR"], lambda r, c: ((AZ[c] / 180 - .5) * .7, (0, .0, .085, .10)[r], .8, .085), (0, 0, 1.02))
P.build(density=.8, angle=40)
P = new("ribbon", "Ribbons", "ribbon")  # 六條布條，各有一根骨頭
for i in range(6):
    a = 2 * pi * (i + .5) / 6
    d, s_ = v((sin(a), -cos(a), 0)), v((cos(a), sin(a), 0))
    rows = []
    for t, w in ((0, .062), (.10, .070), (.36, .082), (.66, .092), (.90, .098), (1.0, .0)):
        q = d * (.218 + .10 * t) + v((0, 0, 1.0 - .70 * t))
        rows.append([q - s_ * w, q + d * .018 * (1 - t), q + s_ * w] if t < 1 else [q - s_ * .06 + v((0, 0, .02)), q + v((0, 0, -.03)), q + s_ * .06 + v((0, 0, .02))])
    G(P, rows, "teamC", lambda r, c: ((c - 1) * .09, (0, .1, .36, .66, .9, 1)[r] * .7, .09, .7), direction=d)
P.build(mirror=False, density=.75, angle=60)
P = new("staff", "Sword", "handslot.r", "R")
tube(P, [(0, -.52, 0), (0, -.46, 0), (0, -.42, 0), (0, .42, 0), (0, .46, 0), (0, .52, 0)], [.040, .046, .034, .034, .046, .040], ["goldR", "goldR", "wrapE", "goldR", "goldR"], 6)
P.build(mirror=False, density=.8, angle=40)
P = new("staffblade", "Sword", "handslot.r", "R")
for s in (1, -1):  # 兩頭的彎刀方向相反，轉起來像風車
    R_ = []
    for y, xc, hw, th in ((.50, .0, .055, .036), (.62, .010, .100, .036), (.86, .045, .118, .032), (1.08, .035, .115, .028), (1.26, -.03, .085, .020), (1.42, -.17, 0, 0)):
        R_.append((((xc - hw) * s, y * s), ((xc + hw) * s, y * s), th))
    out = []
    for (xl, yl), (xr, yr), th in R_:
        l, r = v((xl, yl, 0)), v((xr, yr, 0))
        m = (l + r) / 2
        out.append([l, m + (r - m) * -.5 + v((0, 0, th * .94)), m + v((0, 0, th)), m + (r - m) * .5 + v((0, 0, th * .94)), r])
    G(P, out, "bladeE", lambda r, c: ((-1, -.5, 0, .5, 1)[c], (0, .13, .39, .63, .83, 1)[r], 1, 1), direction=(0, 0, 1))
    G(P, [[(-.10, .47 * s, 0), (-.05, .455 * s, .045), (.05, .455 * s, .045), (.10, .47 * s, 0)], [(-.14, .53 * s, 0), (-.055, .54 * s, .046), (.055, .54 * s, .046), (.14, .53 * s, 0)]], "goldP", None, direction=(0, 0, 1))
P.build(mirror="z", density=1.05, angle=30)

# ================================================================ 鐵牆
CUR = "wall"
P = new("greathelm", "Helmet", "head")  # 桶形全罩盔：平頂、方臉、一道發亮的眼縫
az = [0, 34, 46, 90, 134, 146, 180]
kk = [1.14, 1.34, 1.30, 1.12, 1.30, 1.34, 1.12]
zz = [(.185, .80), (.165, 1.0), (.045, 1.04), (.012, 1.04), (-.022, 1.04), (-.12, 1.06), (-.235, .98)]
rows = [[hpt(a, k * s * 1.08, z_ - (.05 * (1 - a / 34) if (r == 6 and a < 34) else 0)) for a, k in zip(az, kk)] for r, (z_, s) in enumerate(zz)]
G(P, rows, ["goldR", "iron", "goldR", "glowE", "iron", "iron"], lambda r, c: ((c / 6 - .5) * .5, .42 - (zz[r][0] + .235), .27, .42), HC)
G(P, [[HC + v((0, 0, .200))] * 7, rows[0]], "iron", lambda r, c: ((c / 6 - .5) * .3, r * .12, .2, .3), direction=(0, 0, 1))
# 眼縫只留前面，兩側蓋回鐵板
G(P, [[hpt(a, k * 1.04 * 1.10, z_) for a, k in ((46, 1.30), (90, 1.12), (134, 1.30), (146, 1.34), (180, 1.12))] for z_ in (.050, -.026)], "goldR", None, HC)
# 中間一道金稜，十字
G(P, [[hpt(0, 1.32, .19) + v((x, 0, 0)) for x in (0, .022)], [hpt(0, 1.40, .05) + v((x, 0, 0)) for x in (0, .026)], [hpt(0, 1.42, -.03) + v((x, 0, 0)) for x in (0, .026)], [hpt(0, 1.42, -.28) + v((x, 0, 0)) for x in (0, .018)]], "goldP", None, HC)
# 頂上三塊城垛
for y in (-.10, 0, .10):
    box(P, HC + v((0, y, .225)), (.034, 0, 0), (0, .036, 0), (0, 0, .045), "goldP", taper=.85)
P.build(density=1.05, angle=38)
P = new("pauld", "Pauldron", "pauldron")  # 方塊肩甲：平頂、直角
O = SH + v((.075, 0, .0))
for dx, dz, hx, hy, h, m in ((.055, -.150, .115, .165, .075, "iron"), (.040, -.045, .150, .200, .085, "iron"), (-.005, .115, .185, .235, .095, "teamP")):
    c = O + v((dx, 0, dz))
    q = [[-hx, -hy], [hx, -hy], [hx, hy], [-hx, hy], [-hx, -hy]]
    tilt = rad(-16)
    f = lambda x, y, z_, c=c: c + v((x * cos(tilt) - z_ * sin(tilt), y, x * sin(tilt) + z_ * cos(tilt)))
    lo = [f(x * 1.12, y * 1.10, -h) for x, y in q]
    hi = [f(x, y, h * .35) for x, y in q]
    tp = [f(x * .74, y * .74, h) for x, y in q]
    for j in range(4):
        if j == 3:
            continue
        ln = math.dist(lo[j], lo[j + 1]) / 2
        G(P, [[lo[j], lo[j + 1]], [hi[j], hi[j + 1]]], m, lambda r, cc, ln=ln, h=h: ((cc * 2 - 1) * ln, r * h * 1.35, ln, h * 1.35), direction=(lo[j] + lo[j + 1]) / 2 - c)
    for j in range(4):
        G(P, [[hi[j], hi[j + 1]], [tp[j], tp[j + 1]]], "goldR" if m == "teamP" else m, None, direction=v((0, 0, 1)))
    G(P, [[tp[0], tp[1]], [tp[3], tp[2]]], m, lambda r, cc: ((cc * 2 - 1) * hx * .74, r * hy * 1.48, hx * .74, hy * 1.48), direction=(0, 0, 1))
spike(P, O + v((.0, 0, .20)), (-.25, 0, 1), .055, .13, "goldP", 4)
P.build(density=.95, angle=36)
P = new("lorica", "Chest", "chest")  # 一節一節的橫鐵片
for i, z0 in enumerate((1.10, 1.19, 1.28, 1.37, 1.46)):
    ZR = [z0, z0 + .055, z0 + .10]
    rr = torso_grid(ZR, .030 + (.012 if i % 2 else .0), .30, False)
    for j, k in ((3, .93), (4, .86), (5, .92)):
        for r in rr:
            if i >= 3:
                r[j] = r[j] * v((k, k, 1))
    rr[0] = [q * v((1.045, 1.045, 1)) for q in rr[0]]
    G(P, rr, ["iron", "iron"] if i != 2 else ["teamP", "teamP"], lambda r, c, i=i: ((AZT[c] / 180 - .5) * .9, r * .05, .50, .10), v((0, 0, z0 + .05)))
G(P, [torso_grid([1.56], .0, .2, False)[0], torso_grid([1.56], .05, .3, False)[0]], "goldR", None, direction=(0, 0, 1))
P.build(density=.85, angle=40)
P = new("shins", "Body", "lowerleg")
greave(P, "iron", 1.24, .05)
P.build(density=.8, angle=40)
P = new("scutum", "Shield", "handslot.l", "L")  # 長方形大盾：+Y 上、+Z 外
W_, H_ = .44, .66
xs = [0, .13, .26, .37, .44]
ys = [-H_, -H_ + .07, -.22, .22, H_ - .07, H_]
zf = lambda x, y: .125 - .62 * x * x + (.0 if abs(y) < H_ - .01 else -.004)
rows = [[v((x, y + (.05 * (1 - (x / W_) ** 2) * (1 if y > 0 else -1) if abs(y) > H_ - .1 else 0), zf(x, y))) for x in xs] for y in ys]
G(P, rows, "shieldF", lambda r, c: (xs[c], ys[r] + H_, W_, 2 * H_), direction=(0, 0, 1))
bk = [[q + v((0, 0, -.045)) for q in r] for r in rows]
G(P, bk, "wood", lambda r, c: (xs[c], ys[r] + H_, W_, 2 * H_), direction=(0, 0, -1))
G(P, [rows[0], bk[0]], "goldR", None, direction=(0, -1, 0))
G(P, [rows[-1], bk[-1]], "goldR", None, direction=(0, 1, 0))
G(P, [[r[-1] for r in rows], [r[-1] for r in bk]], "goldR", None, direction=(1, 0, 0))
# 盾心：菱形金座加尖錐
G(P, [[v((0, -.24, .13)), v((.0, -.24, .13))], [v((0, 0, .205)), v((.17, 0, .105))], [v((0, .24, .13)), v((0, .24, .13))]], "goldP", lambda r, c: (c * .1, r * .15, .1, .3), direction=(0, 0, 1))
P.build(density=1.15, angle=36)
P = new("scutum2", "Shield", "handslot.l", "L")
lathe(P, (0, 0, .165), (0, 0, 1), [(0, .085), (.035, .072), (.05, .045), (.18, 0)], ["goldR", "goldP", "iron"], 8)
for sx in (1, -1):
    for sy in (1, -1):
        lathe(P, (.375 * sx, .575 * sy, .035), (.4 * sx, 0, 1), [(0, .040), (.025, .030), (.06, 0)], "goldP", 5)
box(P, (0, 0, 0), (.022, 0, 0), (0, .15, 0), (0, 0, .020), "leatherE")
P.build(mirror=False, density=.9, angle=36)
P = new("gladius", "Sword", "handslot.r", "R")
blade(P, "bladeE", [((-.075, .11), (.075, .11), .040), ((-.095, .20), (.095, .20), .040), ((-.078, .48), (.078, .48), .036), ((-.098, .70), (.098, .70), .032), ((-.070, .84), (.070, .84), .022), ((0, 1.0), (0, 1.0), 0)], .55)
G(P, [[(-.155, .06, 0), (-.13, .055, .040), (.13, .055, .040), (.155, .06, 0)], [(-.155, .125, 0), (-.12, .115, .046), (.12, .115, .046), (.155, .125, 0)]], "goldP", None, direction=(0, 0, 1))
P.build(mirror="z", density=1.1, angle=30)
P = new("gladiusgrip", "Sword", "handslot.r", "R")
tube(P, [(0, -.11, 0), (0, .07, 0)], [.033, .033], "wrapE", 6)
lathe(P, (0, -.10, 0), (0, -1, 0), [(0, .036), (.02, .062), (.065, .062), (.095, .03), (.10, 0)], "goldP", 6)
P.build(mirror=False, density=.8, angle=40)

# ================================================================ 三連跳
CUR = "triple"
P = new("cap", "Helmet", "head")
rows = dome(P, "goldP", lambda a: .045 if a < 50 else .0 if a < 100 else -.07, k=1.10, top=1.12, sections=(0, .4, .75, 1))
band(P, rows[-1], "goldR", .032, 1.12)
G(P, [[hpt(0, 1.24, .055), hpt(26, 1.20, .050)], [hpt(0, 1.20, .15), hpt(12, 1.18, .12)], [hpt(0, 1.05, .24), hpt(3, 1.05, .23)]], "teamP", lambda r, c: (c * .05, r * .08, .06, .17), HC)
P.build(density=1.0, angle=42)
P = new("plume", "Helmet", "head")  # 三根很長的羽毛往後甩
for x, ln, el, dx in ((0, .95, 62, 0), (.055, .80, 42, .16), (-.055, .80, 42, -.16)):
    d = v((dx, cos(rad(el)), sin(rad(el))))
    feather(P, HC + v((x, .07, .125)), d, v((0, -sin(rad(el)), cos(rad(el)))), ln, .078, "featherE", curve=(dx * .8, .30, -.42), sh=((0, .22), (.25, .75), (.5, 1), (.75, .95), (.92, .6), (1, 0)))
lathe(P, HC + v((0, .055, .12)), (0, .5, 1), [(-.02, .075), (.03, .06), (.07, .04)], "goldP", 6)
P.build(mirror=False, density=.95, angle=50)
P = new("pauld", "Pauldron", "pauldron")  # 三層葉子形的小肩甲
O = SH + v((.012, 0, .0))
for dx, dz, tl, r_, w, m, tp in ((.05, -.045, -44, .178, 80, "leatherE", .13), (.03, -.015, -26, .195, 84, "goldP", .13), (.0, .012, -6, .205, 88, "teamP", .15)):
    lame(P, O + v((dx, 0, dz)), tl, [(-.05, r_ * .97), (.03, r_), (.10, r_ * .93)], arc(w, 7), m, tip=tp, lip=.035)
P.build(density=.95, angle=42)
P = new("greave", "Greave", "lowerleg")
greave(P, "goldP", 1.12, .10, .07, "goldR")
c = shin_axis(.05)
for s in (1, -1):  # 膝蓋外側的小翅膀
    for i, (el, ln) in enumerate(((66, .27), (38, .24), (10, .19))):
        feather(P, c + v((.095 * s, .0, .03 - .03 * i)), (s * .62, cos(rad(el)), sin(rad(el))), (s, -.4, 0), ln, .038, "featherE", curve=(s * .05, 0, .03), sh=((0, .5), (.6, 1), (1, 0)))
P.build(density=1.0, angle=42)
for sd, sp_ in (("Sword", "R"), ("Sword_L", "L")):
    P = new("scim" + sp_, sd, "handslot." + sp_.lower(), sp_)
    R_ = []
    for y, c, hw, th in ((.10, .0, .050, .036), (.26, -.012, .062, .036), (.48, .000, .078, .034), (.70, .050, .100, .030), (.88, .125, .105, .024), (1.02, .235, .070, .016), (1.12, .385, 0, 0)):
        sl = (.0, .0, .16, .36, .55, .9, 1.0)[len(R_)]
        n_ = unit((1, -sl, 0))
        R_.append(((c - n_[0] * hw, y - n_[1] * hw), (c + n_[0] * hw, y + n_[1] * hw), th))
    R_ = [((-b[0], b[1]), (-a[0], a[1]), t) for a, b, t in R_]
    blade(P, "bladeE", R_, .5)
    G(P, [[(-.12, .02, 0), (-.05, .045, .038), (.05, .06, .038), (.12, .10, 0)], [(-.135, .06, 0), (-.05, .105, .042), (.05, .12, .042), (.13, .15, 0)]], "goldP", None, direction=(0, 0, 1))
    P.build(mirror="z", density=1.0, angle=30)
    P = new("scimgrip" + sp_, sd, "handslot." + sp_.lower(), sp_)
    tube(P, [(0, -.13, 0), (0, .07, 0)], [.032, .032], "wrapE", 6)
    tube(P, [(0, -.12, 0), (.0, -.17, 0), (-.03, -.225, 0), (-.085, -.24, 0)], [.036, .046, .036, 0], "goldP", 6)
    P.build(mirror=False, density=.8, angle=40)

# ================================================================ 裂地
CUR = "crack"
P = new("mask", "Helmet", "head")  # 鐵皮光頭盔，右半邊臉是鐵面、眼睛發紅
rows = dome(P, "iron", lambda a: .060 if a < 60 else .02 if a < 110 else -.04, k=1.09, top=1.09, sections=(0, .4, .75, 1))
band(P, rows[-1], "goldR", .036, 1.09)
P.build(density=1.0, angle=40)
P = new("mask2", "Helmet", "head")
AZ = (-4, -20, -34, -50, -72, -100)
zr = (.075, .035, .005, -.06, -.14, -.225)
kr = (1.17, 1.20, 1.20, 1.20, 1.16, 1.06)
rows = [[hpt(a, k * (1.10 if a == -4 and 2 <= r <= 3 else 1.02), z_ * (1 - .25 * (a < -80)), 1.04) for a in AZ] for r, (z_, k) in enumerate(zip(zr, kr))]
G(P, rows, "faceE", lambda r, c: (AZ[c], zr[r], 1, 1), HC)
inn = [HC + (r[0] - HC) * v((1, .86, 1)) for r in rows]
G(P, [[r[0] for r in rows], inn], "goldR", None, direction=(1, 0, 0))
for a, k, h in ((-38, .11, .15), (-10, .15, .17), (-70, .06, .13)):  # 頭頂右邊三根鐵刺
    n_ = v((sin(rad(a)), .1, cos(rad(a))))
    spike(P, HC + n_ * v((RX, RY, RZ)) * 1.06, n_, .038, h, "goldP", 5)
P.build(mirror=False, density=1.0, angle=40)
P = new("rockL", "Pauldron_L", "pauldron.l")  # 左肩一整塊岩板，裂縫發紅
O = SH + v((.085, 0, .07))
lame(P, SH + v((.03, 0, -.03)), -36, [(.05, .190), (.14, .205), (.24, .19)], arc(100, 6), "iron", tip=.06)
rng = np.random.default_rng(4)
for (dx, dy, dz, sx, sy, sz, tl) in ((-.02, 0, .03, .215, .245, .115, -14), (.055, -.15, .10, .11, .11, .12, -30), (.03, .14, .12, .115, .10, .13, -22), (-.055, .0, .19, .10, .13, .10, 6)):
    t = rad(tl)
    box(P, O + v((dx, dy, dz)), v((cos(t), 0, sin(t))) * sx, (0, sy, 0), v((-sin(t), 0, cos(t))) * sz, "stone", .030, int(dx * 1000 + dy * 100 + 77), .72)
P.build(mirror=False, density=.85, angle=26)
P = new("padR", "Pauldron_R", "pauldron.r")  # 右肩小鐵片加隊伍色
P2 = Part("x", "x")
lame(P, SH + v((.02, 0, -.02)), -34, [(.03, .180), (.12, .196), (.20, .186)], arc(98, 7), "iron", tip=.05)
lame(P, SH + v((.012, 0, .006)), -6, [(-.10, .205), (-.02, .232), (.07, .222), (.13, .190)], arc(100, 7), "teamP", tip=.06, lip=.02)
P.vs = [(-x, y, z_) for x, y, z_ in P.vs]
P.fs = [f[::-1] for f in P.fs]
P.ps = [p[::-1] for p in P.ps]
P.build(mirror=False, density=1.0, angle=42)
P = new("chains", "Chains", "torso")  # 胸前交叉的粗鐵鍊，中間一塊鐵環
for sg in (1, -1):
    S0, H0 = v((.235 * sg, 0, 1.60)), v((-.25 * sg, 0, 1.08))
    C = (S0 + H0) / 2
    ex, ey = unit(S0 - H0), v((0, -1, 0))
    nn = np.cross(ex, ey)
    M_ = 30
    rd = []
    for i in range(M_):
        a = 2 * pi * i / M_
        h = CTX[CUR]["bvh"].ray_cast(Vector(C), Vector(ex * cos(a) + ey * sin(a)))
        rd.append(min(h[3], .42) if h[0] else .25)
    rd = np.array(rd)
    for _ in range(3):
        rd = np.maximum(rd, (np.roll(rd, 1) + np.roll(rd, -1)) / 2 * .995)
    rows = []
    for off, dr in ((-.040, .004), (-.030, .034 + .006 * (sg > 0)), (.030, .034 + .006 * (sg > 0)), (.040, .004)):
        rows.append([C + (ex * cos(2 * pi * i / M_) + ey * sin(2 * pi * i / M_)) * (rd[i % M_] + dr) + nn * off for i in range(M_ + 1)])
    G(P, rows, "chainE", lambda r, c: ((-.04, -.03, .03, .04)[r], c * .052, .04, 1.6), C)
md = v((0, -radius(1.34, 0) - .045, 1.34))
lathe(P, md, (0, -1, .1), [(-.03, .11), (.012, .11), (.03, .075), (.02, .055), (.035, .03), (.04, 0)], ["goldR", "goldR", "iron", "teamP", "teamP"], 8)
P.build(mirror=False, density=.8, angle=40)
P = new("maul", "Sword", "handslot.r", "R")  # 石槌：兩塊石頭夾一道鐵箍
rng = np.random.default_rng(9)
for s in (1, -1):
    prof = [(.07, .19, .175), (.24, .215, .20), (.36, .20, .185), (.44, .13, .12)]
    rows = []
    for x, h, z_ in prof:
        ring = []
        for k in range(9):
            a = 2 * pi * (k % 8 + .5) / 8
            j = 1 + .10 * sin((k % 8) * 5.1 + x * 40 * s)
            ring.append(v((x * s + .02 * sin((k % 8) * 3.3 + s), 1.13 + h * j * cos(a) * 1.08, z_ * j * sin(a) * 1.08)))
        rows.append(ring)
    rows.append([v(((.46) * s, 1.13, 0))] * 9)
    G(P, rows, "stone", lambda r, c: (c / 8 * 1.2, r * .13, .6, .5), (.2 * s, 1.13, 0))
    lathe(P, (.255 * s, 1.13, 0), (s, 0, 0), [(-.045, .20), (-.04, .245), (.04, .245), (.045, .20)], ["goldR", "iron", "goldR"], 8, ref=(0, 1, 0), sq=.93)
box(P, (0, 1.13, 0), (.105, 0, 0), (0, .235, 0), (0, 0, .215), "iron", mats={(2, 1): "rune", (2, -1): "rune"})
spike(P, (0, 1.36, 0), (0, 1, 0), .075, .20, "goldP", 4)
P.build(mirror=False, density=.95, angle=24)
P = new("maulshaft", "Sword", "handslot.r", "R")
tube(P, [(0, -.42, 0), (0, -.36, 0), (0, .16, 0), (0, .21, 0), (0, .80, 0), (0, .92, 0)], [.044, .040, .038, .048, .042, .060], ["goldR", "wrapE", "goldR", "wood", "goldR"], 6)
lathe(P, (0, -.40, 0), (0, -1, 0), [(-.01, .042), (.01, .066), (.06, .062), (.09, .0)], "goldP", 6)
pts = [v((.05 * cos(t * 9), .30 + .42 * t, .05 * sin(t * 9))) for t in np.linspace(0, 1, 14)]
tube(P, pts, [.022 if i % 2 else .013 for i in range(14)], "chainE", 4)
P.build(mirror=False, density=.8, angle=40)

# ================================================================ 獵人
CUR = "spear"
P = new("band", "Helmet", "head")
AZ = (0, 30, 60, 90, 120, 150, 180)
r0, r1, r2 = [hpt(a, 1.10, .070) for a in AZ], [hpt(a, 1.17, .045) for a in AZ], [hpt(a, 1.12, .005) for a in AZ]
G(P, [r0, r1, r2], "teamP", lambda r, c: (AZ[c] / 180 * .4, r * .03, .45, .06), HC)
P.build(density=1.0, angle=40)
P = new("eagle", "Helmet", "head")  # 五根鷹羽，扇形立在腦後
for i, (sp_, ln) in enumerate(((-62, .36), (-32, .47), (0, .54), (32, .47), (62, .36))):
    a = rad(sp_)
    d = v((sin(a), .50, cos(a) * .95))
    feather(P, HC + v((sin(a) * .06, .150, .05 + .03 * cos(a))), d, (0, -1, .4), ln, .070, "eagle", curve=(sin(a) * .05, .14, -.02), sh=((0, .35), (.3, .85), (.72, 1), (1, 0)))
lathe(P, HC + v((0, .165, .05)), (0, 1, .3), [(-.02, .06), (.02, .055), (.035, .03), (.04, 0)], "goldP", 7)
P.build(mirror=False, density=1.0, angle=50)
P = new("pauld", "Pauldron", "pauldron")
lame(P, SH + v((.03, 0, -.03)), -40, [(.06, .172), (.15, .190), (.23, .182)], arc(94, 7), "teamP", tip=.07, lip=.02)
P.build(density=.9, angle=42)
P = new("pelt", "Pelt", "torso")  # 豹紋獸皮：披在兩肩、垂到腰後，邊緣一撮一撮
xs = [0, .10, .20, .31, .43, .52]
rows = []
for j, (y0, z_, dz) in enumerate(((-.150, 1.60, .02), (-.02, 1.70, .05), (.135, 1.66, .06), (.215, 1.48, .06), (.260, 1.28, .03), (.300, 1.10, 0))):
    r_ = []
    for i, x in enumerate(xs):
        k = (1, 1, 1, .96, .86, .74)[j] if i > 2 else 1
        zz_ = z_ + (dz if i else dz * .4) - (.02, .02, .03, .10, .24, .42)[i] * (.75 if j < 3 else .45) + (0 if j < 3 else .0)
        yy_ = y0 + (.05 * (x / .5) if j == 0 else 0) + (.03 * sin(i * 1.9) * (j / 5))
        r_.append(v((x * k * 1.02, yy_, zz_)))
    rows.append(r_)
G(P, rows, "pelt", lambda r, c: (xs[c], r * .17, .53, .85), direction=(0, .5, 1))
for i in range(6):  # 下擺與側邊的毛尖
    a, b = rows[-1][i], rows[-1][min(i + 1, 5)]
    tuft(P, (a + b) / 2 + v((0, 0, .03)), (0, .10, -1), (0, 1, 0), .20 if i % 2 else .14, .066, "pelt")
for j in range(5):
    a = (rows[j][-1] + rows[j + 1][-1]) / 2
    tuft(P, a - v((.03, 0, -.01)), (.75, .1 * (j - 1), -.7), (.6, 0, .8), .15, .070, "pelt")
# 兩隻前腳在胸前打結
tube(P, [(.20, -.13, 1.62), (.17, -.215, 1.53), (.09, -.262, 1.42), (.02, -.275, 1.36)], [.055, .055, .046, .040], "pelt", 6, flat=.6)
tube(P, [(.02, -.275, 1.36), (.055, -.295, 1.29), (.085, -.285, 1.19)], [.036, .046, .0], "pelt", 5, flat=.6)
lathe(P, (0, -.275, 1.365), (0, -1, 0), [(-.03, .055), (.02, .050), (.035, 0)], "goldP", 7)
P.build(density=.75, angle=60)
P = new("coil", "RopeCoil", "hips")  # 右腰一捲繩子
c = v((-.285, .03, .90))
ax = unit((-1, .15, .15))
x_ = unit(np.cross(ax, (0, 0, 1)))
y_ = np.cross(ax, x_)
for k, (r_, o_) in enumerate(((.135, .0), (.120, .045))):
    tube(P, [c + ax * o_ + (x_ * cos(a) + y_ * sin(a) * 1.15) * r_ for a in np.linspace(0, 2 * pi, 13)], [.034] * 13, "ropeE", 5)
box(P, c + v((0, 0, .13)) + ax * .02, ax * .06, x_ * .035, (0, 0, .05), "leatherE")
P.build(mirror=False, density=.8, angle=60)
P = new("spearhead", "Sword", "handslot.r", "R")
G(P, [[(-w, y, 0), (0, y, th), (w, y, 0)] for y, w, th in ((1.12, .045, .030), (1.24, .135, .034), (1.34, .125, .034), (1.60, .062, .024), (1.86, 0, 0))], "bladeE", lambda r, c: (c - 1, (0, .16, .30, .65, 1)[r], 1, 1), direction=(0, 0, 1))
G(P, [[(.05, 1.10, 0), (.02, 1.10, .025)], [(.17, 1.00, 0), (.13, 1.03, .012)], [(.07, 1.17, 0), (.03, 1.17, .025)]], "bladeE", lambda r, c: (1, .1, 1, 1), direction=(0, 0, 1))
G(P, [[(-.05, 1.10, 0), (-.02, 1.10, .025)], [(-.17, 1.00, 0), (-.13, 1.03, .012)], [(-.07, 1.17, 0), (-.03, 1.17, .025)]], "bladeE", lambda r, c: (1, .1, 1, 1), direction=(0, 0, 1))
P.build(mirror="z", density=1.1, angle=30)
P = new("spearshaft", "Sword", "handslot.r", "R")
tube(P, [(0, -.74, 0), (0, -.15, 0), (0, -.12, 0), (0, .46, 0), (0, .49, 0), (0, 1.04, 0), (0, 1.14, 0)], [.027, .027, .033, .030, .033, .027, .042], ["wood", "goldR", "wrapE", "goldR", "wood", "goldP"], 6)
for i in range(3):  # 槍頭底下的兩根羽毛與一撮隊伍色穗子
    a = 2 * pi * i / 3
    feather(P, (.025 * cos(a), .98, .025 * sin(a)), (.55 * cos(a), -.8, .55 * sin(a)), (cos(a), .5, sin(a)), .26, .045, "teamC", sh=((0, .4), (.6, 1), (1, 0)))
tube(P, [(.04 * cos(a), -.735, .04 * sin(a) + .0) for a in np.linspace(0, 2 * pi, 7)], [.014] * 7, "goldR", 4)
P.build(mirror=False, density=.8, angle=40)

# ================================================================ 不敗冠軍
CUR = "champion"
P = new("helm", "Helmet", "head")  # 黑鐵全罩盔、金面甲
rows = dome(P, "blackP", lambda a: .055 if a < 60 else -.02 if a < 100 else -.12, k=1.14, top=1.16)
band(P, rows[-1], "goldR", .038, 1.12)
AZ = (0, 16, 32, 50, 74, 100)
zr = (.060, .022, -.012, -.07, -.15, -.25)
kr = (1.22, 1.24, 1.22, 1.24, 1.20, 1.04)
rows = [[hpt(a, k * (1.12 if a == 0 else 1.0), z_ * (1 - .3 * (a > 80)) - (.04 if (a == 0 and r == 5) else 0), 1.05) for a in AZ] for r, (z_, k) in enumerate(zip(zr, kr))]
G(P, rows, "faceE", lambda r, c: (AZ[c], zr[r], 1, 1), HC)
P.build(density=1.1, angle=40)
P = new("laurel", "Helmet", "head")  # 桂冠：從額前往後兩排大葉子，全部往上翹
for row, (n_, ln, lift, zo) in enumerate(((7, .23, .80, .055), (6, .20, .25, .030))):
    for i in range(n_):
        a = 14 + (148 / (n_ - 1)) * i + (8 if row else 0)
        d = v((sin(rad(a)), -cos(rad(a)), 0))
        tg = v((cos(rad(a)), sin(rad(a)), 0))
        root = hpt(a, 1.20, zo)
        feather(P, root, tg * .75 + d * .55 + v((0, 0, lift)), d, ln * (1.15 if i < 2 and not row else 1), .058, "laurel", curve=d * .05 + v((0, 0, .03)), sh=((0, .25), (.35, 1), (.7, .8), (1, 0)), ridge=.02)
P.build(density=1.0, angle=40)
P = new("crest", "Helmet", "head")  # 頭頂高聳的隊伍色冠羽，外緣一排尖
an = [-58, -34, -8, 18, 44, 72, 100, 126]
rl = [[], [], [], []]
for i, a in enumerate(an):
    n_ = unit((0, sin(rad(a)) / RY, cos(rad(a)) / RZ))
    b = HC + v((0, 1.10 * RY * sin(rad(a)), 1.12 * RZ * cos(rad(a))))
    h = (.09, .19, .26, .29, .29, .27, .23, .13)[i]
    back = v((0, .05 + .02 * i, 0))
    rl[0].append(b + v((.040, 0, 0)))
    rl[1].append(b + n_ * h * .30 + v((.046, 0, 0)))
    rl[2].append(b + n_ * h * .92 + back + v((.030, 0, 0)))
    rl[3].append(b + n_ * (h * 1.05 + (.045 if i % 2 else 0)) + back * 1.3)
G(P, rl, ["goldP", "teamC", "teamC"], lambda r, c: ((c / 7 - .5) * .5, (0, .3, .92, 1.1)[r] * .3, .4, .4), direction=(1, 0, .3))
P.build(density=.9, angle=40)
P = new("pauld", "Pauldron", "pauldron")  # 三層黑金大肩甲，最上面隊伍色，外緣金刺
O = SH + v((.055, 0, .005))
lame(P, O + v((.04, 0, -.06)), -44, [(.10, .205), (.18, .222), (.265, .212)], arc(98, 7), "blackP", tip=.08, lip=.02)
lame(P, O + v((.015, 0, -.02)), -24, [(.05, .240), (.14, .256), (.225, .238)], arc(102, 7), "blackP", tip=.09, lip=.03)
rows, A, U = lame(P, O, 6, [(-.135, .262), (-.10, .285), (-.01, .302), (.08, .292), (.155, .250)], arc(106, 9), "teamP", tip=.09, lip=.035, thick=.08)
for f, ax_, h in ((rad(-52), .02, .15), (rad(-18), .03, .22), (rad(18), .03, .22), (rad(52), .02, .15)):
    n_ = U * cos(f) + v((0, 1, 0)) * sin(f)
    spike(P, O + A * ax_ + n_ * .285, n_ + A * .25, .046, h, "goldP", 5, bend=A * .06)
P.build(density=.95, angle=40)
P = new("cuirass", "Chest", "chest")
cuirass(P, "blackP", [1.095, 1.17, 1.25, 1.33, 1.41, 1.48, 1.54], .032, .30)
# 胸口金色太陽
md = v((0, -radius(1.40, 0) - .050, 1.41))
P.build(density=.95, angle=40)
P = new("sun", "Chest", "chest")
G(P, [[md + v((sin(a), 0, cos(a))) * (.055 if r == 0 else (.16 if k % 2 == 0 else .085)) + v((0, -.028 if r == 0 else .012, 0)) for k, a in enumerate(2 * pi * i / 16 for i in range(17))] for r in range(2)], "goldP", lambda r, c: (c * .02, r * .1, .3, .1), direction=(0, -1, 0))
lathe(P, md + v((0, -.02, 0)), (0, -1, 0), [(0, .056), (.022, .040), (.030, 0)], "glowE", 8)
P.build(mirror=False, density=1.0, angle=30)
P = new("shins", "Body", "lowerleg")
greave(P, "blackP", 1.18, .10, .05)
P.build(density=.8, angle=40)
P = new("cape", "Cape", "torso")  # 短披風：到大腿上面，下擺尖角
xs = np.linspace(-.38, .38, 9)
ts = [0, .10, .30, .55, .80, 1.0]
rows = []
for j, t in enumerate(ts):
    r_ = []
    for i, x in enumerate(xs):
        xx = x * (.80 + .42 * t)
        by = .5
        h = CTX[CUR]["bvh"].ray_cast(Vector((max(-.17, min(.17, xx)), .6, min(1.62 - .7 * t, 1.5))), Vector((0, -1, 0)))
        by = h[0].y if h[0] else .12
        r_.append(v((xx, max(by, .12) + .055 + .10 * t + .024 * cos(i * 2.6) * (.3 + t) - .12 * max(0, abs(xx) - .22) * (1 - t), 1.635 - .05 * abs(x) * 2 - .74 * t - (.08 if (j == 5 and i % 2) else 0))))
    rows.append(r_)
G(P, rows, "teamC", lambda r, c: (xs[c], ts[r] * .74, .38, .74), direction=(0, 1, 0))
P.build(mirror=False, density=.85, angle=75)
P = new("greatblade", "Sword", "handslot.r", "R")
blade(P, "bladeE", [((-.085, .17), (.085, .17), .060), ((-.125, .24), (.125, .24), .060), ((-.105, .34), (.105, .34), .056), ((-.118, .80), (.118, .80), .050), ((-.150, 1.18), (.150, 1.18), .042), ((-.165, 1.30), (.165, 1.30), .036), ((-.095, 1.46), (.095, 1.46), .024), ((0, 1.68), (0, 1.68), 0)], .52)
P.build(mirror="z", density=1.2, angle=30)
P = new("greathilt", "Sword", "handslot.r", "R")  # 展翅護手
G(P, [[(0, .10, .075), (.07, .10, .060), (.16, .13, .040), (.27, .20, .022), (.37, .33, 0)], [(0, .19, .080), (.07, .185, .062), (.16, .21, .042), (.245, .275, .022), (.37, .33, 0)]], "goldP", lambda r, c: ((c / 4 - .5) * .3, r * .08, .16, .08), direction=(0, 0, 1))
G(P, [[(0, .10, .075), (.07, .10, .060), (.16, .13, .040), (.27, .20, .022)], [(0, .085, 0), (.07, .085, 0), (.17, .115, 0), (.29, .19, 0)]], "goldR", None, direction=(0, -1, 0))
G(P, [[(0, .19, .080), (.07, .185, .062), (.16, .21, .042), (.245, .275, .022)], [(0, .20, 0), (.07, .20, 0), (.16, .225, 0), (.24, .29, 0)]], "goldR", None, direction=(0, 1, 0))
P.build(mirror="quad", density=1.0, angle=36)
P = new("greathilt2", "Sword", "handslot.r", "R")
tube(P, [(0, -.36, 0), (0, .11, 0)], [.034, .036], "wrapE", 6)
for s in (1, -1):
    lathe(P, (0, .145, .070 * s), (0, 0, s), [(0, .052), (.022, .040), (.032, 0)], "glowE", 6)
lathe(P, (0, -.35, 0), (0, -1, 0), [(0, .038), (.02, .070), (.07, .078), (.12, .05), (.19, 0)], "goldP", 6)
P.build(mirror=False, density=.9, angle=36)

# ================================================================ 獨立物件：網
CUR = "item"
P = new("netfly", "net_flying", "none")  # 張開的網：八角形，中間鼓、邊緣有鉛墜
rings = [(0, .36), (.35, .33), (.72, .22), (1.05, .06), (1.30, 0)]
rows = [[v((sin(2 * pi * k / 16) * r_ * (1 if k % 2 == 0 or r_ < 1.2 else .90), -cos(2 * pi * k / 16) * r_ * (1 if k % 2 == 0 or r_ < 1.2 else .90), h)) for k in range(17)] for r_, h in rings]
G(P, rows, "netE", lambda r, c: (rows[r][c][0], rows[r][c][1] + 1.4, 1.4, 2.8), direction=(0, 0, 1))
tube(P, [rows[-1][k] for k in range(17)], [.024] * 17, "ropeE", 4)
for k in range(0, 16, 2):
    lathe(P, rows[-1][k], (0, 0, -1), [(-.05, 0), (0, .050), (.07, 0)], "goldP", 5)
P.build(mirror=False, density=.55, angle=60)
P = new("netbody", "net_on_body", "none")  # 罩在人身上：從頭頂垂到膝蓋
prof = [(0, 2.16), (.20, 2.13), (.40, 1.86), (.56, 1.62), (.60, 1.25), (.62, .85), (.72, .50)]
rows = []
for j, (r_, h) in enumerate(prof):
    rows.append([v((sin(2 * pi * k / 16) * r_ * (1 + .09 * cos(k * pi) * (j / 6)) * 1.08, -cos(2 * pi * k / 16) * r_ * (1 + .09 * cos(k * pi) * (j / 6)) * .95, h - (.05 * sin(k * 2.2) if j > 1 else 0))) for k in range(17)])
G(P, rows, "netE", lambda r, c: ((c / 16 - .5) * 3.6, (0, .2, .52, .80, 1.17, 1.57, 1.93)[r], 1.8, 1.95), (0, 0, 1.2))
tube(P, rows[-1], [.026] * 17, "ropeE", 4)
for k in range(0, 16, 2):
    lathe(P, rows[-1][k], (0, 0, -1), [(-.05, 0), (0, .050), (.07, 0)], "goldP", 5)
P.build(mirror=False, density=.55, angle=60)

exec(open(os.path.join(HERE_E, "1b_finish.py"), encoding="utf8").read())
