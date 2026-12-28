"""大塊頭、瘦猴、瘋牛：puppet.py（跟多米點頭的樣張同一套算法）逐格擺好姿勢，烘進舊骨頭名字的骨架，寫成遊戲直接載入的 glb。
用法：python build.py [big monkey bull] [--check]（一隻約一分鐘，要 numpy、Pillow、scipy、numba、opencv）。做完要跑一次 Godot --headless --import。
--check：不寫檔，只量烘好的跟 puppet.py 差多少、腳底與武器離地多少。說明看 README.md。"""
import json, os, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__)) + "/"; sys.path.insert(0, HERE)
sys.path.append(HERE + "../motion")
import numpy as np
import face as facing
from PIL import Image
from puppet import Puppet, SIZE, T as TURN, unit
from rig import qmat, matq, turn

FOES = HERE + "../../../assets/foes/"
TEXTURE = 1024
## 網格 → [(零件, 跟著素體哪根骨頭)]；BONE：被打死時跟著哪根舊骨頭噴飛，空的＝留在身上。
PARTS = {
    "big": {"Helmet": [("big_helm", "Head")], "Cuff_L": [("big_cuff_l", "LeftForeArm")], "Cuff_R": [("big_cuff_r", "RightForeArm")]},
    "monkey": {"Helmet": [("monkey_band", "Head")], "Cuff_L": [("monkey_wrap_l", "LeftForeArm")], "Cuff_R": [("monkey_wrap_r", "RightForeArm")]},
    "bull": {"Horns": [("bull_horns", "Head")], "Snort": [("bull_snort", "Snort")], "Cuff_L": [("bull_cuff_l", "LeftForeArm")], "Cuff_R": [("bull_cuff_r", "RightForeArm")]},
}
BONE = {"Helmet": "head", "Cuff_L": "lowerarm.l", "Cuff_R": "lowerarm.r", "Sword": "handslot.r", "Sword_L": "handslot.l"}
## 這麼短的動作每秒烘 60 格（手勢變化快），其他照舊的 30 格。
FAST = 0.67
## 腳底最多陷進沙裡幾公尺。
SINK = 0.015

# 新骨架的骨頭放在素體哪根骨頭的位置、照素體哪根骨頭轉。胸口放在 Spine1：布娃娃用胸口到肩膀的連線算上半身的方向，放太高會亂甩。
AT = {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "head": "Head"}
LIKE = {"hips": "Hips", "spine": "Spine", "chest": "Spine2", "head": "Head", "cloth_b": "Spine2", "cloth_f": "Hips"}
# 素體的骨頭 → [(舊名, 幾成)]。中間那兩節分給兩邊。
MAP = {"Hips": [("hips", 1)], "Spine": [("spine", 1)], "Spine1": [("spine", .5), ("chest", .5)], "Spine2": [("chest", 1)], "Neck": [("chest", .6), ("head", .4)], "Head": [("head", 1)], "HeadTop_End": [("head", 1)]}
for S, s in (("Left", ".l"), ("Right", ".r")):
    for a, b in (("Shoulder", "shoulder"), ("Shoulder", "pauldron"), ("Arm", "upperarm"), ("ForeArm", "lowerarm"), ("Hand", "wrist"), ("Hand", "hand"), ("UpLeg", "upperleg"), ("Leg", "lowerleg"), ("Foot", "foot"), ("ToeBase", "toes")):
        AT[b + s] = S + ("Arm" if b == "pauldron" else a); LIKE[b + s] = S + a; MAP[S + a] = [(b + s, 1)]
    MAP[S + "Shoulder"] = [("shoulder" + s, 1)]; MAP[S + "Toe_End"] = [("toes" + s, 1)]


def m4(r=np.eye(3), t=(0, 0, 0)):
    m = np.eye(4); m[:3, :3] = r; m[:3, 3] = t; return m


