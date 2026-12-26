"""主角、四個頭目、五種對手的造型：把原本的骨架模型改粗細長短，再把 Sculta 做的零件蒙到骨頭上，寫成同樣結構的 glb。只用 numpy。
用法：python build.py <Sculta 輸出的 props.glb>（run.sh 會叫）。骨頭名字與動作都不變，換掉模型就能用。"""
import json, os, struct, sys
import numpy as np
DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
ROOT = HERE + "../../../assets/gladiator/"
OUT = HERE + "../../../assets/foes/"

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

def reshape(src, bones, belly=0.0, lean=None):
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
    new = np.array([np.linalg.inv(world(k)) for k in joints])
    move = np.array([world(k) @ np.diag([*size[k], 1]) @ old[n] for n, k in enumerate(joints)])
    done = set()
    for nd in nodes:
        if "mesh" not in nd: continue
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            at = p["attributes"]
            if at["POSITION"] in done: continue
            done.add(at["POSITION"])
            P = view(j, buf, at["POSITION"]); J = view(j, buf, at["JOINTS_0"]); W = view(j, buf, at["WEIGHTS_0"]).astype(float); W = W / W.sum(1, keepdims=True)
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
    # 站姿：這根骨頭每一格都多彎幾度（倒地與挨打不動）
    for an in j["animations"]:
        for c in an["channels"]:
            bend = (lean or {}).get(nodes[c["target"]["node"]]["name"])
            if bend is None or c["target"]["path"] != "rotation" or an["name"] in ("death", "hit"): continue
            Q = view(j, buf, an["samplers"][c["sampler"]]["output"]); t = np.radians(bend) / 2
            x, y, z, w = Q.T.copy(); sx, cw = np.sin(t), np.cos(t)
            Q[:] = np.stack([w * sx + x * cw, y * cw + z * sx, z * cw - y * sx, w * cw - x * sx], 1)
    return Model(j, buf, {n: world(i) for n, i in name.items()}, joints)


