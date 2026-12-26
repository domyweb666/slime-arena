"""把現有大劍客／頭目的模型改比例，做成五種對手；順便把 Sculta 的零件拆成一個個 glb。只用 numpy。"""
import json, struct, sys
import numpy as np
DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
ROOT = "../assets/gladiator/"

def load(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20:20 + n]), bytearray(b[28 + n:])
def save(path, j, buf):
    while len(buf) % 4: buf.append(0)
    j["buffers"] = [dict(byteLength=len(buf))]
    js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
def view(j, buf, i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; assert not v.get("byteStride") and "sparse" not in a
    return np.frombuffer(buf, DT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
def quat(q):
    x, y, z, w = q
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
def local(nd, t=None):
    m = np.eye(4); m[:3, :3] = quat(nd.get("rotation", [0, 0, 0, 1])) * np.array(nd.get("scale", [1, 1, 1])); m[:3, 3] = nd.get("translation", [0, 0, 0]) if t is None else t
    return m

def reshape(src, out, bones, belly=0.0, drop=()):
    """bones：骨頭名 → (寬, 長, 厚) 幾倍；左右成對的寫一次。belly：肚子往前凸幾公尺。"""
    j, buf = load(ROOT + src); nodes = j["nodes"]
    size = {}
    for i, nd in enumerate(nodes):
        size[i] = np.array(bones.get(nd["name"], bones.get(nd["name"].rsplit(".", 1)[0], (1, 1, 1))), float)
    parent = {c: i for i, nd in enumerate(nodes) for c in nd.get("children", [])}
    name = {nd["name"]: i for i, nd in enumerate(nodes)}
    skin = j["skins"][0]; joints = skin["joints"]
    hips = name["hips"]
    leg = sum(abs(nodes[name[b]]["translation"][1]) * (size[parent[name[b]]][1] - 1) for b in ("lowerleg.l", "foot.l"))
    rest = np.linalg.norm(nodes[hips]["translation"]); grow = (rest + leg) / rest
    newT = {}
    for i, nd in enumerate(nodes):
        t = np.array(nd.get("translation", [0, 0, 0]), float)
        newT[i] = t * grow if i == hips else t * (size[parent[i]] if i in parent and parent[i] in joints else 1)
    ratio = {i: (grow if i == hips else size[parent[i]] if i in parent and parent[i] in joints else 1) for i in range(len(nodes))}
    def world(i):
        m = local(nodes[i], newT[i])
        return world(parent[i]) @ m if i in parent else m
    ibm = view(j, buf, skin["inverseBindMatrices"]); old = ibm.reshape(-1, 4, 4).transpose(0, 2, 1).copy()
    # 蒙皮矩陣是「骨架座標」：網格節點跟骨架同一個原點
    arm = np.linalg.inv(world(name["GladiatorRig"])) if "GladiatorRig" in name else np.eye(4)
    new = np.array([np.linalg.inv(np.linalg.inv(np.eye(4)) @ world(k)) for k in joints])
    move = np.array([world(k) @ np.diag([*size[k], 1]) @ old[n] for n, k in enumerate(joints)])
    done = set()
    for nd in nodes:
        if "mesh" not in nd: continue
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            at = p["attributes"]
            if at["POSITION"] in done: continue
            done.add(at["POSITION"])
            P = view(j, buf, at["POSITION"]); J = view(j, buf, at["JOINTS_0"]); W = view(j, buf, at["WEIGHTS_0"]).astype(float); W = W / W.sum(1, keepdims=True)
            if nd["name"] in ("Sword", "Sword_L", "Shield"): pass
            h = np.c_[P, np.ones(len(P))]
            Q = np.einsum("nk,nkij,nj->ni", W, move[J], h)[:, :3]
            if belly and nd["name"] in ("Body", "Chest", "Chains"):
                trunk = sum(W[:, k] * np.isin(J[:, k], [joints.index(name[b]) for b in ("spine", "hips", "chest")]) for k in range(W.shape[1]))
                spine = world(name["spine"])[:3, 3]
                dy = (Q[:, 1] - spine[1] - 0.02) / 0.30
                bump = np.exp(-dy * dy) * trunk
                r = np.stack([Q[:, 0] - spine[0], Q[:, 2] - spine[2]], 1); L = np.linalg.norm(r, axis=1) + 1e-6
                front = np.clip(r[:, 1] / L, -0.2, 1)
                Q[:, 0] += r[:, 0] / L * bump * belly * 0.55
                Q[:, 2] += bump * belly * (0.25 + 0.75 * np.clip(front, 0, 1)) * np.sign(r[:, 1])
            P[:] = Q
            a = j["accessors"][at["POSITION"]]; a["min"], a["max"] = P.min(0).tolist(), P.max(0).tolist()
    ibm[:] = new.transpose(0, 2, 1).reshape(-1, 16)
    for i, nd in enumerate(nodes):
        if "translation" in nd: nd["translation"] = np.asarray(newT[i]).tolist()
    seen = set()
    for an in j["animations"]:
        for c in an["channels"]:
            if c["target"]["path"] == "translation":
                acc = an["samplers"][c["sampler"]]["output"]
                if acc in seen: continue
                seen.add(acc); T = view(j, buf, acc); T[:] = T * ratio[c["target"]["node"]]
    save(out, j, buf)

def props():
    j, buf = load("props_raw.glb"); groups = {}
    rng = np.random.default_rng(3)
    for nd in j["nodes"]:
        if "mesh" not in nd: continue
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            m = j["materials"][p["material"]]; c = np.array(m["pbrMetallicRoughness"].get("baseColorFactor", [1, 1, 1, 1]))[:3]
            c = c ** (1 / 1.0)   # 線性值，著色器直接用
            P = view(j, buf, p["attributes"]["POSITION"]); N = view(j, buf, p["attributes"]["NORMAL"]); I = view(j, buf, p["indices"]).reshape(-1)
            P, N = P[I].astype("<f4"), N[I].astype("<f4")
            shade = np.repeat(rng.uniform(0.86, 1.10, len(I) // 3), 3)
            a = {"team": 0.0, "metal": 0.5}.get(m["name"].split(":")[0], 1.0)
            k = 1.35 if m["name"] == "glow" else 1.0
            C = np.c_[np.clip(c[None] * shade[:, None] * k, 0, 1), np.full(len(I), a)].astype("<f4")
            groups.setdefault(nd["name"].split("__")[0], []).append((P, N, C))
    for g, parts in groups.items():
        A = [np.concatenate(x) for x in zip(*parts)]; blob = bytearray(); views, accs = [], []
        for x, t in zip(A, ("VEC3", "VEC3", "VEC4")):
            views.append(dict(buffer=0, byteOffset=len(blob), byteLength=x.nbytes)); blob += x.tobytes()
            accs.append(dict(bufferView=len(views) - 1, componentType=5126, count=len(x), type=t, **({} if accs else dict(min=x.min(0).tolist(), max=x.max(0).tolist()))))
        save("prop_%s.glb" % g, dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=[0])], nodes=[dict(name=g, mesh=0)], meshes=[dict(primitives=[dict(attributes=dict(POSITION=0, NORMAL=1, COLOR_0=2))])], accessors=accs, bufferViews=views), blob)
        print(g, len(A[0]) // 3, "面")

props()
# 大塊頭：頭小、腿短、肚子大、手臂粗
reshape("elite/crack.glb", "big.glb", {"hips": (1.45, 1, 1.4), "spine": (1.45, 1.1, 1.35), "chest": (1.30, 1.0, 1.35), "upperarm": (1.35, 1.0, 1.35), "lowerarm": (1.3, 1.0, 1.3), "wrist": (1.25, 1, 1.25), "hand": (1.2, 1.1, 1.2), "upperleg": (1.35, .84, 1.35), "lowerleg": (1.3, .84, 1.3), "foot": (1.25, 1.05, 1.25), "head": (.95, .92, .95)}, belly=0.34)
# 瘦猴：手長腳細、身體窄
reshape("elite/triple.glb", "monkey.glb", {"hips": (.70, 1, .75), "spine": (.66, 1.0, .72), "chest": (.70, .95, .72), "shoulder": (.8, .9, .8), "upperarm": (.62, 1.12, .62), "lowerarm": (.62, 1.15, .62), "hand": (1.05, 1.1, 1.05), "wrist": (.75, 1, .75), "upperleg": (.62, .98, .62), "lowerleg": (.62, 1.02, .62), "foot": (.95, 1.1, .95), "head": (1.12, 1.08, 1.12)})
# 盾兵：矮壯
reshape("elite/wall.glb", "shield.glb", {"hips": (1.12, 1, 1.12), "spine": (1.12, 1, 1.12), "chest": (1.1, 1, 1.1), "upperleg": (1.15, .85, 1.15), "lowerleg": (1.15, .85, 1.15)})
# 矛兵：高瘦
reshape("elite/spear.glb", "lancer.glb", {"hips": (.74, 1, .8), "spine": (.70, 1.5, .78), "chest": (.72, 1.12, .78), "shoulder": (.8, .92, .8), "upperarm": (.66, 1.05, .66), "lowerarm": (.68, 1.05, .68), "wrist": (.8, 1, .8), "upperleg": (.66, 1.28, .66), "lowerleg": (.68, 1.28, .68), "foot": (.9, 1, .9), "head": (.92, 1.02, .92)})
# 炸彈兵：矮小、腳大頭大
reshape("gladiator.glb", "bomber.glb", {"hips": (1.1, 1, 1.1), "spine": (1.05, .9, 1.1), "chest": (.92, .9, 1.0), "upperarm": (.88, .85, .88), "lowerarm": (.9, .85, .9), "hand": (1.15, 1.1, 1.15), "upperleg": (1.0, .66, 1.0), "lowerleg": (1.0, .66, 1.0), "foot": (1.2, 1.15, 1.2), "head": (1.22, 1.15, 1.22)}, belly=.10)
