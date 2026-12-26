"""讀寫 glb（只用 numpy）。座標一律換成 Z 朝上、鏡頭在 -Y，跟 tools/art/style2 一樣。"""
import json
import struct
import numpy as np

DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
to_z = lambda P: np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1).astype(float)
to_y = lambda P: np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1)


def read(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, buf = json.loads(b[20:20 + n]), b[28 + n:]

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        assert not v.get("byteStride"), "沒處理交錯排列的緩衝"
        x = np.frombuffer(buf, DT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
        return x / np.iinfo(x.dtype).max if a.get("normalized") else x
    return j, acc


def write(path, meshes, materials, atlas):
    """meshes：[(名字, 位移, 材質編號, P, U, C, I)]，P 是 Z 朝上。格式照原本的場地 glb（不打光、頂點色 16 位元、貼圖放外面）"""
    buf, views, accs, ms, nodes = bytearray(), [], [], [], []

    def add(a, comp, typ, target, **kw):
        while len(buf) % 4:
            buf.append(0)
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=a.nbytes, target=target))
        buf.extend(a.tobytes())
        accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=a.size if typ == "SCALAR" else len(a), type=typ, **kw))
        return len(accs) - 1
    for name, off, mat, P, U, C, I in meshes:
        P = to_y(np.asarray(P)).astype(np.float32)
        C = (np.clip(C, 0, 1) * 65535 + .5).astype(np.uint16)
        key = np.concatenate([np.round(P, 4), np.round(U, 5), C // 128], 1)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        I = inv.reshape(-1)[I]
        I = I[(I[:, 0] != I[:, 1]) & (I[:, 1] != I[:, 2]) & (I[:, 0] != I[:, 2])]
        P, U, C = P[first], np.asarray(U)[first].astype(np.float32), C[first]
        N = np.zeros_like(P)
        N[:, 1] = 1                                                  # 不打光，法線用不到
        wide = len(P) > 65535
        ms.append(dict(name=name, primitives=[dict(attributes=dict(
            POSITION=add(P, 5126, "VEC3", 34962, min=P.min(0).tolist(), max=P.max(0).tolist()), NORMAL=add(N, 5126, "VEC3", 34962),
            TEXCOORD_0=add(U, 5126, "VEC2", 34962), COLOR_0=add(C, 5123, "VEC4", 34962, normalized=True)),
            material=mat, indices=add(I.astype(np.uint32 if wide else np.uint16).reshape(-1), 5125 if wide else 5123, "SCALAR", 34963))]))
        nd = dict(name=name, mesh=len(ms) - 1)
        if off is not None:
            nd["translation"] = off
        nodes.append(nd)
    nodes.append(dict(name="Arena28", children=list(range(len(nodes)))))
    while len(buf) % 4:
        buf.append(0)
    j = dict(asset=dict(version="2.0", generator="tools/art/rome_sculta/build.py"), scene=0, scenes=[dict(name="Arena28", nodes=[len(nodes) - 1])], nodes=nodes, meshes=ms,
             materials=materials, **atlas, extensionsUsed=["KHR_materials_unlit"], accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(buf))])
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
