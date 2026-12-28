"""Blender 這一端：把 numpy 算好的網格放進場景、上遊戲的顏色與描邊、擺鏡頭、出圖。"""
import bpy, os, math
import numpy as np
from mathutils import Vector
HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
B = lambda P: np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1)      # 遊戲（Y 朝上）→ Blender（Z 朝上）
INK = (0.10, 0.06, 0.05); lin = lambda c: tuple(x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c)

def start(wide, high, samples=32):
    bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; s.render.engine = "CYCLES"; s.cycles.device = "CPU"; s.cycles.shading_system = True; s.cycles.samples = samples; s.cycles.use_denoising = False
    s.cycles.max_bounces = 1; s.cycles.transparent_max_bounces = 24; s.cycles.pixel_filter_type = "BLACKMAN_HARRIS"; s.cycles.filter_width = 1.2
    s.render.resolution_x, s.render.resolution_y = wide, high; s.view_settings.view_transform = "Standard"; w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; return s

MATS = {}
def material(base, team, tint=(1, 1, 1)):
    key = (base, team, tint)
    if key in MATS: return MATS[key]
    m = bpy.data.materials.new("game"); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); new = t.nodes.new; o = new("ShaderNodeOutputMaterial"); s = new("ShaderNodeScript"); s.mode = "EXTERNAL"; s.filepath = HERE + "look.osl"; s.update()
    c = new("ShaderNodeVertexColor"); c.layer_name = "Col"; p = new("ShaderNodeAttribute"); p.attribute_name = "painted"; g = new("ShaderNodeNewGeometry")
    t.links.new(c.outputs[0], s.inputs["Vert"]); t.links.new(c.outputs[1], s.inputs["Code"]); t.links.new(p.outputs["Fac"], s.inputs["Painted"]); t.links.new(g.outputs["Normal"], s.inputs["Nrm"])
    if base: i = new("ShaderNodeTexImage"); i.image = bpy.data.images.load(base, check_existing=True); i.extension = "REPEAT"; t.links.new(i.outputs[0], s.inputs["Tex"])
    s.inputs["Team"].default_value = (*lin(team), 1); s.inputs["Tint"].default_value = (*tint, 1); t.links.new(s.outputs[0], o.inputs[0]); MATS[key] = m; return m
def ink():
    if "ink" in MATS: return MATS["ink"]
    m = bpy.data.materials.new("ink"); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); new = t.nodes.new; o, e, x, k, g = new("ShaderNodeOutputMaterial"), new("ShaderNodeEmission"), new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader"), new("ShaderNodeNewGeometry")
    e.inputs[0].default_value = (*lin(INK), 1); t.links.new(g.outputs["Backfacing"], k.inputs[0]); t.links.new(x.outputs[0], k.inputs[1]); t.links.new(e.outputs[0], k.inputs[2]); t.links.new(k.outputs[0], o.inputs[0]); MATS["ink"] = m; return m

def mesh(name, g, mat, where=(0, 0, 0), size=1.0, yaw=0.0, group=None, uv_flip=True):
    """g：P N U C I（遊戲座標）。U 是負的＝Sculta 那種頂點色零件。"""
    a = math.radians(yaw); R = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]); P = B(g["P"] * size @ R.T + np.asarray(where)); N = B(g["N"] @ R.T); I = g["I"]
    # 繞向跟法線不合的面翻過來，描邊的「只畫背面」才對
    f = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]); bad = (f * N[I].mean(1)).sum(1) < 0; I = I.copy(); I[bad] = I[bad][:, ::-1]
    me = bpy.data.meshes.new(name); me.from_pydata(P.tolist(), [], I.tolist()); me.update()
    u = me.uv_layers.new(name="UV"); uv = np.c_[g["U"][:, 0], 1 - g["U"][:, 1]][I.reshape(-1)]; u.data.foreach_set("uv", uv.reshape(-1))
    c = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); c.data.foreach_set("color", g["C"].astype("f4").reshape(-1)); c = me.attributes.new("painted", "FLOAT", "POINT"); c.data.foreach_set("value", (g["U"][:, 0] < -.5).astype("f4"))
    me.shade_smooth(); me.normals_split_custom_set_from_vertices(N.tolist()); me.materials.append(mat)
    o = bpy.data.objects.new(name, me); (group or bpy.context.scene.collection).objects.link(o); o["game_N"] = 1; return o

def camera(fov, at, dist, pitch=42.0, yaw=0.0):
    s = bpy.context.scene; c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); s.collection.objects.link(c); s.camera = c; c.data.sensor_fit = "VERTICAL"; c.data.angle = math.radians(fov)
    p, y = math.radians(pitch), math.radians(yaw); d = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p))); c.location = Vector(at) + d * dist; c.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); c.data.clip_end = 300; return c

def trim(me):
    import bmesh; b = bmesh.new(); b.from_mesh(me); lay = b.verts.layers.float_color["Col"]; bmesh.ops.delete(b, geom=[f for f in b.faces if all(v[lay][0] < .3 for v in f.verts)], context="FACES"); b.to_mesh(me); b.free()

