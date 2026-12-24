"""第四步：做動作並匯出 glb。

每段動作只寫幾個關鍵姿勢（髖、脊椎、胸、頭、雙腳、劍的位置與方向），
中間用不會衝過頭的曲線補；手臂和腿用反向運動解出來，所以兩隻手永遠握在劍柄上。

用法：blender --background --python 4_anim.py [-- noexport]
"""
import os
import sys
import math
import bpy
from mathutils import Vector, Matrix, Quaternion
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from bl_util import image, extern_images

FPS = 30
bpy.ops.wm.open_mainfile(filepath=WORK + "/model.blend")
rig = bpy.data.objects["GladiatorRig"]
scene = bpy.context.scene
scene.render.fps = FPS
REST = {b.name: b.matrix_local.copy() for b in rig.data.bones}
PARENT = {b.name: (b.parent.name if b.parent else None) for b in rig.data.bones}
ORDER = [b.name for b in rig.data.bones]
Vv = lambda a: Vector([float(x) for x in a])
D2R = math.radians


def rot(yaw=0, pitch=0, roll=0):
    """yaw 正＝轉向自己的左邊；pitch 正＝往前彎；roll 正＝往自己的左邊倒"""
    return (Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pitch)) @ Quaternion((0, 1, 0), D2R(roll)))


def dirv(az, el):
    a, e = D2R(az), D2R(el)
    return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


def S(gaz, r, h, az, el, edge="h", lh=1.0, lpos=None, lhd=None):
    """劍：握把在方位 gaz、離身體中線 r、高 h；劍尖指向方位 az、仰角 el；edge＝刃朝哪"""
    g = Vector((math.sin(D2R(gaz)) * r, -math.cos(D2R(gaz)) * r, h))
    d = dirv(az, el)
    if edge == "h":
        e = Vector((0, 0, 1)).cross(d)
    elif edge == "v":
        e = dirv(az, el - 90)
    else:
        e = Vector(edge)
    e = (e - d * e.dot(d)).normalized()
    m = Matrix((e, d, e.cross(d))).transposed()  # X=刃 Y=劍尖 Z=厚度
    return dict(g=g, q=m.to_quaternion(), lh=lh, lpos=Vector(lpos) if lpos else None, lhd=Vector(lhd).normalized() if lhd else None)


STANCE = dict(hip=(0, 0.02, -0.075), hr=(-18, 6, 0), sp=(4, 4, 0), ch=(6, 6, 0), hd=(8, -13, 0),
              fl=(0.06, -0.15, 0, 8, 0), fr=(-0.06, 0.17, 0, -34, 0),
              s=S(-14, 0.36, 1.06, 44, 42, "h"))


def K(t, **kw):
    d = dict(STANCE)
    d.update(kw)
    d["t"] = t
    return d


CH = ["hip", "hr", "sp", "ch", "hd", "fl", "fr"]
CLIPS = {}

# ---- 待機：呼吸 ----
CLIPS["idle"] = dict(n=60, loop=True, keys=[
    K(0),
    K(0.5, hip=(0.004, 0.022, -0.098), sp=(4, 6, 0), ch=(6, 8, 0), hd=(8, -15, 0), s=S(-14, 0.37, 1.035, 44, 39, "h")),
    K(1.0)])

# ---- 普攻一：右往左橫掃 ----
CLIPS["attack_1"] = dict(n=15, keys=[
    K(0),
    K(0.22, hip=(-0.05, 0.06, -0.10), hr=(-42, 4, 0), sp=(-14, 4, 0), ch=(-22, 2, 4), hd=(52, 4, 0),
      s=S(-72, 0.40, 1.34, -128, 24, "h"), fl=(0.05, -0.12, 0.0, 0, 0)),
    K(0.36, hip=(0.0, -0.10, -0.13), hr=(-8, 8, 0), sp=(0, 6, 0), ch=(2, 8, 0), hd=(6, 6, 0),
      s=S(-34, 0.50, 1.20, -44, 6, "h"), fl=(0.08, -0.36, 0.05, 6, -10)),
    K(0.48, hip=(0.03, -0.18, -0.15), hr=(24, 9, 0), sp=(10, 6, 0), ch=(16, 8, 0), hd=(-22, 6, 0),
      s=S(16, 0.52, 1.14, 48, 0, "h"), fl=(0.08, -0.46, 0, 10, 0), fr=(-0.06, 0.20, 0.02, -40, 26)),
    K(0.62, hip=(0.04, -0.19, -0.15), hr=(38, 8, 0), sp=(12, 5, 0), ch=(24, 6, 0), hd=(-42, 6, 0),
      s=S(52, 0.42, 1.18, 126, 8, "h"), fl=(0.08, -0.46, 0, 12, 0), fr=(-0.06, 0.20, 0.03, -36, 34)),
    K(0.78, hip=(0.03, -0.14, -0.13), hr=(26, 7, 0), sp=(8, 5, 0), ch=(16, 6, 0), hd=(-28, 4, 0),
      s=S(34, 0.47, 1.10, 92, 18, "h"), fl=(0.08, -0.38, 0.03, 10, 0)),
    K(1.0)])

