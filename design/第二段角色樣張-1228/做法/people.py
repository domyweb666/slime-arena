"""把角色擺好姿勢、穿上裝備，放進 Blender 場景。put(名字, 位置, 轉向)。"""
import os, json
import numpy as np, stage
from rig import Model, spin, swing, unit, m4
import gear, shape
HERE = stage.HERE; FOES = HERE + "../../../assets/foes/"
TEAM = {"hero": "2ecc40", "recruit": "f7f4ee", "shield": "0a7ade", "lancer": "f7f4ee", "bomber": "b00d3a", "big": "7a2bd0", "monkey": "efe02a", "bull": "b00d3a"}
SIZE = {"hero": 1, "recruit": 1, "shield": 1.05, "lancer": 1, "bomber": .95, "big": 1.18, "monkey": .78, "bull": 1.2, "wall": 1.34, "spin": 1.10, "net": 1.0}
TINT = {"wall": (.95, .98, 1.0), "spin": (.62, .50, .46), "net": (1.04, .94, .84)}          # 膚色，乘在貼圖上
hexs = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
BULK = {"wall": {"chest": 1.22, "spine": 1.28, "hips": 1.18, "upperarm": 1.45, "lowerarm": 1.40, "hand": 1.30, "wrist": 1.3, "cuff": 1.42, "upperleg": 1.28, "lowerleg": 1.30, "foot": 1.18, "toes": 1.18}}

def thicken(m, who):
    """照骨頭把身體加粗（不動骨頭，頭不變）：每個點離骨頭的距離放大。"""
    g = m.meshes["Body"]; P = g["P"]; add = np.zeros_like(P); kids = {"upperarm": "lowerarm", "lowerarm": "wrist", "upperleg": "lowerleg", "lowerleg": "foot"}
    here = {b: np.linalg.inv(i) for b, i in zip(g["names"], g["ibm"])}
    for k in range(4):
        for j in np.unique(g["J"][:, k]):
            n = g["names"][j]; base, _, side = n.partition("."); f = BULK[who].get(base)
            if not f: continue
            on = g["J"][:, k] == j; o = here[n][:3, 3]; d = P[on] - o
            if base in kids: ax = unit(here[kids[base] + "." + side][:3, 3] - o); d = d - np.outer(d @ ax, ax)
            elif base in ("chest", "spine", "hips"): d = d * [1, 0, 1]
            elif base in ("foot", "toes"): d = d * [1, .3, 1]
            add[on] += d * (f - 1) * g["W"][on, k][:, None]
    g["P"] = P + add

def pose_new(m, who):
    m.clip("idle", .3); c = lambda: m.w["chest"][:3, 3]
    m.turn("chest", spin([0, 1, 0], {"wall": 12, "spin": 16, "net": -6}[who])); h = m.w["head"][:3, 2]                       # 上半身轉正一點
    m.turn("head", spin([0, 1, 0], {"wall": -10, "spin": -12, "net": 4}[who]))
    if who == "wall": m.reach("r", (-.78, 1.02, .22), (-1, -.5, -.6)); m.aim("r", (-.42, .88, .20)); m.reach("l", (.44, .86, .52), (1, -.4, -.2))
    if who == "spin": m.reach("r", (-.93, 1.36, .06), (-.2, -1, -.5)); m.aim("r", (-1, .10, .10)); m.reach("l", (.93, 1.22, .10), (.2, -1, -.5)); m.aim("l", (1, .10, .10))
    if who == "net": m.reach("r", (-.74, 1.62, .16), (-.7, -.6, -.5)); m.aim("r", (-.5, .8, .3)); m.reach("l", (.50, .98, .40), (1, -.5, -.3))

def put(who, where=(0, 0, 0), yaw=0.0, clip="idle", t=.3):
    k = SIZE[who]; objs = []
    def add(name, g, mat, line=1):
        o = stage.mesh(who + "_" + name, g, mat, where, k, yaw, GROUP.get("now")); o["line"] = line; objs.append(o); return o
    if who not in TINT:
        f = "hero_v2" if who == "hero" else who + "_v2"; m = Model(FOES + f + ".glb"); m.clip(clip, t); mat = stage.material(FOES + ("body" if who == "hero" else who) + "_base.png", hexs(TEAM[who]))
        for n, g in m.meshes.items():
            if n == "Snort": continue
            P, N = m.skin(n); add(n, dict(g, P=P, N=N), mat, 0 if g["extras"].get("no_outline") else 1)
        return m
    m = Model(HERE + "素材/%s.glb" % who)
    if who in BULK: thicken(m, who)
    pose_new(m, who); mat = stage.material(HERE + "素材/%s_base.png" % who, (1, 1, 1), TINT[who]); low = m.skin("Body")[0][:, 1].min()
    for b in m.w: m.w[b] = m4(t=(0, -low - .005, 0)) @ m.w[b]
    for n in ("Body", "Face"): P, N = m.skin(n); add(n, dict(m.meshes[n], P=P, N=N), mat, int(n == "Body"))
    outfit = {"wall": gear.wall, "spin": gear.spinner, "net": gear.netter}[who]()
    for n, (on, b) in outfit.items():
        if isinstance(b, tuple):                                                                                         # 護腕：沿著前臂，從手腕往手肘
            s = on[-1]; a, e = m.w["wrist." + s][:3, 3], m.w["lowerarm." + s][:3, 3]; b = b[1].move(swing([0, 1, 0], e - a), a + (e - a) * .02, BULK.get(who, {}).get("cuff", 1.36 if who == "spin" else 1.22))
        elif on in ("hold", "hold_l"):
            M = m.w["handslot." + ("r" if on == "hold" else "l")]; R = M[:3, :3]
            if who == "spin": y = unit(R[:, 1]); z = unit(np.array([0, .62, .78]) - y * (y @ np.array([0, .62, .78]))); R = np.stack([np.cross(y, z), y, z], 1)      # 圓刃的平面朝向鏡頭
            b.move(R, M[:3, 3])
        elif on == "shield": H = m.w["handslot.l"][:3, 3]; b.move(spin([0, 1, 0], 13) @ spin([1, 0, 0], -7), H + [.04, -.10, .24])
        else: M = m.on(on); b.move(M[:3, :3], M[:3, 3])
        add(n, b.done(58 if who == "spin" and n in ("Helmet", "Skirt") else 38), mat)
    if who == "net":
        net, lead = gear.cast_net(m.w["handslot.r"][:3, 3], unit([-.62, .10, .78])); add("Net", net.done(80), mat)["thin"] = 1; add("Lead", lead.done(), mat)
    return m
GROUP = {}
