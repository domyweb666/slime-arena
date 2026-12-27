"""讀我們的角色 glb、擺姿勢、算蒙皮、把改過的動作寫回去。只認骨頭名字，哪個角色都能用。"""
import json, struct
import numpy as np
DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
def qmat(q):
    x, y, z, w = np.moveaxis(unit(np.asarray(q, float)), -1, 0)
    return np.stack([1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w), 2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w), 2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)], -1).reshape(x.shape + (3, 3))
def matq(m):
    k = np.array([[m[0,0]-m[1,1]-m[2,2], 0, 0, 0], [m[0,1]+m[1,0], m[1,1]-m[0,0]-m[2,2], 0, 0], [m[0,2]+m[2,0], m[1,2]+m[2,1], m[2,2]-m[0,0]-m[1,1], 0], [m[2,1]-m[1,2], m[0,2]-m[2,0], m[1,0]-m[0,1], m.trace()]]) / 3
    return np.linalg.eigh(k)[1][:, -1]
def turn(axis, deg):
    """繞 axis 轉 deg 度；deg 可以是一整串。"""
    a = np.radians(np.asarray(deg, float)) / 2; ax = unit(np.asarray(axis, float)); return qmat(np.concatenate([ax * np.sin(a)[..., None], np.cos(a)[..., None]], -1))
def logv(m):
    """旋轉矩陣 → 軸×弧度。"""
    q = matq(m); q = q if q[3] >= 0 else -q; n = np.linalg.norm(q[:3]); return np.zeros(3) if n < 1e-9 else q[:3] / n * 2 * np.arctan2(n, q[3])
def expv(v):
    n = np.linalg.norm(v); return np.eye(3) if n < 1e-9 else turn(v / n, np.degrees(n))
def between(a, b):
    a, b = unit(a), unit(b); return qmat([*np.cross(a, b), 1 + a @ b])
def mix(a, b, k): return a @ expv(logv(a.T @ b) * k)

