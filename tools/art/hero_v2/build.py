"""大頭卡通主角：把 Tripo 的共用素體（body.glb）與 Sculta 的裝備（gear.glb）裝到「舊骨頭名字、新比例」的骨架上，
十一段動作照舊的換算過來，寫成跟 assets/foes/hero.glb 同樣結構的 glb。要 numpy、Pillow、scipy、numba。
用法：python build.py（約一分鐘）。做完要跑一次 Godot --headless --import。做法與換回舊的看 README.md。"""
import argparse, io, json, os, struct, subprocess, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
FOES = HERE + "../../../assets/foes/"
ASK = argparse.ArgumentParser()
ASK.add_argument("--body", default=HERE + "body.glb", help="素體，骨架要跟 body.glb 一樣")
ASK.add_argument("--gear", default=HERE + "gear.glb", help="零件")
ASK.add_argument("--moves", default=FOES + "hero.glb", help="骨頭名字與動作從哪個舊模型來")
ASK.add_argument("--out", default="hero_v2", help="assets/foes/ 底下的模型檔名")
ASK.add_argument("--skin", default="body", help="貼圖檔名的開頭：<skin>_base.png、<skin>_mask.png")
ASK.add_argument("--plain", action="store_true", help="動作照舊的，不加大")
ARGS = ASK.parse_args()
OLD, OUT = ARGS.moves, ARGS.out
TEXTURE = 1024

# ---------- 角色表：做別的角色就加一份（零件名看 gear.glb） ----------
# 網格 → [(零件, 怎麼跟著身體)]。骨頭名＝整塊跟著那根骨頭；"skin"＝貼著皮膚彎；"cape"＝披風；"hold"＝握在右手。
OUTFIT = {
    "Body": [("strap", "skin")],
    "Helmet": [("helm_roman", "head"), ("crest", "head")],
    "Pauldron_L": [("pauldron", "pauldron.l")],
    "Sword": [("sword", "hold")],
    "Cape": [("cape_roll", "skin"), ("cape", "cape")],
}
BONE = {"Helmet": "head", "Pauldron_L": "pauldron.l", "Sword": "handslot.r", "Cape": "chest"}

# ---------- 樣張定案的數字（design/裝備系統樣張-1228/gear_puppet.gd、puppet_look.gd） ----------
SIZE = 2.04                                                      # 素體總高 1.0 → 公尺
TURN = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)       # 素體面向 +X，遊戲面向 +Z
LIFT = 21.0                                                      # 抬頭幾度，俯角 42 度才看得到眼睛
SWING = {"run": 26.0, "leap_start": 10.0, "leap_air": 24.0}      # 披風往後飄幾度
FLUTTER = {"run": 4.0, "leap_air": 4.0, "idle": 1.5, "victory": 1.5}
UPRIGHT = (6.0, 14.0)                                            # 跳起來舉劍：頭變大了，劍往後仰會穿過頭盔。最多只准仰到「往前 6 度」，再往右手邊歪 14 度讓出臉
PIN = np.array([0, 0.765, -0.15]) * SIZE                         # 披風掛在脖子後面這一點
HINGE = np.array([0, 0.58, 0]) * SIZE                                          # 披風的骨頭放在身體裡面：放在背後的話，布娃娃仰躺時會沉到地下

# 新骨架的骨頭放在素體哪根骨頭的位置；旋轉照舊的，所以動作可以直接搬。
# 胸口放在 Spine1：布娃娃用胸口到肩膀的連線算上半身的方向，放在 Spine2 離肩膀只有 12 公分，會亂甩。
AT = {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "head": "Head"}
# 素體的骨頭 → 舊名（兩個名字＝各分一半）。
MAP = {"Hips": ["hips"], "Spine": ["spine"], "Spine1": ["spine", "chest"], "Spine2": ["chest"], "Neck": ["chest", "head"], "Head": ["head"], "HeadTop_End": ["head"]}
for S, s in (("Left", ".l"), ("Right", ".r")):
    AT.update({"shoulder" + s: S + "Shoulder", "upperarm" + s: S + "Arm", "lowerarm" + s: S + "ForeArm", "wrist" + s: S + "Hand", "hand" + s: S + "Hand",
               "pauldron" + s: S + "Arm", "upperleg" + s: S + "UpLeg", "lowerleg" + s: S + "Leg", "foot" + s: S + "Foot", "toes" + s: S + "ToeBase"})
    MAP.update({S + "Shoulder": ["shoulder" + s], S + "Arm": ["upperarm" + s], S + "ForeArm": ["lowerarm" + s], S + "Hand": ["hand" + s],
                S + "UpLeg": ["upperleg" + s], S + "Leg": ["lowerleg" + s], S + "Foot": ["foot" + s], S + "ToeBase": ["toes" + s], S + "Toe_End": ["toes" + s]})
