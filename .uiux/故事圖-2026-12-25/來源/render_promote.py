"""升級：主角扛著大劍，走向更大的競技場大門。清晨，門裡透出光。"""
import sys, os; sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from story_lib import *
begin((.26, .50, .86), (.98, .86, .66), ((.66, .74, .95), .62), .8)
C = cam((0.1, -6.6, 1.05), (-0.75, 6.0, 2.85), 38, 8.6, 2.2)
Y, GX, GW, GH = 13.0, 2.6, 4.6, 4.2
WALLK, LIGHT = tile("plain", 2.2, (.62, .49, .40), .04, .04, vary=.26), tile("plain", 1.8, (.98, .92, .86), .04, .06, vary=.10)
DARK, GOLD, IRON = flat("dark", (.10, .06, .09)), tile("gold", .6, (1.1, 1, .9), .02, .12), tile("iron", .7, (.9, .95, 1.1), .02)
bpy.ops.mesh.primitive_plane_add(size=160)
bpy.context.object.data.materials.append(ground_mat(24, False, 1.35))
small = [(-15.2, 2.0, 2.3), (-10.9, 2.0, 2.3), (-6.6, 2.0, 2.3), (11.8, 2.0, 2.3), (16.1, 2.0, 2.3)]


def solid(x, z, hw):
    if abs(x - GX) < GW / 2 + .55 + hw and (z < GH or math.hypot(x - GX, z - GH) < GW / 2 + .55 + hw * .7):
        return False
    return not any(z > lv - .1 and abs(x - sx) < w / 2 + .5 + hw * .7 and (z - lv < h or math.hypot(x - sx, z - lv - h) < w / 2 + .5 + hw * .5) for lv in (0., 5.4) for sx, w, h in small)


z, row = 0., 0
while z < 12.0:  # 牆：一塊塊的厚石
    x = -21. + (row % 2) * .8
    while x < 22:
        w = random.uniform(1.3, 1.9)
        if solid(x + w / 2, z + .4, w / 2):
            block(w * .985, 1.2, .79, WALLK, Matrix.Translation((x + w / 2, Y + random.uniform(-.06, .06), z + .4)), .05, .07)
        x += w
    z += .80; row += 1
for x0, x1 in ((-22, GX - GW / 2 - .3), (GX + GW / 2 + .3, 23)):
    block(x1 - x0, .1, 12, DARK, Matrix.Translation(((x0 + x1) / 2, Y + .75, 6)), 0, .001)


def arch(x, y, z0, w, h, depth, n, big):
    """石柱加一圈楔形石，中間那塊最大"""
    r, th = w / 2, .95 if big else .62
    for sx in (-1, 1):
        k, st = 0., (.84 if big else .76)
        while k < h - .05:
            hh = min(st, h - k)
            block(th * .98, depth, hh * .985, LIGHT, Matrix.Translation((x + sx * (r + th / 2 - .04), y, z0 + k + hh / 2)), .03, .06)
            k += hh
    for k in range(n):
        a, key = math.pi * (k + .5) / n, k == n // 2
        ln = th * (1.35 if key else 1)
        X = Matrix.Translation((x + math.cos(a) * (r + ln / 2 - .05), y - (.14 if key else 0), z0 + h + math.sin(a) * (r + ln / 2 - .05))) @ Matrix.Rotation(-(a - math.pi / 2), 4, "Y")
        block(math.pi * (r + th * .45) / n * 1.02, depth * 1.04, ln, LIGHT, X, .03, .06)


arch(GX, Y - .35, 0, GW, GH, 1.9, 13, True)
for sx, w, h in small:
    arch(sx, Y - .12, 0, w, h, 1.35, 7, False); arch(sx, Y - .12, 5.4, w, h, 1.35, 7, False)
    block(w + 1.0, 1.7, .28, LIGHT, Matrix.Translation((sx, Y - .15, 5.42)), .02, .05)
for zz, d, hh in ((5.0, 1.75, .36), (10.75, 1.95, .48), (11.3, 2.3, .30)):
    x = -21.
    while x < 22:
        if zz > 6 or abs(x + 1.2 - GX) > GW / 2 + 1.3:
            block(2.38, d, hh, LIGHT, Matrix.Translation((x + 1.2, Y - .1, zz)), .02, .06)
        x += 2.4
flute = tile("flute", .9, (1.10, 1.05, .98), 0, .08, vary=0)
for x in (-17.35, -13.05, -8.75, -4.45, GX - GW / 2 - 1.45, GX + GW / 2 + 1.45, 9.65, 13.95, 18.25):
    r = .48 if abs(x - GX) < 4 else .36
    for z0, h_ in ((0., 4.8), (5.2, 5.3)):
        block(r * 2.9, r * 2.9, .36, LIGHT, Matrix.Translation((x, Y - .85, z0 + .18)), .02, .06)
        rod((x, Y - .85, z0 + .34), (x, Y - .85, z0 + h_ - .30), r, flute, r * .88, 18)
        block(r * 2.3, r * 2.3, .16, GOLD, Matrix.Translation((x, Y - .85, z0 + h_ - .40)), .01, .04)
        block(r * 2.9, r * 2.9, .32, LIGHT, Matrix.Translation((x, Y - .85, z0 + h_ - .16)), .02, .06)
