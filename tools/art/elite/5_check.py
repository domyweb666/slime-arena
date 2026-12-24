"""第五步：逐格量握把、關節、腳、穿模。直接讀 glb（遊戲真正拿到的那份），不看 .blend。

用法：blender --background --python 5_check.py -- <glb 資料夾> <輸出.csv> [id ...]
左手哪幾格該握著武器，由 3_anim.py 寫在 elite_grips.json（每格 0＝單手、1＝雙手、中間＝正在換手）。

欄位（公尺，都是乘過體型倍率的實際大小）：
  右手離握把／左手離握把  手心到武器握柄中線的最近距離；左手只算該雙手握的格子
  單手格數                左手本來就沒握的格子數／總格數。全是單手的標「單手」，自己拿一把或拿盾的標「左手持物」
  兩手間距                雙手握時沿著柄的最小距離，太小＝兩手疊在一起
  腳陷地／腳離地          腳底最低點低於／高於地面多少（取整段最大）。跳起來的動作本來就會離地
  手腕折／前臂扭          手跟前臂的夾角、前臂到手腕繞軸扭幾度（取整段最大）
  武器插進身體            武器表面的點在頭、軀幹、腿裡面多深（手臂不算），後面寫部位與第幾格
  穿頭盔／穿肩甲／肩甲穿盾  有相交的格子數；肩甲穿盾是左肩甲或頭盔穿過盾面
"""
import csv
import json
import math
import os
import struct
import sys
import numpy as np
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elite_common import ELITES, IDS, HERE_E, GRIP, HAND_D, SHAFT

A = sys.argv[sys.argv.index("--") + 1:]
SRC, CSV = A[0], A[1]
FPS = 30
GRIPS = json.load(open(os.environ.get("ELITE_GRIPS", os.path.join(HERE_E, "elite_grips.json")), encoding="utf8"))
G2 = lambda a: np.array((a[0], a[2], -a[1]), float)  # Blender 座標 -> glb 座標
COMP = {5120: "i1", 5121: "u1", 5122: "i2", 5123: "u2", 5125: "u4", 5126: "f4"}
NUM = dict(SCALAR=1, VEC2=2, VEC3=3, VEC4=4, MAT4=16)


def qmat(q):
    x, y, z, w = q
    return np.array(((1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)), (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)), (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y))))


class Glb:
    def __init__(self, path):
        b = open(path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        self.j, self.b = json.loads(b[20:20 + n]), b[28 + n:]
        self.nodes = self.j["nodes"]
        self.parent = {c: i for i, x in enumerate(self.nodes) for c in x.get("children", ())}
        self.name = {x.get("name"): i for i, x in enumerate(self.nodes)}
        self.anims = {a["name"]: self.anim(a) for a in self.j["animations"]}
        self.ibm = {}
        for s in self.j["skins"]:
            for jn, m in zip(s["joints"], self.acc(s["inverseBindMatrices"])):
                self.ibm[jn] = m.reshape(4, 4).T
        self.meshes = {}
        for i, x in enumerate(self.nodes):
            if "mesh" in x:
                jo = np.array(self.j["skins"][x["skin"]]["joints"])
                P, F, J, W = [], [], [], []
                for p in self.j["meshes"][x["mesh"]]["primitives"]:
                    a = p["attributes"]
                    F.append(self.acc(p["indices"]).reshape(-1, 3).astype(int) + sum(map(len, P)))
                    P.append(self.acc(a["POSITION"]))
                    J.append(jo[self.acc(a["JOINTS_0"]).astype(int)])
                    w = self.acc(a["WEIGHTS_0"]).astype(float)
                    W.append(w / w.sum(1, keepdims=True))
                self.meshes[x["name"]] = tuple(np.concatenate(q) for q in (P, F, J, W))

    def acc(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        t, k = np.dtype(COMP[a["componentType"]]), NUM[a["type"]]
        o, st = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0) or t.itemsize * k
        r = np.lib.stride_tricks.as_strided(np.frombuffer(self.b, np.uint8, st * (a["count"] - 1) + t.itemsize * k, o), (a["count"], t.itemsize * k), (st, 1))
        return np.ascontiguousarray(r).view(t).reshape(a["count"], k)

    def anim(self, a):
        out = {}
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]
            out[c["target"]["node"], c["target"]["path"]] = (self.acc(s["input"])[:, 0].astype(float), self.acc(s["output"]).astype(float), s.get("interpolation", "LINEAR"))
        out["len"] = max(t[-1] for t, _, _ in out.values())
        return out

    def pose(self, clip, t):
        an, W = self.anims[clip], {}

        def val(i, path, dflt):
            if (i, path) not in an:
                return np.array(self.nodes[i].get(path, dflt), float)
            ts, vs, ip = an[i, path]
            k = min(max(int(np.searchsorted(ts, t, "right")) - 1, 0), len(ts) - 1)
            if k == len(ts) - 1 or t <= ts[0] or ip == "STEP":
                return vs[k]
            u, p, q = (t - ts[k]) / (ts[k + 1] - ts[k]), vs[k], vs[k + 1]
            if path == "rotation":
                if p @ q < 0:
                    q = -q
                r = p + (q - p) * u
                return r / np.linalg.norm(r)
            return p + (q - p) * u

        def world(i):
            if i not in W:
                m = np.eye(4)
                m[:3, :3] = qmat(val(i, "rotation", (0, 0, 0, 1))) * val(i, "scale", (1, 1, 1))
                m[:3, 3] = val(i, "translation", (0, 0, 0))
                W[i] = world(self.parent[i]) @ m if i in self.parent else m
            return W[i]
        return {n: world(i) for n, i in self.name.items()}, world

    def skin(self, name, world):
        P, F, J, W = self.meshes[name]
        h = np.concatenate((P, np.ones((len(P), 1))), 1)
        M = {j: world(int(j)) @ self.ibm[int(j)] for j in np.unique(J)}
        lut = np.zeros((max(M) + 1, 4, 4))
        for j, m in M.items():
            lut[j] = m
        return np.einsum("nk,nkij,nj->ni", W, lut[J], h)[:, :3]


