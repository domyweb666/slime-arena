"""第五步：讀匯出的 glb，用遊戲鏡頭角度出圖。

用法：blender --background --python 5_shots.py -- 16 20 24 28 [draft] [center near far side over]
"""
import os
import sys
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(1, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "gladiator"))
import bpy
import numpy as np
from mathutils import Vector, Matrix
from bpy_extras.object_utils import world_to_camera_view
import arena_common as ac
from bl_util import setup, camera, game_cam, render, lin, image

ARGS = sys.argv[sys.argv.index("--") + 1:]
DRAFT = "draft" in ARGS
DS = [int(a) for a in ARGS if a.isdigit()]
KINDS = [a for a in ARGS if a in ("center", "near", "far", "side", "over")] or ["center", "near", "far"]
SIZE = float(os.environ.get("ARENA_CAM", "13.6"))  # 畫面高幾公尺；樣張是 15
NAMES = dict(center="玩家在中央", near="玩家在鏡頭側的邊", far="玩家在遠側的邊", side="玩家在左邊", over="全景")
# scripts/art/team_palette.gd 的十種隊伍色
TEAM = ["2ecc40", "d7191c", "1f5fe0", "ff7a00", "8e2fd0", "f7f4ee", "26262e", "12c4cf", "ff4fa8", "1d5c3a"]
GL = ac.GLAD


def team_mat(i):
    c = [int(TEAM[i][j:j + 2], 16) / 255 for j in (0, 2, 4)]
    m = bpy.data.materials.new("team%d" % i)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    bs, mo = nt.nodes.new("ShaderNodeBsdfDiffuse"), nt.nodes.new("ShaderNodeOutputMaterial")
    a, b, mx = nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeTexImage"), nt.nodes.new("ShaderNodeMix")
    a.image, b.image = image(GL + "/gladiator_base.png"), image(GL + "/gladiator_mask.png", True)
    mx.data_type, mx.blend_type = "RGBA", "MULTIPLY"
    nt.links.new(b.outputs[0], mx.inputs["Factor"])
    nt.links.new(a.outputs[0], mx.inputs[6])
    mx.inputs[7].default_value = (*lin(c), 1)
    nt.links.new(mx.outputs[2], bs.inputs[0])
    nt.links.new(bs.outputs[0], mo.inputs[0])
    return m