TORSO = ["hips", "spine", "chest", "head", "shoulder.l", "shoulder.r"]

DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        b = open(path, "rb").read(); n = struct.unpack_from("<I", b, 12)[0]
        self.j, self.b = json.loads(b[20:20 + n]), b[28 + n:]
        self.nodes = self.j["nodes"]
        self.name = {n["name"].split(":")[-1]: i for i, n in enumerate(self.nodes)}
        self.up = {c: i for i, n in enumerate(self.nodes) for c in n.get("children", [])}
    def view(self, i):
        a = self.j["accessors"][i]; v = self.j["bufferViews"][a["bufferView"]]; assert not v.get("byteStride")
        return np.frombuffer(self.b, DT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
    def mesh(self, node):
        p = self.j["meshes"][self.nodes[node]["mesh"]]["primitives"][0]
        return {k: self.view(v).copy() for k, v in p["attributes"].items()}, self.view(p["indices"]).reshape(-1).astype(int)
    def world(self, i, pose={}):
        """每個節點的（旋轉, 位置）；縮放都是 1，不管。"""
        n = self.nodes[i]; r = mat(pose.get((i, "rotation"), n.get("rotation", [0, 0, 0, 1]))); t = np.array(pose.get((i, "translation"), n.get("translation", [0, 0, 0])), float)
        if i not in self.up: return r, t
        R, T = self.world(self.up[i], pose); return R @ r, R @ t + T


def mat(q):
    x, y, z, w = np.array(q, float) / np.linalg.norm(q)
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
def quat(m):
    k = np.array([[m[0,0]-m[1,1]-m[2,2], 0, 0, 0], [m[0,1]+m[1,0], m[1,1]-m[0,0]-m[2,2], 0, 0], [m[0,2]+m[2,0], m[1,2]+m[2,1], m[2,2]-m[0,0]-m[1,1], 0], [m[2,1]-m[1,2], m[0,2]-m[2,0], m[1,0]-m[0,1], m.trace()]]) / 3
    return np.linalg.eigh(k)[1][:, -1]
def unit(v): return v / np.linalg.norm(v)
def spin(axis, deg):
    a = np.radians(deg) / 2; return mat([*(unit(axis) * np.sin(a)), np.cos(a)])
def swing(a, b):
    """把 a 轉到 b 的最短旋轉。"""
    a, b = unit(a), unit(b); return mat([*np.cross(a, b), 1 + a @ b])
def frame(along, up):
    y = unit(along); x = unit(np.cross(y, up)); return np.stack([x, y, np.cross(x, y)], 1)
def m4(r, t=(0, 0, 0)):
    m = np.eye(4); m[:3, :3] = r; m[:3, 3] = t; return m

old, body, gear = Glb(OLD), Glb(ARGS.body), Glb(ARGS.gear)
ids = {n: i for n, i in old.name.items() if "mesh" not in old.nodes[i]}
oldrest = {n: old.world(i) for n, i in ids.items()}
trip = {n: (TURN @ body.world(i)[0], TURN @ body.world(i)[1] * SIZE) for n, i in body.name.items()}   # 素體站姿，遊戲的方向、公尺

# ---------- 一、新骨架的靜止姿勢 ----------
# 素體的四肢先擺成舊模型靜止的方向，再把舊骨頭放到那些關節上。
fix = {}
for S, s in (("Left", ".l"), ("Right", ".r")):
    for a, b, c, d in (("Arm", "ForeArm", "upperarm", "lowerarm"), ("ForeArm", "Hand", "lowerarm", "wrist"), ("UpLeg", "Leg", "upperleg", "lowerleg"), ("Leg", "Foot", "lowerleg", "foot")):
        fix[S + a] = swing(trip[S + b][1] - trip[S + a][1], oldrest[d + s][1] - oldrest[c + s][1])
sword, _ = old.mesh(old.name["Sword"]); slotR, slotT = oldrest["handslot.r"]
tip = sword["POSITION"][np.argmax(np.linalg.norm(sword["POSITION"] - slotT, axis=1))]
blade = slotR.T @ unit(tip - slotT)                              # 劍尖在掛點座標裡的方向
for S, s in (("Left", ".l"), ("Right", ".r")):
    mine = frame(trip[S + "Hand"][1] - trip[S + "ForeArm"][1], trip[S + "HandIndex1"][1] - trip[S + "HandPinky1"][1])
    fix[S + "Hand"] = frame(oldrest["wrist" + s][1] - oldrest["lowerarm" + s][1], oldrest["handslot" + s][0] @ blade) @ mine.T

posed = {}
def pose(n):
    """素體這根骨頭擺成舊靜止方向之後的（轉了多少, 位置）。"""
    if n not in posed:
        i = body.name[n]; p = body.nodes[body.up[i]]["name"].split(":")[-1]
        if p not in trip or n == "Hips" or p == "Armature": posed[n] = (np.eye(3), trip[n][1])
        else:
            R, T = pose(p); posed[n] = (fix.get(n, np.eye(3) if n in MAP else R), T + R @ (trip[n][1] - trip[p][1]))
    return posed[n]
newat = {b: pose(t)[1] for b, t in AT.items()}
grip = {}
for S, s in (("Left", ".l"), ("Right", ".r")):
    grip[s] = sum(pose(S + "Hand" + f)[1] for f in ("Middle2", "Middle4", "Thumb2")) / 3    # 握拳的中心
    newat["handslot" + s] = grip[s]
newat["cloth_b"] = HINGE
newat["cloth_f"] = newat["hips"] + oldrest["cloth_f"][1] - oldrest["hips"][1]
newat["root"] = np.zeros(3)
chain = ["root", "hips", "spine", "chest", "head"] + [b + s for s in (".l", ".r") for b in ("shoulder", "pauldron", "upperarm", "lowerarm", "wrist", "hand", "handslot", "upperleg", "lowerleg", "foot", "toes")] + ["cloth_f", "cloth_b"]
assert sorted(chain) == sorted(n for n in ids if n != "GladiatorRig")
parent = {b: old.nodes[old.up[ids[b]]]["name"] for b in chain}
rest = {b: (oldrest[b][0], newat[b]) for b in chain}; rest["GladiatorRig"] = (np.eye(3), np.zeros(3))
offset = {b: rest[parent[b]][0].T @ (rest[b][1] - rest[parent[b]][1]) for b in chain}

# ---------- 二、動作 ----------
ratio = rest["upperleg.l"][1][1] / oldrest["upperleg.l"][1][1]
print("髖關節 %.3f 公尺（舊的 %.3f）" % (rest["upperleg.l"][1][1], oldrest["upperleg.l"][1][1]))
miss = 0.0

def forward(rot, hips, cape=None):
    at = {"GladiatorRig": np.zeros(3)}
    for b in chain:
        at[b] = at[parent[b]] + (rot[parent[b]] @ offset[b])
        if b == "hips": at[b] = hips
        if b == "cloth_b" and cape is not None: at[b] = cape(at)
    return at

def frame_pose(clip, w, t, length):
    global miss
    was = {b: w[b] for b in chain}
    rot = {b: was[b][0] for b in chain}; rot["GladiatorRig"] = np.eye(3)
    turn = rot["head"] @ rest["head"][0].T
    rot["head"] = spin(turn[:, 0], -LIFT * (0.3 if clip == "victory" else 1)) @ rot["head"]
    for s in (".l", ".r"): rot["pauldron" + s] = rot["shoulder" + s] @ rest["shoulder" + s][0].T @ rest["pauldron" + s][0]   # 肩甲固定在肩膀上
    apart = was["handslot.l"][1] - was["handslot.r"][1]
    if clip.startswith("leap_"):
        d = was["handslot.r"][0] @ blade; back = np.degrees(np.arctan2(d[2], d[1])); up = max(UPRIGHT[0] - back, 0) if back > -150 else 0
        fixup = spin(np.array([0, 0, 1.0]), UPRIGHT[1] * min(up / 40, 1)) @ spin(np.array([1.0, 0, 0]), up)
        apart = fixup @ apart
        for b in ("wrist.r", "hand.r", "handslot.r", "wrist.l", "hand.l", "handslot.l"): rot[b] = fixup @ rot[b]
    chest = rot["chest"] @ rest["chest"][0].T
    wind = SWING.get(clip, 0) + FLUTTER.get(clip, 0) * np.sin(2 * np.pi * t / length)
    blow = chest @ spin(np.array([1.0, 0, 0]), wind)
    rot["cloth_b"] = blow @ rest["cloth_b"][0]
    cape = lambda at: at["chest"] + chest @ (PIN - rest["chest"][1]) + blow @ (HINGE - PIN)
    hips = rest["hips"][1] + (was["hips"][1] - oldrest["hips"][1]) * ratio
    at = forward(rot, hips, cape)
    # 左手彎到握住劍柄：兩隻手的距離照舊的。
    goal = at["handslot.r"] + apart - rot["hand.l"] @ offset["handslot.l"]
    s, e, h = at["upperarm.l"], at["lowerarm.l"], at["wrist.l"]
    a, b = np.linalg.norm(e - s), np.linalg.norm(h - e)
    way = goal - s; far = np.clip(np.linalg.norm(way), abs(a - b) + .001, a + b - .001); miss = max(miss, abs(far - np.linalg.norm(way))); way = unit(way)
    pole = unit((e - s) - way * ((e - s) @ way)); along = (a * a - b * b + far * far) / (2 * far)
    elbow = s + way * along + pole * np.sqrt(max(a * a - along * along, 0)); end = s + way * far
    rot["upperarm.l"] = swing(e - s, elbow - s) @ rot["upperarm.l"]
    rot["lowerarm.l"] = swing(h - e, end - elbow) @ rot["lowerarm.l"]
    rot["wrist.l"] = rot["hand.l"]
    return rot, forward(rot, hips, cape)

clips = {}
for an in old.j["animations"]:
    keys = {(c["target"]["node"], c["target"]["path"]): old.view(an["samplers"][c["sampler"]]["output"]) for c in an["channels"]}
    times = max((old.view(s["input"]).reshape(-1) for s in an["samplers"]), key=len)
    poses = [];
    for k, t in enumerate(times):
        now = {key: (v[k] if len(v) == len(times) else v[0]) for key, v in keys.items()}
        poses.append(frame_pose(an["name"], {b: old.world(ids[b], now) for b in chain}, t, times[-1]))
    clips[an["name"]] = (times, poses)
print("左手最遠差 %.3f 公尺沒碰到劍柄" % miss)

# ---------- 三、網格 ----------
order = [old.nodes[k]["name"] for k in old.j["skins"][0]["joints"]]; idx = {b: i for i, b in enumerate(order)}
flat = [m4(*rest[b]) for b in order]
bind = [np.linalg.inv(m) for m in flat]                          # 裝備：網格就是靜止姿勢
B, BI = body.mesh(next(i for i, n in enumerate(body.nodes) if "mesh" in n))
names = [body.nodes[k]["name"].split(":")[-1] for k in body.j["skins"][0]["joints"]]
def to_old(n):
    if n in MAP: return MAP[n]
    assert "Hand" in n, n
    return ["hand.l" if n.startswith("Left") else "hand.r"]
# 身體：網格留在素體自己的站姿，綁定矩陣負責轉到新的靜止姿勢（跟樣張一模一樣，不會多扭一次）。
skin = list(bind)
for t, bs in MAP.items():
    if len(bs) == 1 and t in names and not t.endswith("_End"):
        R, T = pose(t); skin[idx[bs[0]]] = bind[idx[bs[0]]] @ m4(R, T - R @ trip[t][1])
def four(W):
    top = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, top, 1); w /= w.sum(1, keepdims=True); top[w <= 0] = 0
    return top.astype("<u2"), w.astype("<f4")
