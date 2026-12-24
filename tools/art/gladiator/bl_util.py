"""Blender 端共用：隊伍色材質、鏡頭、燈光、出圖設定。"""
import json
import math
import os
import struct
import bpy
from mathutils import Vector
from common import OUT

TEAM = dict(red=(0.86, 0.10, 0.07), blue=(0.12, 0.34, 0.92), green=(0.16, 0.62, 0.16), yellow=(0.98, 0.66, 0.06),
            purple=(0.52, 0.16, 0.80), player=(0.18, 0.80, 0.25), guard=(0.36, 0.13, 0.12))


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def image(path, data=False):
    im = bpy.data.images.load(path, check_existing=True)
    if data:
        im.colorspace_settings.name = "Non-Color"
    return im


def team_material(name, color, tex="/gladiator"):
    """tex 給 "/gear/gear" 就是裝備那張圖。跟遊戲裡的 gladiator_team.gdshader 同一條算式：貼圖 × 隊伍色（只在遮罩裡）"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    mo = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(bs.outputs[0], mo.inputs[0])
    bs.inputs["Roughness"].default_value = 0.85
    bs.inputs["Specular IOR Level"].default_value = 0.15
    a = nt.nodes.new("ShaderNodeTexImage")
    a.image = image(OUT + tex + "_base.png")
    b = nt.nodes.new("ShaderNodeTexImage")
    b.image = image(OUT + tex + "_mask.png", True)
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    sp = nt.nodes.new("ShaderNodeSeparateColor")  # 遮罩只有 R 是隊伍色，G 是反光
    nt.links.new(b.outputs[0], sp.inputs[0])
    nt.links.new(sp.outputs[0], mx.inputs["Factor"])
    nt.links.new(a.outputs[0], mx.inputs[6])
    mx.inputs[7].default_value = (*lin(color), 1)
    nt.links.new(mx.outputs[2], bs.inputs["Base Color"])
    return m


# 身上穿什麼：每個部位二選一，不換就是原本那件
PLAIN = ("Body", "Helmet", "Pauldron_L", "Pauldron_R", "Sword")
ROOKIE = ("Body", "pauldron_rookie", "Sword")


def outfit(sword="Sword", helmet="Helmet", armor=None):
    return ("Body", sword) + ((helmet,) if helmet else ()) + ((armor,) if armor else ("Pauldron_L", "Pauldron_R"))


def gpu():
    sc = bpy.context.scene
    try:
        pr = bpy.context.preferences.addons["cycles"].preferences
        pr.compute_device_type = "OPTIX"
        pr.get_devices()
        for d in pr.devices:
            d.use = d.type == "OPTIX"
        sc.cycles.device = "GPU"
    except Exception as e:
        print("cpu", e)


def setup(w, h, samples=64, bg=(0.30, 0.33, 0.38), amb=0.55, sun=2.7, sun_dir=(-0.45, 0.35, -0.82), sun_col=(1.0, 0.93, 0.80), transparent=False):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    gpu()
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.film_transparent = transparent
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    wd = bpy.data.worlds.new("w")
    sc.world = wd
    wd.use_nodes = True
    nt = wd.node_tree
    nt.nodes.clear()
    bgn = nt.nodes.new("ShaderNodeBackground")
    wo = nt.nodes.new("ShaderNodeOutputWorld")
    # 鏡頭看到的底色和打在角色身上的環境光分開
    lp = nt.nodes.new("ShaderNodeLightPath")
    b2 = nt.nodes.new("ShaderNodeBackground")
    b2.inputs[0].default_value = (*bg, 1)
    bgn.inputs[0].default_value = (0.80, 0.88, 1.0, 1)
    bgn.inputs[1].default_value = amb
    mx = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0])
    nt.links.new(bgn.outputs[0], mx.inputs[1])
    nt.links.new(b2.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], wo.inputs[0])
    l = bpy.data.lights.new("sun", "SUN")
    l.energy = sun
    l.angle = math.radians(1.2)
    l.color = sun_col
    o = bpy.data.objects.new("sun", l)
    o.rotation_euler = Vector(sun_dir).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)
    return o


def camera():
    c = bpy.data.cameras.new("cam")
    o = bpy.data.objects.new("cam", c)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.scene.camera = o
    return o


def look(o, pos, target, ortho=None, fov=None):
    o.location = pos
    o.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    if ortho:
        o.data.type = "ORTHO"
        o.data.ortho_scale = ortho
    else:
        o.data.type = "PERSP"
        o.data.sensor_fit = "VERTICAL"
        o.data.angle = math.radians(fov)
    o.data.clip_end = 300


def game_cam(o, focus=(0, 0, 0), size=15.0, pitch=55.0, fov=30.0):
    """跟 scripts/effects/camera_rig.gd 同一套：俯角 55、視角 30、焦點處畫面高 size 公尺"""
    dist = size * 0.5 / math.tan(math.radians(fov) / 2)
    p = math.radians(pitch)
    f = Vector(focus)
    look(o, f + Vector((0, -math.cos(p) * dist, math.sin(p) * dist)), f, fov=fov)


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def extern_images(path):
    """glb 裡的圖改成指向旁邊的 png。內嵌的話 Godot 匯入時會再拆出一張一模一樣的圖"""
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    js = json.loads(raw[20:20 + n])
    blob = raw[20 + n + 8:]
    drop = {im["bufferView"] for im in js.get("images", []) if "bufferView" in im}
    for im in js.get("images", []):
        im.pop("bufferView", None)
        im.pop("mimeType", None)
        im["uri"] = im["name"] + ".png"
    remap, views, out = {}, [], b""
    for i, bv in enumerate(js["bufferViews"]):
        if i in drop:
            continue
        d = blob[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        out += b"\0" * (-len(out) % 4)
        bv["byteOffset"] = len(out)
        out += d
        remap[i] = len(views)
        views.append(bv)
    for a in js["accessors"]:
        if "bufferView" in a:
            a["bufferView"] = remap[a["bufferView"]]
    out += b"\0" * (-len(out) % 4)
    js["bufferViews"], js["buffers"] = views, [dict(byteLength=len(out))]
    t = json.dumps(js, separators=(",", ":"), ensure_ascii=False).encode()
    t += b" " * (-len(t) % 4)
    # 先寫到旁邊再換名字，別人不會讀到寫一半的檔
    with open(path + ".tmp", "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(out)))
        f.write(struct.pack("<II", len(t), 0x4E4F534A) + t + struct.pack("<II", len(out), 0x004E4942) + out)
    os.replace(path + ".tmp", path)