# 大門上方的金紅花邊與盾牌
bm = bmesh.new(); uv = bm.loops.layers.uv.new()
for k in range(5):
    x0 = GX - 3.05 + k * 1.22
    f = bm.faces.new([bm.verts.new(q) for q in ((x0, Y - .72, 7.98), (x0 + 1.22, Y - .72, 7.98), (x0 + 1.22, Y - .72, 8.42), (x0, Y - .72, 8.42))])
    for lp, q in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        lp[uv].uv = q
mesh("key", bm, tile("key", uv=True, edge=0, emis=.12))
block(6.3, .5, .14, LIGHT, Matrix.Translation((GX, Y - .72, 7.92)), .01, .04); block(6.3, .5, .14, LIGHT, Matrix.Translation((GX, Y - .72, 8.48)), .01, .04)
# 吊起一半的鐵柵
for k in range(8):
    x = GX - GW / 2 + GW * (k + .5) / 8
    rod((x, Y + .45, GH + .75), (x, Y + .45, GH + 2.5), .07, IRON, n=8); rod((x, Y + .45, GH + .75), (x, Y + .45, GH + .38), .10, IRON, .0, n=8)
for zz in (GH + 1.05, GH + 1.75):
    block(GW, .16, .16, IRON, Matrix.Translation((GX, Y + .40, zz)), 0, .02)
arena(28, (GX, Y + 19.0, -.05), 1.15, .5, drop=("Crowd_Near", "Props", "Awning"), ground=False)
# 通往大門的石板路
pv = tile("grey", 1.0, (1.25, 1.12, 1.02), .03, .06, vary=.22)
y = -3.2
while y < Y + 4:
    x = -1.75 + random.uniform(-.2, .2)
    while x < 1.75:
        w = random.uniform(.7, 1.15)
        if random.random() > .16 + .5 * (abs(x + w / 2) > 1.5):
            px = GX - .72 + (y - 1.2) * .06 + x + w / 2
            block(w * .95, .80, .10, pv, Matrix.Translation((px, y, -.012)) @ Matrix.Rotation(random.uniform(-.05, .05), 4, "Z"), .025, .03)
        x += w
    y += .86
gm = tile("grey", .5, (1.1, 1, .95), .02, .05, vary=.3)
for _ in range(110):
    s = random.uniform(.03, .10); px, py = random.uniform(-9, 9), random.uniform(-4, 11)
    block(s * 1.6, s * 1.2, s, gm, Matrix.Translation((px, py, s * .25)) @ Matrix.Rotation(random.random() * 6, 4, "Z"), .02, .02)
for s in (-1, 1):
    x = GX + s * (GW / 2 + 1.45)
    banner((x, Y - 1.62, 10.0), 1.55, 3.7, 0, "laurel", 3 + s)
    # 火盆
    p = Vector((GX + s * (GW / 2 + 1.55), Y - 2.5, 0))
    block(.75, .75, .30, LIGHT, Matrix.Translation(p + Vector((0, 0, .15))), .02, .05); rod(p + Vector((0, 0, .28)), p + Vector((0, 0, 1.25)), .17, LIGHT, .13)
    rod(p + Vector((0, 0, 1.22)), p + Vector((0, 0, 1.62)), .18, IRON, .44, 14); rod(p + Vector((0, 0, 1.56)), p + Vector((0, 0, 1.66)), .47, GOLD, .47, 14)
    flame(p + Vector((0, 0, 1.72)), 2.1, light=90)
load_people()
S = G["STORY"]
for s in (-1, 1):
    T, M, _ = person(S["story_guard"], (GX + s * 2.25, Y - 2.3, 0), 10 * s, GUARD, ("Body", "Helmet", "Pauldron_L", "Pauldron_R"), 2)
    spear(T @ M["handslot.r"])
T, M, _ = person(S["story_march"], (1.55, 1.2, 0), 158, PLAYER, ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Sword"), 1)
for i, (p, x, y, yaw, hat) in enumerate(((VIC(.3), 7.6, 9.4, -62, True), (VIC(.6), 8.7, 8.6, -75, False), (("idle", 0), -2.9, 10.4, 52, True), (VIC(.1), -3.9, 9.7, 62, False), (VIC(.8), 9.7, 10.2, -60, True))):
    villager(i, p, (x, y, 0), yaw, .95, hat)
for i, (x, y, s, a) in enumerate(((1.35, .75, .8, .28), (1.95, .85, .7, .25), (1.7, 1.7, 1.2, .4))):
    puff((x, y, .12), s, (.93, .76, .54), a, i)
sun((-.55, .62, -.56), 3.6, (1, .90, .74))
area((-1.6, -4.6, 4.4), (1.55, 1.2, 1.3), 620, (1, .93, .84), 2)
l = area((GX, Y + 5.5, 4.6), (GX, Y - 6, .5), 3000, (1, .84, .55), 4.2)
area((4.2, 4.4, 3.4), (1.55, 1.2, 1.5), 420, (1, .82, .50), 1.2)
area((-1.5, 3.6, 3.0), (1.55, 1.2, 1.4), 200, (.62, .78, 1), 1.2)
shot("promote")