class Model:
    """改好比例的模型：可以拿掉網格、加上零件，再存檔。"""
    def __init__(self, j, buf, rest, joints):
        self.j, self.buf, self.rest, self.joints = j, buf, rest, joints
        self.order = {j["nodes"][k]["name"]: n for n, k in enumerate(joints)}
        self.mesh = {}                                            # 名字 → [(P, N, U, C, J, W, I)]、跟哪根骨頭
        self.bone = {}
        for nd in j["nodes"]:
            if "mesh" not in nd: continue
            p = j["meshes"][nd["mesh"]]["primitives"][0]; at = p["attributes"]
            g = lambda k: view(j, buf, at[k]).copy()
            P = g("POSITION"); W = view(j, buf, at["WEIGHTS_0"]).astype("<f4").copy(); W /= W.sum(1, keepdims=True)
            self.mesh[nd["name"]] = [(P, g("NORMAL"), g("TEXCOORD_0").astype("<f4"), np.ones((len(P), 4), "<f4"), g("JOINTS_0").astype("<u2"), W, view(j, buf, p["indices"]).reshape(-1).astype(int).copy())]
            self.bone[nd["name"]] = (nd.get("extras") or {}).get("bone", {"Helmet": "head", "Pauldron_L": "pauldron.l", "Pauldron_R": "pauldron.r", "Sword": "handslot.r"}.get(nd["name"], ""))
    def drop(self, *names):
        for n in names: self.mesh.pop(n, None)
        return self
    def put(self, mesh, prop, bone, pos=(0, 0, 0), rot=(0, 0, 0), scale=1.0, keep=False):
        """零件掛在 bone 上（那根骨頭的座標，公尺、度）。keep：跟原本同名的網格併在一起，不是換掉。"""
        P, N, C = PROPS[prop]
        x, y, z = np.radians(rot); c, s = np.cos, np.sin
        R = np.array([[c(y), 0, s(y)], [0, 1, 0], [-s(y), 0, c(y)]]) @ np.array([[1, 0, 0], [0, c(x), -s(x)], [0, s(x), c(x)]]) @ np.array([[c(z), -s(z), 0], [s(z), c(z), 0], [0, 0, 1]])
        M = self.rest[bone]
        G = ((P * scale) @ R.T + pos) @ M[:3, :3].T + M[:3, 3]; GN = N @ R.T @ M[:3, :3].T
        J = np.zeros((len(P), 4), "<u2"); J[:, 0] = self.order[bone]; W = np.zeros((len(P), 4), "<f4"); W[:, 0] = 1
        part = (G.astype("<f4"), GN.astype("<f4"), np.full((len(P), 2), -1, "<f4"), C, J, W, np.arange(len(P)))
        if keep: self.mesh[mesh].append(part)
        else: self.mesh[mesh] = [part]
        self.bone.setdefault(mesh, bone)
        if not keep: self.bone[mesh] = bone
        return self
    def save(self, out, texture):
        """重新打包：沒用到的網格不留。UV 是 -1 的頂點用頂點色（著色器看這個分）。"""
        old, src = self.j, self.buf; buf = bytearray(); views, accs = [], []
        def add(x, typ, comp, target=None, **kw):
            while len(buf) % 4: buf.append(0)
            v = dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)
            if target: v["target"] = target
            views.append(v); buf.extend(x.tobytes())
            accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=x.size if typ == "SCALAR" else len(x), type=typ, **kw)); return len(accs) - 1
        def copy(i):
            a = old["accessors"][i]; x = view(old, src, i)
            return add(x, a["type"], a["componentType"], **{k: a[k] for k in ("min", "max", "normalized") if k in a})
        nodes = [dict(n) for n in old["nodes"]]
        rig = next(n for n in nodes if n["name"] == "GladiatorRig")
        gone = {i for i, n in enumerate(nodes) if "mesh" in n}
        rig["children"] = [c for c in rig["children"] if c not in gone]
        meshes = []; tris = 0
        for name, parts in self.mesh.items():
            off = np.cumsum([0] + [len(p[0]) for p in parts])
            P, N, U, C, J, W = [np.concatenate([p[k] for p in parts]) for k in range(6)]
            I = np.concatenate([p[6] + o for p, o in zip(parts, off)]).astype("<u2"); assert len(P) < 65536
            N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6); tris += len(I) // 3
            at = dict(POSITION=add(P, "VEC3", 5126, 34962, min=P.min(0).tolist(), max=P.max(0).tolist()), NORMAL=add(N.astype("<f4"), "VEC3", 5126, 34962), TEXCOORD_0=add(U, "VEC2", 5126, 34962),
                      COLOR_0=add(C.astype("<f4"), "VEC4", 5126, 34962), JOINTS_0=add(J, "VEC4", 5123, 34962), WEIGHTS_0=add(W, "VEC4", 5126, 34962))
            meshes.append(dict(name=name, primitives=[dict(attributes=at, indices=add(I, "SCALAR", 5123, 34963), material=0)]))
            nodes.append(dict(name=name, mesh=len(meshes) - 1, skin=0, extras=dict(bone=self.bone[name])))
            rig["children"].append(len(nodes) - 1)
        # 拿掉舊的網格節點，編號重排
        keep = [i for i in range(len(nodes)) if i not in gone]; to = {k: n for n, k in enumerate(keep)}
        nodes = [nodes[i] for i in keep]
        for n in nodes:
            if "children" in n: n["children"] = [to[c] for c in n["children"]]
        skin = dict(old["skins"][0]); skin["inverseBindMatrices"] = copy(skin["inverseBindMatrices"]); skin["joints"] = [to[k] for k in skin["joints"]]
        if "skeleton" in skin: skin["skeleton"] = to[skin["skeleton"]]
        anims, seen = [], {}
        def once(i):
            if i not in seen: seen[i] = copy(i)
            return seen[i]
        for an in old["animations"]:
            anims.append(dict(name=an["name"], samplers=[dict(s, input=once(s["input"]), output=once(s["output"])) for s in an["samplers"]],
                              channels=[dict(c, target=dict(c["target"], node=to[c["target"]["node"]])) for c in an["channels"]]))
        scenes = [dict(s, nodes=[to[i] for i in s["nodes"]]) for s in old["scenes"]]
        j = dict(asset=dict(version="2.0", generator="tools/art/foes/build.py"), scene=0, scenes=scenes, nodes=nodes, meshes=meshes, skins=[skin], animations=anims, accessors=accs, bufferViews=views,
                 materials=[dict(name="Foe", doubleSided=True, pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=.9))])
        save(OUT + out + ".glb", j, buf); print("%-9s %5d 面  %s" % (out, tris, "、".join(self.mesh)))

