# Sculta 出來的零件 → 零件.glb，照 角色表.json 的數字放到 Tripo 身體上。每一件一個網格，頂點色（透明度 0＝隊伍色、0.5＝金屬、1＝一般）、UV 是 -1、法線照角度抹圓。
import json, struct, sys, os
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = sys.argv[1], os.path.join(HERE, "..", "零件.glb")
SOFT = lambda name: np.cos(np.radians(75 if name in ("drape", "cape", "neckerchief", "crest") else 52))   # 兩面夾角小於這個就抹圓，布抹得更圓
HELD = ("big_hammer", "monkey_knife", "bull_axe")
CAST = json.load(open(os.path.join(HERE, "..", "角色表.json"), encoding="utf8")); BONES = json.load(open(os.path.join(HERE, "..", "骨架.json"), encoding="utf8"))
b = open(SRC, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20+n]); buf = b[20+n+8:]
def view(i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; c = {"SCALAR": 1, "VEC3": 3}[a["type"]]
    t = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
    return np.frombuffer(buf, t, a["count"]*c, v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, c)
groups = {}
for nd in j["nodes"]:
    if "mesh" not in nd: continue
    # 長得一樣的零件 Sculta 會共用網格，位置寫在節點上，這裡乘回去。
    x, y, z, w = nd.get("rotation", [0, 0, 0, 1])
    M = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])*np.array(nd.get("scale", [1, 1, 1]))
    group = nd["name"].split("__")[0]
    for p in j["meshes"][nd["mesh"]]["primitives"]:
        m = j["materials"][p["material"]]; kind = m["name"].split(":")[0]
        c = np.array(m["pbrMetallicRoughness"].get("baseColorFactor", [1, 1, 1, 1]))[:3]
        P = view(p["attributes"]["POSITION"])[view(p["indices"]).reshape(-1)].astype(float)@M.T+np.array(nd.get("translation", [0, 0, 0]))
        P = P.reshape(-1, 3, 3)
        if nd["name"] == "crest__plume":        # 羽冠前後兩頭往中間收圓，從正面看是水滴形，不是切平的一片
            Q = P-[0, .905, -.050]; Q[..., 2] /= .74; a = np.degrees(np.arctan2(Q[..., 1], Q[..., 2])); R = np.hypot(Q[..., 1], Q[..., 2])
            t = np.maximum(np.clip((81-a)/36, 0, 1), np.clip((a-144)/36, 0, 1)*.75); k = np.sqrt(1-(t*.97)**2)
            R = 0.36+(R-0.36)*k; P[..., 0] *= k; a = np.radians(a); P[..., 1] = .905+R*np.sin(a); P[..., 2] = -.050+R*np.cos(a)*.74
        F = np.cross(P[:, 1]-P[:, 0], P[:, 2]-P[:, 0]); area = np.linalg.norm(F, axis=1); keep = area > 1e-10
        P, F, area = P[keep], F[keep], area[keep]; U = F/area[:, None]
        # 角的大小當權重，三角形怎麼切都一樣圓。
        ang = np.stack([np.arccos(np.clip(np.einsum("ij,ij->i", *(lambda x, y: (x/np.linalg.norm(x, axis=1, keepdims=True), y/np.linalg.norm(y, axis=1, keepdims=True)))(P[:, (k+1) % 3]-P[:, k], P[:, (k+2) % 3]-P[:, k])), -1, 1)) for k in range(3)], 1)
        key = np.unique(np.round(P.reshape(-1, 3), 5), axis=0, return_inverse=True)[1].reshape(-1); face = np.repeat(np.arange(len(P)), 3)
        around = {}
        for i, k in enumerate(key): around.setdefault(k, []).append(i)
        N = np.zeros((len(key), 3))
        for i, k in enumerate(key):
            near = np.array(around[k]); f = face[near]; good = U[f]@U[face[i]] > SOFT(group)
            N[i] = (U[f[good]]*(ang.reshape(-1)[near[good]]*area[f[good]])[:, None]).sum(0)
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        V = P.reshape(-1, 3); y = V[:, 1]; shade = np.ones(len(V))
        if group not in HELD and kind != "glow": shade = 0.84+0.24*(y-y.min())/max(np.ptp(y), .02)
        if nd["name"] == "crest__plume":        # 羽冠：每 9 度一束，一束亮一束暗，根部再暗一點，輪廓保持圓
            mid = P.mean(1)-[0, .905, -.050]; mid[:, 2] /= .74; turn = np.degrees(np.arctan2(mid[:, 1], mid[:, 2])); away = np.hypot(V[:, 1]-.905, (V[:, 2]+.050)/.74)
            shade = np.repeat(np.where(np.floor(turn/9) % 2 == 0, 1.0, .74), 3)*np.clip(.66+(away-.15)*1.1, .66, 1.0)
        C = np.c_[np.clip(c[None]*shade[:, None]*(1.35 if kind == "glow" else 1), 0, 1), np.full(len(V), {"team": 0.0, "metal": 0.5}.get(kind, 1.0))]
        groups.setdefault(group, []).append(np.c_[V, N, C, np.full((len(V), 2), (-1, -1))])
