"""三張故事圖共用：讀遊戲現在的人物、裝備、場地（只讀），擺姿勢、打光、出圖與遮罩。
姿勢沿用 tools/art/gladiator/4_anim.py 的解法（只借程式，不寫檔）。Blender 座標：Z 朝上，人面向 -Y。"""
import os, sys, math, random
sys.dont_write_bytecode = True
import bpy, bmesh, numpy as np
from mathutils import Vector, Matrix, Quaternion, noise as mnoise
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "../../.."))
TMP = os.environ.get("STORY_TMP", os.path.join(HERE, "算圖")).replace("\\", "/") + "/"
GL, AR = REPO + "/assets/gladiator/", REPO + "/assets/arena/style2/"
DRAFT = "draft" in sys.argv
W, H = (1266, 585) if DRAFT else (2532, 1170)
PLAYER, GUARD = (0.18, 0.80, 0.25), (0.62, 0.07, 0.06)


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def link(o):
    bpy.context.scene.collection.objects.link(o)
    return o


def begin(top, low, amb, clouds=0.6, turn=0.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(11)
    MATS.clear()
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    p = bpy.context.preferences.addons["cycles"].preferences
    p.compute_device_type = "OPTIX"
    p.get_devices()
    for d in p.devices:
        d.use = d.type == "OPTIX"
    s.cycles.device = "GPU"
    s.cycles.samples, s.cycles.use_denoising = (48 if DRAFT else 256), True
    s.cycles.max_bounces, s.cycles.transparent_max_bounces = 5, 24
    s.render.resolution_x, s.render.resolution_y = W, H
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.color_mode, s.render.image_settings.color_depth = "RGB", "16"
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    nt = w.node_tree
    N, L = nt.nodes.new, nt.links.new
    nt.nodes.clear()
    bg, bg2, mx, lp, out = N("ShaderNodeBackground"), N("ShaderNodeBackground"), N("ShaderNodeMixShader"), N("ShaderNodeLightPath"), N("ShaderNodeOutputWorld")
    tc, sp, cr = N("ShaderNodeTexCoord"), N("ShaderNodeSeparateXYZ"), N("ShaderNodeValToRGB")
    L(tc.outputs["Generated"], sp.inputs[0]); L(sp.outputs[2], cr.inputs[0])
    e = cr.color_ramp.elements
    e[0].color, e[1].color, e[1].position = (*lin(low), 1), (*lin(top), 1), 0.40
    # 一團一團的厚雲
    mp, nz, c2, m2 = N("ShaderNodeMapping"), N("ShaderNodeTexNoise"), N("ShaderNodeValToRGB"), N("ShaderNodeMix")
    mp.inputs["Scale"].default_value, mp.inputs["Rotation"].default_value = (2.0, 2.0, 6.5), (0, 0, turn)
    nz.inputs["Scale"].default_value, nz.inputs["Detail"].default_value, nz.inputs["Distortion"].default_value = 1.9, 7, 0.4
    L(tc.outputs["Generated"], mp.inputs[0]); L(mp.outputs[0], nz.inputs["Vector"]); L(nz.outputs[0], c2.inputs[0])
    c2.color_ramp.elements[0].position, c2.color_ramp.elements[1].position = 0.50, 0.68
    c2.color_ramp.elements[1].color = (clouds,) * 3 + (1,)
    m2.data_type = "RGBA"
    L(c2.outputs[0], m2.inputs["Factor"]); L(cr.outputs[0], m2.inputs[6])
    m2.inputs[7].default_value = (*lin([min(1, x * 1.08 + 0.12) for x in low]), 1)
    L(m2.outputs[2], bg.inputs[0])
    bg2.inputs[0].default_value, bg2.inputs[1].default_value = (*lin(amb[0]), 1), amb[1]
    L(lp.outputs["Is Camera Ray"], mx.inputs[0]); L(bg2.outputs[0], mx.inputs[1]); L(bg.outputs[0], mx.inputs[2]); L(mx.outputs[0], out.inputs[0])


def sun(d, power, col, soft=2.0):
    l = bpy.data.lights.new("sun", "SUN")
    l.energy, l.color, l.angle = power, lin(col), math.radians(soft)
    o = link(bpy.data.objects.new("sun", l))
    o.rotation_euler = Vector(d).to_track_quat("-Z", "Y").to_euler()


def area(loc, at, power, col, size=1.5):
    l = bpy.data.lights.new("a", "AREA")
    l.energy, l.color, l.size = power, lin(col), size
    o = link(bpy.data.objects.new("a", l))
    o.location, o.rotation_euler = loc, (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.visible_camera = False
    return o


def point(loc, power, col, size=0.2):
    l = bpy.data.lights.new("p", "POINT")
    l.energy, l.color, l.shadow_soft_size = power, lin(col), size
    o = link(bpy.data.objects.new("p", l))
    o.location = loc


def cam(loc, at, fov, focus=None, fstop=2.0):
    c = bpy.data.cameras.new("c")
    o = link(bpy.data.objects.new("c", c))
    o.location, o.rotation_euler = loc, (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    c.sensor_fit = "VERTICAL"
    c.angle_y = math.radians(fov)
    if focus:
        c.dof.use_dof, c.dof.focus_distance, c.dof.aperture_fstop = True, focus, fstop
    bpy.context.scene.camera = o
    return o


# ================= 材質 =================
MATS = {}


def _nodes(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m, m.node_tree.nodes.new, m.node_tree.links.new


def _img(path, data=False):
    im = bpy.data.images.load(path, check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def _shade(N, L, col, rough=0.8, metal=None, emis=0.10, edge=0.0, ao=0.6, normal=None):
    """共用的受光：凹處壓暗、邊角提亮、留一點自發光讓暗面不死黑"""
    a = N("ShaderNodeAmbientOcclusion"); a.inputs["Distance"].default_value = 0.35; a.samples = 6
    r = N("ShaderNodeMapRange"); L(a.outputs["AO"], r.inputs[0]); r.inputs[1].default_value, r.inputs[2].default_value, r.inputs[3].default_value = 0.2, 0.9, 1 - ao
    m = N("ShaderNodeMix"); m.data_type, m.blend_type = "RGBA", "MULTIPLY"; m.inputs["Factor"].default_value = 1
    L(col, m.inputs[6]); L(r.outputs[0], m.inputs[7])
    col = m.outputs[2]
    if edge:
        b, g, d = N("ShaderNodeBevel"), N("ShaderNodeNewGeometry"), N("ShaderNodeVectorMath")
        b.samples, b.inputs["Radius"].default_value = 6, edge
        d.operation = "DOT_PRODUCT"; L(b.outputs[0], d.inputs[0]); L(g.outputs["True Normal"], d.inputs[1])
        q = N("ShaderNodeMapRange"); L(d.outputs["Value"], q.inputs[0]); q.inputs[1].default_value, q.inputs[2].default_value, q.inputs[3].default_value, q.inputs[4].default_value = 0.985, 0.80, 0, 0.55
        x = N("ShaderNodeMix"); x.data_type = "RGBA"; x.blend_type = "SCREEN"; L(q.outputs[0], x.inputs["Factor"]); L(col, x.inputs[6]); L(col, x.inputs[7])
        col = x.outputs[2]; normal = b.outputs[0]
    p, o = N("ShaderNodeBsdfPrincipled"), N("ShaderNodeOutputMaterial")
    L(col, p.inputs["Base Color"]); L(col, p.inputs["Emission Color"])
    p.inputs["Emission Strength"].default_value, p.inputs["Specular IOR Level"].default_value = emis, 0.25
    p.inputs["Roughness"].default_value = rough
    if metal is not None:
        s = N("ShaderNodeMath"); s.operation = "MULTIPLY"; L(metal, s.inputs[0]); s.inputs[1].default_value = 0.55; L(s.outputs[0], p.inputs["Metallic"])
        q = N("ShaderNodeMapRange"); L(metal, q.inputs[0]); q.inputs[3].default_value, q.inputs[4].default_value = rough, 0.34; L(q.outputs[0], p.inputs["Roughness"])
    if normal:
        L(normal, p.inputs["Normal"])
    L(p.outputs[0], o.inputs[0])


def team_mat(base, team, sat=.98, val=1.12, emis=0.16):
    key = (base, team)
    if key in MATS:
        return MATS[key]
    m, N, L = _nodes("team")
    t, k = N("ShaderNodeTexImage"), N("ShaderNodeTexImage")
    t.image, k.image = _img(GL + base + "_base.png"), _img(GL + base + "_mask.png", True)
    sp, mx = N("ShaderNodeSeparateColor"), N("ShaderNodeMix")
    L(k.outputs[0], sp.inputs[0]); mx.data_type, mx.blend_type = "RGBA", "MULTIPLY"
    L(sp.outputs[0], mx.inputs["Factor"]); L(t.outputs[0], mx.inputs[6]); mx.inputs[7].default_value = (*lin(team), 1)
    h = N("ShaderNodeHueSaturation"); h.inputs["Saturation"].default_value, h.inputs["Value"].default_value = sat, val; L(mx.outputs[2], h.inputs["Color"])
    sb = N("ShaderNodeMath"); sb.operation, sb.use_clamp = "SUBTRACT", True; L(sp.outputs[1], sb.inputs[0]); L(sp.outputs[2], sb.inputs[1])
    _shade(N, L, h.outputs[0], 0.62, sb.outputs[0], emis, 0, 0.55)
    MATS[key] = m
    return m


# 貼圖集（2048，一格 256）裡會用到的格子：x, y, 寬, 高（單位格）
TILE = dict(brick=(6, 0, 2, 1), greybrick=(4, 0, 2, 1), cream=(7, 7, 1, 1), grey=(6, 7, 1, 1), plain=(0, 1, 1, 1), flute=(1, 1, 1, 1), plank=(4, 4, 2, 1), vplank=(6, 4, 2, 1),
            bark=(2, 2, 1, 2), iron=(7, 2, .5, .5), gold=(7.5, 2, .5, .5), straw=(4, 1, 1, 1), laurel=(6, 2, 1, 2), sunflag=(3, 2, 1, 2), relief=(4, 6, 2, 1), key=(2, 4, 2, .25),
            shield=(6, 6, 1, 1), roof=(0, 7, 2, 1), cloth=(6, 1, 1, 1), rubble=(0, 0, 1, 1), white=(7.5, 2.5, .5, .5), hemp=(0, 6, 1, 1))


def tile_image(key):
    name = "tile_" + key
    if name in bpy.data.images:
        return bpy.data.images[name]
    at = _img(AR + "atlas.png")
    if "atlas" not in MATS:
        MATS["atlas"] = np.array(at.pixels[:], "f").reshape(2048, 2048, 4)[::-1]
    x, y, w, h = [int(q * 256) for q in TILE[key]]
    p = 3 if key not in ("laurel", "sunflag") else 1
    a = MATS["atlas"][y + p:y + h - p, x + p:x + w - p][::-1]
    im = bpy.data.images.new(name, a.shape[1], a.shape[0])
    im.pixels.foreach_set(a.ravel()); im.update(); im.pack()
    return im


def tile(key, size=1.0, tint=(1, 1, 1), edge=0.03, emis=0.06, vary=0.16, sat=1.05, rough=0.85, uv=False, stretch=(1, 1, 1)):
    """貼圖集的格子包到方塊上：三面投影、每塊錯開、明暗有高低"""
    k = (key, size, tint, edge, emis, uv, stretch)
    if k in MATS:
        return MATS[k]
    m, N, L = _nodes(key)
    im = tile_image(key)
    t = N("ShaderNodeTexImage"); t.image = im
    if uv:
        u = N("ShaderNodeTexCoord"); L(u.outputs["UV"], t.inputs[0]); t.extension = "EXTEND"
        fac = None
    else:
        t.projection, t.projection_blend = "BOX", 0.15
        tc, mp, oi, ad, sc = N("ShaderNodeTexCoord"), N("ShaderNodeMapping"), N("ShaderNodeObjectInfo"), N("ShaderNodeVectorMath"), N("ShaderNodeVectorMath")
        asp = im.size[0] / im.size[1]
        mp.inputs["Scale"].default_value = (stretch[0] / size / asp, stretch[1] / size / asp, stretch[2] / size)
        L(tc.outputs["Object"], mp.inputs[0]); sc.operation = "SCALE"; sc.inputs[0].default_value = (13, 7, 29) if vary else (0, 0, 0)
        L(oi.outputs["Random"], sc.inputs["Scale"]); L(mp.outputs[0], ad.inputs[0]); L(sc.outputs[0], ad.inputs[1]); L(ad.outputs[0], t.inputs[0])
        fac = oi.outputs["Random"]
    h = N("ShaderNodeHueSaturation"); h.inputs["Saturation"].default_value = sat; L(t.outputs[0], h.inputs["Color"])
    if fac and vary:
        r = N("ShaderNodeMapRange"); L(fac, r.inputs[0]); r.inputs[3].default_value, r.inputs[4].default_value = 1 - vary, 1 + vary; L(r.outputs[0], h.inputs["Value"])
    c = N("ShaderNodeMix"); c.data_type, c.blend_type = "RGBA", "MULTIPLY"; c.inputs["Factor"].default_value = 1; L(h.outputs[0], c.inputs[6]); c.inputs[7].default_value = (*tint, 1)
    _shade(N, L, c.outputs[2], rough, None, emis, edge)
    MATS[k] = m
    return m


def flat(name, col, emis=0.0, rough=0.9):
    if name in MATS:
        return MATS[name]
    m, N, L = _nodes(name)
    p, o = N("ShaderNodeBsdfPrincipled"), N("ShaderNodeOutputMaterial")
    p.inputs["Base Color"].default_value = p.inputs["Emission Color"].default_value = (*lin(col), 1)
    p.inputs["Emission Strength"].default_value, p.inputs["Roughness"].default_value = emis, rough
    L(p.outputs[0], o.inputs[0])
    MATS[name] = m
    return m


# ================= 場地 =================
def ground_mat(d, light=True, gain=1.0):
    """照 shaders/style2/ground.gdshader 混泥地與草／石板，另外讓它接得到影子。Godot 的 xz = Blender 的 (x, -y)"""
    m, N, L = _nodes("ground")
    paved = d >= 24
    geo, sep = N("ShaderNodeNewGeometry"), N("ShaderNodeSeparateXYZ")
    L(geo.outputs["Position"], sep.inputs[0])

    def op(o_, a, b=0.0, c=None):
        n = N("ShaderNodeMath"); n.operation = o_
        for i, x in enumerate((a, b, c)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                n.inputs[i].default_value = x
            else:
                L(x, n.inputs[i])
        return n.outputs[0]

    def tex(path, rot, scale, off=0.0, uvsock=None, data=False):
        t = N("ShaderNodeTexImage"); t.image = _img(path, data)
        if uvsock:
            L(uvsock, t.inputs[0]); t.extension = "EXTEND"
        else:
            mp = N("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (scale,) * 3; mp.inputs["Rotation"].default_value = (0, 0, rot); mp.inputs["Location"].default_value = (off, off, 0)
            L(geo.outputs["Position"], mp.inputs[0]); L(mp.outputs[0], t.inputs[0])
        return t

    def step(a, b, x):
        r = N("ShaderNodeMapRange"); r.interpolation_type = "SMOOTHSTEP"; r.inputs[1].default_value = a; r.inputs[2].default_value = b; L(x, r.inputs[0]); return r.outputs[0]

    def mix(f, a, b, mode="MIX"):
        n = N("ShaderNodeMix"); n.data_type, n.blend_type = "RGBA", mode
        if isinstance(f, float): n.inputs["Factor"].default_value = f
        else: L(f, n.inputs["Factor"])
        L(a, n.inputs[6])
        if isinstance(b, tuple): n.inputs[7].default_value = b
        else: L(b, n.inputs[7])
        return n.outputs[2]
    a, b = tex(AR + "dirt.png", 0, 0.19), tex(AR + "dirt.png", 0.6435, 0.158, 0.37)
    nz = N("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 0.35; L(geo.outputs["Position"], nz.inputs["Vector"])
    f = step(-0.2, 0.2, op("ADD", op("MULTIPLY", op("SUBTRACT", nz.outputs[0], 0.5), 2.0), op("MULTIPLY", op("SUBTRACT", b.outputs[1], a.outputs[1]), 1.4)))
    soil = mix(f, a.outputs[0], b.outputs[0])
    g = tex(AR + ("pave.png" if paved else "grass.png"), 0, 0.17 if paved else 0.24)
    height = mix(f, a.outputs[1], b.outputs[1])
    if light:
        uv = N("ShaderNodeTexCoord")
        l = tex(AR + "ground_%d.png" % d, 0, 1, uvsock=uv.outputs["UV"], data=True)
        la, lc = l.outputs[1], l.outputs[0]
        need = op("SUBTRACT", 1.0, op("MULTIPLY", la, 1.15))
        over = op("MULTIPLY", step(0.0, 0.12, op("ADD", op("SUBTRACT", g.outputs[1], need), 0.02)), step(0.01, 0.05, la))
        soil = mix(op("MULTIPLY", step(0.05, 0.75, la), 0.4 if paved else 0.55), soil, (0, 0, 0, 1))
        col = mix(over, soil, g.outputs[0])
        height = mix(over, height, g.outputs[1])
        s = N("ShaderNodeVectorMath"); s.operation = "SCALE"; L(lc, s.inputs[0]); s.inputs["Scale"].default_value = 2.0
        c = N("ShaderNodeVectorMath"); c.operation = "MULTIPLY"; L(col, c.inputs[0]); L(s.outputs[0], c.inputs[1]); col = c.outputs[0]
    else:
        col = soil
        m["grass"] = 1
    q = N("ShaderNodeVectorMath"); q.operation = "SCALE"; L(col, q.inputs[0]); q.inputs["Scale"].default_value = gain
    bp = N("ShaderNodeBump"); bp.inputs["Strength"].default_value, bp.inputs["Distance"].default_value = 0.6, 0.06; L(height, bp.inputs["Height"])
    _shade(N, L, q.outputs[0], 0.95, None, 0.08, 0, 0.5, bp.outputs[0])
    return m


def solid_mat(gain=1.0, emis=0.22, sat=1.0):
    """場地的貼圖乘頂點色（衣服顏色在頂點色裡），再讓它吃這張圖自己的光"""
    m, N, L = _nodes("arena")
    t, v, c, u = N("ShaderNodeTexImage"), N("ShaderNodeVertexColor"), N("ShaderNodeVectorMath"), N("ShaderNodeTexCoord")
    t.image = _img(AR + "atlas.png")
    L(u.outputs["UV"], t.inputs[0]); c.operation = "MULTIPLY"; L(t.outputs[0], c.inputs[0]); L(v.outputs[0], c.inputs[1])
    q = N("ShaderNodeVectorMath"); q.operation = "SCALE"; L(c.outputs[0], q.inputs[0]); q.inputs["Scale"].default_value = gain
    h = N("ShaderNodeHueSaturation"); h.inputs["Saturation"].default_value = sat; L(q.outputs[0], h.inputs["Color"])
    _shade(N, L, h.outputs[0], 0.85, None, emis, 0, 0.45)
    return m


def arena(d, at=(0, 0, 0), gain=1.0, emis=0.22, drop=(), ground=True, ggain=1.0, fire=1.0):
    old = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=AR + "arena_%d.glb" % d)
    new = {o.name.split(".")[0]: o for o in bpy.data.objects if o not in old}
    sm = solid_mat(gain, emis)
    fires = []
    for n, o in list(new.items()):
        if o.type != "MESH":
            o.location = Vector(o.location) + Vector(at) if o.parent is None else o.location
            continue
        if n in drop or (n == "Ground" and not ground):
            new.pop(n); bpy.data.objects.remove(o); continue
        if n.startswith("Fire_"):
            fires.append((o, max(q.co.z for q in o.data.vertices))); continue
        o.data.materials.clear(); o.data.materials.append(ground_mat(d, True, ggain) if n == "Ground" else sm)
        o.data.normals_split_custom_set([(0, 0, 0)] * len(o.data.loops))  # 場地的法線全朝上，改回真的朝向才能打光
        for p in o.data.polygons:
            p.use_smooth = False
    bpy.context.view_layer.update()
    for o, h in fires:
        flame(o.matrix_world.translation, h * 1.75 * fire); bpy.data.objects.remove(o)
    return new


def flame(p, tall, power=2.2, light=0.0):
    """照遊戲的火焰著色器畫一張，永遠面向鏡頭（鏡頭要先架好）"""
    v = len([k for k in MATS if str(k).startswith("fire")])
    key = "fire%d" % (random.randrange(6))
    if key not in MATS:
        n = 256
        y, x = np.mgrid[0:n, 0:n].astype("f") / n
        px, py = x * 2 - 1, y
        rs = np.random.RandomState(int(key[4:]) * 7 + 3)

        def noise(fx, fy, sd):
            g = np.random.RandomState(sd).rand(24, 24).astype("f")
            u, w = (px * fx + 5) % 23, (py * fy + 5) % 23
            i, j = u.astype(int), w.astype(int)
            a, b = u - i, w - j
            a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
            return (g[j, i] * (1 - a) + g[j, i + 1] * a) * (1 - b) + (g[j + 1, i] * (1 - a) + g[j + 1, i + 1] * a) * b
        nn, mm = noise(1.2, 3.0, rs.randint(999)), noise(4, 6, rs.randint(999))
        yy = np.clip((py - 0.16) / 0.72, -1, 1)
        wide = 0.40 * np.clip(1 - yy, 0, 1) ** 0.75 * np.clip((yy + 0.16) / 0.26, 0, 1)
        body = np.clip(1 - np.abs(px + (nn - 0.45) * 1.1 * np.clip(yy, 0, 1)) / np.maximum(wide, 1e-3), 0, 1)
        heat = body * (0.70 + 0.9 * mm) * (wide > 1e-3) - np.clip(yy, 0, 1) * 0.30
        ss = lambda a, b, q: (lambda t: t * t * (3 - 2 * t))(np.clip((q - a) / (b - a), 0, 1))
        c = np.stack([ss(.02, .35, heat) * a + ss(.28, .65, heat) * b + ss(.62, 1, heat) * d for a, b, d in ((1, .6, .2), (.16, .62, .5), (.02, .08, .55))], -1)
        glow = np.exp(-(px ** 2 + (py - 0.42) ** 2) * 9) * np.clip((1 - np.maximum(np.abs(px), np.abs(py * 2 - 1))) / .4, 0, 1) * 0.55
        al = np.clip(np.maximum(ss(.02, .3, heat), 0), 0, 1)
        im = bpy.data.images.new(key, n, n, alpha=False, float_buffer=True)
        im.colorspace_settings.name = "Non-Color"
        rgb = c * al[..., None] + glow[..., None] * np.array([.62, .20, .04])
        im.pixels.foreach_set(np.dstack([rgb, al]).astype("f").ravel()); im.update(); im.pack()
        m, N, L = _nodes(key)
        t, e, tr, ad, o = N("ShaderNodeTexImage"), N("ShaderNodeEmission"), N("ShaderNodeBsdfTransparent"), N("ShaderNodeAddShader"), N("ShaderNodeOutputMaterial")
        t.image, e.inputs[1].default_value = im, power
        L(t.outputs[0], e.inputs[0]); L(tr.outputs[0], ad.inputs[0]); L(e.outputs[0], ad.inputs[1]); L(ad.outputs[0], o.inputs[0])
        MATS[key] = m
    c = bpy.context.scene.camera
    q = Matrix.Rotation(math.atan2(-(c.location.x - p[0]), (c.location.y - p[1])) + math.pi, 4, "Z")
    s = tall / 2
    me = bpy.data.meshes.new("flame")
    me.from_pydata([(-s, 0, -tall * .28), (s, 0, -tall * .28), (s, 0, tall * .72), (-s, 0, tall * .72)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new()
    for i, k in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = k
    me.materials.append(MATS[key])
    o = link(bpy.data.objects.new("flame", me))
    o.matrix_world = Matrix.Translation(Vector(p)) @ q
    o.visible_shadow = False
    o["skip"] = 1
    if light:
        point(Vector(p) + Vector((0, -0.1, tall * .3)), light, (1, .62, .28))


# ================= 人 =================
G = {}


def load_people():
    old = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=GL + "gladiator.glb")
    for o in [o for o in bpy.data.objects if o not in old and o.name.startswith("Icosphere")]:
        bpy.data.objects.remove(o)
    rig = bpy.data.objects["GladiatorRig"]
    for g in ("armor_light", "armor_plate", "pauldron_rookie"):
        b = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=GL + "gear/" + g + ".glb")
        for o in [o for o in bpy.data.objects if o not in b]:
            if o.type == "MESH" and o.name.startswith(g):
                for md in o.modifiers:
                    if md.type == "ARMATURE":
                        md.object = rig
                o.parent = rig
            else:
                bpy.data.objects.remove(o)
    for g in ("helmet_wall", "helmet_wing", "sword_heavy", "sword_swift"):
        bpy.ops.import_scene.gltf(filepath=GL + "gear/" + g + ".glb")
    for o in bpy.data.objects:
        if o not in old:
            o.hide_render = True
    # 借 4_anim.py 的姿勢表與反向運動，砍掉開檔與匯出
    path = REPO + "/tools/art/gladiator/4_anim.py"
    src = open(path, encoding="utf-8").read()
    src = src[:src.index('CLIPS["run"] = dict(n=20')].replace('bpy.ops.wm.open_mainfile(filepath=WORK + "/model.blend")', "")
    os.environ["GLAD_WORK"] = TMP + "work"
    G.clear()
    G["__file__"] = path
    exec(compile(src, path, "exec"), G)
    G["rig"] = rig


def pose(p):
    """p＝姿勢名稱、(動作名, 0～1)，或直接給關鍵姿勢"""
    if isinstance(p, tuple):
        p = G["sample"](G["CLIPS"][p[0]], p[1])
    else:
        p = G["sample"](dict(n=1, keys=[G["K"](0, **p), G["K"](1, **p)]), 0.0)
    G["WARN"].clear()
    M = G["solve"](p, "story", 0)
    if G["WARN"]:
        print("WARN 搆不到", dict(G["WARN"]))
    cl = G["cloth"]([p], False)[0]
    R, rig = G["REST"], G["rig"]
    for nm, a in (("cloth_f", cl[0]), ("cloth_b", -cl[1])):
        q = p["qh"] @ Quaternion((1, 0, 0), math.radians(-a))
        M[nm] = Matrix.Translation(M["hips"] @ R["hips"].inverted() @ R[nm].translation) @ q.to_matrix().to_4x4() @ R[nm].to_3x3().to_4x4()
    for nm in G["ORDER"]:
        par = G["PARENT"][nm]
        rig.pose.bones[nm].matrix_basis = (R[par].inverted() @ R[nm]).inverted() @ (M[par].inverted() @ M[nm]) if par else R[nm].inverted() @ M[nm]
    bpy.context.view_layer.update()
    return M


YUP = Matrix.Rotation(math.radians(-90), 4, "X")  # 匯入的裝備是 Z 朝上，掛骨頭要轉回 glTF 的 Y 朝上


def person(p, loc, yaw, team, parts, idx=2, scale=(1, 1, 1), mats=None):
    """擺一個人。parts：本體網格、裝備名都可以；回傳（世界矩陣, 骨頭矩陣）"""
    M = pose(p)
    dg = bpy.context.evaluated_depsgraph_get()
    T = Matrix.Translation(loc) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Diagonal((*scale, 1))
    out = []
    for n in parts:
        src = bpy.data.objects[n]
        body = n in ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Sword")
        if src.modifiers:
            me, X = bpy.data.meshes.new_from_object(src.evaluated_get(dg)), T @ src.matrix_world
        else:
            me, X = src.data.copy(), T @ M["head" if n.startswith("helmet") else "handslot.r"] @ YUP
        me.materials.clear()
        me.materials.append((mats or {}).get(n) or team_mat("gladiator" if body else "gear/gear", team))
        for q in me.polygons:
            q.material_index = 0
        o = link(bpy.data.objects.new("who_" + n, me))
        o.matrix_world, o.pass_index = X, idx
        out.append(o)
    return T, M, out


# ================= 道具 =================
def mesh(name, bm, mat, M=Matrix(), smooth=False, idx=0):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    o = link(bpy.data.objects.new(name, me))
    o.matrix_world, o.pass_index = M, idx
    return o


def block(sx, sy, sz, mat, M, wob=0.05, bev=0.05, idx=0):
    """厚重的石塊：倒角加一點歪"""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    b = min(bev, min(sx, sy, sz) * 0.3)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=1, affect="EDGES", profile=0.5)
    sd = Vector([random.random() * 99 for _ in range(3)])
    for q in bm.verts:
        q.co += mnoise.noise_vector(q.co * 1.7 + sd) * wob
    return mesh("block", bm, mat, M, idx=idx)


def rod(a, b, r, mat, r2=None, n=12, idx=0, wob=0.0):
    a, b = Vector(a), Vector(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length)
    if wob:
        for q in bm.verts:
            q.co += mnoise.noise_vector(q.co * 3 + a) * wob
    return mesh("rod", bm, mat, Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4(), n > 8, idx)


def spear(X, idx=2, low=-1.16, up=1.35):
    """長矛：握在右手，+Y 是矛尖"""
    f = lambda y: X @ Vector((0, y, 0))
    rod(f(low), f(up), 0.030, tile("bark", 0.5, (1.25, 1.0, .85), 0.01), n=10, idx=idx)
    rod(f(up - .10), f(up + .10), 0.050, tile("gold", .4, edge=.01), n=10, idx=idx)
    rod(f(up - .16), f(up - .10), 0.060, tile("gold", .4, edge=.01), n=10, idx=idx)
    bm = bmesh.new()
    rows = [(up + .06, .035, .035), (up + .16, .135, .030), (up + .22, .125, .032), (up + .56, 0, 0)]
    vs = [[bm.verts.new((x * a, y, z * b)) for x, z in ((1, 0), (0, 1), (-1, 0), (0, -1))] if a else [bm.verts.new((0, y, 0))] for y, a, b in rows]
    for p, q in zip(vs, vs[1:]):
        for k in range(4):
            bm.faces.new((p[k], p[(k + 1) % 4], q[0]) if len(q) == 1 else (p[k], p[(k + 1) % 4], q[(k + 1) % 4], q[k]))
    mesh("tip", bm, tile("white", 1.2, (.50, .56, .68), .02, .10, rough=.4), X, idx=idx)


def banner(top, w, ln, yaw=0, key="laurel", seed=0, wave=.10):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    C, R = 12, 22
    X = Matrix.Translation(top) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
    g = [[bm.verts.new(((c / C - .5) * w * (1 - .05 * r / R), -(.04 + wave * math.sin(c / C * 7 + seed + r / R * 3) * r / R + .10 * (r / R) ** 2), -ln * r / R)) for c in range(C + 1)] for r in range(R + 1)]
    for r in range(R):
        for c in range(C):
            f = bm.faces.new((g[r][c], g[r + 1][c], g[r + 1][c + 1], g[r][c + 1]))
            for lp, (i, j) in zip(f.loops, ((r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1))):
                lp[uv].uv = (j / C, 1 - i / R)
    mesh("banner", bm, tile(key, uv=True, edge=0, emis=.12, sat=1.15), X, True)
    rod(X @ Vector((-w * .60, 0, .03)), X @ Vector((w * .60, 0, .03)), .06, tile("bark", .6, edge=.01), n=10)
    for s in (-1, 1):
        rod(X @ Vector((s * w * .60, 0, .03)), X @ Vector((s * w * .72, 0, .03)), .09, tile("gold", .4, edge=.01), .02, n=8)


def shot(name):
    """正片一張，遮罩一張（紅＝主角、綠＝其他人、藍＝遠近 0～60 公尺）"""
    s = bpy.context.scene
    s.render.filepath = TMP + name + ".png"
    bpy.ops.render.render(write_still=True)
    m, N, L = _nodes("mask")
    oi, cd, c, e, o = N("ShaderNodeObjectInfo"), N("ShaderNodeCameraData"), N("ShaderNodeCombineColor"), N("ShaderNodeEmission"), N("ShaderNodeOutputMaterial")
    for i, v in ((0, 1), (1, 2)):
        q = N("ShaderNodeMath"); q.operation = "COMPARE"; q.inputs[1].default_value, q.inputs[2].default_value = v, .1; L(oi.outputs["Object Index"], q.inputs[0]); L(q.outputs[0], c.inputs[i])
    q = N("ShaderNodeMath"); q.operation = "DIVIDE"; q.inputs[1].default_value = 60; L(cd.outputs["View Z Depth"], q.inputs[0]); L(q.outputs[0], c.inputs[2])
    L(c.outputs[0], e.inputs[0]); L(e.outputs[0], o.inputs[0])
    for x in bpy.data.objects:
        if x.get("skip"):
            x.hide_render = True
    s.view_layers[0].material_override = m
    s.world.node_tree.nodes.clear()
    n = s.world.node_tree.nodes
    b, w = n.new("ShaderNodeBackground"), n.new("ShaderNodeOutputWorld")
    b.inputs[0].default_value = (0, 0, 1, 1); s.world.node_tree.links.new(b.outputs[0], w.inputs[0])
    s.cycles.samples, s.cycles.use_denoising = 32, False
    s.view_settings.view_transform = "Raw"
    s.render.filepath = TMP + name + "_mask.png"
    bpy.ops.render.render(write_still=True)


def islands(o):
    """一個網格裡互不相連的一塊一塊：回傳 [(頂點清單, 最小, 最大)]"""
    me, par = o.data, list(range(len(o.data.vertices)))
    seen = {}
    for v in me.vertices:  # 接縫處同位置的點算同一點
        k = tuple(round(c, 4) for c in v.co)
        par[v.index] = seen.setdefault(k, v.index)

    def root(i):
        while par[i] != i:
            par[i] = par[par[i]]; i = par[i]
        return i
    for e in me.edges:
        a, b = root(e.vertices[0]), root(e.vertices[1])
        par[a] = b
    g = {}
    for v in me.vertices:
        g.setdefault(root(v.index), []).append(v.index)
    out = []
    for vs in g.values():
        c = np.array([me.vertices[i].co for i in vs])
        out.append((vs, c.min(0), c.max(0)))
    return out


def cut(o, keep):
    """keep(最小, 最大) 是 False 的那幾塊拿掉"""
    dead = {i for vs, a, b in islands(o) if not keep(a, b) for i in vs}
    bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in dead], context="VERTS")
    bm.to_mesh(o.data); bm.free()


PUFF = {}


def puff(p, size, col, alpha=.6, seed=0):
    """一團沙塵：面向鏡頭的軟邊圖"""
    k = seed % 4
    if k not in PUFF or PUFF[k].name not in bpy.data.images:
        n = 192
        y, x = np.mgrid[0:n, 0:n].astype("f") / n * 2 - 1
        r = np.random.RandomState(k + 40); f = np.zeros((n, n), "f")
        for _ in range(26):
            a, d = r.uniform(0, 6.28), r.uniform(0, .5) ** .8
            s = r.uniform(.16, .36)
            f = np.maximum(f, np.clip(1 - np.hypot(x - math.cos(a) * d * 1.2, y - math.sin(a) * d * .8) / s, 0, 1) ** .7 * r.uniform(.6, 1))
        f = np.clip(f * 1.25, 0, 1); sh = np.clip(.72 + .35 * y + .25 * f, 0, 1.15)
        im = bpy.data.images.new("puff%d" % k, n, n, alpha=True, float_buffer=True); im.colorspace_settings.name = "Non-Color"
        im.pixels.foreach_set(np.dstack([sh, sh, sh, f]).astype("f").ravel()); im.update(); im.pack(); PUFF[k] = im
    m, N, L = _nodes("puff")
    t, d, tr, mx, o, c, a = N("ShaderNodeTexImage"), N("ShaderNodeEmission"), N("ShaderNodeBsdfTransparent"), N("ShaderNodeMixShader"), N("ShaderNodeOutputMaterial"), N("ShaderNodeMix"), N("ShaderNodeMath")
    t.image = PUFF[k]; c.data_type, c.blend_type = "RGBA", "MULTIPLY"; c.inputs["Factor"].default_value = 1; c.inputs[7].default_value = (*lin(col), 1)
    a.operation = "MULTIPLY"; a.inputs[1].default_value = alpha
    L(t.outputs[0], c.inputs[6]); L(c.outputs[2], d.inputs[0]); L(t.outputs[1], a.inputs[0]); L(a.outputs[0], mx.inputs[0]); L(tr.outputs[0], mx.inputs[1]); L(d.outputs[0], mx.inputs[2]); L(mx.outputs[0], o.inputs[0])
    cm = bpy.context.scene.camera
    me = bpy.data.meshes.new("puff"); s = size / 2
    me.from_pydata([(-s, -s * .7, 0), (s, -s * .7, 0), (s, s * .7, 0), (-s, s * .7, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new()
    for i, q in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = q
    me.materials.append(m)
    o = link(bpy.data.objects.new("puff", me))
    o.matrix_world = Matrix.Translation(Vector((p[0], p[1], size * .30))) @ cm.rotation_euler.to_matrix().to_4x4()
    o.visible_shadow = o.visible_diffuse = False
    o["skip"] = 1


def coil(X, r, n, th, mat, idx=1, squash=1.0, gap=None):
    """繞幾圈的繩子，繞著 X 的 Y 軸"""
    gap = gap or th * 1.9
    pts = [X @ Vector((math.cos(a) * r, gap * (a / 6.283 - n / 2), math.sin(a) * r * squash)) for a in [i / 24 * 6.283 for i in range(int(24 * n) + 1)]]
    return rope(pts, th, mat, idx)


def rope(pts, th, mat, idx=1):
    c = bpy.data.curves.new("rope", "CURVE"); c.dimensions = "3D"; c.bevel_depth, c.bevel_resolution, c.use_fill_caps = th, 3, True
    s = c.splines.new("POLY"); s.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        s.points[i].co = (*p, 1)
    c.materials.append(mat)
    o = link(bpy.data.objects.new("rope", c)); o.pass_index = idx
    return o


def hang(a, b, sag, n=24):
    a, b = Vector(a), Vector(b)
    return [a.lerp(b, i / n) - Vector((0, 0, sag * 4 * (i / n) * (1 - i / n))) for i in range(n + 1)]


COATS = [(.74, .50, .30), (.40, .50, .66), (.80, .68, .46), (.66, .34, .26), (.48, .56, .36), (.60, .46, .58), (.80, .76, .66)]


def villager(i, p, loc, yaw, k=.92, hat=True):
    """看熱鬧的人：主角的身體，軀幹、裙、上臂換成布衣，瘦一點，有的戴草帽"""
    src = bpy.data.objects["Body"]
    if "coat" not in G:
        gn = {g.index: g.name for g in src.vertex_groups}
        top = [gn[max(v.groups, key=lambda g: g.weight).group] for v in src.data.vertices]
        keep = ("head", "hand", "lowerleg", "foot", "toes")
        G["coat"] = [sum(top[j].startswith(keep) for j in q.vertices) * 2 < len(q.vertices) for q in src.data.polygons]
    T, M, (o,) = person(p, loc, yaw, (.5, .4, .3), ("Body",), 2, (.80 * k * (-1 if i % 2 else 1), .86 * k, k))
    c = COATS[i % len(COATS)]
    o.data.materials.append(tile("white", 1.3, tuple(lin([min(1, x) for x in c])), 0, .10, sat=.2))
    for q, t in zip(o.data.polygons, G["coat"]):
        q.material_index = int(t)
    if hat:
        X = T @ M["head"] @ Matrix.Translation((0, .245, .01)) @ YUP
        bm = bmesh.new(); n = 16; rows = []
        for z, r in ((-.07, .36), (-.01, .17), (.13, .12), (.16, 0)):
            rows.append([bm.verts.new((r * math.cos(j * 6.283 / n), r * math.sin(j * 6.283 / n), z + .012 * math.sin(j * 2))) for j in range(n)] if r else [bm.verts.new((0, 0, z))])
        for a, b in zip(rows, rows[1:]):
            for j in range(n):
                bm.faces.new((a[j], a[(j + 1) % n], b[0]) if len(b) == 1 else (a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
        mesh("hat", bm, tile("straw", .5, (1.2, 1.1, .9), 0, .1), X, idx=2)
    return o


VIC = lambda u: ("victory", u)
