"""讀 v2 模型、擺姿勢、算出每個點的位置（只用 numpy，Blender 裡外都能跑）。座標是遊戲的：+x 角色左手邊、+y 上、+z 前面、公尺。"""
import json, struct
import numpy as np
DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)
def mat(q):
    x, y, z, w = np.array(q, float) / np.linalg.norm(q)
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
def spin(axis, deg): a = np.radians(deg) / 2; return mat([*(unit(axis) * np.sin(a)), np.cos(a)])
def swing(a, b): a, b = unit(a), unit(b); return mat([*np.cross(a, b), 1 + a @ b])
def m4(r=np.eye(3), t=(0, 0, 0)): m = np.eye(4); m[:3, :3] = r; m[:3, 3] = t; return m


class Model:
    def __init__(s, path):
        b = open(path, "rb").read(); n = struct.unpack_from("<I", b, 12)[0]; s.j, s.b = json.loads(b[20:20 + n]), b[28 + n:]
        s.nodes = s.j["nodes"]; s.id = {n["name"]: i for i, n in enumerate(s.nodes)}; s.up = {c: i for i, n in enumerate(s.nodes) for c in n.get("children", [])}; s.now = {}
        s.meshes = {}
        for n in s.nodes:
            if "mesh" not in n: continue
            p = s.j["meshes"][n["mesh"]]["primitives"][0]; a = p["attributes"]; g = {k: s.view(v).astype(float) for k, v in a.items()}; sk = s.j["skins"][n["skin"]]
            s.meshes[n["name"]] = dict(P=g["POSITION"], N=g["NORMAL"], U=g["TEXCOORD_0"], C=g["COLOR_0"], J=g["JOINTS_0"].astype(int), W=g["WEIGHTS_0"], I=s.view(p["indices"]).reshape(-1, 3).astype(int),
                names=[s.nodes[k]["name"] for k in sk["joints"]], ibm=s.view(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float), extras=n.get("extras", {}))
        s.rest = {n: s.world(n) for n in s.id}; s.solve()
    def view(s, i):
        a = s.j["accessors"][i]; v = s.j["bufferViews"][a["bufferView"]]
        return np.frombuffer(s.b, DT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
    def local(s, n):
        d = s.nodes[s.id[n]]; k = s.now.get(n, {}); m = m4(mat(k.get("rotation", d.get("rotation", [0, 0, 0, 1]))), k.get("translation", d.get("translation", [0, 0, 0]))); m[:3, :3] *= np.array(k.get("scale", d.get("scale", [1, 1, 1]))); return m
    def world(s, n): u = s.up.get(s.id[n]); return s.local(n) if u is None else s.world(s.nodes[u]["name"]) @ s.local(n)
    def solve(s): s.w = {n: s.world(n) for n in s.id}
    def clip(s, name, t):
        an = next(a for a in s.j["animations"] if a["name"] == name); s.now = {}
        for c in an["channels"]:
            sa = an["samplers"][c["sampler"]]; T, V = s.view(sa["input"]).reshape(-1), s.view(sa["output"]).astype(float); k = int(np.clip(np.searchsorted(T, t), 0, len(V) - 1)); s.now.setdefault(s.nodes[c["target"]["node"]]["name"], {})[c["target"]["path"]] = V[k]
        s.solve()
    # ---- 擺姿勢：直接動世界矩陣，底下的骨頭跟著走 ----
    def below(s, n):
        out = [n]
        for c in s.nodes[s.id[n]].get("children", []): out += s.below(s.nodes[c]["name"])
        return out
    def turn(s, n, R, about=None):
        o = s.w[n][:3, 3] if about is None else np.asarray(about, float); M = m4(t=o) @ m4(R) @ m4(t=-o)
        for b in s.below(n): s.w[b] = M @ s.w[b]
    def reach(s, side, goal, pole):
        """手（握拳中心）伸到 goal，手肘往 pole 那邊彎。"""
        a, b, h = ["%s.%s" % (n, side) for n in ("upperarm", "lowerarm", "handslot")]; S, E, H = [s.w[n][:3, 3].copy() for n in (a, b, h)]; goal = np.asarray(goal, float)
        A, B = np.linalg.norm(E - S), np.linalg.norm(H - E); way = goal - S; far = np.clip(np.linalg.norm(way), abs(A - B) + .01, A + B - .005); way = unit(way)
        p = np.asarray(pole, float); p = unit(p - way * (p @ way)); x = (A * A - B * B + far * far) / (2 * far); elbow = S + way * x + p * np.sqrt(max(A * A - x * x, 0)); end = S + way * far
        s.turn(a, swing(E - S, elbow - S)); s.turn(b, swing(s.w[h][:3, 3] - elbow, end - elbow)); return end
    def aim(s, side, tip, amount=1.0):
        """手腕轉到讓武器（掛點的 +Y）朝 tip。"""
        h = "handslot." + side; s.turn("wrist." + side, swing(s.w[h][:3, 1], tip), s.w["wrist." + side][:3, 3])
    def skin(s, name, P=None):
        g = s.meshes[name]; M = np.array([s.w[b] @ i for b, i in zip(g["names"], g["ibm"])]); P = g["P"] if P is None else P
        Q = np.einsum("nk,nkij,nj->ni", g["W"], M[g["J"]], np.c_[P, np.ones(len(P))])[:, :3]; N = np.einsum("nk,nkij,nj->ni", g["W"], M[g["J"]][:, :, :3, :3], g["N"]); return Q, N / np.linalg.norm(N, axis=1, keepdims=True)
    def on(s, bone): return s.w[bone] @ np.linalg.inv(s.rest[bone])     # 靜止姿勢的座標 → 現在