def outline(cam, high, thick=1.8):
    """照 ink_outline.gdshader：每個點沿法線往外撐，畫面上固定粗細（720p 的 1.8 像素），再往後退 1.5 像素；只畫背面。"""
    eye = np.array(cam.matrix_world.translation) if cam.matrix_world.translation.length else np.array(cam.location); bpy.context.view_layer.update(); eye = np.array(cam.matrix_world.translation); ahead = -np.array(cam.matrix_world.col[2])[:3]; k = 2 * math.tan(cam.data.angle / 2) / 720
    for o in [o for o in bpy.context.scene.objects if o.type == "MESH" and o.get("line")]:
        me = o.data; n = len(me.vertices); P = np.empty(n * 3); me.vertices.foreach_get("co", P); P = P.reshape(-1, 3)
        N = np.zeros((n, 3)); L = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get("vector", L); v = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", v); np.add.at(N, v, L.reshape(-1, 3))
        q = np.round(P, 4); _, key = np.unique(q, axis=0, return_inverse=True); key = key.reshape(-1); S = np.zeros((key.max() + 1, 3)); np.add.at(S, key, N); N = S[key] if o.get("weld", 1) else N      # 硬邊拆開的點一起往外推，角才不會裂
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9); px = ((P - eye) @ ahead) * k; away = P - eye; away /= np.linalg.norm(away, axis=1, keepdims=True); Q = P + N * (px * thick)[:, None] + away * (px * 1.5)[:, None]
        h = me.copy(); h.vertices.foreach_set("co", Q.reshape(-1)); h.materials.clear(); h.materials.append(ink()); h.update()
        if o.name.startswith("net_Body"): trim(h)                # 舊頭的眼窩凹進去，描邊會在眼睛旁邊冒出黑線
        x = bpy.data.objects.new(o.name + "_ink", h); o.users_collection[0].objects.link(x)

def render(path): bpy.context.scene.render.filepath = path; bpy.ops.render.render(write_still=True)

ROME = HERE + "../../../../assets/arena/rome/"
def rome():
    """遊戲的羅馬場地（只讀）：ground_rome.gdshader 照抄，牆與石頭用 atlas。"""
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=ROME + "arena_28_v2.glb")
    m = bpy.data.materials.new("rome_ground"); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); new = t.nodes.new; o, s, g, x, uv = new("ShaderNodeOutputMaterial"), new("ShaderNodeScript"), new("ShaderNodeNewGeometry"), new("ShaderNodeSeparateXYZ"), new("ShaderNodeUVMap")
    s.mode = "EXTERNAL"; s.filepath = HERE + "ground.osl"; s.update(); t.links.new(g.outputs["Position"], x.inputs[0]); t.links.new(g.outputs["Position"], s.inputs["Pos"])
    def pic(name, vec, wrap="REPEAT", data=False):
        i = new("ShaderNodeTexImage"); i.image = bpy.data.images.load(ROME + name + ".png"); i.image.alpha_mode = "CHANNEL_PACKED"; i.extension = wrap; i.image.colorspace_settings.name = "Non-Color" if data else "sRGB"; t.links.new(vec, i.inputs[0]); return i
    def at(scale, off=0.0): v = new("ShaderNodeVectorMath"); v.operation = "MULTIPLY_ADD"; v.inputs[1].default_value = (scale, scale, 0); v.inputs[2].default_value = (off, off, 0); t.links.new(g.outputs["Position"], v.inputs[0]); return v.outputs[0]
    for name, i in (("Sand", pic("sand", at(.13))), ("Stone", pic("marble", at(.33))), ("Medal", pic("medal", at(1 / 7, .5), "EXTEND")), ("Light", pic("ground", uv.outputs[0], "EXTEND", True))):
        t.links.new(i.outputs[0], s.inputs[name]); t.links.new(i.outputs[1], s.inputs[name + "A"])
    im = bpy.data.images.load(ROME + "sand.png", check_existing=True); px = np.empty(len(im.pixels), "f4"); im.pixels.foreach_get(px); s.inputs["Mean"].default_value = (*[lin((v,))[0] for v in px.reshape(-1, 4)[:, :3].mean(0)], 1)
    t.links.new(s.outputs[0], o.inputs[0]); made = [o for o in bpy.data.objects if o not in before]
    for q in made:
        if q.type != "MESH": continue
        if q.name.startswith(("Fire", "Crowd", "Stone_Near")): q.hide_render = True
        elif q.name.startswith("Ground"): q.data.materials.clear(); q.data.materials.append(m)
    return made

def shadow(x, z, r):
    """腳下的圓影子。"""
    if "shadow" not in MATS:
        m = bpy.data.materials.new("shadow"); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); new = t.nodes.new; o, k, b, e, a = new("ShaderNodeOutputMaterial"), new("ShaderNodeMixShader"), new("ShaderNodeBsdfTransparent"), new("ShaderNodeEmission"), new("ShaderNodeAttribute")
        a.attribute_name = "dark"; e.inputs[0].default_value = (.03, .015, .02, 1); t.links.new(a.outputs["Fac"], k.inputs[0]); t.links.new(b.outputs[0], k.inputs[1]); t.links.new(e.outputs[0], k.inputs[2]); t.links.new(k.outputs[0], o.inputs[0]); MATS["shadow"] = m
    n = 32; P = [(x, -z, .012)]; F = []; D = [.55]
    for ring, d in ((.55, .45), (1.0, 0.0)): P += [(x + math.cos(2 * math.pi * k / n) * r * ring, -z + math.sin(2 * math.pi * k / n) * r * ring * .85, .012) for k in range(n)]; D += [d] * n
    for k in range(n): j = (k + 1) % n; F += [(0, 1 + k, 1 + j), (1 + k, 1 + n + k, 1 + n + j, 1 + j)]
    me = bpy.data.meshes.new("shadow"); me.from_pydata(P, [], F); c = me.attributes.new("dark", "FLOAT", "POINT"); c.data.foreach_set("value", D); me.materials.append(MATS["shadow"]); o = bpy.data.objects.new("shadow", me); bpy.context.scene.collection.objects.link(o); return o
