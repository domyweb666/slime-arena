# 1_parts.py 的後半：UV、鏡射、權重、環境遮蔽、把三角形資料交給畫貼圖那一步。由 1_parts.py 執行，不單獨跑。
for o in bpy.data.objects:
    o.hide_render = True

# ---- 身體的 UV：兩種膚色各一塊，只排左半邊，右半邊照舊 UV 查表 ----
UV0 = np.empty(len(SRC.data.loops) * 2)
SRC.data.uv_layers[0].data.foreach_get("uv", UV0)
UV0 = UV0.reshape(-1, 2)
half0 = np.array([a.value for a in SRC.data.attributes["srchalf"].data]) == 1
used = ~np.isin(old_mat, [MATS["strap"]])
SKINS = {}
for sk in ("tan", "dark"):
    drop_all = set.intersection(*[set(E["drop"]) for E in ELITES.values() if E["skin"] == sk])
    k = half0 & used & ~np.isin(old_mat, [MATS[d] for d in drop_all])
    fi = np.nonzero(k)[0]
    me = bpy.data.meshes.new("skin_" + sk)
    me.from_pydata([tuple(p) for p in CO0], [], [FACES[i] for i in fi])
    uvl = me.uv_layers.new(name="UVMap")
    li = np.concatenate([np.arange(3 * i, 3 * i + 3) for i in fi])
    uvl.data.foreach_set("uv", UV0[li].ravel())
    o = bpy.data.objects.new("skin_" + sk, me)
    scene.collection.objects.link(o)
    SKINS[sk] = (o, li, fi)

NEWP = list(PARTS)
for o, dens, mir, ang in NEWP:
    select_only(o)
    o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=rad(66), island_margin=0.0, area_weight=0.6)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    # 武器與臉的解析度高一點
    dens = dens * (1.0 if o["group"].startswith("item") else 1.0)
SC = {}


def uv_scale(o, dens):
    me = o.data
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    tri = uv.reshape(-1, 3, 2)
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    au = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum() / 2
    ar = sum(p.area for p in me.polygons)
    me.uv_layers[0].data.foreach_set("uv", uv * math.sqrt(ar / au) * dens * 0.12)


for o, dens, mir, ang in NEWP:
    uv_scale(o, dens)
for o, _, _ in SKINS.values():
    uv_scale(o, 1.0)
bpy.ops.object.select_all(action="DESELECT")
allo = [p[0] for p in NEWP] + [s[0] for s in SKINS.values()]
for o in allo:
    o.select_set(True)
bpy.context.view_layer.objects.active = allo[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="ADD", margin=0.0016, shape_method="AABB")
bpy.ops.object.mode_set(mode="OBJECT")
mirror_all()

# ---- 權重 ----


def torso_w(p):
    sp_, ch = smooth(1.00, 1.12, p[:, 2]), smooth(1.17, 1.33, p[:, 2])
    return {"chest": ch, "spine": (1 - ch) * sp_, "hips": (1 - ch) * (1 - sp_)}


