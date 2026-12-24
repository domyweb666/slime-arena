"""大劍客第二步：新造型的頭盔、肩甲、大劍、六件裝備、新手小肩甲，加上放粗手腳的身體。骨架、關節、節點名都不變。

用法：GLAD_WORK=... blender --background --python hero_2_build.py
輸入 GLAD_WORK/model.blend；輸出 GLAD_WORK/hero/ 的 model.blend、gear.blend、tris_hero.npz、tris_gear.npz、ao_hero.png、ao_gear.png。
後面的 4_anim.py、10_gear_export.py、11_icons.py、12_story.py 只要把 GLAD_WORK 指到 GLAD_WORK/hero 就能直接用。
"""
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
HERE_S = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE_S, "..", "elite"))
from shapes import *

HW = WORK + "/hero"
os.makedirs(HW, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=WORK + "/model.blend")
scene = bpy.context.scene
rig = bpy.data.objects["GladiatorRig"]
SRC = bpy.data.objects["Body"]
for n in ("Helmet", "Pauldron_L", "Pauldron_R", "Sword"):
    bpy.data.objects.remove(bpy.data.objects[n])

# ================= 身體：手腳放粗，骨頭長度不變 =================
FAT = dict(torso=(1.07, 1.05), arm=1.20, fore=1.30, hand=1.24, leg=1.05, shin=1.22, foot=1.24, head=1.0)
VG = {g.index: g.name for g in SRC.vertex_groups}
CO0 = np.array([q.co[:] for q in SRC.data.vertices])
AX = {}
for sd, sx in ((".l", 1), (".r", -1)):
    f = lambda a, sx=sx: v((a[0] * sx, a[1], a[2]))
    AX["upperarm" + sd] = (f(UPPERARM), unit(f(ELBOW) - f(UPPERARM)), FAT["arm"])
    AX["lowerarm" + sd] = (f(ELBOW), unit(f(WRIST) - f(ELBOW)), FAT["fore"])
    AX["upperleg" + sd] = (f(UPPERLEG), unit(f(KNEE) - f(UPPERLEG)), FAT["leg"])
    AX["lowerleg" + sd] = (f(KNEE), unit(f(ANKLE) - f(KNEE)), FAT["shin"])
    for h in ("hand", "wrist"):
        AX[h + sd] = (f(GRIP), None, FAT["hand"])
    for h in ("foot", "toes"):
        AX[h + sd] = (v((f(ANKLE)[0], 0.0, 0.0)), None, FAT["foot"])
co = CO0.copy()
for i, q in enumerate(SRC.data.vertices):
    p, acc_, t = CO0[i], np.zeros(3), 0.0
    for g in q.groups:
        b = VG[g.group]
        if b in AX:
            c, d, s = AX[b]
            r = p - c
            x = c + r * s if d is None else c + d * (r @ d) + (r - d * (r @ d)) * s
        elif b == "head":
            x = v(NECK) + (p - v(NECK)) * FAT["head"]
        else:
            x = p * v((*FAT["torso"], 1))
        acc_ += x * g.weight
        t += g.weight
    co[i] = acc_ / t
# 皮條裙、裡布、前後布往外撐，大腿抬起來才不會從皮條中間穿出來
sk_ = [MATS[n] for n in ("strip", "under", "cloth")]
vm = {i for f in SRC.data.polygons if SRC.data.attributes["mat"].data[f.index].value in sk_ for i in f.vertices}
for i in vm:
    z_ = CO0[i][2]
    k = smooth(1.02, .72, z_)
    n_ = v((CO0[i][0], CO0[i][1] - .005, 0))
    co[i] = CO0[i] * v((1.05, 1.05, 1)) + n_ / (np.linalg.norm(n_) + 1e-6) * (.008 + .040 * k) * (.75 if abs(CO0[i][0]) < .11 else 1)
SRC.data.vertices.foreach_set("co", co.ravel())
SRC.data.update()
old_mat = np.array([a.value for a in SRC.data.attributes["mat"].data])
FACES = [tuple(p.vertices) for p in SRC.data.polygons]
BVH = BVHTree.FromPolygons([tuple(q) for q in co], [f for f, m in zip(FACES, old_mat) if m in (MATS["skin"], MATS["strap"])])


def new(name, node, bone, jit=0.0):
    P = Part(name, node)
    _b = P.build

    def build(**k):
        if jit:  # 手工敲出來的感覺：同一個位置的點一起歪，接縫才不會裂
            for i, p in enumerate(P.vs):
                if abs(p[0]) > 1e-4:
                    s = np.array([[12.9, 78.2, 37.7], [39.3, 11.1, 83.1], [7.1, 51.7, 23.3]]) @ np.round(np.array(p), 3)
                    P.vs[i] = tuple(np.array(p) + (np.modf(np.abs(np.sin(s) * 43758.5))[0] - .5) * 2 * jit)
        o = _b(**k)
        o["bone"] = bone
        return o
    P.build = build
    return P