def dense(V, F, step):
    """把三角形表面撒成一堆點"""
    out = [V]
    for a, b, c in V[F]:
        m = int(max(np.linalg.norm(b - a), np.linalg.norm(c - a), np.linalg.norm(c - b)) / step)
        if m > 1:
            u, w = np.meshgrid(np.arange(m + 1) / m, np.arange(m + 1) / m)
            ok = u + w <= 1
            out.append(a + (b - a) * u[ok][:, None] + (c - a) * w[ok][:, None])
    return np.concatenate(out)


def ang(a, b):
    return math.degrees(math.acos(max(-1, min(1, a @ b / np.linalg.norm(a) / np.linalg.norm(b)))))


rows = []
for e in A[2:] or IDS:
    g = Glb(os.path.join(SRC, e + ".glb"))
    k = ELITES[e]["k"]
    left_item = ELITES[e]["hold"] in ("dual", "shield")
    inv = {n: g.ibm[i] for n, i in g.name.items() if i in g.ibm}
    P, F, J, W = g.meshes["Body"]
    bone = np.array([g.nodes[i]["name"] for i in J[np.arange(len(J)), W.argmax(1)]])
    part = np.full(len(bone), "", "<U4")
    for i, b in enumerate(bone):
        part[i] = "head" if b == "head" else "body" if b in ("hips", "spine", "chest") else "leg" if b.startswith(("upperleg", "lowerleg")) else "foot" if b.startswith(("foot", "toes")) else "arm"
    fp = part[F]
    near = np.where((fp == fp[:, :1]).all(1), fp[:, 0], "arm")
    feet = part == "foot"
    for clip, an in g.anims.items():
        n = round(an["len"] * FPS)
        gr = GRIPS[e].get(clip) or [0] * (n + 1)
        if len(gr) != n + 1:
            raise SystemExit("elite_grips.json 跟 %s 的 %s 格數不合：%d、%d" % (e, clip, len(gr), n + 1))
        empty = clip.startswith("spear_empty") or clip == "spear_pull"
        r = dict(R=0, L=0, Lf=0, gap=9, sink=0, lift=-9, wrist=0, wf=0, twist=0, deep=0, at="", head=0, paul=0, sh=0)
        for i in range(n + 1):
            bw, world = g.pose(clip, i / FPS)
            palm, hdl = {}, {}
            for s, sx in ((".r", -1), (".l", 1)):
                m = bw["hand" + s] @ inv["hand" + s]
                mir = np.array((sx, 1, 1))
                palm[s] = (m @ np.append(G2(GRIP) * mir * k, 1))[:3]
                fd = bw["wrist" + s][:3, 3] - bw["lowerarm" + s][:3, 3]
                bend = ang(fd, m[:3, :3] @ (G2(HAND_D) * mir))
                if bend > r["wrist"]:
                    r["wrist"], r["wf"] = bend, "%s%d" % ("右" if s == ".r" else "左", i)
                a, b = bw["lowerarm" + s] @ inv["lowerarm" + s], m
                q = a[:3, :3].T @ b[:3, :3]
                ax = G2(HAND_D) * mir
                w_ = math.sqrt(max(0, 1 + np.trace(q))) / 2
                v_ = np.array((q[2, 1] - q[1, 2], q[0, 2] - q[2, 0], q[1, 0] - q[0, 1])) / (4 * max(w_, 1e-4))
                tw = abs(math.degrees(2 * math.atan2(v_ @ ax, w_)))
                r["twist"] = max(r["twist"], min(tw, 360 - tw))
            sm = bw["handslot.r"]
            o, d = sm[:3, 3], sm[:3, 1] / np.linalg.norm(sm[:3, 1])

            def off(p):
                y = max(SHAFT[e][0] * k, min(SHAFT[e][1] * k, (p - o) @ d))
                return float(np.linalg.norm(p - o - d * y)), y
            if not empty:
                r["R"] = max(r["R"], off(palm[".r"])[0])
            if gr[i] > .999 and not left_item and not empty:
                x, y = off(palm[".l"])
                if x > r["L"]:
                    r["L"], r["Lf"] = x, i
                r["gap"] = min(r["gap"], abs(y - off(palm[".r"])[1]))
            if left_item:
                r["L"] = max(r["L"], float(np.linalg.norm(palm[".l"] - bw["handslot.l"][:3, 3])))
            V = g.skin("Body", world)
            low = float(V[feet, 1].min())
            r["sink"], r["lift"] = max(r["sink"], -low), max(r["lift"], low)
            lst = lambda a: [tuple(map(float, x)) for x in a]
            tree = lambda v_, f_: BVHTree.FromPolygons(lst(v_), [tuple(map(int, x)) for x in f_])
            hv = [tree(g.skin(m, world), g.meshes[m][1]) for m in g.meshes if m == "Helmet"]
            pv = [tree(g.skin(m, world), g.meshes[m][1]) for m in g.meshes if m.startswith("Pauldron")]
            if not empty:
                T = tree(V, F)
                for w in ("Sword", "Sword_L"):
                    if w not in g.meshes:
                        continue
                    v_, f_ = g.skin(w, world), g.meshes[w][1]
                    t_ = tree(v_, f_)
                    r["head"] += any(len(t_.overlap(t)) > 0 for t in hv)
                    r["paul"] += any(len(t_.overlap(t)) > 0 for t in pv)
                    for q in dense(v_, f_, .05 * k):
                        lo, nn, fi, ds = T.find_nearest(tuple(map(float, q)), .3)
                        if lo is not None and near[fi] in ("head", "body", "leg") and ds > r["deep"] and nn @ (type(lo)(tuple(map(float, q))) - lo) < -.7 * ds:
                            r["deep"], r["at"] = ds, "%s%d" % (dict(head="頭", body="身", leg="腿")[str(near[fi])], i)
            if "Shield" in g.meshes:
                s_ = tree(g.skin("Shield", world), g.meshes["Shield"][1])
                r["sh"] += any(len(s_.overlap(t)) > 0 for t in pv + hv)
        two = sum(x > .999 for x in gr)
        kind = "左手持物" if left_item else "空手" if empty else "單手" if two == 0 else "%d/%d" % (n + 1 - two, n + 1)
        f3 = lambda x: "%.3f" % x
        rows.append([e, clip, n, f3(r["R"]) if not empty else "", f3(r["L"]) if (two and not empty) or left_item else "", r["Lf"] if two and not left_item and not empty else "", kind,
                     f3(r["gap"]) if r["gap"] < 9 else "", f3(max(0, r["sink"])), f3(max(0, r["lift"])), round(r["wrist"]), r["wf"], round(r["twist"]), f3(r["deep"]) if not empty else "", r["at"], r["head"], r["paul"], r["sh"] if "Shield" in g.meshes else ""])
    print("CHECK", e, len(g.anims), flush=True)
HEAD = ["菁英", "動作", "格數", "右手離握把", "左手離握把", "左手最差那格", "單手格數", "兩手間距", "腳陷地", "腳離地", "手腕折", "折最多", "前臂扭", "武器插進身體", "插在哪", "穿頭盔", "穿肩甲", "肩甲穿盾"]
with open(CSV, "w", encoding="utf-8-sig", newline="") as f:
    csv.writer(f).writerows([HEAD] + rows)
num = lambda c: max((float(r[c]) for r in rows if r[c] != ""), default=0)
print("最大：右手 %.3f　左手 %.3f　腳陷地 %.3f　手腕折 %d　前臂扭 %d　武器插進身體 %.3f" % (num(3), num(4), num(8), num(10), num(12), num(13)))