def fix_unlit():
    """glb 的不打光材質：只給鏡頭看、不反光到角色身上；單面材質背面真的看不到，貼反了才抓得出來"""
    for m in bpy.data.materials:
        if not m.name.startswith("arena_"):
            continue
        img = [n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE"][0]
        nt = m.node_tree
        nt.nodes.clear()
        tx, vc, mx, em, tr, ms, lp, geo, mo = (nt.nodes.new(t) for t in ("ShaderNodeTexImage", "ShaderNodeVertexColor", "ShaderNodeMix", "ShaderNodeEmission", "ShaderNodeBsdfTransparent",
                                                                        "ShaderNodeMixShader", "ShaderNodeLightPath", "ShaderNodeNewGeometry", "ShaderNodeOutputMaterial"))
        tx.image = img
        mx.data_type, mx.blend_type = "RGBA", "MULTIPLY"
        mx.inputs["Factor"].default_value = 1
        nt.links.new(tx.outputs[0], mx.inputs[6])
        nt.links.new(vc.outputs[0], mx.inputs[7])
        nt.links.new(mx.outputs[2], em.inputs[0])
        # 透明＝不是鏡頭光，或單面材質的背面
        k = nt.nodes.new("ShaderNodeMath")
        k.operation = "MULTIPLY"
        nt.links.new(lp.outputs["Is Camera Ray"], k.inputs[0])
        if "cloth" in m.name:
            k.inputs[1].default_value = 1
        else:
            iv = nt.nodes.new("ShaderNodeMath")
            iv.operation = "SUBTRACT"
            iv.inputs[0].default_value = 1
            nt.links.new(geo.outputs["Backfacing"], iv.inputs[1])
            nt.links.new(iv.outputs[0], k.inputs[1])
        nt.links.new(k.outputs[0], ms.inputs[0])
        nt.links.new(tr.outputs[0], ms.inputs[1])
        nt.links.new(em.outputs[0], ms.inputs[2])
        nt.links.new(ms.outputs[0], mo.inputs[0])


def shade_mat():
    """角色的影子：壓扁的剪影，同一個人疊到也只暗一次"""
    m = bpy.data.materials.new("shade")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    t, mo = nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeOutputMaterial")
    lp, k, mx = nt.nodes.new("ShaderNodeLightPath"), nt.nodes.new("ShaderNodeMath"), nt.nodes.new("ShaderNodeMix")
    k.operation = "LESS_THAN"
    k.inputs[1].default_value = .5
    mx.data_type = "RGBA"
    nt.links.new(lp.outputs["Transparent Depth"], k.inputs[0])
    nt.links.new(k.outputs[0], mx.inputs["Factor"])
    mx.inputs[6].default_value, mx.inputs[7].default_value = (1, 1, 1, 1), (.30, .25, .37, 1)
    nt.links.new(mx.outputs[2], t.inputs[0])
    nt.links.new(t.outputs[0], mo.inputs[0])
    return m


def fighter(rig, meshes, act, fr, loc, yaw, mat, sh):
    a = bpy.data.actions[act]
    rig.animation_data_create()
    rig.animation_data.action = a
    if a.slots:
        rig.animation_data.action_slot = a.slots[0]
    bpy.context.scene.frame_set(int(fr))
    dg = bpy.context.evaluated_depsgraph_get()
    M = Matrix.Translation(loc) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
    pts = []
    for src in meshes:
        me = bpy.data.meshes.new_from_object(src.evaluated_get(dg))
        me.materials.clear()
        me.materials.append(mat)
        o = bpy.data.objects.new("g", me)
        o.matrix_world = M @ src.matrix_world
        bpy.context.scene.collection.objects.link(o)
        s = me.copy()
        s.materials.clear()
        s.materials.append(sh)
        for v in s.vertices:
            p = o.matrix_world @ v.co
            if not src.name.startswith("Sword"):
                pts.append(p.copy())
            z = max(p.z, 0)
            v.co = (p.x - z * ac.SUN[0] / ac.SUN[2], p.y - z * ac.SUN[1] / ac.SUN[2], .012)
        so = bpy.data.objects.new("s", s)
        bpy.context.scene.collection.objects.link(so)
    return pts


def scene(d):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup(2532, 1170, 24 if DRAFT else 64, amb=.72, sun=2.9, sun_dir=tuple(ac.SUN))
    if DRAFT:
        bpy.context.scene.render.resolution_percentage = 60
    bpy.context.scene.cycles.transparent_max_bounces = 32
    bpy.ops.import_scene.gltf(filepath=ac.OUT + "/arena_%d.glb" % d)
    fix_unlit()
    bpy.ops.import_scene.gltf(filepath=GL + "/gladiator.glb")
    rig = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    ms = [o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() is not None]
    for o in ms:
        o.hide_render = True
    for o in bpy.data.objects:
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            o.hide_render = True
    return rig, ms


def follow(p, R):
    """跟 camera_rig.gd 的 _focus_for 同一個意思：越靠牆偏越多"""
    wall = R - .45
    half = SIZE / 2 * 2532 / 1170
    side = max(wall - half * .48, 3.5)
    k = SIZE / 15
    up, down = 5.0 * k - wall, wall - 4.6 * k
    dist = SIZE / 2 / math.tan(math.radians(15))
    h, b = dist * math.sin(math.radians(55)), dist * math.cos(math.radians(55))
    rest = ((h / math.tan(math.radians(40)) - b) - (b - h / math.tan(math.radians(70)))) / 2
    z = -p[1]
    rx, rz = p[0] / wall, z / wall
    top, bot = min(up, rest), max(down, rest)
    fz = rest + rz * ((bot - rest) if rz > 0 else (rest - top))
    return (rx * side, -fz, 0)


def group(kind, R):
    """玩家（綠）加四到五個對手，圍在玩家附近"""
    w = R - .5
    P = {"center": (0, -.3), "near": (.6, -w + .05), "far": (-1.5, w - .05), "side": (-w + .05, .4), "over": (0, 0)}[kind]
    s = {"center": 1, "near": 1, "far": -1, "side": 1, "over": 1}[kind]
    rel = [("idle", 8, 0, 0, 200), ("attack_1", 6, 2.1, 1.5 * s, 240 if s > 0 else 300), ("run", 5, -3.6, 1.9 * s, 60 if s > 0 else 130), ("leap_slam", 3, 4.6, 3.1 * s, -60 if s > 0 else 220),
           ("hit", 4, -1.9, 3.7 * s, 30 if s > 0 else 160), ("run", 12, 7.0, .9 * s, -80), ("attack_3", 7, -6.6, 4.2 * s, 70)]
    out = []
    for i, (a, f, x, y, yw) in enumerate(rel):
        if kind == "side" and x < 0:
            x = -x * .8 + 1.4
        x, y = P[0] + x, P[1] + y
        q = math.hypot(x, y)
        if q > w and i:
            x, y = x * (w - .3) / q, y * (w - .3) / q
        out.append((a, f, (x, y, 0), yw))
    return P, out


TI = {16: (0, 1, 2, 5, 3, 6, 7), 20: (0, 3, 7, 6, 4, 1, 9), 24: (0, 1, 5, 2, 8, 9, 3), 28: (0, 6, 3, 1, 2, 4, 5)}
for d in DS:
    for kind in KINDS:
        rig, ms = scene(d)
        sh = shade_mat()
        P, g = group(kind, d / 2)
        pts = []
        for i, (a, f, loc, yw) in enumerate(g):
            q = fighter(rig, ms, a, f, loc, yw, team_mat(TI[d][i]), sh)
            if i == 0:
                pts = q
        c = camera()
        if kind == "over":
            game_cam(c, (0, .5, 0), d * 1.35 + 6)
        else:
            game_cam(c, follow(P, d / 2), SIZE)
        bpy.context.view_layer.update()
        y = [world_to_camera_view(bpy.context.scene, c, p).y for p in pts]
        p = (ac.WORK + "/d_%d_%s.png" % (d, kind)) if DRAFT else ac.SHOTS + "/arena_%d_%s.png" % (d, NAMES[kind])
        render(p)
        print("SHOT", p, "角色高", round((max(y) - min(y)) * 1170), "px")
