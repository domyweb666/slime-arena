"""第二段頭目與帶隊的新造型：底（base.py）＋裝備（gear.py）＋手的擺法（cast.py）→ assets/foes/<名字>_v2.glb、_base.png、_mask.png。
python build.py [wall spin net] [--sheet]：一隻約半分鐘。--sheet 順便出 .autotest/leaders_v2/<名字>.png，每段動作四格，不用開 Godot。做完跑一次 Godot 匯入。說明看 README.md。"""
import json, os, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"; ROOT = HERE + "../../../"; sys.path[:0] = [HERE, HERE + "../motion"]
import numpy as np
from PIL import Image
import base, gear, gear_triple, tripo, view
from cast import CAST
from rig import Rig, unit, turn, between, matq, logv, expv, mix
OUT = ROOT + ".autotest/leaders_v2/"; X, Y, Z = np.eye(3); LIFT = 31.0                     # 抬頭幾度，跟 hero_v2/build.py 一樣
BONE = {"Helmet": "head", "Shield": "handslot.l", "Net": "handslot.r", "Rope": "chest", "Pauldron_L": "pauldron.l", "Pauldron_R": "pauldron.r", "Cuff_L": "lowerarm.l", "Cuff_R": "lowerarm.r", "Quiver": "chest", "Straps": "chest", "Sword": "handslot.r", "Sword_L": "handslot.l"}   # 倒下時跟著哪根骨頭噴飛；沒寫的留在身上
KIDS = {"upperarm": "lowerarm", "lowerarm": "wrist", "upperleg": "lowerleg", "lowerleg": "foot"}
SKIRT = {"skirt_f": (0, 1), "skirt_b": (0, -1), "skirt_l": (1, 0), "skirt_r": (-1, 0)}; WAIST, HEM = (.30, 1.0), (.86, .665)
FACING = {"leap_slam": 1.0, "run": .25, "idle": .5, "wall_up": .15, "wall_hold": .15, "wall_bash": 0.0}      # 盾跟著上半身左右轉幾成：舉盾、盾擊要朝正前方，跟判定的扇形對上
smooth = lambda x: x * x * (3 - 2 * x)