# ---- 普攻二：左往右反掃 ----
CLIPS["attack_2"] = dict(n=15, keys=[
    K(0),
    K(0.20, hip=(0.05, 0.02, -0.11), hr=(28, 5, 0), sp=(12, 5, 0), ch=(24, 4, -3), hd=(-44, 4, 0),
      s=S(58, 0.40, 1.24, 132, 18, (0, 0, -1)), fr=(-0.06, 0.17, 0, -30, 12)),
    K(0.36, hip=(0.02, -0.10, -0.13), hr=(4, 9, 0), sp=(4, 6, 0), ch=(4, 8, 0), hd=(-6, 6, 0),
      s=S(22, 0.50, 1.20, 40, 4, (-1, -0.8, 0)), fl=(0.06, -0.24, 0.02, 4, 0), fr=(-0.06, -0.02, 0.08, -10, 10)),
    K(0.48, hip=(-0.03, -0.18, -0.15), hr=(-24, 9, 0), sp=(-8, 6, 0), ch=(-14, 8, 0), hd=(24, 6, 0),
      s=S(-24, 0.52, 1.14, -52, 0, (-0.6, 0.8, 0)), fl=(0.06, -0.02, 0.0, 20, 22), fr=(-0.10, -0.40, 0, -14, 0)),
    K(0.62, hip=(-0.05, -0.18, -0.15), hr=(-40, 8, 0), sp=(-12, 5, 0), ch=(-22, 6, 0), hd=(46, 6, 0),
      s=S(-62, 0.46, 1.16, -116, 8, (0.8, 0.6, 0)), fl=(0.06, -0.02, 0.0, 20, 30), fr=(-0.10, -0.40, 0, -16, 0)),
    K(0.80, hip=(-0.03, -0.10, -0.12), hr=(-30, 7, 0), sp=(-6, 5, 0), ch=(-10, 6, 0), hd=(30, 4, 0),
      s=S(-50, 0.40, 1.14, -70, 30, "h"), fl=(0.06, -0.10, 0.03, 14, 10), fr=(-0.08, -0.12, 0.05, -24, 0)),
    K(1.0)])

# ---- 普攻三：右上往左下斜劈 ----
CLIPS["attack_3"] = dict(n=20, keys=[
    K(0),
    # 先把劍豎起來再往後舉，不然會從左肩和頭盔中間穿過去
    K(0.12, hip=(-0.01, 0.06, -0.07), hr=(-27, 1, 0), sp=(-2, -1, 0), ch=(-5, -2, 3), hd=(26, -4, 0),
      s=S(-22, 0.42, 1.44, 10, 78, (0.7, -0.7, 0)), fl=(0.06, -0.13, 0.03, 4, -4)),
    K(0.25, hip=(-0.03, 0.10, -0.06), hr=(-36, -4, 0), sp=(-8, -6, 0), ch=(-16, -10, 6), hd=(44, 4, 0),
      s=S(-34, 0.24, 1.84, -164, 38, "v"), fl=(0.06, -0.10, 0.06, 0, -8)),
    K(0.34, hip=(-0.02, -0.02, -0.08), hr=(-22, 2, 0), sp=(-4, 2, 0), ch=(-8, 0, 4), hd=(26, 6, 0),
      s=S(-22, 0.40, 1.86, -30, 66, "v"), fl=(0.07, -0.34, 0.08, 4, -12)),
    K(0.42, hip=(0.02, -0.18, -0.20), hr=(4, 16, 0), sp=(4, 12, 0), ch=(4, 14, 0), hd=(-6, -10, 0),
      s=S(6, 0.60, 1.06, 10, -14, "v"), fl=(0.08, -0.52, 0, 8, 0), fr=(-0.06, 0.20, 0.03, -36, 34)),
    K(0.52, hip=(0.03, -0.20, -0.25), hr=(14, 20, 0), sp=(6, 14, 0), ch=(8, 16, 0), hd=(-18, -18, 0),
      s=S(20, 0.52, 0.76, 24, -24, "v"), fl=(0.08, -0.52, 0, 10, 0), fr=(-0.06, 0.20, 0.04, -36, 40)),
    K(0.68, hip=(0.03, -0.19, -0.23), hr=(12, 18, 0), sp=(6, 12, 0), ch=(8, 14, 0), hd=(-16, -14, 0),
      s=S(18, 0.52, 0.80, 24, -22, "v"), fl=(0.08, -0.50, 0, 10, 0), fr=(-0.06, 0.20, 0.04, -36, 38)),
    K(1.0)])