full = np.zeros((len(B["POSITION"]), len(order)))
for k in range(4):
    for v, (j, w) in enumerate(zip(B["JOINTS_0"][:, k], B["WEIGHTS_0"][:, k])):
        bs = to_old(names[j])
        for b in bs: full[v, idx[b]] += w / len(bs)
flesh = B["POSITION"] @ TURN.T * SIZE

def part(name, how):
    G, I = gear.mesh(gear.name[name]); P, N = G["POSITION"].astype(float) * SIZE, G["NORMAL"].astype(float); W = np.zeros((len(P), len(order)))
    if how == "hold":
        R, T = rest["handslot.r"]; P, N = P @ R.T + T, N @ R.T; W[:, idx["handslot.r"]] = 1
    elif how == "skin":
        good = np.isin(full.argmax(1), [idx[b] for b in TORSO]); only = np.zeros(len(order)); only[[idx[b] for b in TORSO]] = 1
        d = ((P[:, None] - flesh[good][None]) ** 2).sum(2) / SIZE ** 2
        W = np.where(d < .0064, 1 / (d + .0002) ** 2, 0) @ (full[good] * only); W[W.sum(1) == 0, idx["chest"]] = 1
    elif how == "cape":
        k = np.clip((PIN[1] - P[:, 1]) / .28, 0, 1); k = k * k * (3 - 2 * k); W[:, idx["chest"]] = 1 - k; W[:, idx["cloth_b"]] = k
    else: W[:, idx[how]] = 1
    if how == "pauldron.l": P[:, 0] = np.maximum(P[:, 0], .004)    # 遊戲看「整件都在左邊」認得它是左肩甲
    return P, N, G["TEXCOORD_0"], G["COLOR_0"].astype("<f4"), W, I