class Leader:
    def __init__(s, who):
        s.who, s.c = who, CAST[who]; s.r = Rig(base.bake(who, s.c["head"], s.c["face"], s.c["left"], hold=s.c.get("hold", "one"))); r = s.r; s.t = tripo.Skin(HERE + s.c["body"], r) if "body" in s.c else None; s.rest = dict(s.t.rest if s.t else r.rest); s.waist, s.hem = s.c.get("skirt", (WAIST, HEM)); s.up = dict(r.up); s.names = list(r.joints); s.extra = []
        s.gear = s.c["gear"](s.t or s.look()); s.add_bones(); s.meshes = {}; s.body(); s.dress(); s.clips = s.moves()

    # ---------- 骨頭 ----------
    def bone(s, name, up, at): s.rest[name] = (np.eye(3), np.asarray(at, float)); s.up[name] = up; s.names.append(name); s.extra.append(name)
    def add_bones(s):
        kinds = {k for parts in s.gear.values() for k, _ in parts if isinstance(k, str)}
        if "skirt" in kinds or "skirt" in s.c:
            for n, (x, z) in SKIRT.items(): s.bone(n, "hips", (x * s.waist[0], s.waist[1], z * s.waist[0]))
        if "braid" in kinds:
            s.path = s.c.get("path", gear.braid_path)(20); s.joint = (2, 8, 14)
            for i, k in enumerate(s.joint): s.bone("braid_%d" % (i + 1), "head" if i == 0 else "braid_%d" % i, s.path[k])
        for side in "lr":
            if "spring." + side in kinds: a = s.rest["foot." + side][1]; s.bone("spring." + side, "foot." + side, (a[0], gear_triple.PLATE, a[2]))      # 彈簧的底盤
        s.idx = {b: i for i, b in enumerate(s.names)}
    def kids(s, b): return [b] + [k for n in s.names if s.up[n] == b for k in s.kids(n)]

    # ---------- 網格 ----------
    def look(s):
        """臉的尺寸：眼球在哪、嘴多高、臉上某一點的表面在哪（靜止姿勢）。"""
        r = s.r; f = r.meshes["Face"]; P = r.skin("Face", r.rest); eye = (f["COLOR_0"][:, 0] < .1) & (f["TEXCOORD_0"][:, 0] > -.5); eyes = {}
        for k in (-1, 1):
            q = P[eye & (P[:, 0] * k > 0)]; A = np.c_[2 * q, np.ones(len(q))]; a = np.linalg.lstsq(A, (q ** 2).sum(1), rcond=None)[0]; eyes[k] = (a[:3], np.sqrt(a[3] + a[:3] @ a[:3]))
        B = r.skin("Body", r.rest); T = B[r.meshes["Body"]["I"]]; T = T[(T[:, :, 1].min(1) > 1.4) & (T[:, :, 2].max(1) > .05)]
        def at(x, y, out=0.0):
            a, b, c = T[:, 0, :2], T[:, 1, :2], T[:, 2, :2]; d = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1]); d = np.where(np.abs(d) < 1e-12, 1e-12, d)
            u = ((x - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (y - a[:, 1])) / d; v = ((b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (x - a[:, 0]) * (b[:, 1] - a[:, 1])) / d; on = (u >= 0) & (v >= 0) & (u + v <= 1)
            z = (T[:, 0, 2] + u * (T[:, 1, 2] - T[:, 0, 2]) + v * (T[:, 2, 2] - T[:, 0, 2]))[on]; return np.array([x, y, (z.max() if len(z) else .20) + out])
        print(s.who, "眼睛", {k: (np.round(m, 3).tolist(), round(float(q), 3)) for k, (m, q) in eyes.items()}); return dict(eyes=eyes, at=at, mouth=s.c.get("mouth", 1.655))
    def new_body(s):
        """Tripo 的身體：裙片交給裙子的骨頭，被鐵甲蓋住的面拿掉。"""
        t = s.t; W = np.zeros((len(t.P), len(s.names)))
        for b, w in t.W.items(): W[:, s.idx[b]] = w
        if "skirt" in s.c:
            on = t.flap; r = np.hypot(t.P[:, 0], t.P[:, 2]); loose = np.clip((s.waist[1] + .03 - t.P[:, 1]) / .10, 0, 1) * on; W[:, s.idx["hips"]] -= loose; D = np.stack([np.maximum((t.P[:, 0] * x + t.P[:, 2] * z) / np.maximum(r, .01), 0) ** 2 for x, z in SKIRT.values()], 1)
            leg = .5 * np.clip((s.waist[1] - .08 - t.P[:, 1]) / .18, 0, 1) * on; left = np.clip(t.P[:, 0] / .50 + .5, 0, 1); W[:, s.idx["upperleg.l"]] += leg * left; W[:, s.idx["upperleg.r"]] += leg * (1 - left)       # 裙片跟著大腿走一半，腿才不會穿出來
            for k, n in enumerate(SKIRT): W[:, s.idx[n]] = (loose - leg) * D[:, k] / D.sum(1)
        I = t.I[~t.gone]; use = np.unique(I); new = np.full(len(W), -1); new[use] = np.arange(len(use)); s.meshes["Body"] = s.pack(t.Q[use], t.N[use], t.b.UV[use], t.C[use], W[use], new[I])
        s.skin = np.array([t.bind(b) if b in t.rest else s.inv(b) for b in s.names]); s.bind = np.array([s.inv(b) for b in s.names]); s.tex = t.texture(**s.c.get("eyes", {})); s.tex = view.srgb(np.clip(view.lin(s.tex) * s.c["bright"], 0, 1)) if "bright" in s.c else s.tex
        if "paint" in s.c: s.tex = s.c["paint"](s.tex, t)
    def body(s):
        if s.t: return s.new_body()
        r = s.r; many = len(s.names)
        for m in ("Body", "Face"):
            g = r.meshes[m]; W = np.zeros((len(g["POSITION"]), many))
            for k in range(4): np.add.at(W, (np.arange(len(W)), g["JOINTS_0"][:, k].astype(int)), g["WEIGHTS_0"][:, k])
            P, U, I = g["POSITION"].astype(float), g["TEXCOORD_0"], g["I"]
            if m == "Body" and "bulk" in s.c: P = s.thicken(P, W, g["inv"])
            if m == "Face" and s.c.get("drop_face"): continue
            s.meshes[m] = s.pack(P, g["NORMAL"], U, g["COLOR_0"], W, I)
        s.skin = np.array(list(r.meshes["Body"]["inv"]) + [s.inv(b) for b in s.extra]); s.bind = np.array([s.inv(b) for b in s.names])
        t = np.asarray(Image.open(OUT + s.who + "_base.png").convert("RGB")) / 255.; l = view.lin(t); sat = (l.max(-1) - l.min(-1)) / np.maximum(l.max(-1), .001)      # 膚色乘上去，眼白與黑色不動
        s.tex = view.srgb(np.clip(l * (1 + (np.array(s.c["tint"]) - 1) * view.ss(.12, .30, sat)[..., None]), 0, 1))
    def inv(s, b): m = np.eye(4); R, T = s.rest[b]; m[:3, :3] = R.T; m[:3, 3] = -R.T @ T; return m
    def thicken(s, P, W, inv):
        """照骨頭把身體加粗：每個點離骨頭的距離放大，骨頭與頭不動。"""
        here = {b: np.linalg.inv(m)[:3, 3] for b, m in zip(s.r.joints, inv)}; add = np.zeros_like(P)
        for j, n in enumerate(s.r.joints):
            b, _, side = n.partition("."); f = s.c["bulk"].get(b); on = W[:, j] > 0
            if not f or not on.any(): continue
            d = P[on] - here[n]
            if b in KIDS: ax = unit(here[KIDS[b] + "." + side] - here[n]); d = d - np.outer(d @ ax, ax)
            elif b in ("chest", "spine", "hips"): d = d * [1, 0, 1]
            elif b in ("foot", "toes"): d = d * [1, .3, 1]
            add[on] += d * (f - 1) * W[on, j][:, None]
        return P + add
    @staticmethod
    def pack(P, N, U, C, W, I):
        top = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, top, 1); w[w < .004] = 0; w = w / w.sum(1, keepdims=True); top = top.copy(); top[w <= 0] = 0
        return dict(P=np.asarray(P, "<f4"), N=np.asarray(N, "<f4"), U=np.asarray(U, "<f4"), C=np.asarray(C, "<f4"), J=top.astype("<u2"), W=w.astype("<f4"), I=np.asarray(I).reshape(-1, 3))
    def dress(s):
        for m, parts in s.gear.items():
            got = []
            for on, bag in parts:
                if isinstance(bag, dict):                                                     # 貼著身體推出來的鐵甲：跟底下的皮膚同一組權重
                    W = np.zeros((len(bag["P"]), len(s.names)))
                    if on: W[:, s.idx[on]] = 1
                    else:
                        for b, w in s.t.W.items(): W[:, s.idx[b]] = w[bag["src"]]
                        arm = [s.idx[b + q] for b in ("upperarm", "lowerarm", "wrist", "hand") for q in (".l", ".r")]; W[np.ix_(bag["P"][:, 1] < 1.22, arm)] = 0; low = bag["P"][:, 1] < 1.0; W[low] = 0; W[low, s.idx["spine"]] = 1; W /= np.maximum(W.sum(1, keepdims=True), 1e-6)      # 鐵甲下緣是硬的，不跟手臂走
                    got.append((bag["P"], bag["N"], bag["U"], bag["C"], W, bag["I"])); continue
                if isinstance(on, tuple):                                                     # 護腕：沿著前臂，從手腕往手肘
                    _, b, k = on; side = b[-1]; a, e = s.rest["wrist." + side][1], s.rest[b][1]; bag.move(between(Y, unit(e - a)), a + (e - a) * .02, k); on = b
                if on in ("hold", "hold_l", "handslot.l"): on = "handslot." + ("r" if on == "hold" else "l"); R, T = s.rest[on]; bag.move(R, T)
                g = bag.done(getattr(bag, "hard", 58 if m == "Skirt" or on == "braid" else 80 if m == "Net" else 38)); P = g["P"]; W = np.zeros((len(P), len(s.names)))
                if on == "skirt":
                    r = np.hypot(P[:, 0], P[:, 2]); low, wide = s.c.get("loose", (.33, .14)); loose = np.clip((r - low) / wide, 0, 1); W[:, s.idx["hips"]] = 1 - loose
                    for n, (x, z) in SKIRT.items(): W[:, s.idx[n]] = loose * np.maximum((P[:, 0] * x + P[:, 2] * z) / np.maximum(r, .01), 0) ** 2
                elif on == "cape": k = smooth(np.clip((s.rest["chest"][1][1] + .34 - P[:, 1]) / .30, 0, 1)); W[:, s.idx["chest"]] = 1 - k; W[:, s.idx["cloth_b"]] = k       # 披風：領口跟胸口，下面跟披風的骨頭
                elif on == "braid":
                    k = np.linalg.norm(P[:, None] - s.path[None], axis=2).argmin(1); W[np.arange(len(P)), [s.idx["head"] if q < s.joint[0] else s.idx["braid_%d" % sum(q >= j for j in s.joint)] for q in k]] = 1
                elif on.startswith("coil."): k = np.clip((P[:, 1] + .045) / (gear_triple.PLATE + .10), 0, 1); W[:, s.idx["foot" + on[4:]]] = 1 - k; W[:, s.idx["spring" + on[4:]]] = k      # 彈簧圈：上面跟腳、下面跟底盤
                else: W[:, s.idx[on]] = 1
                got.append((P, g["N"], g["U"], g["C"], W, g["I"]))
            n = np.cumsum([0] + [len(g[0]) for g in got]); s.meshes[m] = s.pack(*[np.concatenate([g[i] for g in got]) for i in range(5)], np.concatenate([g[5] + o for g, o in zip(got, n)]))
        if "Eyes_On" in s.meshes:                                                            # 自己畫的眼睛、嘴併進 Face：不描黑邊，盔飛掉也留在臉上
            e = s.meshes.pop("Eyes_On"); f = s.meshes.get("Face"); e["mine"] = True
            if f is None: s.meshes["Face"] = e
            else: s.meshes["Face_On"] = e
        n = {m: len(g["I"]) for m, g in s.meshes.items()}; print(s.who, "面數", n, "共", sum(n.values()))
    def flesh(s, m): return m == "Body" or (m == "Face" and not s.meshes[m].get("mine"))

    # ---------- 動作 ----------
    def fk(s, p, b, R):
        """把 b 轉到 R，底下的骨頭跟著走。"""
        D = R @ p[b][0].T; o = p[b][1]
        for k in s.kids(b):
            if k in p: p[k] = (D @ p[k][0], o + D @ (p[k][1] - o))
    def limb(s, p, up, lo, end, goal, pole):
        a, b, c = p[up][1], p[lo][1], p[end][1]; A, B = np.linalg.norm(b - a), np.linalg.norm(c - b); way = goal - a; far = np.clip(np.linalg.norm(way), abs(A - B) + .01, A + B - .004); way = unit(way)
        q = np.asarray(pole, float); q = unit(q - way * (q @ way)); x = (A * A - B * B + far * far) / (2 * far); elbow = a + way * x + q * np.sqrt(max(A * A - x * x, 0)); hand = a + way * far
        s.fk(p, up, between(b - a, elbow - a) @ p[up][0]); s.fk(p, lo, between(p[end][1] - elbow, hand - elbow) @ p[lo][0])
    def frame(s, p, keep=1.0):
        """上半身的方向：左右轉跟 keep 成，前後左右彎跟四成。"""
        lean = p["chest"][0] @ s.rest["chest"][0].T; f = lean @ Z; a = np.degrees(np.arctan2(f[0], f[2])); return turn(Y, a * keep) @ expv(logv(turn(Y, -a) @ lean) * .4)
    def hand(s, p, side, clip, t, high=0.):
        plan = s.c["hands"].get(clip, {}); keys = plan.get(side, s.c["hands"][""].get(side)); F = s.frame(p, FACING.get(clip, .7) if side == "l" and s.c.get("shield") else 1.0); slot = "handslot." + side
        if side == "l" and "two" in s.c and clip not in ("death", *s.c.get("free", ())):               # 雙手武器：左拳握在右拳下面 two 公尺的握把上
            for _ in range(4):                                                              # 左手搆不到握把：右手往左肩靠過去，劍的方向不變
                R, T = p["handslot.r"]; R = R.copy(); way = T - R[:, 1] * s.c["two"] - p["upperarm.l"][1]; far = np.linalg.norm(way) - .97 * sum(np.linalg.norm(p[a][1] - p[b][1]) for a, b in (("upperarm.l", "lowerarm.l"), ("lowerarm.l", slot)))
                if far <= 0: break
                s.limb(p, "upperarm.r", "lowerarm.r", "handslot.r", T - unit(way) * far, F @ np.array(s.c["elbow"][0], float)); s.fk(p, "wrist.r", between(p["handslot.r"][0][:, 1], R[:, 1]) @ p["wrist.r"][0]); p["handslot.r"] = (R, p["handslot.r"][1])
                if "deep" in s.c: s.shallow(p, high)
            R, T = p["handslot.r"]; goal = T - R[:, 1] * s.c["two"]; aim = goal
            for _ in range(5): s.limb(p, "upperarm.l", "lowerarm.l", slot, aim, F @ np.array(s.c["elbow"][1], float)); s.fk(p, "wrist.l", between(p[slot][0][:, 1], R[:, 1]) @ p["wrist.l"][0]); aim = aim + (goal - p[slot][1]) * .8       # 手腕一轉拳頭會跑掉，多對幾次
            s.gap = max(getattr(s, "gap", 0), np.linalg.norm(p[slot][1] - T + R[:, 1] * s.c["two"])); return
        if keys is None: return
        ts = [k[0] for k in keys]; i = int(np.clip(np.searchsorted(ts, t, "right") - 1, 0, len(keys) - 1)); j = min(i + 1, len(keys) - 1); u = 0 if i == j else smooth(np.clip((t - ts[i]) / (ts[j] - ts[i]), 0, 1)); mid = lambda n: np.asarray(keys[i][n], float) * (1 - u) + np.asarray(keys[j][n], float) * u
        goal = p["chest"][1] + F @ (mid(1) - s.rest["chest"][1]); pole = F @ np.array(s.c["elbow"]["rl".index(side)], float)
        # 拳頭到位：手掌接在前臂上，把拳頭當成前臂的末端
        s.limb(p, "upperarm." + side, "lowerarm." + side, slot, goal, pole)
        if side == "l" and s.c.get("shield"):
            y, x = mid(2); push = float(mid(3)); p[slot] = (F @ turn(Y, y) @ turn(X, x), p[slot][1] + F @ (Z * push)); return
        aim = unit(F @ unit(mid(2))); s.fk(p, "wrist." + side, between(p[slot][0][:, 1], aim) @ p["wrist." + side][0])
        if keys[i][3] is not None:
            z = F @ mid(3); z = unit(z - aim * (z @ aim)); p[slot] = (np.stack([np.cross(aim, z), aim, z], 1), p[slot][1])
        elif s.who == "net" and side == "r": z = F @ np.array([.2, .9, -.3]); z = unit(z - aim * (z @ aim)); p[slot] = (np.stack([np.cross(aim, z), aim, z], 1), p[slot][1])       # 網不要自己打轉
    def shallow(s, p, up):
        """長武器最多插進地裡 deep 公尺，太深就轉平一點。up：這一格腳本來離地多少。"""
        ground = s.sole(p) - max(up, 0)
        for _ in range(40):
            P = s.bent("Sword", p); i = P[:, 1].argmin(); aim = p["handslot.r"][0][:, 1]
            if P[i, 1] >= ground - s.c["deep"]: return
            s.fk(p, "wrist.r", turn(np.cross(aim, Y), 2.5 * np.sign((P[i] - p["handslot.r"][1]) @ aim)) @ p["wrist.r"][0])
    def borrow(s):
        """專屬招式從舊模型搬：骨頭的方向照抄，骨盆高度照腿長比例，再補抬頭。"""
        old = Rig(ROOT + s.c["moves"]); all_ = old.clips(); s.r.rest = dict(s.r.rest, **s.t.rest) if s.t else s.r.rest; k = s.r.rest["hips"][1][1] / old.rest["hips"][1][1]; out = {}; off = {b: (None, None) if s.r.up[b] is None else s.r.rest[s.r.up[b]][0].T @ (s.r.rest[b][1] - s.r.rest[s.r.up[b]][1]) for b in s.r.bones}
        s.lows = {}
        for clip in s.c["extra"]:
            ts, poses = all_[clip]; made = []; s.lows[clip] = [old.low(q) / (old.rest["hips"][1][1] / (s.rest["hips"][1][1] if s.t else .95)) for q in poses]
            for q in poses:
                p = {}
                for b in s.r.bones:
                    R = q[b][0]; u = s.r.up[b]
                    if b == "head": R = turn((R @ s.rest["head"][0].T)[:, 0], -LIFT) @ R
                    if b.startswith("pauldron"): R = p[u][0] @ s.rest[u][0].T @ s.rest[b][0]
                    p[b] = (R, np.zeros(3)) if u is None else (R, s.r.rest["hips"][1] + (q["hips"][1] - old.rest["hips"][1]) * k) if b == "hips" else (R, p[u][1] + p[u][0] @ off[b])
                made.append(p)
            out[clip] = (ts, made)
        return out
    def moves(s):
        clips = s.r.clips(); lows = {}
        if s.t:
            for clip, (ts, poses) in clips.items(): made, lows[clip] = s.t.poses(s.r, poses); clips[clip] = (ts, made)
        clips.update(s.borrow()); s.lows.update(lows); done = {}
        for clip, (ts, poses) in clips.items():
            out = []
            for k, (t, p) in enumerate(zip(ts, poses)):
                p = {b: (R.copy(), np.array(T, float)) for b, (R, T) in p.items()}
                if clip == "idle": s.fk(p, "chest", turn(Y, s.c["turn"][0]) @ p["chest"][0]); s.fk(p, "head", turn(Y, s.c["turn"][1]) @ p["head"][0])
                s.springs(p, clip, t)
                for side in "rl":
                    s.hand(p, side, clip, t, s.lows[clip][k] if clip in s.lows else 0)
                    if side == "r" and "deep" in s.c: s.shallow(p, s.lows[clip][k] if clip in s.lows else 0)
                if clip in s.lows: lift = max(s.lows[clip][k], -.03) + .015 - s.sole(p, t if clip == "death" else 0); p = {b: (R, T + [0, lift * (b != "root"), 0]) for b, (R, T) in p.items()}
                out.append(p)
            if s.extra: s.swing(clip, ts, out)
            if s.c.get("shield"):                                                             # 盾的下緣不插進沙裡
                for p in out: low = s.bent("Shield", p)[:, 1].min(); R, T = p["handslot.l"]; p["handslot.l"] = (R, T + [0, max(.03 - low, 0), 0])
            done[clip] = (np.asarray(ts, float), out)
        return done
    def sole(s, p, down=0):
        """這一格身體最低的點。穿彈簧的人連 Outfit 一起量，腳皮已經拿掉了；倒地 down 秒後改成背貼地，彈簧陷進沙裡。"""
        low = s.bent("Body", p)[:, 1].min()
        if "spring.l" not in s.idx: return low
        g = s.meshes["Body"]; soft = np.isin(g["J"], [s.idx[b] for b in SKIRT]) & (g["W"] > 0); back = s.bent("Body", p)[~soft.any(1), 1].min(); u = smooth(min(down / .35, 1)); return min(back, s.bent("Outfit", p)[:, 1].min()) * (1 - u) + back * u
    def springs(s, p, clip, t):
        """彈簧：跟著腳，但歪得比腳少；伸縮幾倍寫在 cast.py 的 spring。"""
        if "spring.l" not in s.idx: return
        keys = s.c["spring"].get(clip, [(0, 1)]); long = np.interp(t, *zip(*keys))
        for side in "lr":
            R, T = p["foot." + side]; D = R @ s.rest["foot." + side][0].T; foot = s.rest["foot." + side][1]; y = np.degrees(np.arctan2(D[0, 2], D[2, 2])); flat = turn(Y, y) @ expv(logv(turn(Y, -y) @ D) * .4) if clip != "death" else D
            p["spring." + side] = (flat, T + D @ (Y * -foot[1]) + flat @ (Y * gear_triple.PLATE * long))
    def swing(s, clip, ts, poses):
        """裙子與辮子：裙擺被腿頂起來、跟著上下跑動飄；辮子慢半拍。倒地時裙子收起來貼著腿。"""
        n = len(poses); loop = clip in ("idle", "run", "leap_air", "victory", "spin_loop"); dt = ts[1] - ts[0]; hip = np.array([p["hips"][1] for p in poses]); head = np.array([p["head"][1] for p in poses])
        v = (np.roll(head, -1, 0) - np.roll(head, 1, 0)) / (2 * dt) if loop else np.gradient(head, dt, axis=0); WAIST, HEM = s.waist, s.hem; slope = np.arctan2(WAIST[1] - HEM[1], HEM[0] - WAIST[0]); raw = np.zeros((n, 4))
        for i, p in enumerate(poses):
            H = p["hips"][0] @ s.rest["hips"][0].T; at = lambda b: (p[b][1] - p["hips"][1]) @ H + s.rest["hips"][1]
            legs = np.concatenate([[at("upperleg." + q) * (1 - u) + at("lowerleg." + q) * u for u in (.4, .7, 1)] + [at("lowerleg." + q) * (1 - u) + at("foot." + q) * u for u in (.35, .7, 1)] for q in "lr"])
            for j, (x, z) in enumerate(SKIRT.values()):
                along = legs[:, 0] * x + legs[:, 2] * z; aside = np.abs(legs[:, 0] * z - legs[:, 2] * x); ok = (along > .16) & (aside < along * 1.3 + .1)
                if ok.any(): ang = np.arctan2(WAIST[1] - legs[ok, 1], np.maximum(along[ok] - WAIST[0] + .12, .02)); raw[i, j] = max(slope - ang.min() + s.c.get("room", .30), 0)
            air = {"leap_air": .45, "spin_loop": .30, "spin_dizzy": .05}.get(clip, 0) + (np.interp(ts[i], [0, .1, .2, .5], [.45, .75, .25, 0]) if clip == "leap_slam" else 0) + (np.interp(ts[i], [.08, .2], [0, .45]) if clip == "leap_start" else 0) + (.12 * np.sin(np.pi * 4 * ts[i] / ts[-1]) if clip == "run" else 0)
            raw[i] = np.minimum(raw[i] + air * np.array([1, 1, 1, 1]), 1.15)
            if clip == "death": raw[i] = raw[i] * (1 - min(ts[i] / .3, 1)) - .80 * smooth(min(ts[i] / .35, 1))
        pad = (lambda a: np.concatenate([a[-3:], a, a[:3]])) if loop else (lambda a: np.concatenate([a[:1]] * 3 + [a] + [a[-1:]] * 3)); soft = lambda a: np.stack([np.convolve(c, np.ones(3) / 3, "same") for c in pad(a).T], 1)[3:-3]; raw = np.maximum(soft(raw), raw * .8 if clip != "death" else -9); drift = soft(v)
        for i, p in enumerate(poses):
            HR = p["hips"][0] @ s.rest["hips"][0].T
            for j, (b, (x, z)) in enumerate(SKIRT.items()):
                p[b] = (HR @ turn(np.cross((x, 0, z), Y), np.degrees(raw[i, j])), p["hips"][1] + HR @ (s.rest[b][1] - s.rest["hips"][1]))
            if not hasattr(s, "path"): continue
            D = p["head"][0] @ s.rest["head"][0].T; pull = D.T @ np.clip(-drift[i], -2.5, 2.5) * .10; phase = 2 * np.pi * ts[i] / ts[-1]; sway = .07 * np.sin(phase) if loop else 0
            if clip == "spin_loop": pull = np.array([0, .10, 0])                              # 轉起來甩平
            u, at = "head", p["head"][1]
            for k in range(3):
                b = "braid_%d" % (k + 1); T = p[u][1] + p[u][0] @ s.rest[u][0].T @ (s.rest[b][1] - s.rest[u][1]); tail = s.path[-1] - s.rest[b][1]; tilt = turn(np.cross(tail, pull) + [1e-9, 0, 0], min(np.degrees(np.linalg.norm(pull)) * .9, 16)) @ turn(Y, np.degrees(sway)); p[b] = (p[u][0] @ s.rest[u][0].T @ tilt, T); u = b
    def bent(s, m, p, N=False):
        g = s.meshes[m]; use = s.skin if s.flesh(m) else s.bind; M = np.zeros((len(s.names), 4, 4)); M[:, 3, 3] = 1
        for i, b in enumerate(s.names):
            if b in p: M[i, :3, :3], M[i, :3, 3] = p[b]
        M = (M @ use)[g["J"]]; return unit(np.einsum("nk,nkij,nj->ni", g["W"], M[..., :3, :3], g["N"])) if N else np.einsum("nk,nkij,nj->ni", g["W"], M[..., :3, :], np.c_[g["P"], np.ones(len(g["P"]))])

    # ---------- 寫檔、出圖 ----------
    def write(s):
        j0 = s.r.j; buf = bytearray(); views, accs = [], []
        def add(x, typ, comp, target=None, **kw):
            while len(buf) % 4: buf.append(0)
            v = dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)
            if target: v["target"] = target
            views.append(v); buf.extend(x.tobytes()); accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=len(x), type=typ, **kw)); return len(accs) - 1
        nodes = [json.loads(json.dumps(n)) for n in j0["nodes"] if "mesh" not in n]; assert len(nodes) == 30 and nodes[29]["name"] == "GladiatorRig"; rig = nodes[29]; rig["children"] = [c for c in rig["children"] if c < 29]; ids = {n["name"]: i for i, n in enumerate(nodes)}
        off = {b: s.rest[b] if s.up[b] is None else (s.rest[s.up[b]][0].T @ s.rest[b][0], s.rest[s.up[b]][0].T @ (s.rest[b][1] - s.rest[s.up[b]][1])) for b in s.names}
        for b in s.extra: ids[b] = len(nodes); nodes.append(dict(name=b, translation=off[b][1].tolist(), rotation=matq(off[b][0]).tolist())); nodes[ids[s.up[b]]].setdefault("children", []).append(ids[b])
        ibm = lambda m: add(np.asarray(m).transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4", 5126); joints = [ids[b] for b in s.names]; skins = [dict(joints=joints, inverseBindMatrices=ibm(s.bind)), dict(joints=joints, inverseBindMatrices=ibm(s.skin))]; out = []
        for m, g in s.meshes.items():
            at = dict(POSITION=add(g["P"], "VEC3", 5126, 34962, min=g["P"].min(0).tolist(), max=g["P"].max(0).tolist()), NORMAL=add(g["N"], "VEC3", 5126, 34962), TEXCOORD_0=add(g["U"], "VEC2", 5126, 34962), COLOR_0=add(g["C"], "VEC4", 5126, 34962), JOINTS_0=add(g["J"], "VEC4", 5123, 34962), WEIGHTS_0=add(g["W"], "VEC4", 5126, 34962))
            out.append(dict(name=m, primitives=[dict(attributes=at, indices=add(g["I"].reshape(-1).astype("<u4"), "SCALAR", 5125, 34963), material=0)])); rig["children"].append(len(nodes)); nodes.append(dict(name=m, mesh=len(out) - 1, skin=int(s.flesh(m)), extras={"bone": BONE.get(m, ""), **({"no_outline": True} if m.startswith("Face") else {})}))
        anims = []
        for clip in sorted(s.clips):
            ts, poses = s.clips[clip]; ti = add(ts.astype("<f4"), "SCALAR", 5126, min=[float(np.float32(ts[0]))], max=[float(np.float32(ts[-1]))]); ch, sa = [], []
            for b in s.names:
                u = s.up[b]; still = matq(off[b][0]); q = np.array([matq(p[b][0] if u is None else p[u][0].T @ p[b][0]) for p in poses]); t = np.array([p[b][1] if u is None else p[u][0].T @ (p[b][1] - p[u][1]) for p in poses])
                for k in range(len(q)):
                    if q[k] @ (q[k - 1] if k else still) < 0: q[k] *= -1
                if b != "root" and np.abs(q @ still).min() > 1 - 1e-7: e = matq(off[b][0] @ turn(X, .15)); q[:] = e if e @ still > 0 else -e       # 跟靜止姿勢一樣的軌 Godot 會丟掉，換動作時會停在上一段的樣子
                for path, x, typ in [("rotation", q, "VEC4")] + ([("translation", t, "VEC3")] if b in ("hips", "cloth_b", "cloth_f", "spring.l", "spring.r") or (b == "handslot.l" and s.c.get("shield")) else []): sa.append(dict(input=ti, output=add(x.astype("<f4"), typ, 5126), interpolation="LINEAR")); ch.append(dict(sampler=len(sa) - 1, target=dict(node=ids[b], path=path)))
            anims.append(dict(name=clip, channels=ch, samplers=sa))
        while len(buf) % 4: buf.append(0)
        j = dict(asset=dict(version="2.0", generator="tools/art/leaders_v2/build.py"), scene=0, scenes=j0["scenes"], nodes=nodes, meshes=out, skins=skins, animations=anims, materials=j0["materials"], accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(buf))]); js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode(); js += b" " * (-len(js) % 4); path = ROOT + "assets/foes/" + s.who
        open(path + "_v2.glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
        Image.fromarray((s.tex * 255 + .5).astype("uint8")).save(path + "_base.png", optimize=True); Image.new("RGB", (4, 4)).save(path + "_mask.png")
        p = s.clips["idle"][1][0]; print("寫好 %s_v2.glb %.0f KB，站著頭頂 %.2f 公尺" % (s.who, os.path.getsize(path + "_v2.glb") / 1024, max(s.bent(m, p)[:, 1].max() for m in s.meshes if m not in ("Sword", "Sword_L", "Net")) * s.c["size"]))
    def shot(s, p, az, el, mid, high, size, wide=None, hide=()): return view.shot([(s.bent(m, p), s.bent(m, p, True), g["U"], g["C"], g["I"], not m.startswith("Face")) for m, g in s.meshes.items() if m not in hide], s.tex, az, el, np.asarray(mid, float), high, size, wide=wide)
    def sheet(s, clips=None, at=(0, .33, .66, 1), az=20, size=230):
        import cv2; rows = []
        for clip in clips or [c for c in s.clips if not c.startswith(("attack", "intro"))]:
            ts, ps = s.clips[clip]; row = np.hstack([s.shot(ps[int(round(u * (len(ps) - 1)))], az, 42, (0, 1.15, 0), 3.5, size) for u in at]); row = (np.clip(row, 0, 1) * 255).astype('uint8').copy(); cv2.putText(row, clip, (6, 18), 0, .5, (0, 0, 0), 1, cv2.LINE_AA); rows.append(row)
        if len(rows) % 2: rows.append(np.ones_like(rows[0]))
        half = len(rows) // 2; Image.fromarray(np.hstack([np.vstack(rows[:half]), np.vstack(rows[half:])])).save(OUT + s.who + ".png")


if __name__ == "__main__":
    for who in [a for a in sys.argv[1:] if a[0] != "-"] or CAST:
        one = Leader(who); one.write()
        if "--sheet" in sys.argv: one.sheet(next((a[8:].split(",") for a in sys.argv if a.startswith("--clips=")), None))