for o, *_ in NEWP:
    p = np.array([q.co[:] for q in o.data.vertices])
    side = (p[:, 0] >= 0).astype(float)
    b = o["bone"]
    if b in ("pauldron", "lowerleg"):
        W = {b + ".l": side, b + ".r": 1 - side}
    elif b in ("torso", "chest"):
        W = torso_w(p)
    elif b == "arm":
        W = body_weights(p)
    elif b == "ribbon":
        t = smooth(1.0, .90, p[:, 2])
        i_ = (np.degrees(np.arctan2(p[:, 0], -p[:, 1])) % 360 // 60).astype(int)
        W = {"hips": 1 - t, **{"ribbon.%d" % (j + 1): t * (i_ == j) for j in range(6)}}
    elif b == "none":
        W = None
    else:
        W = {b: np.ones(len(p))}
    if W:
        apply_w(o, W)

groups = {}
for o, *_ in NEWP:
    groups.setdefault(o["group"], []).append(o)
final, SPACE, BONE = {}, {}, {}
for g, objs in groups.items():
    SPACE[g], BONE[g] = objs[0]["space"], objs[0]["bone"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = objs[0].data.name = g
    final[g] = objs[0]

# ---- 頭小一點：頭盔跟著縮 ----
for g, o in final.items():
    e, node = g.split("/")
    if node == "Helmet":
        s = ELITES[e]["head"]
        for q in o.data.vertices:
            q.co = Vector(NECK) + (q.co - Vector(NECK)) * s

# ---- 環境遮蔽 ----
mat = bpy.data.materials.new("Elite")
mat.use_nodes = True
img = bpy.data.images.new("elite_ao", 2048, 2048)
tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
tn.image = img
mat.node_tree.nodes.active = tn
scene.render.engine = "CYCLES"
try:
    pr_ = bpy.context.preferences.addons["cycles"].preferences
    pr_.compute_device_type = "OPTIX"
    pr_.get_devices()
    for d_ in pr_.devices:
        d_.use = True
    scene.cycles.device = "GPU"
except Exception as ex:
    print("cpu bake", ex)
scene.cycles.samples = 64
if scene.world is None:
    scene.world = bpy.data.worlds.new("w")
scene.world.light_settings.distance = 0.30


def halfcopy(o, want):
    c = o.copy()
    c.data = o.data.copy()
    scene.collection.objects.link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    lay = bm.faces.layers.int["srchalf"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] != want], context="FACES")
    bm.to_mesh(c.data)
    bm.free()
    c.hide_render = False
    return c


first = True
for o in final.values():
    o.data.materials.clear()
    o.data.materials.append(mat)
    o.hide_render = True
    a, b = halfcopy(o, 1), halfcopy(o, 0)
    select_only(a)
    bpy.ops.object.bake(type="AO", use_clear=first, margin=4)
    first = False
    bpy.data.objects.remove(a)
    bpy.data.objects.remove(b)
img.filepath_raw = EW + "/ao.png"
img.file_format = "PNG"
img.save()

# ---- 三角形資料 ----


def edge_flags(me, lim=30):
    """每個三角形三條邊是不是凸的銳邊（1）或開口邊（1），給描亮用"""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    out = np.zeros((len(bm.faces), 3), np.float32)
    for f in bm.faces:
        for j, l in enumerate(f.loops):
            ed = l.edge  # 邊 j -> j+1，對面的頂點是 j+2
            if len(ed.link_faces) < 2:
                out[f.index, (j + 2) % 3] = 1
            elif ed.is_convex and ed.calc_face_angle(0) > rad(lim):
                out[f.index, (j + 2) % 3] = 1
    bm.free()
    return out


rec = {k: [] for k in ("uv", "pos", "nrm", "mat", "par", "par2", "grp", "edge")}
names = list(final)
for gi, (g, o) in enumerate(final.items()):
    me = o.data
    k = np.array([a.value for a in me.attributes["srchalf"].data]) == 1
    li = np.array([l.vertex_index for l in me.loops]).reshape(-1, 3)
    co = np.array([q.co[:] for q in me.vertices])
    rec["uv"].append(np.array([d.uv[:] for d in me.uv_layers[0].data]).reshape(-1, 3, 2)[k])
    rec["pos"].append(co[li][k])
    rec["nrm"].append(np.array([c.vector[:] for c in me.corner_normals]).reshape(-1, 3, 3)[k])
    rec["mat"].append(np.array([a.value for a in me.attributes["mat"].data])[k])
    for n in ("par", "par2"):
        rec[n].append(np.array([d.vector[:] for d in me.attributes[n].data]).reshape(-1, 3, 3)[..., :2][k])
    rec["grp"].append(np.full(k.sum(), gi))
    rec["edge"].append(edge_flags(me)[k])