def radius(z_, a, cap):
    d = Vector((sin(rad(a)), -cos(rad(a)), 0))
    best = 0
    for dz in (-0.03, 0, 0.03):
        for sx in (1, -1):
            h = BVH.ray_cast(Vector((0, 0, min(z_ + dz, 1.55))), Vector((d.x * sx, d.y, 0)))
            if h[0]:
                best = max(best, h[3])
    return min(best, cap)


def shoulder_spike(P, O, tilt, f, ax_, r_, h, w, m, out=.4, bend=(0, 0, 0), n=5):
    t = rad(tilt)
    A = v((cos(t), 0, sin(t)))
    n_ = v((-sin(t), 0, cos(t))) * cos(f) + v((0, 1, 0)) * sin(f)
    spike(P, v(O) + A * ax_ + n_ * r_, n_ + A * out, w, h, m, n, bend)


# ================================================================ 本體：頭盔
P = new("helmet", "Helmet", "head", .0025)
rows = dome(P, "bronzeE", lambda a: .040 if a < 50 else .005 if a < 80 else -.07 if a < 120 else -.115, k=1.10, top=1.10, AZ=(0, 24, 48, 72, 98, 126, 154, 180))
# 帽簷：前面一道厚眉、後面往外翹的護頸
az_ = (0, 24, 48, 72, 98, 126, 154, 180)
k1 = (1.34, 1.32, 1.24, 1.16, 1.16, 1.28, 1.44, 1.50)
e1 = [HC + (q - HC) * v((k / 1.10, k / 1.10, 1)) + v((0, 0, -.004 if a < 90 else -.034)) for q, k, a in zip(rows[-1], k1, az_)]
e0 = [q + v((0, 0, .022)) for q in rows[-1]]
e2 = [q - v((0, 0, .024)) for q in e1]
e3 = [HC + (q - HC) * v((.80, .80, 1)) for q in e2]
G(P, [e0, e1, e2, e3], "goldR", lambda r, c: ((c / 7 - .5) * .5, r * .015, .5, .05), HC)
# 護頰：往前收成尖，外緣有厚度
ck = [[hpt(a + d, k - .05 * t, .010 - (.185, .225, .150)[i] * t) for i, (a, k) in enumerate(((40, 1.24), (68, 1.20), (98, 1.14)))] for t, d in ((0, 0), (.5, -5), (1, -17))]
G(P, ck, "bronzeE", lambda r, c: ((c - 1) * .06, r * .10, .06, .20), HC)
inn = [[HC + (q - HC) * v((.88, .88, 1)) for q in r] for r in ck]
G(P, [ck[-1], inn[-1]], "goldR", None, direction=(0, 0, -1))
G(P, [[r[0] for r in ck], [r[0] for r in inn]], "goldR", None, direction=(-1, -.4, 0))
# 鼻梁一條鐵
G(P, [[hpt(0, 1.42, .075) + v((x, 0, 0)) for x in (0, .020)], [hpt(0, 1.46, .02) + v((x, 0, 0)) for x in (0, .022)], [hpt(0, 1.34, -.075) + v((x, 0, 0)) for x in (0, .010)]], "iron", None, HC)
# 羽冠：一整片往後拖的鬃毛，上緣一撮一撮高低不同
an = [-60, -44, -26, -8, 10, 28, 46, 64, 82, 100, 118]
hh = [.095, .165, .185, .215, .200, .232, .208, .228, .190, .205, .150]
rows = [[], [], [], []]
for i, (a, h) in enumerate(zip(an, hh)):
    b = HC + v((0, 1.08 * RY * sin(rad(a)), 1.08 * RZ * cos(rad(a))))
    n_ = unit((0, sin(rad(a)) / RY, cos(rad(a)) / RZ))
    tg = v((0, cos(rad(a)), -sin(rad(a))))
    for j, (t, w) in enumerate(((0, .030), (.30, .046), (.72, .036), (1.0, 0))):
        rows[j].append(b + n_ * (h * t - .01) + tg * (.075 * t * t) + v((w * (1 if j != 2 or i % 2 else .7), 0, 0)))
G(P, rows, ["goldR", "teamC", "teamC"], lambda r, c: ((0, .3, .72, 1)[r] - .5, c * .05, .06, .29), direction=(1, 0, 0))
G(P, [[rows[j][0] for j in range(4)], [rows[j][0] * v((0, 1, 1)) for j in range(4)]], "teamC", None, direction=(0, -1, 0))
P.build(density=1.15, angle=42)
# 腦後垂下來的馬尾，不鏡射，偏一邊
P = new("tail", "Helmet", "head")
for x0, dx, ln, w in ((.0, .035, .30, .052), (-.030, -.035, .24, .040)):
    a = HC + v((x0, .175, -.005))
    G(P, [[a + v((-w * .7, 0, 0)), a + v((0, .03, .01)), a + v((w * .7, 0, 0))], [a + v((dx * .5 - w, .055, -ln * .4)), a + v((dx * .5, .100, -ln * .36)), a + v((dx * .5 + w, .055, -ln * .4))],
          [a + v((dx * 1.1 - w * .8, .075, -ln * .75)), a + v((dx * 1.1, .115, -ln * .72)), a + v((dx * 1.1 + w * .8, .075, -ln * .75))], [a + v((dx * 1.6, .085, -ln))] * 3],
      "teamC", lambda r, c, ln=ln, w=w: ((c - 1) * .6, r * ln / 3, .06, .29), direction=(0, 1, 0))