class Bake:
    def __init__(s, who):
        s.who, s.p = who, Puppet(who); p = s.p; hero = p.hero; s.nodes_from = hero.j
        s.names = [hero.j["nodes"][k]["name"] for k in hero.j["skins"][0]["joints"]]; s.up = dict(hero.up)
        s.extra = [n for n in ("Tail1", "Tail2", "Tail3") if n in p.b.id] + (["Snort"] if "Snort" in PARTS[who] else [])
        # Godot 裡樣張整隻多搬了 Armature 那一截，骨盆才在正中間；puppet.py 的座標不含，這裡加回來。
        s.push = m4(t=p.arm * SIZE); L = m4(TURN); big = lambda m: s.push @ m4(m[:3, :3], m[:3, 3] * SIZE)
        s.stand = {n: big(L @ m @ L.T) for n, m in {n: p.rest[n] for n in p.b.names}.items()}       # 素體自己的站姿，遊戲方向、公尺
        # ---- 靜止姿勢：四肢先擺成舊模型靜止的方向，骨頭的旋轉照舊的 ----
        s.fixed = {}
        for n in p.b.names: s.fix(n)
        at = lambda n: (s.fixed[n] @ np.r_[s.stand[n][:3, 3], 1])[:3]
        s.rest = {b: m4(hero.rest[b][0], at(n)) for b, n in AT.items()}; s.rest["root"] = m4()
        for S, q in (("Left", ".l"), ("Right", ".r")):
            grip = (at(S + "HandMiddle2") + at(S + "HandMiddle4") + at(S + "HandThumb2")) / 3
            if S in p.weapon: m = big(L @ p.rest[S + "Hand"] @ p.weapon[S]); m = s.fixed[S + "Hand"] @ m; r, grip = m[:3, :3], m[:3, 3]      # 掛點的方向＝武器的方向，+Y 是尖端
            else: r = hero.rest["handslot" + q][0]
            s.rest["handslot" + q] = m4(r, grip)
        s.rest["cloth_b"] = s.push @ m4(hero.rest["cloth_b"][0], np.array([0, .58, 0]) * SIZE); s.rest["cloth_f"] = m4(hero.rest["cloth_f"][0], s.rest["hips"][:3, 3] + hero.rest["cloth_f"][1] - hero.rest["hips"][1])
        for i, n in enumerate(s.extra):
            if n == "Snort": s.up[n] = "head"; s.rest[n] = s.push @ m4(t=np.array([0, .775, .205]) * SIZE); head = s.stand["Head"][:3, 3]; s.rest[n][:3, 3] = head + (s.rest[n][:3, 3] - head) * facing.BIG
            else: s.up[n] = s.extra[i - 1] if i else "hips"; s.rest[n] = m4(t=at(n)); MAP[n] = [(n, 1)]; LIKE[n] = n
        s.names += s.extra; s.idx = {b: i for i, b in enumerate(s.names)}; s.bind = {b: np.linalg.inv(s.rest[b]) for b in s.names}
        s.offset = {b: s.rest[b] if s.up[b] is None else s.bind[s.up[b]] @ s.rest[b] for b in s.names}
        s.build_meshes()

    def fix(s, n):
        """素體這根骨頭：自己的站姿 → 新骨架的靜止姿勢，要乘的矩陣。"""
        if n in s.fixed: return s.fixed[n]
        p, up = s.p, s.p.par[n]; o = s.stand[n][:3, 3]; M = m4() if up is None else s.fix(up)
        r = p.fix.get(n, M[:3, :3] if "Hand" in n else np.eye(3)); t = (M @ np.r_[o, 1])[:3]; s.fixed[n] = m4(r, t - r @ o); return s.fixed[n]

    def moved(s):
        """puppet 現在的姿勢：素體每根骨頭從站姿到現在的矩陣（遊戲方向、公尺、已貼地）。"""
        p = s.p; L = m4(TURN); out = {}
        for n in p.b.names:
            m = L @ p.g[n] @ np.linalg.inv(p.rest[n]) @ L.T; m[:3, 3] *= SIZE; m[1, 3] += p.seat * SIZE; out[n] = s.push @ m @ np.linalg.inv(s.push)
        return out

    def pose(s, clip, at):
        """這一刻每根舊名骨頭的世界矩陣。"""
        s.p.pose(clip, at); D = s.moved(); s.D = D; w = {"root": m4()}
        for b, n in LIKE.items():
            if b in s.idx: w[b] = D[n] @ np.linalg.inv(s.fixed[n]) @ s.rest[b]
        for S, q in (("Left", ".l"), ("Right", ".r")): w["handslot" + q] = D[S + "Hand"] @ np.linalg.inv(s.fixed[S + "Hand"]) @ s.rest["handslot" + q]
        if "Snort" in s.idx:   # 鼻息只有準備衝與衝的時候看得到：平常縮到沒有
            k = (.98 + .02 * np.sin(2 * np.pi * at / s.p.clips[clip][0][-1])) if clip in ("bull_ready", "bull_charge") else .001
            w["Snort"] = D["Head"] @ s.rest["Snort"]; w["Snort"][:3, :3] *= k
        # 樣張只看腳上幾個點貼地，腳掌、肚子的肉還是會沉進沙裡：整隻抬到最低點離地 -SINK 為止。
        s.raised = max(-SINK - s.bent("Body", w)[s.solid, 1].min(), 0)
        for b in w:
            if b != "root": w[b] = m4(t=(0, s.raised, 0)) @ w[b]
        return w

    # ---------- 網格 ----------
    def build_meshes(s):
        p = s.p; b = p.b; n = len(s.names); full = np.zeros((len(b.P), n)); s.mesh = {}
        for k, name in enumerate(b.names):
            for to, w in MAP.get(name, [("hand" + (".l" if name.startswith("Left") else ".r"), 1)]): full[:, s.idx[to]] += b.W[:, k] * w
        # 身體留在素體自己的站姿，綁定矩陣負責轉到靜止姿勢，跟樣張一模一樣。
        s.skin = {q: s.bind[q].copy() for q in s.names}
        for name, to in MAP.items():
            if len(to) == 1 and name in s.fixed and not name.endswith("_End"): s.skin[to[0][0]] = s.bind[to[0][0]] @ s.fixed[name]
        s.solid = full[:, [s.idx[n] for n in s.extra if n != "Snort"]].sum(1) < .5      # 尾巴碰地不算
        neck, head = full[:, s.idx["head"]], s.stand["Head"][:3, 3]; s.away = neck < .01          # 頭放大、標出臉：tools/art/motion/face.py
        s.mesh["Body"] = s.pack(facing.grow(b.P * SIZE, neck, head), b.N, b.UV, facing.mark(b.P * SIZE, neck, head), full, b.I)
        for mesh, parts in PARTS[s.who].items():
            got = []
            for part, on in parts:
                g = p.gear[part]; W = np.zeros((len(g["P"]), n)); W[:, s.idx["Snort" if on == "Snort" else MAP[on][0][0]]] = 1; M = (m4() if on == "Snort" else s.fixed[on]) @ s.push
                P, N = g["P"] * SIZE @ M[:3, :3].T + M[:3, 3], g["N"] @ M[:3, :3].T
                if mesh == "Helmet": P, N = facing.push_back(s.who, P, N)
                if on in ("Head", "Snort"): P = facing.grow(P, np.ones(len(P)), head if on == "Snort" else s.rest["head"][:3, 3])
                got.append((P, N, g["UV"], g["C"], W, g["I"]))
            s.mesh[mesh] = s.pack(*got[0])
        for S, q, mesh in (("Right", ".r", "Sword"), ("Left", ".l", "Sword_L")):
            if S in p.weapon: g = p.mesh[S]; W = np.zeros((len(g["P"]), n)); W[:, s.idx["handslot" + q]] = 1; R = s.rest["handslot" + q]; s.mesh[mesh] = s.pack(g["P"] * SIZE @ R[:3, :3].T + R[:3, 3], g["N"] @ R[:3, :3].T, g["UV"], g["C"], W, g["I"])
        print(s.who, "面數", {k: len(m["I"]) for k, m in s.mesh.items()}, "共", sum(len(m["I"]) for m in s.mesh.values()))

    @staticmethod
    def pack(P, N, U, C, W, I):
        top = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, top, 1); w[w < .004] = 0; w /= w.sum(1, keepdims=True); top[w <= 0] = 0
        return dict(P=P.astype("<f4"), N=N.astype("<f4"), U=U.astype("<f4"), C=C.astype("<f4"), J=top.astype("<u2"), W=w.astype("<f4"), I=np.asarray(I).reshape(-1, 3))

    def bent(s, mesh, w):
        g = s.mesh[mesh]; use = s.skin if mesh == "Body" else s.bind; M = np.array([w[b] @ use[b] for b in s.names]); return np.einsum("nk,nkij,nj->ni", g["W"], M[g["J"]], np.c_[g["P"], np.ones(len(g["P"]))])[:, :3]

    # ---------- 動作 ----------
    def times(s, clip):
        t = s.p.clips[clip][0]; long = float(t[-1])
        return np.linspace(0, long, round(long * 60) + 1) if long < FAST and clip != "run" else np.asarray(t, float)

    def clips(s): return [a["name"] for a in s.nodes_from["animations"]] + s.p.borrowed


