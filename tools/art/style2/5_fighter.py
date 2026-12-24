"""第五步：大劍客換貼圖、調剪影。骨架、動作、節點名、貼圖座標都不動，只改頂點位置與顏色。
先跑過 tools/art/gladiator/1_body_sdf.py 和 2_build.py（GLAD_WORK 指到中間檔資料夾），再跑這支：
GLAD_WORK=... python 5_fighter.py    輸出 payload/assets/gladiator/ 的 glb、base、mask
"""
import json
import re
import struct
from s2 import *

GDIR = os.path.join(HERE, "..", "gladiator")
DST = os.path.join(OUT, "assets/gladiator")
os.makedirs(DST, exist_ok=True)
os.environ["GLAD_OUT"] = DST
sys.path.insert(0, GDIR)
import paint_lib as pl
from common import MATS

# ================= 貼圖：沿用 3_paint.py 的畫法，換色階、加重明暗 =================
stops = lambda n: [(i / 6, c) for i, c in enumerate(RAMP[n])]
pl.BRONZE, pl.GOLD, pl.STEEL = stops("bronze"), stops("gold"), stops("iron")


def light(n):
    """上面亮、側面掉得快、朝下的地方留一點冷反光"""
    d = n @ pl.L
    return np.clip(.40 + .66 * d, 0, 1) ** 1.25 + .12 * np.clip(-n[:, 2], 0, 1)


def leather(self, extra, dark=1.0):
    t = (.06 + .74 * self.lt * (.30 + .70 * self.ao)) * dark + extra * 1.3
    return pl.ramp(t, stops("leather"))


def metal(self, n, extra, st_=None):
    """三段金屬：上緣白、中間暗帶、底部冷反光"""
    b = np.interp(n @ pl.L, [-1, -.45, -.05, .25, .55, .82, 1.0], [.30, .10, .16, .34, .52, .74, .92])
    return pl.ramp(b * (.35 + .65 * self.ao) + extra * 1.25, st_ or pl.BRONZE)


old_init, old_save = pl.Canvas.__init__, pl.Canvas.save


def init(self, *a, **k):
    old_init(self, *a, **k)
    self.ao = np.clip(self.ao, 0, 1) ** 1.55
    self.dents = self.dents * 1.35


def save_(self, col, team, base_png, mask_png, size=1024):
    M, s_ = self.M, np.abs(self.PR[:, 0])
    is_blade = M == MATS["blade"]
    gold = np.isin(M, [MATS[n] for n in ("guard", "pommel", "buckle")])
    lum = col @ np.array([.3, .59, .11])
    # 隊伍色：暗處再壓、亮處拉開，中間調飽滿
    t = team > .5
    g = col[t, 0]
    col[t] = np.clip(.10 + 1.02 * g ** 1.25, 0, 1)[:, None]
    # 刃：冷鋼底、亮刃口
    b = is_blade
    e = st(.58, .70, s_[b])
    col[b] = np.clip(col[b] * (1.02, 1.06, 1.16) + (.05, .06, .08) + e[:, None] * (.10, .16, .20), 0, 1)
    old_save(self, col, team, base_png, mask_png, size)
    # 遮罩：R 隊伍色、G 會反光的地方
    gl = np.zeros((self.S, self.S), np.float32)
    v = np.zeros(len(M), np.float32)
    v[b] = .45 + .55 * e
    v[gold] = .55
    metalish = np.isin(M, [MATS[n] for n in ("bronze", "helmet")]) & ~t
    v[metalish] = .35 * st(.35, .8, lum[metalish])
    gl[self.on] = v
    gl = np.asarray(Image.fromarray((gaussian_filter(gl, 1.2) * 255).astype(np.uint8)).resize((size, size), Image.BOX))
    r = np.asarray(Image.open(mask_png).convert("L"))
    Image.fromarray(np.dstack([r, gl, np.zeros_like(r)])).save(mask_png)
    # 整張再推一次對比：暗處偏紫，亮處偏暖
    im = np.asarray(Image.open(base_png).convert("RGB"), np.float32) / 255
    y = im @ np.array((.3, .59, .11), np.float32)
    w = (r / 255.)[..., None]
    k = np.clip(im * (1 + .30 * (st(.2, .75, y) - .5)[..., None]), 0, 1)
    k = k + (np.array((.030, .004, .045)) * (1 - st(0, .30, y))[..., None])
    k = np.clip(y[..., None] + (k - y[..., None]) * 1.14, 0, 1)
    Image.fromarray(((k * (1 - w) + im * w) * 255).astype(np.uint8)).save(base_png)


