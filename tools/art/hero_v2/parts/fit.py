# 量素體：把背帶、斜披布這些要貼身的東西沿著軀幹繞一圈的點算出來，寫成 Sculta 看得懂的清單。
# 座標跟 gear.sculta 一樣：+X 角色的左手邊、-Y 正面、Z 朝上，光頭身高＝1。
import json, struct, sys, os
import numpy as np
from scipy.spatial import ConvexHull
HERE = os.path.dirname(os.path.abspath(__file__))
b = open(os.path.join(HERE, "..", "body.glb"), "rb").read(); n = struct.unpack("<I", b[12:16])[0]
j = json.loads(b[20:20+n]); buf = b[20+n+8:]
def view(i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    t = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]); o = v.get("byteOffset", 0)+a.get("byteOffset", 0); s = v.get("byteStride", 0) or t.itemsize*c
    return np.stack([np.frombuffer(buf, t, c, o+s*k) for k in range(a["count"])])
p = j["meshes"][0]["primitives"][0]; at = p["attributes"]
P = view(at["POSITION"]).astype(float); P = np.c_[-P[:, 2], -P[:, 0], P[:, 1]]
names = [j["nodes"][k]["name"].split(":")[1] for k in j["skins"][0]["joints"]]
J, W = view(at["JOINTS_0"]), view(at["WEIGHTS_0"]).astype(float); dom = np.array(names)[J[np.arange(len(P)), W.argmax(1)]]
I = view(p["indices"]).reshape(-1, 3).astype(int)
torso = np.isin(dom, ["Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"])
T = I[torso[I].all(1)]
rng = np.random.default_rng(1); r = np.sqrt(rng.random((len(T), 60, 1))); q = rng.random((len(T), 60, 1))
S = (P[T[:, 0], None]*(1-r)+P[T[:, 1], None]*r*(1-q)+P[T[:, 2], None]*r*q).reshape(-1, 3)

def loop(a, b, shift, gap, count):
    """通過 a、b（正面看的兩點）而且平行 Y 軸的平面，切軀幹一圈，往外推 gap。"""
    a, b = np.array([a[0], 0, a[1]]), np.array([b[0], 0, b[1]]); d = (b-a)/np.linalg.norm(b-a); nrm = np.cross(d, [0, 1, 0])
    o = a+nrm*shift; s = S[abs((S-o)@nrm) < .010]; long = np.linalg.norm(b-a)
    uv = np.c_[(s-o)@d, s[:, 1]]; uv = uv[(uv[:, 0] > -.03) & (uv[:, 0] < long+.03)]
    h = uv[ConvexHull(uv).vertices]; mid = (h.max(0)+h.min(0))/2; rad = (h.max(0)-h.min(0))/2
    # 每個方向從中心往外量到凸包邊上（用橢圓角度，點才分得平均）。
    out = []; want, count = count, 96      # 先切很細再抹平，最後才抽稀，帶子才不會縮進肉裡
    for k in range(count):
        w = 2*np.pi*k/count; ray = np.array([np.cos(w)*rad[0], np.sin(w)*rad[1]]); best = 0
        for e, f in zip(h, np.roll(h, -1, 0)):
            m = np.c_[ray, e-f]
            if abs(np.linalg.det(m)) > 1e-12:
                t, u = np.linalg.solve(m, e-mid)
                if t > 0 and -1e-6 <= u <= 1+1e-6: best = max(best, t)
        out.append(mid+ray*best)
    out = np.array(out); back = np.roll(out, 1, 0); fwd = np.roll(out, -1, 0); out = (out*2+back+fwd)/4
    for _ in range(12): out = (out*2+np.roll(out, 1, 0)+np.roll(out, -1, 0))/4
    back = np.roll(out, 1, 0); fwd = np.roll(out, -1, 0)
    tan = fwd-back; side = np.c_[tan[:, 1], -tan[:, 0]]; side /= np.linalg.norm(side, axis=1, keepdims=True)
    out = out+side*gap*np.sign(((out-mid)*side).sum(1, keepdims=True))
    out = out[np.arange(want)*count//want]
    return o+out[:, :1]*d+np.c_[np.zeros(want), out[:, 1], np.zeros(want)]

def text(rows): return "[" + ", ".join("[" + ", ".join("(%.4f,%.4f,%.4f)" % tuple(q) for q in row) + "]" for row in rows) + "]"
def band(name, a, b, width, gap, count, rows=2):
    print("%s = %s" % (name, text([loop(a, b, width*(k/(rows-1)-.5), gap(k) if callable(gap) else gap, count) for k in range(rows)])))

band("strap_pts", (.105, .765), (-.115, .520), .046, .014, 16)
band("drape_pts", (.100, .770), (-.110, .545), .125, lambda k: (.012, .030, .018, .030, .012)[k], 22, 5)
band("sling_pts", (.088, .775), (.088, .520), .036, .013, 14)