def check(who):
    """烘好的跟 puppet.py 比：身體每個點（頭放大過，不算）差多少公尺、腳底與武器最低離地（遊戲裡的大小）。"""
    s = Bake(who); k = s.p.look["大小"]
    for clip in s.clips():
        bad, mean, foot, up, tip = 0, 0, [], 0, {}; ts = s.times(clip)[::2]
        for t in ts:
            w = s.pose(clip, t); truth = dict((n, m) for n, m in s.p.parts() if n not in ("gear",)); mine = s.bent("Body", w) * k; lift = (s.push[:3, 3] + [0, s.raised, 0]) * k; up = max(up, s.raised * k); d = np.linalg.norm(mine - lift - truth["body"]["P"], axis=1)[s.away]; bad = max(bad, d.max()); mean = max(mean, d.mean()); foot.append(mine[:, 1].min())
            for S, m in (("Right", "Sword"), ("Left", "Sword_L")):
                if m in s.mesh: P = s.bent(m, w) * k; tip.setdefault(m, []).append(P[:, 1].min()); assert np.abs(P - lift - truth[S]["P"]).max() < 2e-3, (clip, t, m)
        print("%-7s %-12s 身體最多差 %.3f 平均 %.4f 抬高 %.3f 腳底 %+.3f～%+.3f 武器最低 %s" % (who, clip, bad, mean, up, min(foot), max(foot), " ".join("%+.3f" % min(v) for v in tip.values())))