# ---- 跳劈 ----
OVER = S(-4, 0.22, 2.06, 180, 41, "v")
CLIPS["leap_start"] = dict(n=6, keys=[
    K(0),
    K(0.55, hip=(0, 0.06, -0.30), hr=(-12, 26, 0), sp=(0, 14, 0), ch=(-4, 8, 0), hd=(8, -24, 0),
      s=S(-24, 0.60, 1.14, 26, 66, "h"), fl=(0.04, -0.12, 0, 6, 0), fr=(-0.04, 0.12, 0, -20, 12)),
    K(0.80, hip=(0, 0.0, -0.10), hr=(-9, 14, 0), sp=(0, 3, 0), ch=(-3, -2, 0), hd=(7, -8, 0),
      s=S(-14, 0.54, 1.74, 10, 84, (0.35, -0.9, 0)), fl=(0.035, -0.09, 0.04, 5, 14), fr=(-0.035, 0.15, 0.01, -14, 32)),
    K(1.0, hip=(0, -0.05, 0.06), hr=(-6, 2, 0), sp=(0, -8, 0), ch=(-2, -12, 0), hd=(6, 6, 0), s=OVER,
      fl=(0.03, -0.06, 0.10, 4, 30), fr=(-0.03, 0.18, 0.02, -8, 52))])
AIR = dict(hip=(0, -0.02, 0.10), hr=(-4, -6, 0), sp=(0, -10, 0), ch=(0, -14, 0), hd=(4, 16, 0), s=OVER,
           fl=(0.05, -0.26, 0.46, 4, 34), fr=(-0.04, 0.36, 0.34, -6, 62))
CLIPS["leap_air"] = dict(n=12, loop=True, keys=[
    K(0, **AIR),
    K(0.5, **dict(AIR, hip=(0, -0.02, 0.115), ch=(0, -17, 0), s=S(-4, 0.21, 2.07, 180, 36, "v"),
                  fr=(-0.04, 0.38, 0.37, -6, 66))),
    K(1.0, **AIR)])
SLAM = dict(hip=(0.02, -0.16, -0.40), hr=(4, 34, 0), sp=(2, 18, 0), ch=(2, 18, 0), hd=(-4, -36, 0),
            s=S(4, 0.74, 0.50, 4, -15, "v"), fl=(0.10, -0.46, 0, 12, 0), fr=(-0.10, 0.34, 0.05, -22, 48))
CLIPS["leap_slam"] = dict(n=18, keys=[
    K(0, **AIR),
    K(0.056, hip=(0, -0.07, -0.03), hr=(0, 6, 0), sp=(0, 0, 0), ch=(0, -4, 0), hd=(0, 4, 0), s=S(0, 0.46, 1.98, 0, 84, "v"),
      fl=(0.07, -0.36, 0.22, 7, 12), fr=(-0.07, 0.32, 0.20, -12, 48)),
    K(0.111, hip=(0.01, -0.12, -0.20), hr=(2, 20, 0), sp=(1, 10, 0), ch=(1, 9, 0), hd=(-2, -14, 0), s=S(2, 0.70, 1.34, 2, 30, "v"),
      fl=(0.095, -0.44, 0.04, 10, 0), fr=(-0.095, 0.32, 0.08, -19, 44)),
    K(0.165, **SLAM),
    K(0.25, **dict(SLAM, hip=(0.02, -0.15, -0.375), s=S(4, 0.74, 0.54, 4, -14, "v"))),
    K(0.52, **dict(SLAM, hip=(0.02, -0.15, -0.36), s=S(4, 0.73, 0.55, 4, -15, "v"))),
    K(0.78, hip=(0, -0.05, -0.16), hr=(-8, 14, 0), sp=(2, 8, 0), ch=(4, 8, 0), hd=(4, -8, 0),
      s=S(-4, 0.48, 0.92, 24, 14, "v"), fl=(0.08, -0.30, 0.03, 10, 0), fr=(-0.08, 0.24, 0.02, -28, 20)),
    K(1.0)])

# ---- 受擊 ----
CLIPS["hit"] = dict(n=10, keys=[
    K(0),
    K(0.28, hip=(-0.02, 0.15, -0.12), hr=(-28, -12, 0), sp=(-4, -12, 4), ch=(-10, -14, 6), hd=(16, -20, 8),
      s=S(-14, 0.24, 1.24, 30, 66, "h"), fl=(0.06, -0.10, 0.04, 8, -14), fr=(-0.06, 0.26, 0, -34, 0)),
    K(0.55, hip=(-0.01, 0.11, -0.13), hr=(-24, -2, 0), sp=(0, -4, 2), ch=(-2, -4, 2), hd=(10, 2, 0),
      s=S(-18, 0.32, 1.12, 38, 52, "h"), fr=(-0.06, 0.24, 0, -34, 0)),
    K(1.0)])

# ---- 倒地：往後倒，手攤開，劍還在右手 ----
DOWN = dict(hip=(0.02, 0.30, -0.795), hr=(-6, -88, 0), sp=(0, 2, 0), ch=(0, 3, 0), hd=(14, 2, 0),
            fl=(0.12, -0.50, 0.02, 24, -38), fr=(-0.10, -0.34, 0.0, -20, -4))
