"""第四步：寫出 glb（不打光材質、頂點色已含光影、貼圖用外部檔）。用法：python 4_export.py 16 20 24 28"""
import importlib
import json
import struct
import sys
import numpy as np
from arena_common import *

breaks = importlib.import_module("3_ground").breaks
G = lambda P: np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1)  # Blender Z 朝上 -> Godot Y 朝上


def ground(d):
    """極座標網格，貼圖座標跟 3_ground 的展開一致"""
    rb, tb = breaks(d)
    R = d / 2
    rr = [R * .5, R, R + .5, R + 3, R + 9, ARENAS[d]["rout"], 75.0]
    n = 80
    P, U, I = [(0, 0, 0)], [(.5, .5)], []
    for r in rr:
        f = np.interp(r, rb, tb)
        for j in range(n):
            a = 2 * np.pi * j / n
            P.append((r * np.cos(a), r * np.sin(a), 0))
            U.append((.5 + f * np.cos(a), .5 - f * np.sin(a)))
    for j in range(n):
        I.append((0, 1 + j, 1 + (j + 1) % n))
    for k in range(len(rr) - 1):
        for j in range(n):
            a, b, q = 1 + k * n + j, 1 + k * n + (j + 1) % n, n
            I += [(a, a + q, b + q), (a, b + q, b)]
    return np.array(P, float), np.array(U), np.ones((len(P), 4)), np.array(I)


def export(d):
    z = np.load(WORK + "/arena_%d.npz" % d)
    names = sorted({k.split("|")[0] for k in z.files})
    data = {"Ground": (*ground(d), np.zeros(3))}
    for n in names:
        data[n] = tuple(z[n + "|" + t] for t in "PUCIO")
    buf, views, acc, meshes, nodes = bytearray(), [], [], [], []

    def add(a, comp, typ, target, norm=False, mm=False):
        while len(buf) % 4:
            buf.append(0)
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=a.nbytes, target=target))
        buf.extend(a.tobytes())
        c = dict(bufferView=len(views) - 1, componentType=comp, count=len(a) if typ != "SCALAR" else a.size, type=typ)
        if norm:
            c["normalized"] = True
        if mm:
            c["min"], c["max"] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(c)
        return len(acc) - 1

    total, rep = 0, {}
    for n, (P, U, C, I, O) in data.items():
        P = G(P - O).astype(np.float32)
        C = (np.clip(C, 0, 1) * 65535 + .5).astype(np.uint16)
        key = np.concatenate([np.round(P, 4), np.round(U, 5), C // 128], 1)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        I = inv.reshape(-1)[I]
        P, U, C = P[first], U[first].astype(np.float32), C[first]
        N = np.zeros_like(P)
        N[:, 1] = 1
        mat = 1 if n == "Ground" else 2 if n.startswith("Flag") or n == "Awning" else 0
        prim = dict(attributes=dict(POSITION=add(P, 5126, "VEC3", 34962, mm=True), NORMAL=add(N, 5126, "VEC3", 34962), TEXCOORD_0=add(U, 5126, "VEC2", 34962),
                                    COLOR_0=add(C, 5123, "VEC4", 34962, True)), material=mat,
                    indices=add(I.astype(np.uint32 if len(P) > 65535 else np.uint16).reshape(-1), 5125 if len(P) > 65535 else 5123, "SCALAR", 34963))
        meshes.append(dict(name=n, primitives=[prim]))
        nd = dict(name=n, mesh=len(meshes) - 1)
        if np.any(O):
            nd["translation"] = G(O[None])[0].tolist()
        nodes.append(nd)
        total += len(I)
        g = n.split("_")[0]
        rep[g] = rep.get(g, 0) + len(I)
    root = "Arena%d" % d
    nodes.append(dict(name=root, children=list(range(len(nodes)))))
    mt = lambda nm, tx, two: dict(name=nm, doubleSided=two, extensions={"KHR_materials_unlit": {}}, pbrMetallicRoughness=dict(baseColorTexture=dict(index=tx), metallicFactor=0, roughnessFactor=1))
    j = dict(asset=dict(version="2.0", generator="tools/art/arena/4_export.py"), scene=0, scenes=[dict(name=root, nodes=[len(nodes) - 1])], nodes=nodes, meshes=meshes,
             materials=[mt("arena_solid", 0, False), mt("arena_ground", 1, False), mt("arena_cloth", 0, True)],
             textures=[dict(source=0, sampler=0), dict(source=1, sampler=0)], images=[dict(name="arena_atlas", uri="arena_atlas.png"), dict(name="arena_%d_ground" % d, uri="arena_%d_ground.jpg" % d)],
             samplers=[dict(magFilter=9729, minFilter=9987, wrapS=33071, wrapT=33071)], extensionsUsed=["KHR_materials_unlit"], accessors=acc, bufferViews=views, buffers=[dict(byteLength=len(buf))])
    while len(buf) % 4:
        buf.append(0)
    j["buffers"][0]["byteLength"] = len(buf)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    p = OUT + "/arena_%d.glb" % d
    with open(p, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
    print("GLB", d, total, "tris", os.path.getsize(p) // 1024, "KB", len(nodes) - 1, "nodes", rep)


for d in [int(a) for a in sys.argv[1:]] or [16, 20, 24, 28]:
    export(d)