P.build(mirror=False, density=.8, angle=60)

# ================================================================ 本體：肩甲（三層甲片，最上面隊伍色，外緣往上翹）
P = new("pauldron", "Pauldron", "pauldron", .004)
O = SH + v((.018, 0, .004))
lame(P, O + v((.012, 0, -.02)), -42, [(.07, .158), (.15, .176), (.225, .170)], arc(94, 7), "leatherE", tip=.02, saw=.028)
lame(P, O + v((.010, 0, -.004)), -23, [(.02, .188), (.10, .204), (.170, .188)], arc(98, 7, -3), "iron", tip=.070, lip=.036)
lame(P, O, 2, [(-.135, .196), (-.110, .238), (-.045, .262), (.030, .244), (.090, .206)], arc(98, 9, -4), "teamP", tip=.085, lip=.066)
# 護頸：內緣豎起來的一片，前低後高
t = rad(6)
A, U = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t)))
ph = arc(62, 6, 10)
hg = [.012, .045, .070, .085, .070, .015]
nrm = [U * cos(f) + v((0, 1, 0)) * sin(f) for f in ph]
a_ = [O - A * .118 + n_ * .222 for n_ in nrm]
b_ = [q + n_ * h - A * .030 for q, n_, h in zip(a_, nrm, hg)]
c_ = [q + A * .030 + n_ * .004 for q, n_ in zip(b_, nrm)]
G(P, [a_, b_], "bronzeE", lambda r, c: ((c / 5 - .5) * .44, r * .08, .22, .08), direction=-A)
G(P, [b_, c_], "goldR", None, direction=U)
G(P, [c_, [q + A * .045 for q in a_]], "bronzeE", lambda r, c: ((c / 5 - .5) * .44, r * .08, .22, .08), direction=A)
shoulder_spike(P, O, 2, rad(-30), .070, .228, .155, .042, "horn", .75, (.02, 0, .05))
P.build(density=.95, angle=40)
P = new("pauldspikeL", "Pauldron", "pauldron")  # 左肩多兩根，右肩只有一根：左右不一樣才不死板
shoulder_spike(P, O, 2, rad(4), .080, .236, .205, .048, "horn", .70, (.03, 0, .07))
shoulder_spike(P, O, 2, rad(40), .070, .228, .150, .042, "horn", .75, (.02, .03, .05))
P.build(mirror=False, density=.9, angle=42)

# ================================================================ 本體：大劍（劍尖 1.50 不變）
P = new("blade", "Sword", "handslot.r")
B = [((-.098, .13), (.098, .13), .058), ((-.142, .185), (.142, .185), .060), ((-.132, .46), (.130, .46), .058), ((-.130, .60), (.092, .625), .058), ((-.132, .66), (.134, .675), .056),
     ((-.148, .95), (.148, .95), .054), ((-.168, 1.14), (.168, 1.14), .048), ((-.150, 1.26), (.150, 1.26), .040), ((0, 1.50), (0, 1.50), 0)]
blade(P, "bladeE", B, .58)
P.build(mirror="z", density=1.05, angle=30)
P = new("hilt", "Sword", "handslot.r", .002)
tube(P, [(-.235, .225, 0), (-.215, .160, 0), (-.120, .125, 0), (0, .115, 0), (.120, .125, 0), (.215, .160, 0), (.235, .225, 0)], [0, .032, .036, .050, .036, .032, 0], ["bronzeE", "bronzeE", "goldR", "goldR", "bronzeE", "bronzeE"], 6, flat=1.25, side=(0, 1, 0))
lathe(P, (0, .135, 0), (0, 0, 1), [(-.092, 0), (-.080, .038), (-.05, .058), (.05, .058), (.080, .038), (.092, 0)], "iron", 7)
tube(P, [(0, -.335, 0), (0, -.10, 0), (0, .10, 0)], [.036, .032, .036], "wrapE", 6)
lathe(P, (0, -.325, 0), (0, -1, 0), [(-.01, .036), (.012, .062), (.052, .060), (.075, .034), (.112, 0)], ["goldR", "bronzeE", "bronzeE", "iron"], 6)
P.build(mirror=False, density=.9, angle=38)

# ================================================================ 重劍：厚鐵板，斜切的頭，崩口，鐵箍
P = new("heavy_blade", "sword_heavy", "handslot.r")
T_ = .072
R = [((-.150, .150), (.150, .150), T_), ((-.196, .200), (.200, .200), T_), ((-.200, .50), (.206, .50), T_), ((-.202, .575), (.158, .560), T_), ((-.204, .63), (.212, .605), T_),
     ((-.150, .79), (.216, .79), T_), ((-.212, .835), (.218, .835), T_), ((-.220, 1.08), (.226, 1.11), T_), ((-.228, 1.24), (.238, 1.37), T_ * .95), ((-.205, 1.325), (.215, 1.495), 0)]