Gd = dict(g=Vector((-0.62, 0.74, 0.10)), q=S(0, 0, 0, -118, 1, (0.4, -0.7, 0.0)).get("q"), lh=0.0, lpos=Vector((0.74, 0.86, 0.09)))
CLIPS["death"] = dict(n=36, keys=[
    K(0),
    K(0.14, hip=(-0.02, 0.14, -0.10), hr=(-24, -14, 0), sp=(-4, -12, 0), ch=(-6, -16, 4), hd=(10, -22, 0),
      s=S(-34, 0.32, 1.24, 6, 60, "h", 0.3, (0.44, -0.30, 1.24)), fr=(-0.06, 0.26, 0.0, -34, 0)),
    K(0.34, hip=(0.0, 0.20, -0.36), hr=(-14, -22, 0), sp=(0, -4, 0), ch=(0, 4, 0), hd=(4, 14, 0),
      s=S(-58, 0.60, 0.92, -60, 20, "h", 0, (0.56, -0.10, 0.92)), fl=(0.08, -0.22, 0.0, 12, 0), fr=(-0.08, 0.02, 0.0, -24, 0)),
    K(0.56, **dict(DOWN, hip=(0.01, 0.30, -0.70), hr=(-8, -66, 0), ch=(0, 12, 0), hd=(8, 26, 0),
                   s=dict(g=Vector((-0.66, 0.42, 0.52)), q=S(0, 0, 0, -88, 6, "h")["q"], lh=0.0, lpos=Vector((0.74, 0.50, 0.50))))),
    K(0.68, **dict(DOWN, s=Gd)),
    K(0.76, **dict(DOWN, hip=(0.02, 0.30, -0.770), fl=(0.12, -0.50, 0.06, 24, -44), s=Gd)),
    K(0.86, **dict(DOWN, s=Gd)),
    K(1.0, **dict(DOWN, s=Gd))])

# ---- 勝利：右手舉劍，左拳握在腰邊 ----
V0 = dict(hip=(0.02, 0.0, -0.02), hr=(-8, -3, 0), sp=(0, -5, 0), ch=(-4, -8, 3), hd=(10, -10, 0),
          fl=(0.09, -0.08, 0, 14, 0), fr=(-0.09, 0.06, 0, -26, 0),
          s=S(-72, 0.44, 1.98, -62, 78, "h", 0, (0.46, -0.22, 1.12)))
CLIPS["victory"] = dict(n=60, loop=True, keys=[
    K(0, **V0),
    K(0.18, **dict(V0, hip=(0.02, 0.0, -0.07), ch=(-6, 0, 2), hd=(10, 0, 0), s=S(-70, 0.47, 1.84, -60, 66, "h", 0, (0.47, -0.24, 1.08)))),
    K(0.32, **dict(V0, hip=(0.02, 0.0, 0.0), ch=(-2, -13, 4), hd=(8, -18, 0), s=S(-72, 0.42, 2.04, -70, 84, "h", 0, (0.46, -0.20, 1.15)))),
    K(0.60, **dict(V0, s=S(-72, 0.43, 2.0, -66, 80, "h", 0, (0.46, -0.22, 1.13)))),
    K(1.0, **V0)])

# ---- 故事圖用的定格姿勢：只留在 anim.blend，不匯出到遊戲 ----
STORY = dict(
    # 雙手被綁在身前，低著頭走
    story_captive=dict(hip=(0.01, 0.0, -0.05), hr=(4, 6, 1), sp=(-3, 9, 0), ch=(-5, 12, 0), hd=(4, 16, 0),
                       fl=(0.0, -0.30, 0.0, 4, -12), fr=(0.0, 0.32, 0.0, -6, 34), s=S(0, 0.36, 0.95, -86, 6, "h", 1)),
    # 押送的人：右手拄長矛，左手往前指
    story_guard=dict(hip=(0, 0, -0.03), hr=(-6, 2, 0), sp=(2, 2, 0), ch=(4, 2, 0), hd=(6, -4, 0),
                     fl=(0.04, -0.20, 0, 8, -6), fr=(-0.04, 0.18, 0, -22, 16), s=S(-58, 0.46, 1.16, 0, 88, (1, 0, 0), 0, (0.40, -0.58, 1.26))),
    # 扛著劍往前走
    story_march=dict(hip=(0.01, -0.04, -0.045), hr=(-8, 5, 1), sp=(4, 2, 0), ch=(8, 0, 0), hd=(2, -10, 0),
                     fl=(0.0, 0.32, 0.0, 5, 38), fr=(0.0, -0.34, 0.0, -5, -14), s=S(-42, 0.36, 1.36, -166, 46, (-0.9, 0.3, 0.2), 0, (0.52, -0.20, 0.90))),
    # 兩手掌心朝上托著木劍
    story_receive=dict(hip=(0, 0.0, -0.03), hr=(-4, 0, 0), sp=(1, -2, 0), ch=(2, -4, 0), hd=(2, 14, 0),
                       fl=(0.03, -0.12, 0, 12, 0), fr=(-0.03, 0.10, 0, -20, 0),
                       s=S(-29, 0.50, 1.22, -90, 0, (0, 0, 1), 0, (0.25, -0.44, 1.22), (1, 0, 0))),
)
for _k, _p in STORY.items():
    CLIPS[_k] = dict(n=1, keys=[K(0, **_p), K(1, **_p)])


