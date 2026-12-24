"""出圖共用：菁英材質（跟 elite_team.gdshader 同一條算式）、燈、鏡頭。"""
import os
import sys
import math
import bpy
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elite_common import *
from bl_util import image, lin, camera, look, game_cam, render, TEAM, gpu
import bl_util

NODES = {}


def elite_material(name, color, base=None, mask=None, glow=None, net=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N = lambda t: nt.nodes.new(t)
    bs, mo = N("ShaderNodeBsdfPrincipled"), N("ShaderNodeOutputMaterial")
    nt.links.new(bs.outputs[0], mo.inputs[0])
    bs.inputs["Roughness"].default_value = .9
    bs.inputs["Specular IOR Level"].default_value = .1
    a, b = N("ShaderNodeTexImage"), N("ShaderNodeTexImage")
    a.image = image(base or ELITE_OUT + "/elite_base.png")
    b.image = image(mask or ELITE_OUT + "/elite_mask.png", True)
    sp = N("ShaderNodeSeparateColor")
    nt.links.new(b.outputs[0], sp.inputs[0])
    mx = N("ShaderNodeMix")
    mx.data_type, mx.blend_type = "RGBA", "MULTIPLY"
    nt.links.new(sp.outputs[0], mx.inputs["Factor"])
    nt.links.new(a.outputs[0], mx.inputs[6])
    mx.inputs[7].default_value = (*lin(color), 1)
    nt.links.new(mx.outputs[2], bs.inputs["Base Color"])
    if base is None:
        g = N("ShaderNodeTexImage")
        g.image = image(ELITE_OUT + "/elite_glow.png")
        nt.links.new(g.outputs[0], bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value = 1.6
        if net:
            iv = N("ShaderNodeMath")
            iv.operation = "LESS_THAN"
            iv.inputs[1].default_value = .5
            nt.links.new(sp.outputs[2], iv.inputs[0])
            nt.links.new(iv.outputs[0], bs.inputs["Alpha"])
    return m


def studio(w, h, samples=32, transparent=False, bg=(.20, .19, .24), sun=3.0, amb=.62):
    """暖主光從左上後方來、環境冷，跟 style2 說的一樣"""
    s = bl_util.setup(w, h, samples, bg=bg, amb=amb, sun=sun, sun_dir=(.50, .30, -.80), sun_col=(1.0, .89, .70), transparent=transparent)
    return s


def tile(files, out, cols, pad=0, scale=1.0, labels=None):
    pass


def grab(path, jobs, hide=()):
    """開一個 .blend，把 [(動作, 第幾格)] 的姿勢抓成陣列。回傳每個姿勢一串 (節點, 頂點, 面, uv)"""
    bpy.ops.wm.open_mainfile(filepath=path)
    rig = bpy.data.objects["GladiatorRig"]
    obs = [o for o in bpy.data.objects if o.type == "MESH" and o.name not in hide]
    out = []
    for act, fr in jobs:
        a = bpy.data.actions[act]
        rig.animation_data.action = a
        if a.slots:
            rig.animation_data.action_slot = a.slots[0]
        bpy.context.scene.frame_set(int(fr))
        dg = bpy.context.evaluated_depsgraph_get()
        L_ = []
        for o in obs:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
            v_ = np.empty(len(me.vertices) * 3)
            me.vertices.foreach_get("co", v_)
            f_ = np.empty(len(me.loops), int)
            me.loops.foreach_get("vertex_index", f_)
            u_ = np.empty(len(me.loops) * 2)
            me.uv_layers[0].data.foreach_get("uv", u_)
            n_ = np.empty(len(me.loops) * 3)
            me.corner_normals.foreach_get("vector", n_)
            L_.append((o.name, v_.reshape(-1, 3), f_.reshape(-1, 3), u_, n_.reshape(-1, 3)))
        out.append(L_)
    return out


def place(pose, mat, loc=(0, 0, 0), yaw=0, scale=1.0, skip=(), only=None):
    M = Matrix.Translation(loc) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Scale(scale, 4)
    for nm, v_, f_, u_, n_ in pose:
        if nm in skip or (only and nm not in only):
            continue
        me = bpy.data.meshes.new(nm)
        me.from_pydata(v_.tolist(), [], f_.tolist())
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", u_)
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.normals_split_custom_set(n_.tolist())
        me.materials.append(mat)
        o = bpy.data.objects.new(nm, me)
        o.matrix_world = M
        bpy.context.scene.collection.objects.link(o)


def empty_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return bpy.context.scene


def ground(size=60, col=("#2a1a18", "#5a3322", "#7c4a2e", "#a06a42"), z=0.0):
    """紅褐沙地：只給驗證圖用"""
    m = bpy.data.materials.new("sand")
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value = 1
    bs.inputs["Specular IOR Level"].default_value = 0
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    a, b = nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeTexNoise")
    a.inputs["Scale"].default_value, b.inputs["Scale"].default_value = .55, 5.0
    a.inputs["Detail"].default_value = b.inputs["Detail"].default_value = 6
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "FLOAT"
    mx.inputs[0].default_value = .5
    for q in (a, b):
        nt.links.new(geo.outputs["Position"], q.inputs["Vector"])
    nt.links.new(a.outputs[0], mx.inputs[2])
    nt.links.new(b.outputs[0], mx.inputs[3])
    r = nt.nodes.new("ShaderNodeValToRGB")
    h = lambda s: (*lin(tuple(int(s[i:i + 2], 16) / 255 for i in (1, 3, 5))), 1)
    r.color_ramp.elements[0].position, r.color_ramp.elements[0].color = .30, h(col[0])
    r.color_ramp.elements[1].position, r.color_ramp.elements[1].color = .74, h(col[3])
    for p, c in ((.45, col[1]), (.58, col[2])):
        r.color_ramp.elements.new(p).color = h(c)
    nt.links.new(mx.outputs[0], r.inputs[0])
    nt.links.new(r.outputs[0], bs.inputs["Base Color"])
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    bpy.context.object.data.materials.append(m)