meshes = {}
for m, parts in OUTFIT.items():
    got = [part(*p) for p in parts]
    if m == "Body": got.insert(0, (flesh, B["NORMAL"] @ TURN.T, B["TEXCOORD_0"], np.ones((len(flesh), 4), "<f4"), full, BI))
    base = np.cumsum([0] + [len(g[0]) for g in got])
    J, W = four(np.concatenate([g[4] for g in got]))
    meshes[m] = dict(P=np.concatenate([g[0] for g in got]).astype("<f4"), N=np.concatenate([g[1] for g in got]).astype("<f4"), U=np.concatenate([g[2] for g in got]).astype("<f4"),
                     C=np.concatenate([g[3] for g in got]), J=J, W=W, I=np.concatenate([g[5] + o for g, o in zip(got, base)]))
print("面數", {m: len(g["I"]) // 3 for m, g in meshes.items()}, "共", sum(len(g["I"]) // 3 for g in meshes.values()))

def bent(m, rot, at):
    g = meshes[m]; use = skin if m == "Body" else bind
    M = np.array([m4(rot[b], at[b]) @ use[i] for i, b in enumerate(order)])
    return np.einsum("nk,nkij,nj->ni", g["W"], M[g["J"]], np.c_[g["P"], np.ones(len(g["P"]))])[:, :3]

# 腳底最低點對齊舊模型那一格：腿的比例不一樣，不修會踩進沙裡或浮起來。
soles = {n: old.mesh(old.name[n])[0] for n in ("Body",)}
oldbind = np.array([np.linalg.inv(m4(*oldrest[b])) for b in order])
for an in old.j["animations"]:
    keys = {(c["target"]["node"], c["target"]["path"]): old.view(an["samplers"][c["sampler"]]["output"]) for c in an["channels"]}
    times, poses = clips[an["name"]]; raw = []; low = []
    for k in range(len(times)):
        now = {key: (v[k] if len(v) == len(times) else v[0]) for key, v in keys.items()}
        M = np.array([m4(*old.world(ids[b], now)) for b in order]) @ oldbind; g = soles["Body"]
        raw.append(np.einsum("nk,nkj,nj->n", g["WEIGHTS_0"], M[g["JOINTS_0"]][:, :, 1], np.c_[g["POSITION"], np.ones(len(g["POSITION"]))]).min())
        low.append(bent("Body", *poses[k])[:, 1].min())
    shift = np.maximum(raw, -.03) - low; shift = np.clip(shift, -.2, .2)
    print("%-11s 腳底差 %+.3f ～ %+.3f" % (an["name"], shift.min(), shift.max()))
    for (rot, at), up in zip(poses, shift):
        for b in chain:
            if b != "root": at[b] = at[b] + np.array([0, up, 0])

# ---------- 四、寫檔 ----------
buf = bytearray(); views, accs = [], []
def add(x, typ, comp, target=None, **kw):
    while len(buf) % 4: buf.append(0)
    v = dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)
    if target: v["target"] = target
    views.append(v); buf.extend(x.tobytes()); accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=len(x), type=typ, **kw)); return len(accs) - 1
