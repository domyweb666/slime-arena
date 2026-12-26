"""只在一開始跑過一次：從 Blender 版場地 glb 的 Pit 拿出留著不動的東西（地門、斷劍、長矛、牆腳碎石），存成 litter.npz。
用法：python extract_litter.py <Blender 版的 arena_28_v2.glb>（git show 630d1a5:assets/arena/rome/arena_28_v2.glb）"""
import os
import sys
import numpy as np
import glb

j, acc = glb.read(sys.argv[1])
p = [m for m in j["meshes"] if m["name"] == "Pit"][0]["primitives"][0]
I = acc(p["indices"]).reshape(-1, 3)
assert len(I) == 6527, "不是原本那顆 glb，三角形的順序對不上"
I = np.r_[I[5631:5879], I[6015:]]                                    # 5631 之前是門、柱、像；5879 到 6014 是四面紅盾
use, inv = np.unique(I, return_inverse=True)
A = p["attributes"]
np.savez_compressed(os.path.join(os.path.dirname(os.path.abspath(__file__)), "litter.npz"), P=glb.to_z(acc(A["POSITION"])[use]).astype(np.float32),
                    U=acc(A["TEXCOORD_0"])[use].astype(np.float32), C=acc(A["COLOR_0"])[use].astype(np.float32), I=inv.reshape(-1, 3).astype(np.uint16))
print("litter", len(I), "面")