blade(P, "bladeC", R, .72)
P.build(mirror="z", density=1.0, angle=30)
P = new("heavy_hilt", "sword_heavy", "handslot.r")
box(P, (0, .345, 0), (.214, 0, 0), (0, .036, 0), (0, 0, .084), "iron", .004, 3)
box(P, (0, .130, 0), (.215, 0, 0), (0, .046, 0), (0, 0, .088), "bronzeE", .006, 5)
for sx in (1, -1):
    spike(P, (.205 * sx, .13, 0), (sx, .35, 0), .040, .085, "iron", 4)
tube(P, [(0, -.335, 0), (0, -.10, 0), (0, .10, 0)], [.038, .034, .038], "wrapE", 6)
lathe(P, (0, -.325, 0), (0, -1, 0), [(-.01, .038), (.010, .074), (.080, .076), (.105, .045), (.106, 0)], ["goldR", "iron", "iron", "iron"], 6)
P.build(mirror=False, density=.9, angle=36)

# ================================================================ 快劍：窄、往後彎、刃亮，背上有倒鉤
P = new("swift_blade", "sword_swift", "handslot.r")
R = []
for y, hw, th in ((.135, .056, .040), (.24, .080, .042), (.44, .078, .041), (.66, .080, .040), (.88, .090, .037), (1.08, .098, .034), (1.24, .086, .029), (1.38, .056, .020), (1.50, 0, 0)):
    u = (y - .135) / 1.365
    c = .125 * sin(pi * u * .92) - .22 * u ** 2.4
    sl = .125 * pi * .92 * cos(pi * u * .92) / 1.365 - .22 * 2.4 * u ** 1.4 / 1.365
    n_ = unit((1, -sl, 0))
    R.append(((c - n_[0] * hw, y - n_[1] * hw), (c + n_[0] * hw, y + n_[1] * hw), th))
R[5] = ((R[5][0][0] - .045, R[5][0][1] + .05), R[5][1], R[5][2])  # 背上的倒鉤
blade(P, "bladeS", R, .46)
P.build(mirror="z", density=1.05, angle=30)
P = new("swift_hilt", "sword_swift", "handslot.r")
tube(P, [(.150, .035, 0), (.110, .085, 0), (0, .115, 0), (-.100, .130, 0), (-.155, .190, 0)], [0, .026, .044, .028, 0], ["goldP", "goldR", "goldR", "goldP"], 6, flat=1.2, side=(0, 1, 0))
tube(P, [(0, -.335, 0), (0, -.10, 0), (0, .10, 0)], [.032, .029, .032], "wrapE", 6)
lathe(P, (0, -.325, 0), (0, -1, 0), [(-.01, .032), (.010, .050), (.035, .048), (.115, 0)], ["goldR", "goldP", "goldP"], 6)
for x, dx in ((.0, .05), (.0, -.03)):  # 柄尾兩條隊伍色布條
    a, w = v((x, -.375, 0)), .026
    G(P, [[a - v((w * .5, 0, 0)), a + v((w * .5, 0, 0))], [a + v((dx - w, -.09, .02)), a + v((dx + w, -.09, .02))], [a + v((dx * 1.4 - w, -.20, -.01)), a + v((dx * 1.4 + w, -.17, -.01))]], "teamC", lambda r, c: ((c - .5) * .1, r * .1, .06, .29), direction=(0, 0, 1))
P.build(mirror=False, density=.9, angle=38)

# ================================================================ 鐵面頭盔：寬帽簷、整張鐵臉、粗鐵脊
P = new("wall", "helmet_wall", "head", .002)
rows = dome(P, "iron", lambda a: .012, k=1.17, top=1.17, sections=(0, .45, .8, 1), AZ=(0, 26, 52, 78, 104, 130, 156, 180))
az_ = (0, 26, 52, 78, 104, 130, 156, 180)
b1 = [hpt(a, k, z_) for a, k, z_ in zip(az_, (1.78, 1.76, 1.62, 1.54, 1.56, 1.76, 1.98, 2.04), (-.010, -.012, -.014, -.018, -.030, -.058, -.084, -.092))]
b2 = [q - v((0, 0, .028)) for q in b1]
bp = lambda r, c: ((c / 7 - .5) * .6, r * .05, .6, .10)
G(P, [[q + v((0, 0, .020)) for q in rows[-1]], b1], "iron", lambda r, c: ((c / 7 - .5) * .6, r * .09, .31, .09), direction=(0, 0, 1))
G(P, [b1, b2], "goldR", bp, HC)
G(P, [b2, [hpt(a, 1.05, -.03) for a in az_]], "void", bp, direction=(0, 0, -1))
zf = [-.008, -.075, -.150, -.225]
faz = (0, 18, 36, 56, 80, 104)
G(P, [[hpt(a - (5 * r if c == 5 else 0), (1.36, 1.42, 1.36, 1.10)[r] * (1.0, .965, .93, .92, .93, .92)[c], z_ + (.060 if (c == 5 and r == 3) else .025 if (c == 4 and r == 3) else -.022 if (c == 0 and r == 3) else 0)) for c, a in enumerate(faz)] for r, z_ in enumerate(zf)],
  "faceE", lambda r, c: (faz[c], zf[r], .3, .3), HC)
