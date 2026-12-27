"""讀、改、存一個有骨架的 GLB（只有一個網格）。座標一律換成遊戲方向：+X 左手邊、+Y 上、+Z 正面。"""
import json, struct, io
import numpy as np
from PIL import Image
DT = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
T = np.array([[0, 0, -1.], [0, 1, 0], [1, 0, 0]])      # Tripo（面向 +X）→ 遊戲
def qmat(q):
    x, y, z, w = np.array(q, float)/np.linalg.norm(q); return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
class Body:
    def __init__(s, path):
        b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; s.j = json.loads(b[20:20+n]); s.buf = b[28+n:]; j = s.j
        s.up = {c: i for i, x in enumerate(j["nodes"]) for c in x.get("children", [])}
        p = j["meshes"][0]["primitives"][0]; s.a = p["attributes"]; s.P = s.view(s.a["POSITION"]).astype(float)@T.T; s.N = s.view(s.a["NORMAL"]).astype(float)@T.T; s.UV = s.view(s.a["TEXCOORD_0"]).astype(float); s.I = s.view(p["indices"]).reshape(-1, 3).astype(int)
        s.names = [j["nodes"][i]["name"].split(":")[-1] for i in j["skins"][0]["joints"]]; s.id = {n: i for i, n in enumerate(s.names)}
        s.rest = {n: s.world(k) for n, k in zip(s.names, j["skins"][0]["joints"])}; s.at = {n: T@m[:3, 3] for n, m in s.rest.items()}
        s.par = {n: (j["nodes"][s.up[k]]["name"].split(":")[-1] if k in s.up else None) for n, k in zip(s.names, j["skins"][0]["joints"])}
        J, W = s.view(s.a["JOINTS_0"]).astype(int), s.view(s.a["WEIGHTS_0"]).astype(float); W = W/W.sum(1, keepdims=True); s.W = np.zeros((len(J), len(s.names)))
        for k in range(4): np.add.at(s.W, (np.arange(len(J)), J[:, k]), W[:, k])
        v = j["bufferViews"][j["images"][0]["bufferView"]]; s.tex = np.asarray(Image.open(io.BytesIO(s.buf[v.get("byteOffset", 0):v.get("byteOffset", 0)+v["byteLength"]])).convert("RGB")).copy()
    def view(s, i):
        a = s.j["accessors"][i]; v = s.j["bufferViews"][a["bufferView"]]; return np.frombuffer(s.buf, DT[a["componentType"]], a["count"]*NC[a["type"]], v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
    def world(s, i):
        x = s.j["nodes"][i]; M = np.eye(4); M[:3, :3] = qmat(x.get("rotation", [0, 0, 0, 1]))*np.array(x.get("scale", [1, 1, 1])); M[:3, 3] = x.get("translation", [0, 0, 0]); return s.world(s.up[i])@M if i in s.up else M
    def weld(s): return np.unique(np.round(s.P, 5), axis=0, return_inverse=True)[1].reshape(-1)
    def shift(s, d):
        """整隻搬 d（遊戲方向）。改根節點，骨頭跟著走。"""
        d = np.array(d, float); s.P = s.P+d; i = next(i for i, x in enumerate(s.j["nodes"]) if i not in s.up and x.get("children") and "mesh" not in x); x = s.j["nodes"][i]; x["translation"] = (np.array(x.get("translation", [0, 0, 0]))+d@T).tolist()
        ks = s.j["skins"][0]["joints"]; s.rest = {n: s.world(k) for n, k in zip(s.names, ks)}; s.at = {n: T@m[:3, 3] for n, m in s.rest.items()}
    def add_bone(s, name, parent, at):
        """加一根骨頭（不轉、位置用遊戲方向），一開始沒有任何點跟它走。"""
        ks = s.j["skins"][0]["joints"]; pk = ks[s.id[parent]]; L = np.linalg.inv(s.rest[parent])@np.block([[np.eye(3), (np.array(at, float)@T)[:, None]], [np.zeros((1, 3)), 1]]); R = L[:3, :3]/np.linalg.norm(L[:3, :3], axis=0)
        from scipy.spatial.transform import Rotation; k = len(s.j["nodes"]); s.j["nodes"].append({"name": "mixamorig:"+name, "translation": L[:3, 3].tolist(), "rotation": Rotation.from_matrix(R).as_quat().tolist()}); s.j["nodes"][pk].setdefault("children", []).append(k); s.up[k] = pk
        ks.append(k); s.id[name] = len(s.names); s.names.append(name); s.par[name] = parent; s.rest[name] = s.world(k); s.at[name] = np.array(at, float); s.W = np.c_[s.W, np.zeros(len(s.P))]
    def drop(s, dead):
        """dead 的三角形丟掉，沒人用的點也丟掉。"""
        s.I = s.I[~dead]; use = np.unique(s.I); new = np.full(len(s.P), -1); new[use] = np.arange(len(use)); s.I = new[s.I]; s.P, s.N, s.UV, s.W = s.P[use], s.N[use], s.UV[use], s.W[use]
    def skin(s, pose):
        """pose：每根骨頭的 4×4（Godot 倒出來的，遊戲方向、模型大小）乘上靜止反矩陣。回傳點與法線。"""
        M = np.stack([pose[n] for n in s.names]); m = np.einsum("nk,kij->nij", s.W, M); P = np.einsum("nij,nj->ni", m, np.c_[s.P, np.ones(len(s.P))])[:, :3]; N = np.einsum("nij,nj->ni", m[:, :3, :3], s.N); return P, N/np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    def save(s, path, quality=92):
        o = np.argsort(-s.W, 1)[:, :4]; w = np.take_along_axis(s.W, o, 1); w[w < .004] = 0; w /= w.sum(1, keepdims=True); o[w == 0] = 0
        blob, views, acc = b"", [], []
        def put(x, typ, target=None, **k):
            nonlocal blob
            views.append(dict(buffer=0, byteOffset=len(blob), byteLength=x.nbytes, **({"target": target} if target else {}))); blob += x.tobytes(); blob += b"\0"*(-len(blob) % 4)
            acc.append(dict(bufferView=len(views)-1, componentType={"<f4": 5126, "<u2": 5123, "|u1": 5121}[x.dtype.str], count=len(x), type=typ, **k)); return len(acc)-1
        P = (s.P@T).astype("<f4"); at = {"POSITION": put(P, "VEC3", 34962, min=P.min(0).tolist(), max=P.max(0).tolist()), "NORMAL": put((s.N@T).astype("<f4"), "VEC3", 34962), "TEXCOORD_0": put(s.UV.astype("<f4"), "VEC2", 34962), "JOINTS_0": put(o.astype("u1"), "VEC4", 34962), "WEIGHTS_0": put(w.astype("<f4"), "VEC4", 34962)}
        I = put(s.I.reshape(-1).astype("<u2"), "SCALAR", 34963); mesh = next(i for i, x in enumerate(s.j["nodes"]) if "mesh" in x); base = np.linalg.inv(s.world(mesh)); inv = np.stack([np.linalg.inv(s.rest[n]) for n in s.names]).transpose(0, 2, 1).astype("<f4"); ib = put(inv.reshape(-1, 16), "MAT4")
        f = io.BytesIO(); Image.fromarray(s.tex).save(f, "JPEG", quality=quality, subsampling=0); img = np.frombuffer(f.getvalue(), "u1"); views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(img))); blob += img.tobytes(); blob += b"\0"*(-len(blob) % 4)
        j = {k: v for k, v in s.j.items() if k not in ("extensionsUsed", "extensionsRequired", "animations")}; j["accessors"], j["bufferViews"], j["buffers"] = acc, views, [dict(byteLength=len(blob))]; mat = {"name": "body", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 1}}
        j["materials"], j["textures"], j["images"] = [mat], [{"source": 0}], [{"bufferView": len(views)-1, "mimeType": "image/jpeg"}]; j["meshes"] = [{"name": "Mesh_0", "primitives": [{"attributes": at, "indices": I, "material": 0}]}]; j["skins"] = [dict(s.j["skins"][0], inverseBindMatrices=ib)]
        h = json.dumps(j, separators=(",", ":")).encode(); h += b" "*(-len(h) % 4); open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 28+len(h)+len(blob))+struct.pack("<II", len(h), 0x4E4F534A)+h+struct.pack("<II", len(blob), 0x004E4942)+blob)
