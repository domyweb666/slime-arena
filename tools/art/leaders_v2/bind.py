"""Tripo 沒骨架的素體 → 有骨架的 bodies/<名字>.glb（不用 Tripo 的骨架額度）。
python bind.py wall [--look]：關節位置寫在 bodies.json（遊戲方向：+x 左手邊、+y 上、+z 前面；整隻約 1 高、腳底 0；左右只寫左邊）。
做法：Blender 把身體包成一層封閉的膜、算骨頭的熱度權重，再搬回原本的點；裙片、眼珠、皮帶扣這些獨立的小塊另外指定；最後把張開的手握成拳頭。
--look 出 .autotest/leaders_v2/bind_<名字>.png：彎手彎腿看有沒有扯壞。之後跑 build.py。"""
import io, json, os, struct, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"; ROOT = HERE + "../../../"; OUT = ROOT + ".autotest/leaders_v2/"
BLENDER = os.environ.get("BLENDER", "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe")
PARENT = {"Hips": None, "Flap": "Hips", "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck", "Eye": "Head", "HeadTop_End": "Head", "Shoulder": "Spine2", "Arm": "Shoulder", "ForeArm": "Arm", "Hand": "ForeArm",
          "Index1": "Hand", "Middle1": "Hand", "Pinky1": "Hand", "Thumb1": "Hand", "Grip": "Hand", "UpLeg": "Hips", "Leg": "UpLeg", "Foot": "Leg", "ToeBase": "Foot", "Toe_End": "ToeBase"}
FINGER = {"Index1", "Middle1", "Pinky1", "Thumb1", "Grip"}; MID = {"Hips", "Flap", "Eye", "Spine", "Spine1", "Spine2", "Neck", "Head", "HeadTop_End"}
NEXT = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop_End", "Shoulder": "Arm", "Arm": "ForeArm", "ForeArm": "Hand", "Hand": "Middle1", "UpLeg": "Leg", "Leg": "Foot", "Foot": "ToeBase", "ToeBase": "Toe_End"}


def names(at):
    """bodies.json 的關節 → {骨頭名: (位置, 爸爸)}，右邊照鏡子。"""
    out = {}; full = lambda n, S: n if n in MID else S + ("Hand" if n in FINGER else "") + n
    for n, up in PARENT.items():
        for S, k in ((("", 1),) if n in MID else (("Left", 1), ("Right", -1))): p = at[n]; out[full(n, S)] = ([p[0] * k, p[1], p[2]], None if up is None else full(up, S))
    return out


def heat(work):
    """在 Blender 裡跑：封閉的膜＋自動權重，再依最近的面搬回原本的點。"""
    import bpy, numpy as np
    d = np.load(work + ".npz", allow_pickle=True); P, F = d["P"], d["F"]; bones = json.loads(str(d["bones"]))
    bpy.ops.wm.read_factory_settings(use_empty=True); go = lambda o: (bpy.ops.object.select_all(action="DESELECT"), o.select_set(True), setattr(bpy.context.view_layer.objects, "active", o))
    def mesh(name): m = bpy.data.meshes.new(name); m.from_pydata(P.tolist(), [], F.tolist()); o = bpy.data.objects.new(name, m); bpy.context.scene.collection.objects.link(o); return o
    skin, proxy = mesh("skin"), mesh("proxy"); go(proxy)
    if d["fill"]: bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.fill_holes(sides=0); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")       # 好幾塊拼起來的身體，每塊的開口先補起來才包得成膜
    r = proxy.modifiers.new("r", "REMESH"); r.mode = "VOXEL"; r.voxel_size = float(d["voxel"]); bpy.ops.object.modifier_apply(modifier="r"); print("PROXY", len(proxy.data.vertices))
    a = bpy.data.armatures.new("a"); arm = bpy.data.objects.new("a", a); bpy.context.scene.collection.objects.link(arm); go(arm); bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t) in bones.items(): e = a.edit_bones.new(n); e.head, e.tail = h, t
    bpy.ops.object.mode_set(mode="OBJECT"); go(proxy); arm.select_set(True); bpy.context.view_layer.objects.active = arm; bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    from mathutils.bvhtree import BVHTree
    from mathutils.interpolate import poly_3d_calc
    pm = proxy.data; group = {g.index: list(bones).index(g.name) for g in proxy.vertex_groups if g.name in bones}; W = np.zeros((len(pm.vertices), len(bones)))
    for v in pm.vertices:
        for g in v.groups:
            if g.group in group: W[v.index, group[g.group]] = g.weight
    co = [v.co for v in pm.vertices]; po = [list(p.vertices) for p in pm.polygons]; tree = BVHTree.FromPolygons(co, po); got = np.zeros((len(P), len(bones)))
    for i, p in enumerate(P): q, _, f, _ = tree.find_nearest(p); got[i] = np.array(poly_3d_calc([co[k] for k in po[f]], q)) @ W[po[f]]
    print("EMPTY", int((W.sum(1) < 1e-4).sum()), int((got.sum(1) < 1e-4).sum())); np.save(work + "_w.npy", got)