G(P, [[hpt(a, 1.12, 0.0) for a in (104, 130, 156, 180)], [hpt(a, 1.16, -.150) for a in (104, 130, 156, 180)]], "iron", lambda r, c: ((c / 3 - .5) * .2, r * .15, .11, .15), HC)
an = [-64, -38, -12, 16, 44, 72, 98]
ridge = []
for a, h, w in zip(an, (.020, .070, .092, .098, .092, .070, .02), (.022, .034, .040, .040, .040, .034, .022)):
    b = HC + v((0, 1.13 * RY * sin(rad(a)), .004 + 1.12 * RZ * cos(rad(a))))
    n_ = unit((0, sin(rad(a)) / RY, cos(rad(a)) / RZ))
    ridge.append([b + v((w, 0, 0)), b + n_ * h * .8 + v((w * .75, 0, 0)), b + n_ * h])
G(P, [[r[j] for r in ridge] for j in range(3)], ["teamP", "teamP"], lambda r, c: ((c / 6 - .5) * .42, r * .06, .22, .12), direction=(1, 0, .4))
spike(P, hpt(70, 1.12, .085), (1, -.25, .55), .036, .13, "horn", 5, bend=(.0, 0, .04))
P.build(density=1.1, angle=40)

# ================================================================ 飛翼頭盔：亮銅開面盔、額前尖飾、兩側大翅膀
P = new("wing", "helmet_wing", "head", .002)
AZw = (0, 24, 48, 72, 98, 126, 154, 180)
rows = dome(P, "goldP", lambda a: .055 if a < 40 else .030 if a < 70 else -.03 if a < 110 else -.10, k=1.09, top=1.10, sections=(0, .40, .75, 1), AZ=AZw)
band(P, rows[-1], "goldR", .034, 1.14)
q = [hpt(0, 1.26, .045), hpt(26, 1.20, .040), hpt(18, 1.06, .125), hpt(0, .92, .235)]
G(P, [[q[0], q[1]], [q[3], q[2]]], "teamP", lambda r, c: ((c - .5) * .08, r * .16, .055, .17), HC)
G(P, [[hpt(a + d, 1.16 - .05 * t, .010 - (.175, .205, .125)[i] * t) for i, a in enumerate((50, 74, 100))] for t, d in ((0, 0), (.5, -4), (1, -14))], "goldP", lambda r, c: ((c - 1) * .06, r * .09, .06, .18), HC)
root0 = HC + v((RX * 1.16, .004, .030))
for i in range(6):
    el = (86, 69, 52, 35, 17, -2)[i]
    ln = (.300, .400, .440, .410, .330, .235)[i]
    d = unit((.74 + .03 * i, cos(rad(el)), sin(rad(el)) * .95))
    feather(P, root0 + v((.005 * i, .010 * i, -.010 * i)) - d * .02, d, unit((1, -.25, -.35)), ln, .056, "featherE", curve=(.07, 0, .02), ridge=.020)
lathe(P, HC + v((RX * 1.10, 0, .026)), (1, 0, 0), [(-.012, .062), (.022, .058), (.030, .034), (.060, 0)], ["goldR", "teamP", "goldP"], 7)
P.build(density=1.1, angle=42)

# ================================================================ 鐵甲：整圈胸甲、大肩甲
ZR = [1.095, 1.19, 1.30, 1.41, 1.53]
AZT = [0, 20, 42, 66, 90, 114, 138, 160, 180]
P = new("cuirass", "armor_plate", "torso")
RR = np.array([[radius(z_, a, .285) for a in AZT] for z_ in ZR])
for _ in range(2):
    pad = np.pad(RR, 1, mode="edge")
    RR = np.maximum(RR, (pad[2:, 1:-1] + pad[:-2, 1:-1] + pad[1:-1, 2:] + pad[1:-1, :-2]) / 4)
