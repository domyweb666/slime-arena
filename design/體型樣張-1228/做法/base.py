# 讀素體，把臉清乾淨：眉骨抹平、鬍子眉毛嘴巴塗回皮膚。算一次存 .autotest/bodies/base.npz，heads.py 再拿去捏成每個人。
# 座標跟 gear.sculta 一樣：+X 角色的左手邊、-Y 正面、Z 朝上，光頭身高＝1。
import json, struct, io, sys
import numpy as np, cv2
from PIL import Image
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix, diags, identity
from scipy.sparse.linalg import spsolve
SRC, OUT = "design/裝備系統樣張-1228/素體.glb", ".autotest/bodies/base.npz"
b = open(SRC, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20+n]); buf = b[28+n:]
def view(i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    t = np.dtype({5121: "u1", 5123: "<u2", 5126: "<f4"}[a["componentType"]]); o = v.get("byteOffset", 0)+a.get("byteOffset", 0)
    return np.frombuffer(buf, t, a["count"]*c, o).reshape(-1, c)
at = j["meshes"][0]["primitives"][0]["attributes"]
P = view(at["POSITION"]).astype(float); P = np.c_[-P[:, 2], -P[:, 0], P[:, 1]]
N = view(at["NORMAL"]).astype(float); N = np.c_[-N[:, 2], -N[:, 0], N[:, 1]]
UV = view(at["TEXCOORD_0"]).astype(float); I = view(5).reshape(-1, 3).astype(int)
names = [j["nodes"][k]["name"].split(":")[1] for k in j["skins"][0]["joints"]]
J, W = view(at["JOINTS_0"]), view(at["WEIGHTS_0"]).astype(float); dom = np.array(names)[J[np.arange(len(P)), W.argmax(1)]]
v = j["bufferViews"][6]; tex = np.asarray(Image.open(io.BytesIO(buf[v["byteOffset"]:v["byteOffset"]+v["byteLength"]])).convert("RGB")).astype(np.float32)/255
S = tex.shape[0]
head = np.isin(dom, ["Head", "HeadTop_End", "Neck"]); ball = np.zeros(len(P), int)          # 1＝左眼珠 2＝右眼珠
weld, inv = np.unique(np.round(P, 5), axis=0, return_inverse=True); inv = inv.reshape(-1); T = inv[I]
from scipy.sparse.csgraph import connected_components
E = np.r_[T[:, :2], T[:, 1:], T[:, ::2]]; A = coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), shape=(len(weld),)*2).tocsr(); A = ((A+A.T) > 0).astype(float)
lab = connected_components(A)[1]
for c in range(lab.max()+1):
    m = lab == c
    if weld[m][:, 2].min() > .8: ball[m[inv]] = 1 if weld[m][:, 0].mean() > 0 else 2
# 每個貼圖點對到身上哪裡
tri = I[head[I].any(1)]; mapP = np.zeros((S, S, 3), np.float32); mapN = np.zeros((S, S, 3), np.float32); mapV = np.full((S, S, 3), -1, np.int32); mapB = np.zeros((S, S, 3), np.float32)
for f in tri:
    q = UV[f]*S-.5; lo = np.floor(q.min(0)).astype(int)-2; hi = np.ceil(q.max(0)).astype(int)+3
    X, Y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1])); d = np.linalg.det(np.c_[q[1]-q[0], q[2]-q[0]])
    if abs(d) < 1e-9: continue
    l1 = ((X-q[0, 0])*(q[2, 1]-q[0, 1])-(Y-q[0, 1])*(q[2, 0]-q[0, 0]))/d; l2 = ((q[1, 0]-q[0, 0])*(Y-q[0, 1])-(q[1, 1]-q[0, 1])*(X-q[0, 0]))/d
    B = np.stack([1-l1-l2, l1, l2], -1); inside = B.min(-1); pad = 2.0/max(np.sqrt(abs(d)), 1)
    old = mapB[Y % S, X % S].min(-1); had = mapV[Y % S, X % S, 0] >= 0
    ok = (inside > -1e-6) | ((inside > -pad) & (~had | (inside > old)))
    mapV[Y[ok] % S, X[ok] % S] = f; mapB[Y[ok] % S, X[ok] % S] = B[ok]