pl.light, pl.Canvas.__init__, pl.Canvas.save, pl.Canvas.leather, pl.Canvas.metal = light, init, save_, leather, metal
src = open(os.path.join(GDIR, "3_paint.py"), encoding="utf8").read()
SK = "[" + ", ".join("(%.3f, %r)" % (a, b) for a, b in stops("skin")) + "]"
src, n = re.subn(r"\[\(0, \(52, 20, 24\)\).*?\(1, \(255, 222, 168\)\)\]", SK, src, count=1, flags=re.S)
assert n == 1, "3_paint.py 的皮膚色階找不到了"
src = src.replace("t = 0.10 + 0.62 * lt * (0.45 + 0.55 * A)", "t = 0.05 + 0.80 * lt * (0.30 + 0.70 * A)", 1)
exec(compile(src, "3_paint.py", "exec"), {"__name__": "paint", "__file__": os.path.join(GDIR, "3_paint.py")})

# ================= 剪影：依骨頭放大，權重混合，關節不動 =================
raw = open(os.path.join(REPO, "assets/gladiator/gladiator.glb"), "rb").read()
n = struct.unpack("<I", raw[12:16])[0]
J, buf = json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def acc(i):
    a = J["accessors"][i]
    v = J["bufferViews"][a["bufferView"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    assert "byteStride" not in v
    return np.frombuffer(bytes(buf[o:o + a["count"] * NC[a["type"]] * CT[a["componentType"]]().nbytes]), CT[a["componentType"]]).reshape(a["count"], -1).copy()


def add(arr, like):
    """新資料接在檔尾，回傳 accessor 編號"""
    a = dict(J["accessors"][like])
    while len(buf) % 4:
        buf.append(0)
    J["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=arr.nbytes, target=J["bufferViews"][a["bufferView"]].get("target", 34962)))
    buf.extend(arr.tobytes())
    a.update(bufferView=len(J["bufferViews"]) - 1, count=arr.size if a["type"] == "SCALAR" else len(arr))
    a.pop("byteOffset", None)
    if "min" in a:
        a["min"], a["max"] = arr.reshape(len(arr), -1).min(0).tolist(), arr.reshape(len(arr), -1).max(0).tolist()
    J["accessors"].append(a)
    return len(J["accessors"]) - 1


sk = J["skins"][0]
names = [J["nodes"][i]["name"] for i in sk["joints"]]
IB = acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
REST = np.linalg.inv(IB)
ix = {q: i for i, q in enumerate(names)}
# 骨頭：（粗細倍率, 長度方向倍率）
GROW = {"lowerarm": (1.34, 1), "wrist": (1.30, 1), "hand": (1.30, 1.18), "upperarm": (1.16, 1), "lowerleg": (1.26, 1), "foot": (1.34, 1.16), "toes": (1.30, 1.20),
        "upperleg": (1.10, 1), "pauldron": (1.30, 1.30), "head": (1.10, 1.10), "chest": (1.08, 1), "shoulder": (1.08, 1)}
msk = np.asarray(Image.open(DST + "/gladiator_mask.png"))[..., 0] / 255
UVB = None


def grow(P, jt, wt):
    out = np.zeros_like(P)
    h = np.c_[P, np.ones(len(P))]
    for c in range(4):
        for j in np.unique(jt[:, c]):
            m = (jt[:, c] == j) & (wt[:, c] > 0)
            if not m.any():
                continue
            nm = re.split(r"[._]", names[j])[0]
            q = h[m] @ IB[j].T                          # 骨頭自己的座標，Y 沿著骨頭
            r_, l_ = GROW.get(nm, (1, 1))
            q[:, [0, 2]] *= r_
            q[:, 1] *= l_
            if nm == "handslot":                          # 大劍：長度不變，刃加寬加厚，護手與柄頭加大
                b = st(.12, .22, q[:, 1])
                q[:, 0] *= 1.30 + .14 * b
                q[:, 2] *= 1.45
            out[m] += wt[m, c:c + 1] * (q @ REST[j].T)[:, :3]
    return out


def spikes(items, V_, jt, wt, uv3):
    """加尖刺。items：（根部位置, 方向, 長, 粗）"""
    P, N_, U, JT, WT = [], [], [], [], []
    for p, d, L_, rad in items:
        k = np.argmin(((V_ - p) ** 2).sum(1))
        d = d / np.linalg.norm(d)
        x = np.cross(d, (0, 0, 1) if abs(d[2]) < .9 else (1, 0, 0))
        x /= np.linalg.norm(x)
        y = np.cross(d, x)
        for i in range(5):
            a, b = 2 * np.pi * i / 5, 2 * np.pi * (i + 1) / 5
            e0, e1 = x * np.cos(a) + y * np.sin(a), x * np.cos(b) + y * np.sin(b)
            P += [p + e0 * rad - d * .02, p + e1 * rad - d * .02, p + d * L_]
            N_ += [e0, e1, (e0 + e1) / 2 + d]
            U += list(uv3)
            JT += [jt[k]] * 3
            WT += [wt[k]] * 3
    N_ = np.array(N_)
    return np.array(P), N_ / np.linalg.norm(N_, axis=1, keepdims=True), np.array(U), np.array(JT), np.array(WT)


T = np.load(os.environ["GLAD_WORK"] + "/tris.npz")          # 刃口最大的一塊三角形，尖刺借它的貼圖
cand = np.where((T["mat"] == MATS["blade"]) & (np.abs(T["par"][..., 0]).min(1) > .30))[0]
uvc = T["uv"][cand]
ar = np.abs(np.cross(uvc[:, 1] - uvc[:, 0], uvc[:, 2] - uvc[:, 0]))
uv3 = uvc[ar.argmax()].copy()
uv3[:, 1] = 1 - uv3[:, 1]
uv3 = uv3.mean(0) + (uv3 - uv3.mean(0)) * .8
total = 0
for nd in J["nodes"]:
    if "mesh" not in nd:
        continue
    for pr in J["meshes"][nd["mesh"]]["primitives"]:
        A = pr["attributes"]
        P0, N0, U0 = acc(A["POSITION"]), acc(A["NORMAL"]), acc(A["TEXCOORD_0"])
        jt, wt, I = acc(A["JOINTS_0"]), acc(A["WEIGHTS_0"]).astype(np.float32), acc(pr["indices"]).ravel()
        wt /= wt.sum(1, keepdims=True)
        P = grow(P0.astype(float), jt, wt)
        nm, items = nd["name"], []
        if nm == "Helmet":                                # 羽冠整片拉高、往後拖
            u = (U0 % 1 * 1023).astype(int)
            cr = msk[u[:, 1], u[:, 0]] > .5
            top = P[cr, 1].min() if cr.any() else 0
            hgt = np.clip((P[:, 1] - 1.95) / .2, 0, 1) * cr
            P[:, 1] += hgt * .15
            P[:, 2] -= hgt * .06
        if nm.startswith("Pauldron"):
            sg = 1 if P[:, 0].mean() > 0 else -1
            c = P.mean(0)
            P[:, 1] += .035
            for ang, z_, L_ in ((62, .02, .20), (36, .10, .17), (36, -.10, .17)):
                d = np.array((sg * np.cos(np.radians(ang)), np.sin(np.radians(ang)), z_ * 3))
                q = (P - c) @ (d / np.linalg.norm(d))
                items.append((P[q.argmax()] - d * .03, d, L_, .048))
        if nm == "Body":                                  # 護腕外側兩根尖刺
            for side in ("l", "r"):
                j = ix["lowerarm." + side] if "lowerarm." + side in ix else ix["lowerarm_" + side]
                sg = 1 if side == "l" else -1
                o, ax = REST[j][:3, 3], REST[j][:3, 1]
                out_ = np.array((sg * .75, .55, 0.0)) - ax * np.dot((sg * .75, .55, 0), ax)
                out_ /= np.linalg.norm(out_)
                for t in (.12, .20):
                    items.append((o + ax * t + out_ * .072, out_ - ax * .25, .11, .030))
        if items:
            p_, n_, u_, j_, w_ = spikes(items, P, jt, wt, uv3)
            I = np.concatenate([I, len(P) + np.arange(len(p_))])
            P, N0, U0, jt, wt = np.r_[P, p_], np.r_[N0, n_], np.r_[U0, u_], np.r_[jt, j_], np.r_[wt, w_]
        wo = acc(A["WEIGHTS_0"])
        wt = (wt * {np.uint8: 255, np.uint16: 65535}.get(wo.dtype.type, 1)).astype(wo.dtype)
        keys = dict(POSITION=P.astype(np.float32), NORMAL=N0.astype(np.float32), TEXCOORD_0=U0.astype(np.float32), JOINTS_0=jt.astype(acc(A["JOINTS_0"]).dtype), WEIGHTS_0=wt)
        for a_ in list(A):
            if a_ not in keys:
                del A[a_]
        for a_, v in keys.items():
            A[a_] = add(np.ascontiguousarray(v), A[a_])
        pr["indices"] = add(I.astype(acc(pr["indices"]).dtype), pr["indices"])
        total += len(I) // 3
while len(buf) % 4:
    buf.append(0)
J["buffers"][0]["byteLength"] = len(buf)
js = json.dumps(J, separators=(",", ":"), ensure_ascii=False).encode()
js += b" " * (-len(js) % 4)
open(DST + "/gladiator.glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
print("FIGHTER tris", total, os.path.getsize(DST + "/gladiator.glb") // 1024, "KB")