RR = RR + .032 + np.array([.010, .012, .004, .012, .014, .018, .012, 0, 0])
RR[-1] -= .010
ARM = [1, 1, .98, .84, .66, .70, .94, 1, 1]
rows = [[v((RR[i, j] * sin(rad(a)), -RR[i, j] * cos(rad(a)), ZR[0] + (z_ - ZR[0]) * ARM[j])) for j, a in enumerate(AZT)] for i, z_ in enumerate(ZR)]
G(P, rows, "steelT", lambda r, c: (AZT[c] / 180 * .72, ZR[r] - ZR[0], .72, ZR[-1] - ZR[0]), v((0, 0, 1.3)))
G(P, [rows[0], [q * v((.90, .90, 1)) for q in rows[0]]], "goldR", None, direction=(0, 0, -1))
G(P, [rows[-1], [q * v((.78, .78, 1)) + v((0, 0, .014)) for q in rows[-1]]], "goldR", None, direction=(0, 0, 1))
P.build(density=.85, angle=42)
P = new("bigpauldron", "armor_plate", "pauldron", .003)
O2 = SH + v((.045, 0, .004))
lame(P, O2 + v((0, 0, -.03)), -44, [(.10, .186), (.18, .204), (.265, .200)], arc(98, 6), "iron", tip=.03)
lame(P, O2, -24, [(.05, .222), (.14, .236), (.225, .222)], arc(104, 7), "iron", tip=.045, lip=.015)
lame(P, O2, 5, [(-.130, .240), (-.100, .280), (-.03, .300), (.060, .278), (.125, .232)], arc(104, 8, -3), "teamP", tip=.080, lip=.055, thick=.09)
t = rad(6)
A, U = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t)))
ph, hg = arc(66, 6, 12), [.02, .080, .118, .125, .095, .02]
nrm = [U * cos(f) + v((0, 1, 0)) * sin(f) for f in ph]
a_ = [O2 - A * .112 + n_ * .262 for n_ in nrm]
b_ = [q + n_ * h - A * .022 for q, n_, h in zip(a_, nrm, hg)]
c_ = [q + A * .028 for q in b_]
np_ = lambda r, c: ((c / 5 - .5) * .5, r * .12, .25, .12)
G(P, [a_, b_], "iron", np_, direction=-A)
G(P, [b_, c_], "goldR", None, direction=U)
G(P, [c_, [q + A * .032 for q in a_]], "iron", np_, direction=A)
for f, h in ((rad(-36), .09), (rad(6), .12), (rad(48), .09)):
    shoulder_spike(P, O2, 5, f, .060, .272, h, .050, "goldP", .25, n=4)
P.build(density=.95, angle=40)

# ================================================================ 皮甲：只有左肩、一圈毛、短披風、斜皮帶
P = new("lightpauldron", "armor_light", "pauldron", .003)
O3 = SH + v((.026, 0, 0))
lame(P, O3 + v((0, 0, -.012)), -36, [(.07, .182), (.16, .204), (.25, .196)], arc(98, 6), "leatherE", tip=.02, saw=.028)
lame(P, O3, 8, [(-.150, .236), (-.10, .262), (.0, .272), (.10, .246), (.155, .205)], arc(104, 8), "teamP", tip=.045, lip=.030)
t = rad(-10)
A, U = v((cos(t), 0, sin(t))), v((-sin(t), 0, cos(t)))
for i, f in enumerate(arc(100, 10)):
    n_ = U * cos(f) + v((0, 1, 0)) * sin(f)
    tuft(P, O3 + A * .10 + n_ * .215, A * .9 + n_ * .30 + v((0, 0, -.5)), n_, .19 + .03 * (i % 2), .070, "fur", bend=-.02)
P.build(mirror=False, density=.95, angle=42)
P = new("lightstrap", "armor_light", "torso")
S0, H0 = v((.225, 0, 1.585)), v((-.22, 0, 1.075))
C = (S0 + H0) / 2
ex, ey = unit(S0 - H0), v((0, -1, 0))
nn = np.cross(ex, ey)
M_ = 20
rd = []
for i in range(M_):
    a = 2 * pi * i / M_
    h = BVH.ray_cast(Vector(C), Vector(ex * cos(a) + ey * sin(a)))
    rd.append(min(h[3], .38) if h[0] else .2)
rd = np.array(rd)
for _ in range(3):
    rd = np.maximum(rd, (np.roll(rd, 1) + np.roll(rd, -1)) / 2 * .998)
