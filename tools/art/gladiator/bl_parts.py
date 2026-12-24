"""Blender 端共用：零件、UV、鏡射、權重、烘環境遮蔽。2_build.py（本體）和 8_gear.py（裝備）都用這份。"""
import math
import bpy
import bmesh
import numpy as np
from common import *

PARTS = []  # (obj, texel 倍率, 鏡射, 銳邊角度)

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Part:
    """一塊零件：頂點、面、每面材質、每角參數（s 橫向公尺, t 縱向公尺, 半寬, 總長）。"""

    rev = ("buckle", "strip", "cloth", "crest", "blade", "guard")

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
        rev = {MATS[k] for k in self.rev}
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
        bpy.context.scene.collection.objects.link(o)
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


def select_only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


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


def mirror_all():
    """UV 排好之後才鏡射，左右共用同一塊貼圖"""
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
        elif mir == "z":
            add_mirrored(o, (2,))
            me = o.data
            for p, a in zip(me.polygons, me.attributes["srchalf"].data):
                a.value = 1 if p.center.z >= 0 else 0
        select_only(o)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(ang)) if False else None
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(ang))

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
    arm_w = arm_w * np.where((s_arm > 0.04) & (q[:, 0] < 0.42), smooth(0.195, 0.10, near), 1.0)  # 腋下那片背肌留給胸口，手舉高才不會拉成一張皮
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
