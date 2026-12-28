"""把 bind.py 綁好的 Tripo 身體換進 build.py 的 Leader：骨頭的方向照舊、位置換成新身體的，動作照腿長重接。cast.py 有寫 body 的人才用。
也提供貼著身體長的裝備：shell（把身體的一片面往外推成鐵甲）、radius（量身體某個方向有多粗）。"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"; sys.path.append(HERE + "../shapes_v2")
import numpy as np
import face as facing
from PIL import Image
from glb import Body
from rig import unit, turn, between
TALL = 2.04; X, Y, Z = np.eye(3)                                                     # 素體 1 高 → 幾公尺，跟 shapes_v2 一樣
AT = {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "head": "Head"}
MAP = {"Hips": [("hips", 1)], "Flap": [("hips", 1)], "Eye": [("head", 1)], "Spine": [("spine", 1)], "Spine1": [("spine", .5), ("chest", .5)], "Spine2": [("chest", 1)], "Neck": [("chest", .6), ("head", .4)], "Head": [("head", 1)], "HeadTop_End": [("head", 1)]}
LIMBS = []
for S, q in (("Left", ".l"), ("Right", ".r")):
    for a, b in (("Shoulder", "shoulder"), ("Arm", "pauldron"), ("Arm", "upperarm"), ("ForeArm", "lowerarm"), ("Hand", "wrist"), ("Hand", "hand"), ("HandGrip", "handslot"), ("UpLeg", "upperleg"), ("Leg", "lowerleg"), ("Foot", "foot"), ("ToeBase", "toes")): AT[b + q] = S + a
    for a, b in (("Shoulder", "shoulder"), ("Arm", "upperarm"), ("ForeArm", "lowerarm"), ("Hand", "wrist"), ("UpLeg", "upperleg"), ("Leg", "lowerleg"), ("Foot", "foot"), ("ToeBase", "toes"), ("Toe_End", "toes")): MAP[S + a] = [(b + q, 1)]
    LIMBS += [(S + a, S + b, c + q, d + q) for a, b, c, d in (("Arm", "ForeArm", "upperarm", "lowerarm"), ("ForeArm", "Hand", "lowerarm", "wrist"), ("UpLeg", "Leg", "upperleg", "lowerleg"), ("Leg", "Foot", "lowerleg", "foot"))]
def m4(r=np.eye(3), t=(0, 0, 0)): m = np.eye(4); m[:3, :3] = r; m[:3, 3] = t; return m


class Skin:
    def __init__(s, path, rig):
        """rig：hero_v2 的骨架。s.rest：每根骨頭新的靜止姿勢；s.fixed：素體的骨頭從自己的站姿轉到靜止姿勢。"""
        b = s.b = Body(path); old = s.old = dict(rig.rest); s.at = {n: p * TALL for n, p in b.at.items()}; s.P = b.P * TALL; at = lambda n: s.at[n]; o = lambda n: old[n][1]
        fix = {a: between(at(c) - at(a), o(d) - o(e)) for a, c, e, d in LIMBS}
        frame = lambda along, up: (lambda y: (lambda x: np.stack([x, y, np.cross(x, y)], 1))(unit(np.cross(y, up))))(unit(along)); R, t = old["handslot.r"]; V = rig.meshes["Sword"]["POSITION"]; blade = unit(R.T @ (V[np.argmax(np.linalg.norm(V - t, axis=1))] - t))
        for S, q in (("Left", ".l"), ("Right", ".r")): fix[S + "Hand"] = frame(o("wrist" + q) - o("lowerarm" + q), old["handslot" + q][0] @ blade) @ frame(at(S + "Hand") - at(S + "ForeArm"), at(S + "HandIndex1") - at(S + "HandPinky1")).T
        s.fixed = {}
        for n in b.names:
            u = b.par[n]; M = s.fixed.get(u, m4()); r = fix.get(n, M[:3, :3] if "Hand" in n else np.eye(3)); p = (M @ np.r_[at(n), 1])[:3]; s.fixed[n] = m4(r, p - r @ at(n))
        s.rest = {k: (R, (s.fixed[AT[k]] @ np.r_[at(AT[k]), 1])[:3]) if k in AT else (R, T.copy()) for k, (R, T) in old.items()}
        for k in ("cloth_b", "cloth_f"): s.rest[k] = (old[k][0], s.rest["hips"][1] + old[k][1] - old["hips"][1])
        s.k = s.rest["hips"][1][1] / old["hips"][1][1]
        full = {}                                                                       # 素體的點各跟哪根骨頭
        for n, i in b.id.items():
            for to, w in MAP.get(n, [("hand" + (".l" if n.startswith("Left") else ".r"), 1)]): full[to] = full.get(to, 0) + b.W[:, i] * w
        s.W = full; s.head = s.at["Head"]; s.Q = facing.grow(s.P, full["head"], s.head); s.C = facing.mark(s.P, full["head"], s.head); s.N = b.N; s.I = b.I; s.gone = np.zeros(len(b.I), bool); s.flap = b.W[:, b.id["Flap"]] > .5
        T = np.zeros((len(s.P), 4, 4))                                                    # 站姿 → 靜止姿勢：裝備是在靜止姿勢上做的
        for n, i in b.id.items(): T += b.W[:, i][:, None, None] * s.fixed[n]
        s.R = np.einsum("nij,nj->ni", T, np.c_[s.Q, np.ones(len(s.Q))])[:, :3]; s.RN = unit(np.einsum("nij,nj->ni", T[:, :3, :3], s.N))
        s.key = np.unique(np.round(s.P, 5), axis=0, return_inverse=True)[1].reshape(-1)
    def poses(s, rig, poses):
        """hero_v2 的一段動作 → 新骨架的（轉向照抄，骨盆的位移照腿長），另外回傳原本腳底離地多少。"""
        off = {b: None if rig.up[b] is None else s.rest[rig.up[b]][0].T @ (s.rest[b][1] - s.rest[rig.up[b]][1]) for b in rig.bones}; out = []
        for q in poses:
            p = {}
            for b in rig.bones: u = rig.up[b]; R = q[b][0]; p[b] = (R, q[b][1].copy()) if u is None else (R, s.rest["hips"][1] + (q["hips"][1] - s.old["hips"][1]) * s.k) if b == "hips" else (R, p[u][1] + p[u][0] @ off[b])
            out.append(p)
        return out, [rig.low(q) * s.k for q in poses]
    def bind(s, b):
        """皮膚的反矩陣：綁在素體自己的站姿，負責轉到靜止姿勢。"""
        n = next((n for n, to in MAP.items() if len(to) == 1 and to[0][0] == b and n in s.fixed and not n.endswith("_End")), None); R, T = s.rest[b]; return np.linalg.inv(m4(R, T)) @ (m4() if n is None else s.fixed[n])
    def texture(s, size=1024, look=(.10, -.32, 1.), iris=(.36, .20, .09)):
        """貼圖縮到遊戲用的大小，順便重畫眼珠：Tripo 的眼白偏灰偏咖啡，遊戲的打光會當成皮膚。look 是看哪裡（x 往鼻子為正），iris 是眼珠顏色。"""
        t = np.asarray(Image.fromarray(s.b.tex).resize((size, size), Image.LANCZOS)) / 255.; eye = s.b.W[:, s.b.id["Eye"]] > .5; f = s.I[eye[s.I].all(1)]
        if not len(f): return t
        t = t.copy(); face_ = np.zeros((size, size), bool)
        for k in (1, -1):
            q = s.P[eye & (s.P[:, 0] * k > 0)]; mid = (q.max(0) + q.min(0)) / 2; mid[2] = q[:, 2].max() - np.ptp(q[:, 0]) / 2; aim = unit(np.array([-look[0] * k, look[1], look[2]])); up = unit(Y - aim * aim[1]); side = np.cross(up, aim)
            for tri in f[(s.P[f][:, :, 0] * k > 0).all(1)]:
                uv = s.b.UV[tri] * size - .5; lo = np.maximum(np.floor(uv.min(0)).astype(int) - 2, 0); hi = np.minimum(np.ceil(uv.max(0)).astype(int) + 3, size); gx, gy = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
                M = np.c_[uv, np.ones(3)].T
                if abs(np.linalg.det(M)) < 1e-6: continue
                w = np.stack([gx, gy, np.ones_like(gx)], -1) @ np.linalg.inv(M).T; inside = w.min(-1) > -.02; near = (w.min(-1) > -1.5) & ~face_[gy, gx]; on = inside | near       # 邊緣多塗兩格，縮圖才不會露縫
                d = unit(w @ s.P[tri] - mid); c = np.degrees(np.arccos(np.clip(d @ aim, -1, 1))); shine = np.degrees(np.arccos(np.clip(d @ unit(aim + up * .22 + side * .16), -1, 1))); z = lambda a, r: (1 - facing.ease(r - 2.5, r + 2.5, a))[..., None]
                col = np.array([.97, .96, .93]) * np.ones(d.shape); col = col + (np.array(iris) * .45 - col) * z(c, 31); col = col + (np.array(iris) - col) * z(c, 26); col = col + (np.array([.03, .02, .02]) - col) * z(c, 14); col = col + (1 - col) * z(shine, 6)
                t[gy[on], gx[on]] = col[on]; face_[gy[inside], gx[inside]] = True
        return t

    # ---------- 貼著身體長的裝備（靜止姿勢的座標） ----------
    def radius(s, mid, axis, angle, high, bones, thick=.05, front=Z):
        """從 mid 沿 axis 往上 high 公尺的地方，往 angle 度（0＝front）看出去，身體最遠到哪。bones：只看跟著這些骨頭的點。"""
        axis = unit(axis); f = unit(front - axis * (front @ axis)); l = np.cross(axis, f); w = sum(s.W[b] for b in bones); T = s.I[w[s.I].min(1) > .3]
        a = np.radians(angle); d = f * np.cos(a) + l * np.sin(a); best = 0.
        A, B, C = (s.R[T[:, k]] for k in range(3)); e1, e2 = B - A, C - A
        for h in np.linspace(high - thick / 2, high + thick / 2, 3):                     # 射線從裡往外，取最遠的交點
            o = mid + axis * h; q = np.cross(d, e2); det = (e1 * q).sum(1); ok = np.abs(det) > 1e-12; inv = np.where(ok, 1 / np.where(ok, det, 1), 0); t = o - A; u = (t * q).sum(1) * inv; r = np.cross(t, e1); v = (r @ d) * inv; far = (e2 * r).sum(1) * inv; hit = ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (far > 0)
            if hit.any(): best = max(best, far[hit].max())
        return best
    def cover(s, mid, axis, bone, low, high):
        """護腕這種不會掉的裝備完全蓋住的皮膚拿掉：沿 axis 從 low 到 high 公尺。"""
        h = (s.R - mid) @ unit(axis); s.gone |= ((h > low) & (h < high) & (s.W[bone] > .5))[s.I].all(1)
    def on(s, xy, out=0.):
        """身體正面 (x, y) 那一點的表面，往外 out 公尺。"""
        A, B, C = (s.R[s.I[:, k]] for k in range(3)); e1, e2 = (B - A)[:, :2], (C - A)[:, :2]; d = np.array(xy) - A[:, :2]; det = e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]; ok = np.abs(det) > 1e-12; det = np.where(ok, det, 1); u = (d[:, 0] * e2[:, 1] - d[:, 1] * e2[:, 0]) / det; v = (e1[:, 0] * d[:, 1] - e1[:, 1] * d[:, 0]) / det; hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1); z = A[:, 2] + u * (B - A)[:, 2] + v * (C - A)[:, 2]; return np.array([*xy, z[hit].max() + out])
    def shell(s, pick, out, color, rim, band=.03, hide=True, rim_from=-9):
        """把 pick 選到的面往外推 out 公尺當鐵甲，邊緣加一圈寬 band 的 rim 色厚邊。回傳 (P, N, C, 點各自抄哪個身體點, I)。hide：底下完全蓋住的皮膚刪掉。"""
        on = pick[s.I].all(1); F = s.I[on]; K = s.key[F]; edges = {}
        for f, t in zip(K, F):
            for a, b in ((0, 1), (1, 2), (2, 0)): edges.setdefault((min(f[a], f[b]), max(f[a], f[b])), []).append((f[a], f[b], t[a], t[b]))
        rimmed = [e[0] for e in edges.values() if len(e) == 1]; many = s.key.max() + 1; N = np.zeros((many, 3)); np.add.at(N, s.key, s.RN); N = unit(N); M = np.zeros((many, 3)); M[s.key] = s.R; first = np.zeros(many, int); first[s.key] = np.arange(len(s.key))
        at = np.unique(K); new = {k: i for i, k in enumerate(at)}; P = [M[k] + N[k] * out for k in at]; NN = [N[k] for k in at]; C = [color] * len(at); src = [first[k] for k in at]; I = [[new[a], new[b], new[c]] for a, b, c in K if len({a, b, c}) == 3]
        nx = {a: b for a, b, _, _ in rimmed}; pv = {b: a for a, b, _, _ in rimmed}; inner = {}                       # 厚邊：外側、頂、內側三排，沿邊界平滑
        if rim is not None:
            line = {k: M[k] for k in set(nx) | set(pv)}
            for _ in range(8): line = {k: line[k] * .5 + (line.get(nx.get(k), line[k]) + line.get(pv.get(k), line[k])) * .25 for k in line}
            base = len(P); order = {}
            for k in line:
                a, b = line.get(pv.get(k), line[k]), line.get(nx.get(k), line[k]); along = unit(b - a); n = N[k]; side = unit(np.cross(n, along)); order[k] = len(P)      # side 指向甲的裡面
                for d, h, nn in ((-.35, -.010, -side), (-.35, out + .016, unit(n - side)), (.65, out + .016, unit(n + side)), (.65, out - .004, side)): P.append(line[k] + side * d * band + n * h); NN.append(nn); C.append(rim); src.append(first[k])
            for a, b, _, _ in rimmed:
                if min(line[a][1], line[b][1]) < rim_from: continue                         # 下緣被腰帶蓋住，不用包邊
                for j in range(3): q = (order[a] + j, order[b] + j, order[b] + j + 1, order[a] + j + 1); I += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
        if hide:
            lip = np.zeros(many, bool); lip[list(set(nx) | set(pv))] = True
            dead = on & ~lip[s.key[s.I]].any(1); s.gone |= dead; print("鐵甲", int(on.sum()), "面，底下皮膚拿掉", int(dead.sum()))
        P, NN, I = np.array(P), np.array(NN), np.array(I); fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]); flip = (fn * NN[I].sum(1)).sum(1) < 0; I[flip] = I[flip][:, ::-1]
        return dict(P=P, N=NN, C=np.array(C), src=np.array(src), I=I, U=np.full((len(P), 2), -1.0))