rows = [[C + (ex * cos(2 * pi * i / M_) + ey * sin(2 * pi * i / M_)) * (rd[i % M_] + dr) + nn * off for i in range(M_ + 1)] for off, dr in ((-.062, .002), (-.054, .030), (.054, .030), (.062, .002))]
G(P, rows, "leatherE", lambda r, c: ((-.062, -.054, .054, .062)[r], c * .08, .062, 1.8), C)
md = C + ey * (rd[M_ // 4] + .030)
lathe(P, md, ey, [(-.02, .088), (.010, .088), (.022, .062), (.045, 0)], ["goldR", "goldP", "iron"], 9)
P.build(mirror=False, density=.8, angle=40)
P = new("cape", "armor_light", "torso")
xs, ts = np.linspace(-.235, .335, 8), [0, .10, .30, .56, .80, 1.0]
rows = []
for j, t in enumerate(ts):
    r_ = []
    for i, x in enumerate(xs):
        z_ = 1.612 - .030 * abs(i / 7 - .45) * 2 - .52 * t - ((.045 if i % 2 else 0) + .03 * (i % 3) if j == 5 else 0)
        xx = .05 + (x - .05) * (1 + .18 * t)
        h = BVH.ray_cast(Vector((max(-.17, min(.17, xx)), .6, min(z_, 1.50))), Vector((0, -1, 0)))
        by = h[0].y if h[0] else .10
        r_.append(v((xx, max(by, .105) + .038 + .060 * t + .020 * cos(i * 2.4 + .5) * (.3 + t) - .10 * max(0, abs(xx - .05) - .19) * (1 - t), z_)))
    rows.append(r_)
G(P, rows, "teamC", lambda r, c: (xs[c] - .05, ts[r] * .52, .285, .52), direction=(0, 1, 0))
P.build(mirror=False, density=.95, angle=75)

# ================================================================ 新手：左肩一小片皮
P = new("rookie", "pauldron_rookie", "pauldron", .003)
lame(P, SH + v((.006, 0, -.012)), -14, [(-.080, .180), (.01, .202), (.10, .194), (.170, .160)], arc(90, 6), "leatherE", tip=.02, saw=.018)
P.build(mirror=False, density=1.0, angle=45)

# ================= UV：本體一張、裝備一張 =================
for o in bpy.data.objects:
    o.hide_render = True
UV0 = np.empty(len(SRC.data.loops) * 2)
SRC.data.uv_layers[0].data.foreach_get("uv", UV0)
UV0 = UV0.reshape(-1, 2)
fi = np.nonzero(np.array([a.value for a in SRC.data.attributes["srchalf"].data]) == 1)[0]
li0 = np.concatenate([np.arange(3 * i, 3 * i + 3) for i in fi])
me = bpy.data.meshes.new("skinuv")
me.from_pydata([tuple(p) for p in co], [], [FACES[i] for i in fi])
me.uv_layers.new(name="UVMap").data.foreach_set("uv", UV0[li0].ravel())
SKIN = bpy.data.objects.new("skinuv", me)
scene.collection.objects.link(SKIN)
GEAR = ("sword_heavy", "sword_swift", "helmet_wall", "helmet_wing", "armor_plate", "armor_light", "pauldron_rookie")


def uv_scale(o, dens):
    me = o.data
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    tri = uv.reshape(-1, 3, 2)
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    au = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum() / 2
    me.uv_layers[0].data.foreach_set("uv", uv * math.sqrt(sum(p.area for p in me.polygons) / au) * dens * .3)


for o, dens, mir, ang in PARTS:
    select_only(o)
    o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=rad(66), island_margin=0.0, area_weight=0.6)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    uv_scale(o, dens)
uv_scale(SKIN, 1.0)
for objs in ([SKIN] + [p[0] for p in PARTS if p[0]["group"] not in GEAR], [p[0] for p in PARTS if p[0]["group"] in GEAR]):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="ADD", margin=0.0028, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
mirror_all()
nu = np.empty(len(li0) * 2)
SKIN.data.uv_layers[0].data.foreach_get("uv", nu)
nu = nu.reshape(-1, 2)
UM = {(round(a[0], 5), round(a[1], 5)): b for a, b in zip(UV0[li0], nu)}
SRC.data.uv_layers[0].data.foreach_set("uv", np.array([UM[(round(a[0], 5), round(a[1], 5))] for a in UV0]).ravel())
bpy.data.objects.remove(SKIN)

# ================= 權重、併件、左右肩甲各自歪一點 =================
for o, *_ in PARTS:
    p = np.array([q.co[:] for q in o.data.vertices])
    side, b = (p[:, 0] >= 0).astype(float), o["bone"]
    if b == "pauldron":
        W = {"pauldron.l": side, "pauldron.r": 1 - side}
    elif b == "torso":
        sp_, ch = smooth(1.00, 1.12, p[:, 2]), smooth(1.17, 1.33, p[:, 2])
        W = {"chest": ch, "spine": (1 - ch) * sp_, "hips": (1 - ch) * (1 - sp_)}
    else:
        W = {b: np.ones(len(p))}
    apply_w(o, W)
groups, final = {}, {}
for o, *_ in PARTS:
    groups.setdefault(o["group"], []).append(o)
for g, objs in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = objs[0].data.name = g
    final[g] = objs[0]
pa = final.pop("Pauldron")
for nm, sgn, k, turn in (("Pauldron_L", 1, 1.05, 5), ("Pauldron_R", -1, .96, 4)):
    o = pa.copy()
    o.data = pa.data.copy()
    o.name = o.data.name = nm
    scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[q for q in bm.verts if q.co.x * sgn < 0], context="VERTS")
    c = Vector(SH * v((sgn, 1, 1)))
    M4 = Matrix.Translation(c) @ Matrix.Rotation(rad(turn), 4, "Z") @ Matrix.Rotation(rad(-3 * sgn), 4, "Y") @ Matrix.Scale(k, 4) @ Matrix.Translation(-c)
    bm.transform(M4)
    bm.to_mesh(o.data)
    bm.free()
    final[nm] = o
bpy.data.objects.remove(pa)
final["Body"] = SRC
tot = 0
for g, o in final.items():
    print("TRIS", g, len(o.data.polygons))
    tot += len(o.data.polygons) if g not in GEAR else 0
print("TRIS 本體合計", tot)

# ================= 環境遮蔽 =================
scene.render.engine = "CYCLES"
try:
    pr_ = bpy.context.preferences.addons["cycles"].preferences
    pr_.compute_device_type = "OPTIX"
    pr_.get_devices()
    for d_ in pr_.devices:
        d_.use = True
    scene.cycles.device = "GPU"