nodes = []
for n in old.nodes:
    if "mesh" in n: continue
    n = json.loads(json.dumps(n)); n.pop("scale", None)
    if n["name"] in offset: n["translation"] = offset[n["name"]].tolist()
    nodes.append(n)
assert len(nodes) == 30 and nodes[29]["name"] == "GladiatorRig"      # 網格的節點排在骨頭後面，骨頭的編號不變
rig = nodes[29]; rig["children"] = [c for c in rig["children"] if c < 29]
ibm = lambda ms: add(np.array(ms).transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4", 5126)
joints = old.j["skins"][0]["joints"]
skins = [dict(joints=joints, inverseBindMatrices=ibm(bind)), dict(joints=joints, inverseBindMatrices=ibm(skin))]
out = []
for m, g in meshes.items():
    at = dict(POSITION=add(g["P"], "VEC3", 5126, 34962, min=g["P"].min(0).tolist(), max=g["P"].max(0).tolist()), NORMAL=add(g["N"], "VEC3", 5126, 34962), TEXCOORD_0=add(g["U"], "VEC2", 5126, 34962),
              COLOR_0=add(g["C"], "VEC4", 5126, 34962), JOINTS_0=add(g["J"], "VEC4", 5123, 34962), WEIGHTS_0=add(g["W"], "VEC4", 5126, 34962))
    out.append(dict(name=m, primitives=[dict(attributes=at, indices=add(g["I"].astype("<u4"), "SCALAR", 5125, 34963), material=0)]))
    rig["children"].append(len(nodes)); nodes.append(dict(name=m, mesh=len(out) - 1, skin=1 if m == "Body" else 0, extras={"bone": BONE.get(m, "")}))
anims = []
for name, (times, poses) in clips.items():
    ti = add(times.astype("<f4"), "SCALAR", 5126, min=[float(times.min())], max=[float(times.max())]); ch, sa = [], []
    def track(b, path, x):
        sa.append(dict(input=ti, output=add(x.astype("<f4"), "VEC4" if path == "rotation" else "VEC3", 5126), interpolation="LINEAR")); ch.append(dict(sampler=len(sa) - 1, target=dict(node=ids[b], path=path)))
    for b in chain:
        q = np.array([quat(r[parent[b]].T @ r[b]) for r, _ in poses])
        for k in range(1, len(q)):
            if q[k] @ q[k - 1] < 0: q[k] *= -1
        track(b, "rotation", q)
        if b in ("hips", "cloth_b"): track(b, "translation", np.array([r[parent[b]].T @ (a[b] - a[parent[b]]) for r, a in poses]))
    anims.append(dict(name=name, channels=ch, samplers=sa))
j = dict(asset=dict(version="2.0", generator="tools/art/hero_v2/build.py"), scene=0, scenes=old.j["scenes"], nodes=nodes, meshes=out, skins=skins, animations=anims, materials=old.j["materials"], accessors=accs, bufferViews=views)
while len(buf) % 4: buf.append(0)
j["buffers"] = [dict(byteLength=len(buf))]
js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode(); js += b" " * (-len(js) % 4)
open(FOES + OUT + ".glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
v = body.j["bufferViews"][body.j["images"][0]["bufferView"]]
Image.open(io.BytesIO(body.b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGB").resize((TEXTURE, TEXTURE), Image.LANCZOS).save(FOES + ARGS.skin + "_base.png", optimize=True)
Image.new("RGB", (4, 4)).save(FOES + ARGS.skin + "_mask.png")                 # 素體沒有隊伍色也沒有反光，全黑
print("寫好", OUT + ".glb", "%.0f KB" % (os.path.getsize(FOES + OUT + ".glb") / 1024))
if not ARGS.plain:   # 動作加大：強度表在 tools/art/motion/exaggerate.py
    made = FOES + OUT + ".glb"
    subprocess.run([sys.executable, HERE + "../motion/exaggerate.py", made, made], check=True, env=dict(os.environ, PYTHONUTF8="1"))
