# 素體的共用工具：讀檔、切細、照骨頭改比例、存成新的 glb。座標：+X 角色的左手邊、-Y 正面、Z 朝上，原本身高＝1。
import json, struct, io, os
import numpy as np
from PIL import Image
SRC, D = "design/裝備系統樣張-1228/素體.glb", "design/體型樣張-1228/"
def ss(a, b, x): t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)
def out3(v): return np.c_[-v[:, 1], v[:, 2], -v[:, 0]]
def in3(v): return np.c_[-v[:, 2], -v[:, 0], v[:, 1]]
b = open(SRC, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; DOC = json.loads(b[20:20+n]); BUF = b[28+n:]
def view(i):
    a = DOC["accessors"][i]; v = DOC["bufferViews"][a["bufferView"]]; c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    t = np.dtype({5121: "u1", 5123: "<u2", 5126: "<f4"}[a["componentType"]]); return np.frombuffer(BUF, t, a["count"]*c, v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, c)
JO = DOC["skins"][0]["joints"]; NAMES = [DOC["nodes"][k]["name"].split(":")[1] for k in JO]; B = {n: i for i, n in enumerate(NAMES)}
UP = {c: i for i, nd in enumerate(DOC["nodes"]) for c in nd.get("children", [])}; PARENT = [JO.index(UP[k]) if UP[k] in JO else -1 for k in JO]
IBM = view(DOC["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float); REST = np.linalg.inv(IBM); JP = in3(REST[:, :3, 3])
ORDER = sorted(range(len(NAMES)), key=lambda i: (lambda f: f(f, i))(lambda f, k: 0 if PARENT[k] < 0 else 1+f(f, PARENT[k])))
AT = DOC["meshes"][0]["primitives"][0]["attributes"]
W0 = np.zeros((len(view(0)), len(NAMES))); _j, _w = view(AT["JOINTS_0"]).astype(int), view(AT["WEIGHTS_0"]).astype(float); [np.add.at(W0, (np.arange(len(_j)), _j[:, k]), _w[:, k]) for k in range(4)]; W0 /= W0.sum(1, keepdims=True)
NEXT = {"Arm": "ForeArm", "ForeArm": "Hand", "UpLeg": "Leg", "Leg": "Foot", "Shoulder": "Arm"}
def rot(axis, deg):
    a = np.radians(deg); c, s = np.cos(a), np.sin(a); return {"x": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]), "y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), "z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[axis]
def frames(cfg):
    """cfg：骨頭（不分左右）→ s=(x,y,z) 或 fat、len，加 rot（矩陣，照左手邊寫，右邊自動鏡射）、move。回傳每根骨頭的新位置與線性矩陣。"""
    pos, lin = np.zeros_like(JP), np.zeros((len(NAMES), 3, 3)); flip = np.diag([-1., 1, 1])
    for i in ORDER:
        name = NAMES[i]; side = -1 if name.startswith("Right") else 1; short = name.replace("Left", "").replace("Right", ""); p = PARENT[i]
        pos[i] = JP[i] if p < 0 else pos[p]+lin[p]@(JP[i]-JP[p]); c = cfg.get(short)
        if c is None and p >= 0 and (short.startswith("Hand") or short.startswith("Toe") or short.startswith("HeadTop")): lin[i] = lin[p]; continue
        c = c or {}; m = np.array(c.get("move", (0, 0, 0)), float); m[0] *= side; pos[i] += m
        if "fat" in c or "len" in c:
            a = JP[B[name.replace(short, NEXT[short])]]-JP[i]; a /= np.linalg.norm(a); f = c.get("fat", 1.0); S = np.eye(3)*f+(c.get("len", 1.0)-f)*np.outer(a, a)
        else: S = np.diag(np.array(c.get("s", (1, 1, 1)), float))
        R = np.array(c.get("rot", np.eye(3))); lin[i] = (R if side > 0 else flip@R@flip)@S
    return pos, lin
def skin(P, W, pos, lin): return np.einsum("ij,ijk->ik", W, np.einsum("jkl,ijl->ijk", lin, P[:, None]-JP[None])+pos[None])
class Mesh:
    """頂點全部是「原本素體的位置」；切細用的中點照法線鼓起來，圓的地方才會圓。"""
    def __init__(s, P, N, UV, I, W, tag): s.P, s.N, s.UV, s.I, s.W, s.tag = P.copy(), N.copy(), UV.copy(), I.copy(), W.copy(), tag.copy()
    def weld(s): s.inv = np.unique(np.round(s.P, 5), axis=0, return_inverse=True)[1].reshape(-1)
    def vn(s, v):
        s.weld(); F = np.cross(v[s.I[:, 1]]-v[s.I[:, 0]], v[s.I[:, 2]]-v[s.I[:, 0]]); a = np.zeros((s.inv.max()+1, 3)); [np.add.at(a, s.inv[s.I[:, k]], F) for k in range(3)]; a = a[s.inv]; return a/np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)
    def split(s, Q, where, long):
        """Q：變形後的位置；where：可以切的點；變形後長過 long 的邊從中間切開。"""
        s.weld(); w = s.vn(s.P); E = np.r_[s.I[:, [0, 1]], s.I[:, [1, 2]], s.I[:, [2, 0]]]; L = np.linalg.norm(Q[E[:, 0]]-Q[E[:, 1]], axis=1); ok = (L > long) & where[E].all(1)
        key = np.sort(s.inv[E], 1); hot = set(map(tuple, key[ok])); new, P, N, UV, W, tag = {}, [], [], [], [], []; base = len(s.P)
        def mid(a, b):
            k = (min(a, b), max(a, b))
            if (min(s.inv[a], s.inv[b]), max(s.inv[a], s.inv[b])) not in hot: return None
            if k not in new:
                a, b = sorted((a, b), key=lambda i: (s.inv[i], i)); m = (s.P[a]+s.P[b])/2; pa = m-w[a]*((m-s.P[a])@w[a]); pb = m-w[b]*((m-s.P[b])@w[b]); new[k] = base+len(P)
                P.append(m*.35+(pa+pb)/2*.65); v = s.N[a]+s.N[b]; N.append(v/max(np.linalg.norm(v), 1e-9)); UV.append((s.UV[a]+s.UV[b])/2); W.append((s.W[a]+s.W[b])/2); tag.append(s.tag[a] if s.tag[a] == s.tag[b] else 0)
            return new[k]
        I = []
        for a, b, c in s.I.tolist():
            x, y, z = mid(a, b), mid(b, c), mid(c, a); k = (x is not None)+(y is not None)+(z is not None)
            if k == 0: I.append((a, b, c)); continue
            if k == 3: I += [(a, x, z), (x, b, y), (z, y, c), (x, y, z)]; continue
            while x is None or (k == 2 and z is not None): a, b, c, x, y, z = b, c, a, y, z, x
            I += [(a, x, c), (x, b, c)] if k == 1 else [(x, b, y), (a, x, y), (a, y, c)]
        if P: s.P, s.N, s.UV, s.W, s.tag = np.r_[s.P, P], np.r_[s.N, N], np.r_[s.UV, UV], np.r_[s.W, W], np.r_[s.tag, tag]
        s.I = np.array(I); return len(P)
    def turned(s, Q):
        """法線跟著面轉：面轉多少，原本的法線就轉多少。"""
        a, b = s.vn(s.P), s.vn(Q); v = np.cross(a, b); c = (a*b).sum(1, keepdims=True); N = s.N*c+np.cross(v, s.N)+v*(v*s.N).sum(1, keepdims=True)/np.maximum(1+c, .05); bad = (N*b).sum(1) < .2; N[bad] = b[bad]; return N/np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
def save(path, m, Q, N, W, pos, img):
    j = json.loads(json.dumps(DOC)); order = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, order, 1); w /= w.sum(1, keepdims=True); order = np.where(w > 1e-6, order, 0); w = np.where(w > 1e-6, w, 0)
    # 骨頭只搬位置，方向照舊，動作才套得上。
    world = REST.copy(); world[:, :3, 3] = out3(pos); ibm = np.linalg.inv(world); s = io.BytesIO(); Image.fromarray((np.clip(img, 0, 1)*255).round().astype(np.uint8)).save(s, "JPEG", quality=93, subsampling=0)
    for i in range(len(NAMES)):
        p = PARENT[i]
        if p >= 0: j["nodes"][JO[i]]["translation"] = [float(x) for x in (np.linalg.inv(world[p])@world[i])[:3, 3]]
        else:
            nd = j["nodes"][JO[i]]; old = np.array(nd["translation"]); t = np.linalg.inv(REST[i])
            up = UP[JO[i]]; a = j["nodes"][up]; assert not any(k in a for k in ("rotation", "translation", "matrix", "scale")), "骨架節點有自己的位置"; nd["translation"] = [float(x) for x in world[i][:3, 3]]
    assert len(Q) < 65535
    data = [out3(Q).astype("<f4"), out3(N).astype("<f4"), m.UV.astype("<f4"), order.astype("u1"), w.astype("<f4"), m.I.reshape(-1).astype("<u2"), s.getvalue(), ibm.transpose(0, 2, 1).reshape(-1, 16).astype("<f4")]
    kind = ["VEC3", "VEC3", "VEC2", "VEC4", "VEC4", "SCALAR", None, "MAT4"]; comp = [5126, 5126, 5126, 5121, 5126, 5123, None, 5126]; blob = b""; views = []; acc = []
    for k, d in enumerate(data):
        raw = d if isinstance(d, bytes) else d.tobytes(); v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw)}
        if k < 6: v["target"] = 34963 if k == 5 else 34962
        views.append(v); blob += raw; blob += b"\0"*(-len(blob) % 4)
        if kind[k]: acc.append({"bufferView": k, "componentType": comp[k], "count": len(d), "type": kind[k]})
    acc[0].update(min=data[0].min(0).tolist(), max=data[0].max(0).tolist()); p = j["meshes"][0]["primitives"][0]; p["attributes"] = {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "JOINTS_0": 3, "WEIGHTS_0": 4}; p["indices"] = 5
    j["skins"][0]["inverseBindMatrices"] = 6; j["images"][0]["bufferView"] = 6; j["accessors"], j["bufferViews"] = acc, views; j["buffers"] = [{"byteLength": len(blob)}]; t = json.dumps(j).encode(); t += b" "*(-len(t) % 4)
    open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 28+len(t)+len(blob))+struct.pack("<II", len(t), 0x4E4F534A)+t+struct.pack("<II", len(blob), 0x004E4942)+blob)