except Exception as ex:
    print("cpu bake", ex)
scene.cycles.samples = 96
scene.world = scene.world or bpy.data.worlds.new("w")
scene.world.light_settings.distance = 0.35


def halfcopy(o, want):
    c = o.copy()
    c.data = o.data.copy()
    scene.collection.objects.link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    lay = bm.faces.layers.int["srchalf"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] != want], context="FACES")
    bm.to_mesh(c.data)
    bm.free()
    return c


for sheet, names in (("hero", [g for g in final if g not in GEAR]), ("gear", GEAR)):
    mat = bpy.data.materials.new(sheet)
    mat.use_nodes = True
    img = bpy.data.images.new(sheet + "_ao", 1024, 1024)
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = img
    mat.node_tree.nodes.active = tn
    first = True
    pairs = {}
    for g in names:
        final[g].data.materials.clear()
        final[g].data.materials.append(mat)
        pairs[g] = (halfcopy(final[g], 1), halfcopy(final[g], 0))
    for g in names:  # 本體的零件互相遮（劍除外），裝備各烘各的
        if g == "Pauldron_R":
            continue
        for h, ab in pairs.items():
            on = h == g or (sheet == "hero" and "Sword" not in (g, h))
            for c in ab:
                c.hide_render = not on
        select_only(pairs[g][0])
        bpy.ops.object.bake(type="AO", use_clear=first, margin=6)
        first = False
    for a, b in pairs.values():
        bpy.data.objects.remove(a)
        bpy.data.objects.remove(b)
    img.filepath_raw = HW + "/ao_%s.png" % sheet
    img.file_format = "PNG"
    img.save()


# ================= 三角形資料給畫貼圖那一步 =================
def edge_flags(me, lim=26):
    """三條邊哪幾條是凸的銳邊或開口邊，給描亮用。邊 j 的對面頂點是 j+2"""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    out = np.zeros((len(bm.faces), 3), np.float32)
    for f in bm.faces:
        for j, l in enumerate(f.loops):
            ed = l.edge
            if len(ed.link_faces) < 2 or (ed.is_convex and ed.calc_face_angle(0) > rad(lim)):
                out[f.index, (j + 2) % 3] = 1
    bm.free()
    return out


UVOLD = UV0.reshape(-1, 3, 2)
for sheet, names in (("hero", [g for g in final if g not in GEAR and g != "Pauldron_R"]), ("gear", GEAR)):
    rec = {k: [] for k in ("uv", "pos", "nrm", "mat", "par", "par2", "grp", "edge")}
    for gi, g in enumerate(names):
        me = final[g].data
        k = np.array([a.value for a in me.attributes["srchalf"].data]) == 1
        li = np.array([l.vertex_index for l in me.loops]).reshape(-1, 3)
        rec["uv"].append(np.array([d.uv[:] for d in me.uv_layers[0].data]).reshape(-1, 3, 2)[k])
        rec["pos"].append(np.array([q.co[:] for q in me.vertices])[li][k])
        rec["nrm"].append(np.array([c.vector[:] for c in me.corner_normals]).reshape(-1, 3, 3)[k])
        rec["mat"].append(np.array([a.value for a in me.attributes["mat"].data])[k])
        for n in ("par", "par2"):
            rec[n].append(np.array([d.vector[:] for d in me.attributes[n].data]).reshape(-1, 3, 3)[..., :2][k])
        rec["edge"].append(edge_flags(me)[k])
        rec["grp"].append(np.full(k.sum(), gi))
        if g == "Body":  # 身體另外帶舊的貼圖座標，拿來查 body_src.npz
            rec["uvold"] = [np.zeros((sum(map(len, rec["uv"])) - k.sum(), 3, 2)), UVOLD[k]]
    if "uvold" in rec:
        rec["uvold"].append(np.zeros((sum(map(len, rec["uv"])) - sum(map(len, rec["uvold"])), 3, 2)))
    np.savez(HW + "/tris_%s.npz" % sheet, names=list(names), **{k: np.concatenate(a) for k, a in rec.items()})

# ================= 存成兩個檔 =================
slot = rig.data.bones["handslot.r"].matrix_local.copy()
for g, o in final.items():
    o.hide_render = False
    if g.lower().startswith("sword"):
        o.data.transform(slot)
    for k in ("bone", "group"):
        if k in o:
            del o[k]
    if "Armature" not in o.modifiers:
        o.modifiers.new("Armature", "ARMATURE")
    o.modifiers["Armature"].object = rig
    o.parent = rig
for keep, path in ((lambda g: g not in GEAR, "/model.blend"), (lambda g: g in GEAR, "/gear.blend")):
    bpy.data.libraries.write(HW + "/_tmp.blend", {rig} | {o for g, o in final.items() if keep(g)}) if False else None
    hid = [o for g, o in final.items() if not keep(g)]
    for o in hid:
        scene.collection.objects.unlink(o)
    bpy.ops.wm.save_as_mainfile(filepath=HW + path, copy=True)
    for o in hid:
        scene.collection.objects.link(o)
print("HERO BUILD DONE")