# ================= 跑（用算的） =================
def run_pose(u):
    a = 2 * math.pi * u

    def foot(ph, x, yaw):
        w = (u + ph) % 1.0
        if w < 0.40:  # 著地：從前面滑到後面
            k = w / 0.40
            y = -0.34 + 0.74 * k
            zz = 0.0
            pit = -14 * (1 - k * 3.4) if k < 0.3 else 44 * max(0, (k - 0.55) / 0.45) ** 1.3
        else:
            k = (w - 0.40) / 0.60
            y = 0.40 - 0.80 * (k * k * (3 - 2 * k)) + 0.06 * math.sin(k * math.pi * 2) * 0.5 + 0.06 * k
            zz = 0.40 * math.sin(math.pi * min(1, k * 1.08)) ** 1.1 * (1 - 0.45 * k)
            pit = 44 + 34 * math.sin(k * math.pi) - 58 * k
        return (x, y, zz, yaw, pit)
    bob = 0.040 * math.cos(2 * a + 0.6)
    tw = math.sin(a + 0.5)  # 左腳往前的時候骨盆轉
    d = dict(hip=(0.012 * math.sin(a), -0.06, -0.075 + bob), hr=(-8 + 9 * tw, 17, 2.5 * math.sin(a)),
             sp=(-5 * tw, 5, 0), ch=(-6 - 11 * tw, 7, 0), hd=(12 + 9 * tw, -26, 0),
             fl=foot(0.25, -0.03, 2), fr=foot(0.75, 0.03, -2))
    d["s"] = S(-62 - 5 * tw, 0.42 + 0.015 * tw, 1.02 + bob * 0.6 + 0.015 * tw, -152 - 4 * tw, -9 + 3 * math.cos(2 * a), "h")
    return d


# ================= 補間 =================
def pchip(ts, ys, t, loop):
    n = len(ts)
    if t <= ts[0]:
        return ys[0]
    if t >= ts[-1]:
        return ys[-1]
    h = [ts[i + 1] - ts[i] for i in range(n - 1)]
    dl = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    for i in range(1, n - 1):
        if dl[i - 1] * dl[i] > 0:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / dl[i - 1] + w2 / dl[i])
    i = max(j for j in range(n - 1) if ts[j] <= t)
    s = (t - ts[i]) / h[i]
    return ((2 * s ** 3 - 3 * s ** 2 + 1) * ys[i] + (s ** 3 - 2 * s ** 2 + s) * h[i] * m[i]
            + (-2 * s ** 3 + 3 * s ** 2) * ys[i + 1] + (s ** 3 - s ** 2) * h[i] * m[i + 1])


def sample(clip, u):
    ks = clip["keys"]
    ts = [k["t"] for k in ks]
    out = {}
    for c in CH:
        out[c] = tuple(pchip(ts, [k[c][i] for k in ks], u, False) for i in range(len(ks[0][c])))
    qs = []
    for k in ks:
        q = k["s"]["q"].copy()
        if qs and q.dot(qs[-1]) < 0:
            q.negate()
        qs.append(q)
    q = Quaternion([pchip(ts, [a[i] for a in qs], u, False) for i in range(4)])
    q.normalize()
    g = Vector([pchip(ts, [k["s"]["g"][i] for k in ks], u, False) for i in range(3)])
    lh = pchip(ts, [k["s"]["lh"] for k in ks], u, False)
    lp = [k["s"]["lpos"] or Vector((0.3, -0.3, 1.0)) for k in ks]
    lp = Vector([pchip(ts, [p[i] for p in lp], u, False) for i in range(3)])
    out["s"] = dict(g=g, q=q, lh=lh, lpos=lp, lhd=ks[0]["s"].get("lhd"))
    return out


# ================= 解姿勢 =================
HD, HH, HP = Vv(HAND_D), Vv(HAND_H), Vv(HAND_P)
MIR = lambda a: Vector((-a.x, a.y, a.z))
WARN = {}
SOLE = {}  # 腳底的點（{".l": [(骨頭, 靜止位置)]}），解腳的時候量有沒有陷進地面。讀完模型才填


def frame_from(d_, h_, side):
    """手的朝向：d 前臂方向、h 握把方向 -> 相對靜止姿勢的旋轉"""
    d0, h0 = (HD, HH) if side == ".l" else (MIR(HD), MIR(HH))
    A = Matrix((d0, h0, d0.cross(h0))).transposed()
    B = Matrix((d_, h_, d_.cross(h_))).transposed()
    return (B @ A.transposed()).to_quaternion()


