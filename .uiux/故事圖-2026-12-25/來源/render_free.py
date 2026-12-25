"""破關：主角在羅馬大競技場中央，雙手接過木劍。大劍插在旁邊，頭盔放在腳邊，花瓣落下來。"""
import sys, os; sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from story_lib import *
begin((.18, .46, .90), (.80, .90, .96), ((.66, .76, .96), .72), .85)
C = cam((0.05, -6.4, 1.30), (-0.30, 0.0, 1.42), 30, 6.5, .75)
A = arena(28, gain=1.05, emis=.25, ggain=1.45, drop=("Crowd_Near",))
load_people()
S = G["STORY"]
at, yaw = (1.30, 0, 0), -16
T, M, _ = person(S["story_receive"], at, yaw, PLAYER, ("Body", "armor_light"), 1)
a, b = T @ M["handslot.r"].translation, T @ M["handslot.l"].translation
y_ = (b - a).normalized(); z_ = (Vector((0, 0, 1)) - y_ * y_.z).normalized()
X = Matrix((y_.cross(z_), y_, z_)).transposed().to_4x4(); X.translation = a
X = X @ Matrix.Rotation(math.radians(35), 4, "Y")
# 木劍：整支都是淺色木頭
wood = tile("white", .5, (.62, .34, .14), .012, .20, vary=0, sat=.6)
bm = bmesh.new()
rows = [[bm.verts.new((x * h, y, z * t)) for x, z in ((-1, 0), (0, 1), (1, 0), (0, -1))] if h else [bm.verts.new((0, y, 0))] for y, h, t in ((.10, .070, .030), (.20, .078, .032), (.72, .074, .030), (.86, .052, .024), (.98, 0, 0))]
for p, q in zip(rows, rows[1:]):
    for k in range(4):
        bm.faces.new((p[k], p[(k + 1) % 4], q[(k + 1) % 4], q[k]) if len(q) > 1 else (p[k], p[(k + 1) % 4], q[0]))
mesh("rudis", bm, wood, X, idx=1)
block(.32, .065, .075, wood, X @ Matrix.Translation((0, .095, 0)), .005, .015, 1)
rod(X @ Vector((0, -.13, 0)), X @ Vector((0, .08, 0)), .026, wood, idx=1)
block(.095, .075, .095, wood, X @ Matrix.Translation((0, -.155, 0)), .005, .02, 1)


def prop(n, X):
    o = bpy.data.objects[n]
    me = o.data.copy(); me.materials.clear(); me.materials.append(team_mat("gear/gear", PLAYER))
    q = link(bpy.data.objects.new("prop", me)); q.matrix_world, q.pass_index = X @ YUP, 1
    c = [q.matrix_world @ v.co for v in me.vertices]
    print("dbg", n, [round(min(p[i] for p in c), 2) for i in range(3)], [round(max(p[i] for p in c), 2) for i in range(3)])
    return q


R = lambda d, x: Matrix.Rotation(math.radians(d), 4, x)
prop("sword_heavy", Matrix.Translation((2.62, .75, 1.18)) @ R(9, "Y") @ R(24, "Z") @ R(-90, "X"))
prop("helmet_wing", Matrix.Translation((.22, -.35, -.035)) @ R(12, "Z") @ R(90, "X"))
# 劍插進去翻起來的土
clod = tile("grey", .4, (.95, .46, .26), .015, .05, vary=.25)
for i in range(26):
    q, r, k = random.random() * 6.283, random.uniform(.10, .34), random.uniform(.05, .13)
    block(k * 1.4, k * 1.1, k, clod, Matrix.Translation((2.42 + math.cos(q) * r * 1.2, .76 + math.sin(q) * r * .8, k * .2)) @ R(random.random() * 360, "Z") @ R(random.uniform(-30, 30), "X"), .03, .02)
# 花瓣
cols = [tile("cloth", .3, tuple(lin(c)), 0, .25, sat=.1) for c in ((.95, .14, .12), (1, .90, .80), (1, .72, .16))]
for i in range(260):
    fly = random.random() < .62
    p = Vector((random.uniform(-5.5, 6.5), random.uniform(-2.0, 9), random.uniform(.3, 5.2) if fly else .025))
    s = random.uniform(.045, .078)
    bm = bmesh.new()
    g = [bm.verts.new(k) for k in ((-s, 0, 0), (-s * .3, -s * .6, s * .25), (s * .6, -s * .45, s * .3), (s, 0, .1 * s), (s * .5, s * .5, s * .3), (-s * .4, s * .55, s * .25))]
    bm.faces.new(g)
    mesh("petal", bm, cols[i % 3], Matrix.Translation(p) @ R(random.random() * 360, "Z") @ R(random.uniform(-75, 75) if fly else 0, "X"), True)
sun((.50, .55, -.67), 4.6, (1, .93, .74))
area((3.4, 2.6, 3.6), (1.3, 0, 1.4), 330, (1, .90, .62), 1.2)
area((-1.2, 2.4, 3.0), (1.3, 0, 1.4), 200, (.70, .84, 1), 1.2)
shot("free")
