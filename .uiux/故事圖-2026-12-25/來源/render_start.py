"""開場：主角雙手被綁，兩個守衛押進鄉下沙坑，傍晚逆光。"""
import sys, os; sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from story_lib import *
begin((.30, .27, .52), (1.0, .64, .30), ((.62, .56, .80), .60), .75)
C = cam((0.15, -3.6, 1.15), (-0.72, 4.0, 1.70), 31, 6.9, 1.7)
A = arena(16, gain=1.05, ggain=1.25, drop=("Crowd_Far", "Crowd_Left", "Crowd_Right", "Crowd_Near"))
# 門板拿掉，換成往裡推開的兩扇
inside = lambda a, b: a[0] > -1.74 and b[0] < 1.74 and b[2] < 2.0 and a[1] > 8.5 and not (b[2] < .7 and a[2] < .01)
cut(A["Gate"], lambda a, b: not (inside(a, b) or (a[1] > 8.6 and b[1] < 8.85 and a[2] > 1.7 and b[2] < 2.3 and abs(a[0]) < 1.4)))
plank, iron = tile("bark", 1.1, (1.25, 1.15, 1.05), .02), tile("iron", .7, (1.3, 1.35, 1.5), .02)
for sx in (-1, 1):
    h, d = Vector((1.60 * sx, 8.50, 0)), Vector((.80 * sx, -.60, 0)).normalized()
    yaw = math.atan2(d.y, d.x)
    for k in range(4):
        z = 1.95 + .16 * math.sin(k * 4 + sx)
        block(.33, .13, z, plank, Matrix.Translation(h + d * (.18 + .36 * k) + Vector((0, 0, z / 2 + .06))) @ Matrix.Rotation(yaw, 4, "Z"), .04, .03)
    for z in (.55, 1.5):
        block(1.5, .07, .16, iron, Matrix.Translation(h + d * .74 + Vector((-.10 * sx * abs(d.y), -.10 * abs(d.x), z))) @ Matrix.Rotation(yaw, 4, "Z"), .01, .02)
load_people()
S = G["STORY"]
at = (1.15, 3.0, 0)
# 兩隻手腕併在肚子前面
S["story_captive"] = dict(S["story_captive"], hd=(4, 13, 0), s=G["S"](-7.5, .56, .93, -4, 70, "h", 0, (.075, -.555, .93), (.07, -.34, .94)))
T, M, _ = person(S["story_captive"], at, -14, PLAYER, ("Body", "pauldron_rookie"), 1)
# 兩個手腕繞在一起的粗麻繩，一頭牽在後面守衛手裡
hemp = tile("hemp", .16, (1.0, .86, .68), 0, .14, vary=0, sat=.75)
wr, wl = T @ M["wrist.r"].translation, T @ M["wrist.l"].translation
hr, hl = T @ M["hand.r"].translation, T @ M["hand.l"].translation
gd = ("Body", "Helmet", "Pauldron_L", "Pauldron_R")
T1, M1, _ = person(S["story_guard"], (2.80, 4.2, 0), -24, GUARD, gd, 2)
spear(T1 @ M1["handslot.r"])
T2, M2, _ = person(S["story_guard"], (-.55, 5.0, 0), 12, GUARD, gd, 2)
spear(T2 @ M2["handslot.r"])
er, el = T @ M["lowerarm.r"].translation, T @ M["lowerarm.l"].translation
c, d = (wr + wl) / 2, ((hr + hl) / 2 - (er + el) / 2).normalized()
side = (wl - wr); side = (side - d * side.dot(d)).normalized()
X = Matrix((side, d, side.cross(d))).transposed().to_4x4(); X.translation = c + d * .012
w = (wl - wr).length / 2 + .076
for k in range(2):
    rope([X @ Vector((math.cos(q) * w, (k - .5) * .043 + .012 * math.sin(q * 2 + k), math.sin(q) * .090)) for q in [i / 32 * 6.2832 for i in range(33)]], .023, hemp)
# 再橫著繞過兩個拳頭前面，正面才看得出手被綁住
hc, up = (hr + hl) / 2 + (T.to_3x3() @ Vector((0, -.045, 0))), Vector((0, 0, 1))
fw = side.cross(up).normalized()
for k in range(3):
    rope([hc + side * math.cos(q) * ((hl - hr).length / 2 + .095) + fw * math.sin(q) * .118 + up * ((k - 1) * .042 + .010 * math.sin(q * 2 + k)) for q in [i / 40 * 6.2832 for i in range(41)]], .022, hemp)
gh = T1 @ M1["handslot.l"].translation
rope(hang(X @ Vector((w, 0, 0)), gh, .22), .022, hemp)
coil(Matrix.Translation(gh) @ (T1 @ M1["handslot.l"]).to_3x3().to_4x4(), .062, 2, .022, hemp, 2)
# 牆外看熱鬧的人
for i, (p, x, y, yaw, hat) in enumerate(((VIC(.3), -5.0, 9.4, 28, True), (VIC(.85), -4.25, 9.6, 20, False), (VIC(.6), -6.6, 8.7, 40, True), (VIC(.1), 5.75, 9.0, -28, True), ("a", 4.3, 9.9, -22, True), (VIC(.45), -2.9, 10.4, 12, False))):
    villager(i, ("idle", 0) if p == "a" else p, (x, y, .55), yaw, .92, hat)
for i, (x, y, s, a) in enumerate(((.85, 3.5, 1.3, .55), (1.5, 3.6, 1.1, .5), (1.2, 2.72, .9, .35), (2.6, 4.7, 1.1, .5), (3.1, 4.6, 1.0, .4), (-.7, 5.4, 1.0, .35))):
    puff((x, y, .16), s, (.90, .62, .40), a, i)
sun((.42, -.80, -.40), 5.0, (1, .72, .42))
area((-1.8, -1.6, 3.4), (1.15, 3.0, 1.3), 400, (1, .93, .84), 2)
area((3.6, 6.6, 3.6), (1.15, 3.0, 1.5), 420, (1, .66, .30), 1.2)
area((-1.4, 6.0, 3.2), (1.15, 3.0, 1.5), 260, (1, .62, .34), 1.2)
shot("start")