def thin(work):
    """在 Blender 裡跑：手腳這種面太多的地方減面，貼圖位置照留。"""
    import bpy, numpy as np
    d = np.load(work + ".npz", allow_pickle=True); bpy.ops.wm.read_factory_settings(use_empty=True); m = bpy.data.meshes.new("m"); m.from_pydata(d["P"].tolist(), [], d["F"].tolist()); u = m.uv_layers.new(name="u"); u.data.foreach_set("uv", d["U"].astype("f4").reshape(-1)); m.shade_smooth()
    o = bpy.data.objects.new("m", m); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True)
    for i, (y0, y1, x0, x1, keep) in enumerate(d["boxes"]):
        g = o.vertex_groups.new(name=str(i)); on = [v.index for v in o.data.vertices if y0 <= v.co[1] <= y1 and x0 <= abs(v.co[0]) <= x1]; g.add(on, 1.0, "REPLACE"); inside = set(on); many = sum(all(k in inside for k in p.vertices) for p in o.data.polygons)
        q = o.modifiers.new("d", "DECIMATE"); q.ratio = 1 - many * (1 - keep) / len(o.data.polygons); q.vertex_group = str(i); q.vertex_group_factor = 1000; q.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d"); print("THIN", many, len(o.data.polygons))
    m = o.data; I = np.array([list(p.vertices) for p in m.polygons]); P = np.array([v.co for v in m.vertices]); N = np.array([v.normal for v in m.vertices]); U = np.zeros(len(m.loops) * 2, "f4"); m.uv_layers[0].data.foreach_get("uv", U); np.savez(work + "_t.npz", P=P, N=N, I=I, U=U.reshape(-1, 3, 2))


def blender(what, work):
    log = subprocess.run([BLENDER, "-b", "-P", HERE + "bind.py", "--", what, work], capture_output=True, text=True, encoding="utf8", errors="replace"); print("\n".join(l for l in log.stdout.splitlines() if l.startswith(("PROXY", "EMPTY", "THIN")) or "rror" in l or "ailed" in l))