def two_bone(a, t, l1, l2, pole):
    d = t - a
    L = d.length
    Lm = min(L, (l1 + l2) * 0.9985)
    d.normalize()
    t2 = a + d * Lm
    c = (l1 * l1 + Lm * Lm - l2 * l2) / (2 * Lm)
    h = math.sqrt(max(0, l1 * l1 - c * c))
    p = pole - d * pole.dot(d)
    p.normalize()
    return a + d * c + p * h, t2, L - Lm


def align(rest_dir, new_dir, rest_side, new_side):
    """把靜止方向轉到新方向，並讓側向（關節彎的平面）跟著"""
    def fr(d, s):
        d = d.normalized()
        s = (s - d * s.dot(d)).normalized()
        return Matrix((d, s, d.cross(s))).transposed()
    return (fr(new_dir, new_side) @ fr(rest_dir, rest_side).transposed()).to_quaternion()


def solve(p, clip, fi):
    M = {}

    def place(name, q, head=None):
        """q 是相對靜止姿勢的整體旋轉；head 沒給就跟著父骨頭"""
        r = REST[name]
        if head is None:
            par = PARENT[name]
            head = M[par] @ REST[par].inverted() @ r.translation
        M[name] = Matrix.Translation(head) @ q.to_matrix().to_4x4() @ r.to_3x3().to_4x4()

    I = Quaternion()
    place("root", I, Vector((0, 0, 0)))
    qh = rot(*p["hr"])
    place("hips", qh, Vv(HIPS) + Vector(p["hip"]))
    qs = qh @ rot(*p["sp"])
    place("spine", qs)
    qc = qs @ rot(*p["ch"])
    place("chest", qc)
    place("head", qc @ rot(*p["hd"]))
    s = p["s"]
    g, q = s["g"], s["q"]
    sd = q @ Vector((0, 1, 0))
    if s["lh"] > 0.999 or s["lh"] > 0:
        pass
    chest_d = lambda a: qc @ a
    for side, sx in ((".r", -1), (".l", 1)):
        f = (lambda a: Vv(a)) if sx > 0 else (lambda a: MIR(Vv(a)))
        l1 = (Vv(ELBOW) - Vv(UPPERARM)).length
        l2 = (Vv(WRIST) - Vv(ELBOW)).length
        best = None
        cands = [None] if side == ".r" else [0.25, 0.235, 0.22, 0.205, 0.19, 0.265, 0.28]
        for sl in cands:
            if side == ".r":
                grip, hdl = g, sd
            else:
                on = g - sd * sl
                w = s["lh"]
                grip = on.lerp(s["lpos"] or on, 1 - w)
                hdl = sd if w > 0.5 else s.get("lhd") or (chest_d(Vector((-0.35, -0.55, 0.75)))).normalized()
            # 肩膀：手舉高時鎖骨跟著抬
            sh_rest = M["chest"] @ REST["chest"].inverted() @ REST["shoulder" + side].translation
            up = (qc.inverted() @ (grip - (M["chest"] @ REST["chest"].inverted() @ f(UPPERARM)))).z
            fw = (qc.inverted() @ (grip - (M["chest"] @ REST["chest"].inverted() @ f(UPPERARM)))).y
            lift = 32 * max(0, min(1, (up + 0.12) / 0.6))
            fwd = 16 * max(0, min(1, (-fw - 0.15) / 0.4))
            q_sh = qc @ Quaternion((0, 1, 0), D2R(-lift * sx)) @ Quaternion((0, 0, 1), D2R(-fwd * sx))
            a = sh_rest + q_sh @ (f(UPPERARM) - f(SHOULDER_IN))
            pole = chest_d(Vector((0.75 * sx, 0.35, -0.62 + 0.55 * max(0, min(1, up / 0.5)))))
            fd = (grip - a).normalized()
            for _ in range(6):
                d0 = fd - hdl * fd.dot(hdl)
                if d0.length < 1e-3:
                    d0 = chest_d(Vector((0, -1, 0)))
                    d0 = d0 - hdl * d0.dot(hdl)
                d0.normalize()
                beta = d0.angle(fd)
                tau = min(D2R(38), beta * 0.55)
                axis = d0.cross(fd)
                if axis.length > 1e-5:
                    qt = Quaternion(axis.normalized(), tau)
                else:
                    qt = Quaternion()
                hd_, hh_ = qt @ d0, qt @ hdl
                q_hand = frame_from(hd_, hh_, side)
                wrist = grip - q_hand @ (f(GRIP) - f(WRIST))
                e, wr, miss = two_bone(a, wrist, l1, l2, pole)
                fd = (wr - e).normalized()
            if best is None or miss < best[0] - 0.004:
                best = (miss, q_sh, a, e, wr, q_hand, hdl, sl, D2R(0) + beta - tau)
        miss, q_sh, a, e, wr, q_hand, hdl, sl, bend = best
        key = "%s%s" % (clip, side)
        if miss > 0.02:
            WARN[key] = max(WARN.get(key, 0), miss)
        place("shoulder" + side, q_sh)
        # 上臂、前臂：彎曲平面對齊
        rd1, rd2 = f(ELBOW) - f(UPPERARM), f(WRIST) - f(ELBOW)
        nr = chest_d(Vector((0, 1, 0)))
        bend_n = (e - a).cross(wr - e)
        if bend_n.length < 1e-4:
            bend_n = pole.cross(wr - a) * -1
        bend_n.normalize()
        # 靜止時手肘彎曲面的法線：手往前收，左手法線朝下偏後
        rest_n = rd1.cross(rd1.cross(Vector((0, 1, 0)))).normalized()
        rest_n = Vector((0, 1, 0)).cross(rd1).normalized()
        rest_n = rest_n if rest_n.dot(rd1.cross(Vector((0, -1, 0)))) > 0 else -rest_n
        q_ua = align(rd1, e - a, rest_n, bend_n)
        place("upperarm" + side, q_ua, a)
        q_la0 = align(rd2, wr - e, rest_n, bend_n)
        # 前臂跟著手掌轉一半，手腕才不會擰成麻花
        hx = (q_la0.inverted() @ q_hand)
        ax_ = rd2.normalized()
        tw = 2 * math.atan2(hx.x * ax_.x + hx.y * ax_.y + hx.z * ax_.z, hx.w)
        tw = (tw + math.pi) % (2 * math.pi) - math.pi
        q_la = q_la0 @ Quaternion(ax_, tw * 0.6)
        place("lowerarm" + side, q_la, e)
        place("wrist" + side, q_hand)
        place("hand" + side, q_hand)
        if side == ".r":
            M["handslot.r"] = Matrix.Translation(g if miss < 1e-4 else M["hand.r"] @ REST["hand.r"].inverted() @ f(GRIP)) @ q.to_matrix().to_4x4()
        else:
            place("handslot.l", q_hand)
        rel = qc.inverted() @ q_ua
        place("pauldron" + side, q_sh @ I.slerp(q_sh.inverted() @ q_ua, 0.30))
    for side, sx, fk in ((".l", 1, "fl"), (".r", -1, "fr")):
        f = (lambda a: Vv(a)) if sx > 0 else (lambda a: MIR(Vv(a)))
        x, y, z_, yaw, pit = p[fk]
        qf = Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pit))
        ank = f(ANKLE) + Vector((x, y, z_))
        if pit > 0:  # 墊腳尖：以腳掌為支點
            ball = f(BALL) + Vector((x, y, z_))
            ank = ball + qf @ (f(ANKLE) - f(BALL))
        hp = M["hips"] @ REST["hips"].inverted() @ f(UPPERLEG)
        ank0, up = ank, 0.0
        for _ in range(4):
            ank = ank0 + Vector((0, 0, up))
            l1 = (Vv(KNEE) - Vv(UPPERLEG)).length
            l2 = (Vv(ANKLE) - Vv(KNEE)).length
            pole = Quaternion((0, 0, 1), D2R(p["hr"][0] * 0.5 + yaw * 0.5)) @ Vector((0.16 * sx, -1, 0.25 if clip != "death" else 0.9))
            kn, an, miss = two_bone(hp, ank, l1, l2, pole)
            if miss > 0.02:
                key = "%s%s" % (clip, fk)
                WARN[key] = max(WARN.get(key, 0), miss)
            rd1, rd2 = f(KNEE) - f(UPPERLEG), f(ANKLE) - f(KNEE)
            fwd_r = Vector((0, -1, 0))
            k_dir = kn - (hp + an) / 2
            if k_dir.length < 1e-3:
                k_dir = pole
            q_ul = align(rd1, kn - hp, fwd_r, k_dir)
            q_ll = align(rd2, an - kn, fwd_r, k_dir)
            place("upperleg" + side, q_ul, hp)
            place("lowerleg" + side, q_ll, kn)
            place("foot" + side, qf, an)
            place("toes" + side, Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pit * 0.25 if pit > 0 and z_ < 0.06 else pit)))
            p["thigh" + side] = math.degrees(math.atan2(-(qh.inverted() @ (kn - hp)).y, -(qh.inverted() @ (kn - hp)).z))
            p["knee" + side] = kn
            low = min([(M[b] @ REST[b].inverted() @ q_).z for b, q_ in SOLE.get(side, ())], default=0.0)
            if low > -0.002:
                break
            up -= low  # 腳底陷進地面，把腳踝抬高那麼多再解一次
    p["qh"] = qh
    return M