def read_props(path):
    j, buf = load(path); groups = {}
    rng = np.random.default_rng(3)
    for nd in j["nodes"]:
        if "mesh" not in nd: continue
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            m = j["materials"][p["material"]]; kind = m["name"].split(":")[0]
            c = np.array(m["pbrMetallicRoughness"].get("baseColorFactor", [1, 1, 1, 1]))[:3]
            P = view(j, buf, p["attributes"]["POSITION"]); N = view(j, buf, p["attributes"]["NORMAL"]); I = view(j, buf, p["indices"]).reshape(-1)
            P, N = P[I].astype("<f4"), N[I].astype("<f4")
            shade = np.repeat(rng.uniform(0.86, 1.10, len(I) // 3), 3)      # 每個三角形深淺差一點，不會一整片死平
            C = np.c_[np.clip(c[None] * shade[:, None] * (1.35 if kind == "glow" else 1), 0, 1), np.full(len(I), {"team": 0.0, "metal": 0.5}.get(kind, 1.0))].astype("<f4")
            groups.setdefault(nd["name"].split("__")[0], []).append((P, N, C))
    return {g: tuple(np.concatenate(x) for x in zip(*parts)) for g, parts in groups.items()}

PROPS = read_props(sys.argv[1])
os.makedirs(OUT, exist_ok=True)
SOFT = ("Helmet", "Pauldron_L", "Pauldron_R", "Greave_L", "Greave_R", "Pelt", "RopeCoil", "NetHip")

# ---------- 主角 ----------（骨頭長度不改：動作、商店的裝備都照原本的位置）
HERO = {"chest": (1.10, 1, 1.08), "upperarm": (1.12, 1, 1.12), "lowerarm": (1.18, 1, 1.18), "wrist": (1.22, 1, 1.22), "hand": (1.2, 1.1, 1.2), "head": (1.15, 1.12, 1.15), "lowerleg": (1.12, 1, 1.12), "foot": (1.15, 1.08, 1.15), "spine": (.98, 1, .98)}
reshape("gladiator.glb", HERO).put("Sword", "bigsword", "handslot.r").put("Helmet", "plume", "head", (0, .10, .02), (0, 0, 0), .95, keep=True).put("Cape", "cape", "chest", (0, .28, 0)).save("hero", "gladiator")

# ---------- 頭目 ----------
reshape("elite/bull.glb", {"chest": (1.28, 1, 1.25), "spine": (1.12, 1, 1.12), "upperarm": (1.35, 1, 1.35), "lowerarm": (1.30, 1, 1.30), "wrist": (1.2, 1, 1.2), "hand": (1.2, 1.1, 1.2), "head": (1.12, 1, 1.12), "upperleg": (.95, 1, .95), "lowerleg": (.9, 1, .9), "foot": (1.1, 1, 1.1)}).put("Helmet", "horns", "head", (0, .32, .06), (0, 0, 0), 1.35, keep=True).save("bull", "elite")
reshape("elite/wall.glb", {"hips": (1.15, 1, 1.15), "spine": (1.25, 1, 1.22), "chest": (1.22, 1, 1.22), "upperarm": (1.2, 1, 1.2), "lowerarm": (1.2, 1, 1.2), "upperleg": (1.25, 1, 1.25), "lowerleg": (1.3, 1, 1.3), "foot": (1.2, 1, 1.2), "handslot.l": (1.18, 1.18, 1.0)}).put("Helmet", "tower", "head", (0, .42, 0), keep=True).put("Shield", "thorns", "handslot.l", (0, 0, .06), (90, 0, 0), keep=True).save("wall", "elite")
reshape("elite/spear.glb", {"hips": (.88, 1, .9), "spine": (.82, 1, .86), "chest": (.95, 1, .95), "upperarm": (.86, 1, .86), "lowerarm": (.95, 1, .95), "upperleg": (.86, 1, .86), "lowerleg": (.88, 1, .88)}).put("Helmet", "antlers", "head", (0, .36, .02), (0, 0, 0), 1.25, keep=True).put("Quiver", "quiver", "chest", (0, .12, -.36), (0, 0, 24)).save("spear", "elite")
reshape("elite/champion.glb", {"chest": (1.12, 1, 1.1), "upperarm": (1.15, 1, 1.15), "lowerarm": (1.15, 1, 1.15), "head": (1.05, 1, 1.05)}).put("Sun", "sun", "chest", (0, .52, -.46), (0, 0, 0), 1.15).save("champion", "elite")

# ---------- 五種對手 ----------
reshape("elite/crack.glb", {"hips": (1.45, 1, 1.4), "spine": (1.45, 1.1, 1.35), "chest": (1.30, 1.0, 1.35), "upperarm": (1.35, 1.0, 1.35), "lowerarm": (1.3, 1.0, 1.3), "wrist": (1.25, 1, 1.25), "hand": (1.2, 1.1, 1.2), "upperleg": (1.35, .84, 1.35), "lowerleg": (1.3, .84, 1.3), "foot": (1.25, 1.05, 1.25), "head": (.95, .92, .95)}, belly=0.34) \
    .drop(*SOFT).put("Sword", "hammer", "handslot.r", scale=.80).save("big", "elite")
reshape("elite/triple.glb", {"hips": (.70, 1, .75), "spine": (.66, 1.0, .72), "chest": (.70, .95, .72), "shoulder": (.8, .9, .8), "upperarm": (.62, 1.12, .62), "lowerarm": (.62, 1.15, .62), "hand": (1.05, 1.1, 1.05), "wrist": (.75, 1, .75), "upperleg": (.62, .98, .62), "lowerleg": (.62, 1.02, .62), "foot": (.95, 1.1, .95), "head": (1.12, 1.08, 1.12)}, lean={"chest": 20, "head": -18}) \
    .drop(*SOFT).put("Sword", "knife", "handslot.r", scale=1.35).put("Sword_L", "knife", "handslot.l", scale=1.35).put("Helmet", "scarf", "head", (0, .25, 0)).save("monkey", "elite")
reshape("elite/wall.glb", {"hips": (1.12, 1, 1.12), "spine": (1.12, 1, 1.12), "chest": (1.1, 1, 1.1), "upperleg": (1.15, .85, 1.15), "lowerleg": (1.15, .85, 1.15)}) \
    .drop("Pauldron_L", "Pauldron_R").put("Shield", "shield", "handslot.l").save("shield", "elite")
reshape("elite/spear.glb", {"hips": (.74, 1, .8), "spine": (.70, 1.5, .78), "chest": (.72, 1.12, .78), "shoulder": (.8, .92, .8), "upperarm": (.66, 1.05, .66), "lowerarm": (.68, 1.05, .68), "wrist": (.8, 1, .8), "upperleg": (.66, 1.28, .66), "lowerleg": (.68, 1.28, .68), "foot": (.9, 1, .9), "head": (.92, 1.02, .92)}) \
    .drop(*SOFT).put("Sword", "spear", "handslot.r").put("Helmet", "hat", "head", (0, .33, 0)).save("lancer", "elite")
reshape("elite/net.glb", {"hips": (1.1, 1, 1.1), "spine": (1.05, .9, 1.1), "chest": (.92, .9, 1.0), "upperarm": (.88, .85, .88), "lowerarm": (.9, .85, .9), "hand": (1.15, 1.1, 1.15), "upperleg": (1.0, .66, 1.0), "lowerleg": (1.0, .66, 1.0), "foot": (1.2, 1.15, 1.2), "head": (1.22, 1.15, 1.22)}, belly=.10) \
    .drop(*SOFT).put("Barrel", "barrel", "chest", (0, .15, -.55)).put("Sword", "torch", "handslot.r").put("Helmet", "cap", "head", (0, .28, 0)).save("bomber", "elite")