def main(who, look):
    import numpy as np
    from PIL import Image
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    sys.path.append(HERE + "../shapes_v2")
    from glb import Body, T
    from rig import turn, unit
    c = json.load(open(HERE + "bodies.json", encoding="utf8"))[who]; b = open(ROOT + c["來源"], "rb").read(); n = struct.unpack("<I", b[12:16])[0]; s = Body.__new__(Body); s.j = json.loads(b[20:20 + n]); s.buf = b[28 + n:]; j = s.j; at = j["meshes"][0]["primitives"][0]
    P, N, UV = (s.view(at["attributes"][k]).astype(float) for k in ("POSITION", "NORMAL", "TEXCOORD_0")); P, N = P @ T.T, N @ T.T; P[:, 1] -= P[:, 1].min(); P *= c.get("倍", 1.); I = s.view(at["indices"]).reshape(-1, 3).astype(int)
    v = j["bufferViews"][j["images"][0]["bufferView"]]; o = v.get("byteOffset", 0); tex = np.asarray(Image.open(io.BytesIO(s.buf[o:o + v["byteLength"]])).convert("RGB")).copy()
    os.makedirs(OUT, exist_ok=True); work = OUT + "bind_" + who
    if "減面" in c:
        q, key = np.unique(np.round(P, 5), axis=0, return_inverse=True); np.savez(work + ".npz", P=q, F=key.reshape(-1)[I], U=UV[I], boxes=np.array(c["減面"], float)); blender("--thin", work); d = np.load(work + "_t.npz"); full = np.c_[d["P"][d["I"]].reshape(-1, 3), d["N"][d["I"]].reshape(-1, 3), d["U"].reshape(-1, 2)]; full, I = np.unique(np.round(full, 5), axis=0, return_inverse=True); I = I.reshape(-1, 3); P, N, UV = full[:, :3], full[:, 3:6], full[:, 6:]; d.close(); os.remove(work + ".npz"); os.remove(work + "_t.npz")
    # ---- 拆出獨立的小塊 ----
    Q, key = np.unique(np.round(P, 5), axis=0, return_inverse=True); key = key.reshape(-1); K = key[I]
    def pieces(F, many): e = np.vstack([F[:, :2], F[:, 1:]]); return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (many, many)), False)[1]
    lab = pieces(K, len(Q)); size = np.bincount(lab[K[:, 0]], minlength=lab.max() + 1); main_ = {int(size.argmax())} | {k for k in range(len(size)) if size[k] >= c.get("大塊", 1e9)}; body = np.isin(lab, list(main_)); cut = np.zeros(len(Q), bool)      # 大塊：腿、腳跟身體不相連時，幾面以上也算身體
    if "裙刀" in c:                                                                        # 裙片跟身體連在一起：比 [高] 低、碰不到地的塊就是裙片
        low = K[(Q[K, 1] < c["裙刀"]).all(1) & (np.abs(Q[K, 0]) < c["關節"]["Arm"][0] - .02).all(1)]; part = pieces(low, len(Q)); used = np.unique(low); flaps = [k for k in np.unique(part[used]) if Q[used[part[used] == k], 1].min() > .15]; cut[used[np.isin(part[used], flaps)]] = True; body &= ~cut; print("切下裙片", len(flaps), "塊")
    bones = names(dict(c["關節"], Flap=c["關節"]["Hips"], Eye=c["關節"]["Head"])); ends = {}
    for n in bones:
        base = n.replace("Left", "").replace("Right", ""); S = n[:len(n) - len(base)]
        if base in NEXT: m = NEXT[base]; ends[n] = (bones[n][0], bones[m if m in MID else S + ("Hand" if m in FINGER else "") + m][0])
    heated = len(ends); ends["Flap"], ends["Eye"] = ends["Hips"], ends["Head"]; hold = {n: i for i, n in enumerate(ends)}
    new = np.full(len(Q), -1); new[body] = np.arange(body.sum()); F = new[K[body[K].all(1)]]; F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    np.savez(work + ".npz", P=Q[body], F=F, bones=json.dumps(dict(list(ends.items())[:heated])), voxel=c.get("膜", .009), fill="大塊" in c); blender("--heat", work)
    w = np.load(work + "_w.npy"); os.remove(work + ".npz"); os.remove(work + "_w.npy"); W = np.zeros((len(Q), len(hold))); W[np.ix_(body, range(heated))] = w; none = body & (W.sum(1) < 1e-4)
    # 左右腿、左右手互相沾到的拿掉；手臂不吃腿與骨盆，頭不吃手臂
    x = Q[:, 0]; side = np.array([0 if n in MID else 1 if n.startswith("Left") else -1 for n in ends]); limb = np.array([n not in MID and "Shoulder" not in n for n in ends]); W[np.ix_(x > .03, np.where(limb & (side < 0))[0])] = 0; W[np.ix_(x < -.03, np.where(limb & (side > 0))[0])] = 0
    ax, ay = c["關節"]["Arm"][:2]; trunk = np.abs(x) < ax - .01; free = np.clip((Q[:, 1] - (ay - .165)) / .12, 0, 1)                # 腋下以下的背與側腹不跟手臂走，鐵甲才不會被扯開
    for n, i in hold.items():
        if n.endswith("ForeArm") or n.endswith("Hand"): W[trunk, i] = 0
        elif n.endswith("Arm"): W[trunk, i] *= free[trunk]
    none = body & (W.sum(1) < 1e-4)
    if none.any(): W[none] = W[body & ~none][np.linalg.norm(Q[none][:, None] - Q[body & ~none][None], axis=2).argmin(1)]
    # ---- 裙片與小塊 ----
    skirt = cut.copy(); W[cut] = 0; W[cut, hold["Flap"]] = 1; strips = c.get("裙片", {}).get("片", 0); strips = strips if isinstance(strips, list) else [strips]
    for k in np.unique(lab):
        if k in main_: continue
        on = lab == k; q = Q[on].mean(0); W[on] = 0
        if c.get("裙片") and size[k] in strips and q[1] < c["關節"]["Spine"][1]: skirt |= on; W[on, hold["Flap"]] = 1
        else: W[on, hold["Hips" if q[1] < bones["Neck"][0][1] else "Eye" if "眼" not in c or (c["眼"][0] < q[1] < c["眼"][1] if isinstance(c["眼"], list) else size[k] == c["眼"]) else "Head"]] = 1                 # 眼珠、皮帶扣
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    if "皮帶" in c:                                                                        # 皮帶不跟著腿扭：高 [從, 到] 之間整圈跟骨盆
        low, high = c["皮帶"]; arm = W[:, [i for n, i in hold.items() if n.endswith(("Arm", "Hand"))]].sum(1); k = ((Q[:, 1] > low) & (Q[:, 1] < high) & body & (arm < .3) & (np.abs(x) < c["關節"]["Arm"][0] + .02)); W[k] = 0; W[k, hold["Hips"]] = 1
    # ---- 握拳：先彎指節再彎指根 ----
    g = c["手指"]; ease = lambda a, z, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (z - a), 0, 1)); fold = np.eye(3)[None].repeat(len(Q), 0); mid = np.array(bones["LeftHand"][0]); bent = Q.copy()
    for k in (1, -1):
        one = body & (x * k > mid[0] - .10) & (Q[:, 1] < g["指根"][1] + .012) & (Q[:, 1] > g.get("下", -1)); low = one & (Q[:, 1] < g["指根"][1] - g.get("虎口", .003)); part = pieces(K[low[K].all(1)], len(Q)); got = [p for p in np.unique(part[low]) if (part[low] == p).sum() > 8]
        ok = low & np.isin(part, got); part = np.where(ok, part, -1); lost = one & ~ok; part[lost] = part[ok][np.linalg.norm(Q[lost][:, None] - Q[ok][None], axis=2).argmin(1)]; got.sort(key=lambda p: (x[one & (part == p)] * k).mean()); print("手指分成", len(got), "塊", [round(float((x[one & (part == p)] * k).mean()), 3) for p in got])
        thumb = one & (part == got[0]); rest = one & ~thumb; root = np.array(bones[("Left" if k > 0 else "Right") + "HandThumb1"][0])
        for on, mid_, deg, a, z in ((rest, g["指節"], -g["彎"][1], .012, -.012), (rest, g["指根"], -g["彎"][0], .012, -.012), (thumb, root[:2] * [k, 1], g["拇指彎"], 0, -.05)):
            pin = np.array([mid_[0] * k, mid_[1], 0]); R = turn([0, 0, 1], deg * k * ease(mid_[1] + a, mid_[1] + z, Q[:, 1]) * on); bent = np.einsum("nij,nj->ni", R, bent - pin) + pin; fold = np.einsum("nij,njk->nik", R, fold)
    P = bent[key]; N = np.einsum("nij,nj->ni", fold[key], N)
    # ---- 寫檔 ----
    s.P, s.N, s.UV, s.I, s.tex = P, unit(N), UV, I, tex; s.names = list(bones); s.id = {n: i for i, n in enumerate(s.names)}; s.par = {n: u for n, (_, u) in bones.items()}; s.W = np.zeros((len(P), len(s.names)))
    for n, i in hold.items(): s.W[:, s.id[n]] = W[key, i]
    nodes = [dict(name="Mesh_0", mesh=0, skin=0), dict(name="Armature", children=[2])]; s.up = {}
    for n, (p, u) in bones.items(): nodes.append(dict(name="mixamorig:" + n, translation=((np.array(p) - (0 if u is None else np.array(bones[u][0]))) @ T).tolist()))
    for n, (_, u) in bones.items():
        i, k = s.id[n] + 2, 1 if u is None else s.id[u] + 2; s.up[i] = k
        if u: nodes[k].setdefault("children", []).append(i)
    s.j = dict(asset=dict(version="2.0", generator="tools/art/leaders_v2/bind.py"), scene=0, scenes=[dict(nodes=[0, 1])], nodes=nodes, skins=[dict(joints=[i + 2 for i in range(len(s.names))])]); s.rest = {n: s.world(s.id[n] + 2) for n in s.names}
    s.save(HERE + "bodies/%s.glb" % who); print(who, "寫好", len(I), "面，裙片", len(np.unique(lab[skirt])), "片")
    if look: preview(who, HERE + "bodies/%s.glb" % who)