def cloth(frames, loop):
    """前後布片：被大腿頂起來，再加一點慢半拍的擺動"""
    vf = vb = 0.0
    xf = xb = 0.0
    out = [None] * len(frames)
    prev = frames[-2 if loop else 0]["hip"]
    for rep in range(3 if loop else 1):
        for i, p in enumerate(frames):
            lean = p["hr"][1]
            th = [p["thigh.l"], p["thigh.r"]]
            acc = max(-1.5, min(1.5, (p["hip"][2] - prev[2]) * 120))  # 砸地那一下掉太快，不夾住布會整片翻起來
            prev = p["hip"]
            tgf = max(max(th) * 0.55 - 6, lean * 0.75) + 2 - acc * 3
            tgb = max(-min(th) * 0.45 - 6, -lean * 0.75) * (1 - 0.6 * max(0, min(1, (lean - 20) / 14))) + 2 - acc * 3
            if i == 0 and rep == 0:
                xf, xb = tgf, tgb
            vf = vf * 0.52 + (tgf - xf) * 0.42
            vb = vb * 0.52 + (tgb - xb) * 0.42
            xf += vf
            xb += vb
            out[i] = (max(-20, min(78, xf)), max(-25, min(16, xb)))
    return out


for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
_body = bpy.data.objects["Body"]
_vg = {g.index: g.name for g in _body.vertex_groups}
for q_ in _body.data.vertices:
    b_ = _vg[max(q_.groups, key=lambda g: g.weight).group]
    if b_.startswith(("foot", "toes")) and q_.co.z < 0.06:
        SOLE.setdefault(b_[-2:], []).append((b_, q_.co.copy()))