class Rig:
    def __init__(self, path):
        b = open(path, "rb").read(); n = struct.unpack_from("<I", b, 12)[0]
        self.j, self.buf = json.loads(b[20:20 + n]), bytearray(b[28 + n:]); self.nodes = self.j["nodes"]
        self.id = {x["name"]: i for i, x in enumerate(self.nodes)}; up = {c: i for i, x in enumerate(self.nodes) for c in x.get("children", [])}
        self.bones = []
        def walk(i):
            if "mesh" not in self.nodes[i] and self.nodes[i]["name"] != "GladiatorRig": self.bones.append(self.nodes[i]["name"])
            for c in self.nodes[i].get("children", []): walk(c)
        walk(self.id["GladiatorRig"])
        self.up = {b: (self.nodes[up[self.id[b]]]["name"] if self.nodes[up[self.id[b]]]["name"] in self.bones else None) for b in self.bones}
        self.off = {b: np.array(self.nodes[self.id[b]].get("translation", [0, 0, 0]), float) for b in self.bones}
        self.r0 = {b: qmat(self.nodes[self.id[b]].get("rotation", [0, 0, 0, 1])) for b in self.bones}
        self.rest = self.world({}, {}); self.joints = [self.nodes[k]["name"] for k in self.j["skins"][0]["joints"]]
        self.meshes = {}
        for x in self.nodes:
            if "mesh" in x:
                p = self.j["meshes"][x["mesh"]]["primitives"][0]; m = {k: self.view(v).copy() for k, v in p["attributes"].items()}; m["I"] = self.view(p["indices"]).reshape(-1, 3).astype(int)
                m["inv"] = self.view(self.j["skins"][x["skin"]]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float); self.meshes[x["name"]] = m
        s = self.meshes["Sword"]["POSITION"]; R, T = self.rest["handslot.r"]; self.tip = R.T @ (s[np.argmax(np.linalg.norm(s - T, axis=1))] - T)
    def view(self, i):
        a = self.j["accessors"][i]; v = self.j["bufferViews"][a["bufferView"]]
        return np.frombuffer(self.buf, DT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
    def world(self, rot, pos):
        """各骨頭對爸爸的旋轉、位置 → 世界的（旋轉, 位置）。沒給的用靜止姿勢。"""
        out = {}
        for b in self.bones:
            r, t = rot.get(b, self.r0[b]), pos.get(b, self.off[b]); u = self.up[b]
            out[b] = (r, t) if u is None else (out[u][0] @ r, out[u][0] @ t + out[u][1])
        return out
    def clips(self):
        out = {}
        for an in self.j["animations"]:
            times = max((self.view(s["input"]).reshape(-1) for s in an["samplers"]), key=len); poses = []
            tr = {(self.nodes[c["target"]["node"]]["name"], c["target"]["path"]): self.view(an["samplers"][c["sampler"]]["output"]) for c in an["channels"]}
            for k in range(len(times)):
                at = {key: (v[k] if len(v) == len(times) else v[0]) for key, v in tr.items()}
                poses.append(self.world({b: qmat(v) for (b, p), v in at.items() if p == "rotation"}, {b: np.array(v, float) for (b, p), v in at.items() if p == "translation"}))
            out[an["name"]] = (times.astype(float), poses)
        return out
    def skin(self, name, pose, what="POSITION"):
        m = self.meshes[name]; M = np.zeros((len(self.joints), 4, 4)); M[:, 3, 3] = 1
        for i, b in enumerate(self.joints): M[i, :3, :3], M[i, :3, 3] = pose[b]
        M = M @ m["inv"]; w = m["WEIGHTS_0"]; J = m["JOINTS_0"].astype(int)
        if what == "NORMAL": return unit(np.einsum("nk,nkij,nj->ni", w, M[J][..., :3, :3], m["NORMAL"]))
        return np.einsum("nk,nkij,nj->ni", w, M[J][..., :3, :], np.c_[m["POSITION"], np.ones(len(w))])
    def low(self, pose): return self.skin("Body", pose)[:, 1].min()
    def sword(self, pose): R, T = pose["handslot.r"]; return T, T + R @ self.tip
    def save(self, path, clips):
        """只換動作，其他原封不動。hips 與 cloth_* 才有位移，跟原本一樣。"""
        buf = bytearray(self.buf); j = json.loads(json.dumps(self.j))
        def add(x, typ, **kw):
            while len(buf) % 4: buf.append(0)
            j["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)); buf.extend(x.tobytes()); j["accessors"].append(dict(bufferView=len(j["bufferViews"]) - 1, componentType=5126, count=len(x), type=typ, **kw)); return len(j["accessors"]) - 1
        for an in j["animations"]:
            times, poses = clips[an["name"]]; t = times.astype("<f4").reshape(-1, 1); ti = add(t, "SCALAR", min=[float(t.min())], max=[float(t.max())]); ch, sa = [], []
            for b in self.bones:
                u = self.up[b]; q = np.array([matq(p[b][0] if u is None else p[u][0].T @ p[b][0]) for p in poses])
                for k in range(1, len(q)):
                    if q[k] @ q[k-1] < 0: q[k] *= -1
                t = np.array([p[b][1] if u is None else p[u][0].T @ (p[b][1] - p[u][1]) for p in poses])
                for path_, x, typ in (("rotation", q, "VEC4"), ("translation", t, "VEC3")):
                    if path_ == "translation" and np.abs(t - self.off[b]).max() < 1e-5: continue
                    sa.append(dict(input=ti, output=add(x.astype("<f4"), typ), interpolation="LINEAR")); ch.append(dict(sampler=len(sa) - 1, target=dict(node=self.id[b], path=path_)))
            an["channels"], an["samplers"] = ch, sa
        while len(buf) % 4: buf.append(0)
        j["buffers"] = [dict(byteLength=len(buf))]; js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode(); js += b" " * (-len(js) % 4)
        open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