def preview(who, path):
    import numpy as np, view
    from PIL import Image
    from glb import Body
    from rig import turn
    b = Body(path); up = b.par; X, Y, Z = np.eye(3); rows = []
    tests = [{}, {"LeftArm": turn(Z, 75), "RightArm": turn(Z, -75)}, {"LeftArm": turn(X, -80), "RightArm": turn(X, -80), "LeftForeArm": turn(X, -70), "RightForeArm": turn(X, -70)}, {"LeftUpLeg": turn(X, -60), "RightUpLeg": turn(X, 35), "LeftLeg": turn(X, 60), "RightLeg": turn(X, 50)}, {"Head": turn(Y, 45), "Spine1": turn(X, 25), "Spine2": turn(Y, 25)}]
    for t in tests:
        G = {}
        for n in b.names: o = b.at[n]; L = np.eye(4); R = t.get(n, np.eye(3)); L[:3, :3] = R; L[:3, 3] = o - R @ o; G[n] = L if up[n] not in G else G[up[n]] @ L
        P, N = b.skin(G); rows.append(np.hstack([view.shot([(P, N, b.UV, np.ones((len(P), 4)), b.I, False)], b.tex / 255., az, 10, np.array([0, .55, 0]), 1.35, 420, sand=False) for az in (0, 60, 180)]))
    Image.fromarray((np.clip(np.vstack(rows), 0, 1) * 255).astype("uint8")).save(OUT + "bind_%s.png" % who)


if __name__ == "__main__":
    if "--heat" in sys.argv: heat(sys.argv[-1])
    elif "--thin" in sys.argv: thin(sys.argv[-1])
    else:
        sys.path[:0] = [HERE]
        for who in [a for a in sys.argv[1:] if a[0] != "-"]: main(who, "--look" in sys.argv)