def write(who):
    s = Bake(who); old = s.nodes_from; buf = bytearray(); views, accs = [], []
    def add(x, typ, comp, target=None, **kw):
        while len(buf) % 4: buf.append(0)
        v = dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)
        if target: v["target"] = target
        views.append(v); buf.extend(x.tobytes()); accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=len(x), type=typ, **kw)); return len(accs) - 1
    nodes = [json.loads(json.dumps(n)) for n in old["nodes"] if "mesh" not in n]; assert len(nodes) == 30 and nodes[29]["name"] == "GladiatorRig"     # 骨頭的編號跟舊的一樣
    rig = nodes[29]; rig["children"] = [c for c in rig["children"] if c < 29]; ids = {n["name"]: i for i, n in enumerate(nodes)}
    for b in s.extra: ids[b] = len(nodes); nodes.append(dict(name=b)); nodes[ids[s.up[b]]].setdefault("children", []).append(ids[b])
    for b in s.names:
        n = nodes[ids[b]]; n.pop("scale", None); n["translation"] = s.offset[b][:3, 3].tolist(); n["rotation"] = matq(s.offset[b][:3, :3]).tolist()
    ibm = lambda m: add(np.array([m[b] for b in s.names]).transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4", 5126); joints = [ids[b] for b in s.names]
    skins = [dict(joints=joints, inverseBindMatrices=ibm(s.bind)), dict(joints=joints, inverseBindMatrices=ibm(s.skin))]; out = []
    for m, g in s.mesh.items():
        at = dict(POSITION=add(g["P"], "VEC3", 5126, 34962, min=g["P"].min(0).tolist(), max=g["P"].max(0).tolist()), NORMAL=add(g["N"], "VEC3", 5126, 34962), TEXCOORD_0=add(g["U"], "VEC2", 5126, 34962), COLOR_0=add(g["C"], "VEC4", 5126, 34962), JOINTS_0=add(g["J"], "VEC4", 5123, 34962), WEIGHTS_0=add(g["W"], "VEC4", 5126, 34962))
        out.append(dict(name=m, primitives=[dict(attributes=at, indices=add(g["I"].reshape(-1).astype("<u4"), "SCALAR", 5125, 34963), material=0)])); rig["children"].append(len(nodes)); nodes.append(dict(name=m, mesh=len(out) - 1, skin=1 if m == "Body" else 0, extras={"bone": BONE.get(m, "")}))
    anims = []
    for clip in sorted(s.clips()):
        ts = s.times(clip); poses = [s.pose(clip, t) for t in ts]; ti = add(ts.astype("<f4"), "SCALAR", 5126, min=[0.0], max=[float(np.float32(ts[-1]))]); ch, sa = [], []
        for b in s.names:
            u = s.up[b]; loc = np.array([w[b] if u is None else np.linalg.inv(w[u]) @ w[b] for w in poses]); size = np.linalg.norm(loc[:, :3, :3], axis=1); q = np.array([matq(m[:3, :3] / k) for m, k in zip(loc, size)]); still = matq(s.offset[b][:3, :3])
            for k in range(len(q)):
                if q[k] @ (q[k - 1] if k else still) < 0: q[k] *= -1
            # 整段都跟靜止姿勢一樣的軌，Godot 匯入時會丟掉，換動作時就停在上一段的樣子：轉一點點讓它留著。
            if b != "root" and np.abs(q @ still).min() > 1 - 1e-7: r = matq(s.offset[b][:3, :3] @ turn([1, 0, 0], .15)); q[:] = r if r @ still > 0 else -r
            t = loc[:, :3, 3]; tracks = [("rotation", q, "VEC4")]
            if b in ("hips", "chest", "head", "cloth_b", "cloth_f"): tracks.append(("translation", t, "VEC3"))
            else: assert np.abs(t - s.offset[b][:3, 3]).max() < .004 or b == "Snort", (clip, b, np.abs(t - s.offset[b][:3, 3]).max())
            if b == "Snort": tracks.append(("scale", size, "VEC3"))
            for path, x, typ in tracks: sa.append(dict(input=ti, output=add(x.astype("<f4"), typ, 5126), interpolation="LINEAR")); ch.append(dict(sampler=len(sa) - 1, target=dict(node=ids[b], path=path)))
        anims.append(dict(name=clip, channels=ch, samplers=sa))
    while len(buf) % 4: buf.append(0)
    j = dict(asset=dict(version="2.0", generator="tools/art/shapes_v2/build.py"), scene=0, scenes=old["scenes"], nodes=nodes, meshes=out, skins=skins, animations=anims, materials=old["materials"], accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(buf))])
    js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode(); js += b" " * (-len(js) % 4); path = FOES + who + "_v2.glb"
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
    Image.fromarray(s.p.b.tex).resize((TEXTURE, TEXTURE), Image.LANCZOS).save(FOES + who + "_base.png", optimize=True); Image.new("RGB", (4, 4)).save(FOES + who + "_mask.png")     # 素體沒有隊伍色也沒有反光，全黑
    k = s.p.look["大小"]; idle = s.pose("idle", .3); top = max(s.bent(m, idle)[:, 1].max() for m in s.mesh if m not in ("Sword", "Sword_L")) * k
    print("%s：%.0f KB，size %.2f，reach %.2f，站著頭頂 %.2f 公尺，骨頭 head 高 %.2f 公尺" % (who, os.path.getsize(path) / 1024, k, s.p.mesh["Right"]["P"][:, 1].max() * SIZE * k, top, idle["head"][1, 3] * k))


if __name__ == "__main__":
    for who in [a for a in sys.argv[1:] if a[0] != "-"] or list(PARTS): (check if "--check" in sys.argv else write)(who)