CN0 = np.array([c.vector[:] for c in SRC.data.corner_normals])
UVMAP = {}
for sk, (o, li, fi) in SKINS.items():
    nu = np.empty(len(li) * 2)
    o.data.uv_layers[0].data.foreach_get("uv", nu)
    nu = nu.reshape(-1, 2)
    UVMAP[sk] = {(round(a[0], 5), round(a[1], 5)): tuple(b) for a, b in zip(UV0[li], nu)}
    vi = np.array([FACES[i] for i in fi])
    rec["uv"].append(nu.reshape(-1, 3, 2))
    rec["pos"].append(CO0[vi])
    rec["nrm"].append(CN0[li].reshape(-1, 3, 3))
    rec["mat"].append(np.full(len(fi), MATS["bodyS"]))
    rec["par"].append(UV0[li].reshape(-1, 3, 2))
    rec["par2"].append(np.repeat(old_mat[fi][:, None, None], 3, 1) * np.array([1.0, 0.0]))
    rec["edge"].append(np.zeros((len(fi), 3), np.float32))
    names.append("skin/" + sk)
    rec["grp"].append(np.full(len(fi), len(names) - 1))
np.savez(EW + "/tris.npz", names=names, **{k: np.concatenate(a) for k, a in rec.items()})

# ---- 每個菁英自己的身體 ----
TOT = {}
for e, E in ELITES.items():
    o = SRC.copy()
    o.data = SRC.data.copy()
    o.name = o.data.name = e + "/Body0"
    scene.collection.objects.link(o)
    for q, c in zip(o.data.vertices, CTX[e]["co"]):
        q.co = c
    mp = UVMAP[E["skin"]]
    miss = 0
    nu = np.zeros_like(UV0)
    dead = np.isin(old_mat, [MATS[d] for d in E["drop"]])
    for i, uvk in enumerate(UV0):
        t = mp.get((round(uvk[0], 5), round(uvk[1], 5)))
        if t is None:
            miss += not dead[i // 3]
        else:
            nu[i] = t
    o.data.uv_layers[0].data.foreach_set("uv", nu.ravel())
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.nonzero(dead)[0]], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    TOT[e] = len(o.data.polygons)
    if miss:
        print("UV MISS", e, miss)

# ---- 武器從自己的座標搬到掛點；左右成對的拆成兩件 ----
for g, o in list(final.items()):
    if SPACE[g]:
        o.data.transform(rig.data.bones["handslot.r" if SPACE[g] == "R" else "handslot.l"].matrix_local)
    e, node = g.split("/")
    if node in ("Pauldron", "Greave"):
        for nm, sgn, sd in (("_L", 1, ".l"), ("_R", -1, ".r")):
            c = o.copy()
            c.data = o.data.copy()
            c.name = c.data.name = g + nm
            scene.collection.objects.link(c)
            bm = bmesh.new()
            bm.from_mesh(c.data)
            bmesh.ops.delete(bm, geom=[q for q in bm.verts if q.co.x * sgn < 0], context="VERTS")
            bm.to_mesh(c.data)
            bm.free()
            final[g + nm] = c
            BONE[g + nm] = BONE[g] + sd
        bpy.data.objects.remove(o)
        del final[g]
for g, o in final.items():
    e, node = g.split("/")
    n = len(o.data.polygons)
    o["bone"] = {"torso": "chest", "ribbon": "hips", "arm": ""}.get(BONE[g], BONE[g])
    if e in TOT:
        TOT[e] += n
    print("TRIS", g, n)
for e, n in TOT.items():
    print("TOTAL", e, n, "OVER" if n > 8000 else "")
for o in list(bpy.data.objects):
    if o.name.split("/")[0] not in ELITES and o.name.split("/")[0] != "item" and o is not rig:
        bpy.data.objects.remove(o)
bpy.ops.wm.save_as_mainfile(filepath=EW + "/parts.blend")
print("PARTS DONE")