# 角色表的零件：骨＝掛哪根骨頭。原點＝零件自己的基準點，放到＝移到新身體的哪裡，倍率＝左右、上下、前後各放大幾倍，低頭＝往前傾幾度。
# 沿＝順著前臂的零件（Sculta 的 Z 軸）：粗＝半徑放大幾倍、長＝長度放大幾倍、收＝手腕那頭再縮幾成、起＝從手肘往手腕移多少（前臂長度的幾成）、偏＝圓心往旁邊挪。名字結尾 @l、@r＝左右各一個，右邊是左邊鏡射。
def carry(rows, who, c, side):
    P, N, rest = rows[:, :3], rows[:, 3:6], rows[:, 6:]; flip = np.diag([-1.0 if side == "r" else 1.0, 1, 1])
    if "沿" in c:
        a, h = np.array(BONES[who][c["沿"][0]]), np.array(BONES[who][c["沿"][1]]); y = (h-a)/np.linalg.norm(h-a); x = np.cross(y, [0, 0, 1.]); x /= np.linalg.norm(x); z = np.cross(x, y)
        P = P*np.c_[1-c.get("收", 0)*P[:, 1]/.13, np.ones(len(P)), 1-c.get("收", 0)*P[:, 1]/.13]; k = np.array([c["粗"], c.get("長", 1), c["粗"]*c.get("扁", 1)]); M = np.stack([x, y, z], 1); ro = np.radians(c.get("轉", 0)); M = M@np.array([[np.cos(ro), 0, np.sin(ro)], [0, 1, 0], [-np.sin(ro), 0, np.cos(ro)]]); P = (P*k)@M.T+a+y*np.linalg.norm(h-a)*c["起"]+np.array(c.get("偏", [0, 0, 0])); N = (N/k)@M.T
    else:
        k = np.array(c.get("倍率", [1, 1, 1])); t = np.radians(c.get("低頭", 0)); R = np.array([[1, 0, 0], [0, np.cos(t), -np.sin(t)], [0, np.sin(t), np.cos(t)]]); P = ((P-c["原點"])*k)@R.T+c["放到"]; N = (N/k)@R.T
    N = N/np.linalg.norm(N, axis=1, keepdims=True); out = np.c_[P@flip, N@flip, rest]
    return out.reshape(-1, 3, 12)[:, ::-1].reshape(-1, 12) if side == "r" else out
ready = {}
for who, c in CAST.items():
    if who not in BONES: continue
    for name, row in c["零件"].items():
        base, _, side = name.partition("@"); assert base in groups, "Sculta 沒有這個零件：%s" % base
        ready[name.replace("@", "_")] = [carry(np.concatenate(groups[base]), who, row, side)]
    for h in ("右手", "左手"):
        if c[h] in groups: k = c.get("武器倍率", 1); ready[c[h]] = [np.c_[g[:, :3]*k, g[:, 3:]] for g in groups[c[h]]]
groups = ready
nodes, meshes, views, acc, blob, size = [], [], [], [], b"", {}
def put(a, kind, target):
    global blob
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target}); blob += a.tobytes(); blob += b"\0"*(-len(blob) % 4)
    one = {"bufferView": len(views)-1, "componentType": {"f": 5126, "u": 5123}[a.dtype.kind], "count": len(a), "type": kind}
    if target == 34962: one.update(min=a.min(0).tolist(), max=a.max(0).tolist())
    acc.append(one); return len(acc)-1
for name, parts in groups.items():
    rows = np.round(np.concatenate(parts), 5).astype("<f4"); rows, idx = np.unique(rows, axis=0, return_inverse=True); size[name] = len(idx)//3
    at = {"POSITION": put(rows[:, :3], "VEC3", 34962), "NORMAL": put(rows[:, 3:6], "VEC3", 34962), "TEXCOORD_0": put(rows[:, 10:], "VEC2", 34962), "COLOR_0": put(rows[:, 6:10], "VEC4", 34962)}
    meshes.append({"name": name, "primitives": [{"attributes": at, "indices": put(idx.reshape(-1).astype("<u2"), "SCALAR", 34963), "material": 0}]}); nodes.append({"name": name, "mesh": len(meshes)-1})
doc = {"asset": {"version": "2.0", "generator": "sculta+bake.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes, "materials": [{"name": "gear"}], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
head = json.dumps(doc).encode(); head += b" "*(-len(head) % 4)
open(OUT, "wb").write(struct.pack("<III", 0x46546C67, 2, 28+len(head)+len(blob))+struct.pack("<II", len(head), 0x4E4F534A)+head+struct.pack("<II", len(blob), 0x004E4942)+blob)
print("面數", size)