rig.animation_data_create()
CLIPS["run"] = dict(n=20, loop=True, fn=run_pose)
ORDER_C = ["idle", "run", "attack_1", "attack_2", "attack_3", "leap_start", "leap_air", "leap_slam", "hit", "death", "victory"] + list(STORY)
for name in ORDER_C:
    c = CLIPS[name]
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    frames, mats = [], []
    for i in range(c["n"] + 1):
        u = i / c["n"]
        p = c["fn"](u % 1.0 if c.get("loop") else u) if "fn" in c else sample(c, u)
        mats.append(solve(p, name, i))
        frames.append(p)
    cl = cloth(frames, c.get("loop"))
    if c.get("loop"):
        cl[-1] = cl[0]
    lastq = {}
    for i, (M, p) in enumerate(zip(mats, frames)):
        qh = p["qh"]
        for nm, ang in (("cloth_f", cl[i][0]), ("cloth_b", -cl[i][1])):
            q = qh @ Quaternion((1, 0, 0), D2R(-ang))
            r = REST[nm]
            hd = M["hips"] @ REST["hips"].inverted() @ r.translation
            M[nm] = Matrix.Translation(hd) @ q.to_matrix().to_4x4() @ r.to_3x3().to_4x4()
        for nm in ORDER:
            par = PARENT[nm]
            pb = rig.pose.bones[nm]
            loc = REST[nm] if par is None else M[par] @ REST[par].inverted() @ REST[nm]
            basis = loc.inverted() @ M[nm]
            q = basis.to_quaternion()
            if nm in lastq and q.dot(lastq[nm]) < 0:
                q.negate()
            lastq[nm] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=i, group=nm)
            if nm in ("hips", "handslot.r"):
                pb.location = basis.translation
                pb.keyframe_insert("location", frame=i, group=nm)
    act.frame_range = (0, c["n"])
    act.use_frame_range = True
    act.use_cyclic = bool(c.get("loop"))
    print("CLIP", name, round(c["n"] / FPS, 3))
print("WARN（手或腳搆不到的距離，公尺）", {k: round(a, 3) for k, a in WARN.items()})

# ================= 材質、匯出 =================
mat = bpy.data.materials.new("Gladiator_base")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
mo = nt.nodes.new("ShaderNodeOutputMaterial")
tx = nt.nodes.new("ShaderNodeTexImage")
tx.image = image(OUT + "/gladiator_base.png")
nt.links.new(tx.outputs[0], bs.inputs["Base Color"])
nt.links.new(bs.outputs[0], mo.inputs[0])
bs.inputs["Roughness"].default_value = 0.9
mat.use_backface_culling = False
for o in bpy.data.objects:
    if o.type == "MESH":
        o.data.materials.clear()
        o.data.materials.append(mat)
        for a in ("mat", "par", "par2", "srchalf"):
            if a in o.data.attributes:
                o.data.attributes.remove(o.data.attributes[a])
rig.animation_data.action = bpy.data.actions["idle"]
bpy.ops.wm.save_as_mainfile(filepath=WORK + "/anim.blend")
if "noexport" not in sys.argv:
    for nm in STORY:
        bpy.data.actions.remove(bpy.data.actions[nm])
    for tr in list(rig.animation_data.nla_tracks):
        rig.animation_data.nla_tracks.remove(tr)
    bpy.ops.export_scene.gltf(filepath=OUT + "/gladiator.glb", export_format="GLB", export_animations=True,
                              export_animation_mode="ACTIONS", export_yup=True, export_skins=True,
                              export_force_sampling=True, export_optimize_animation_size=True,
                              export_all_influences=False, export_image_format="AUTO", export_extras=False)
    extern_images(OUT + "/gladiator.glb")
print("ANIM DONE")