on = mapV[..., 0] >= 0; vi, ba = mapV[on], mapB[on]
pos = np.einsum("ij,ijk->ik", ba, P[vi]); eye = ball[vi[:, 0]]; col = tex[on]
def hsv(c): return cv2.cvtColor(c.reshape(-1, 1, 3).astype(np.float32), cv2.COLOR_RGB2HSV).reshape(-1, 3)
h = hsv(col); face = eye == 0
# 皮膚＝夠亮又夠橘；鬍子眉毛周圍再多挖一圈
dirty = face & ((h[:, 2] < .50) | (h[:, 1] < .28)) & (pos[:, 2] > .72)
z, x, y = pos[:, 2], pos[:, 0], pos[:, 1]
near = cKDTree(pos[dirty][::3]).query(pos, distance_upper_bound=.009)[0] < .009
mouth = (abs(x) < .055) & (y < -.04) & (z > .755) & (z < .822)
crease = (abs(x) < .075) & (y < -.05) & (z > .845) & (z < .925)
hole = face & (near | mouth | crease) & ~((y > .02) & (z > .80) & (abs(x) > .09))
good = face & ~hole & (h[:, 2] > .5); src = np.flatnonzero(good)[::7]; kd = cKDTree(pos[src]); todo = np.flatnonzero(hole)
clean = col.copy(); d, k = kd.query(pos[todo], k=400); w = np.exp(-(d/np.maximum(d[:, :1]+.018, .02))**2); clean[todo] = (col[src][k]*w[..., None]).sum(1)/w.sum(1, keepdims=True)
cheek = np.median(col[good & (z > .82) & (z < .85) & (y < -.03) & (abs(x) > .05)], 0); fore = np.median(col[good & (z > .93) & (y < -.03)], 0); far = np.clip(d[:, :1]/.03, 0, 1)*.8; shade = (.80+.20*np.clip((z[todo]-.735)/.05, 0, 1))[:, None]; front = np.clip((-.02-y[todo])/.04, 0, 1)[:, None]
clean[todo] = clean[todo]*(1-far*front)+(cheek*.6+fore*.4)*shade*far*front
print("要補的點", hole.sum(), "眼珠", (eye > 0).sum())
# 眉骨抹平：深色眉毛那一圈的點用周圍的面重新撐平
vc = hsv(tex[np.clip((UV[:, 1]*S).astype(int), 0, S-1), np.clip((UV[:, 0]*S).astype(int), 0, S-1)])
wx = weld; br = np.zeros(len(weld), bool)
br[(abs(wx[:, 0]) < .082) & (wx[:, 1] < -.045) & (wx[:, 2] > .872) & (wx[:, 2] < .925)] = True
br |= (abs(wx[:, 0]) < .064) & (wx[:, 1] < -.060) & (wx[:, 2] > .764) & (wx[:, 2] < .8245)     # 嘴唇跟鬍子的凹凸也抹掉
br &= ~np.isin(np.arange(len(weld)), inv[ball > 0])
deg = np.asarray(A.sum(1)).reshape(-1); L = identity(len(weld))-diags(1/np.maximum(deg, 1))@A; M = (L.T@L).tocsr(); f, r = np.flatnonzero(br), np.flatnonzero(~br)
flat = weld.copy(); flat[f] = spsolve(M[f][:, f].tocsc(), -(M[f][:, r]@weld[r]))
print("抹平的點", br.sum(), "最多移動", np.linalg.norm(flat-weld, axis=1).max())
np.savez(OUT, P=P, N=N, UV=UV, I=I, head=head, ball=ball, flat=flat[inv], inv=inv, tex=tex, on=on, vi=vi, ba=ba, col=col, clean=clean, eye=eye)
