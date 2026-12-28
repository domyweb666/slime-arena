"""量數字：面數、武器長度、背有多厚、武器插進盔與身體幾公分。python 4_measure.py"""
import os, sys, struct, json
sys.dont_write_bytecode = True; H = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"; sys.path.insert(0, H)
import numpy as np
from rig import Model
from cast4 import CAST
def back(m):
    """仰躺時軀幹碰到地的厚度：靜止姿勢裡，留在身上的網格在胸口高度往後凸多少（公尺）；頭同理。"""
    m.now = {}; m.solve(); out = {"chest": 0, "head": 0}
    for n, g in m.meshes.items():
        if g["extras"].get("bone"): continue
        P, _ = m.skin(n); own = np.array(g["names"])[g["J"][:, 0]]
        for b in out: q = P[own == b]; out[b] = max(out[b], (m.w[b][2, 3] - q[:, 2]).max()) if len(q) else out[b]
    return out
F = H + "../../../../assets/foes/"; ref = back(Model(F + "hero_v2.glb")); print("主角", {k: round(float(v), 3) for k, v in ref.items()})
for who in ("big", "bull"): b = back(Model(F + who + "_v2.glb")); print(who, {k: round(float(v), 3) for k, v in b.items()})
for who, c in CAST.items():
    m = Model(H + "../模型/%s_v2.glb" % who); b = back(m); m.now = {}; m.solve(); g = m.meshes["Sword"]; M = m.rest["handslot.r"]; q = (g["P"] - M[:3, 3]) @ M[:3, :3]; faces = sum(len(x["I"]) for x in m.meshes.values()); top = max(m.skin(n)[0][:, 1].max() for n in m.meshes if n != "Sword")
    print(who, "面數", faces, "size", c["size"], "reach（模型單位）%.2f" % q[:, 1].max(), "乘 size %.2f" % (q[:, 1].max() * c["size"]), {k: round(float(v), 3) for k, v in b.items()}, "建議 thick %.1f head %.1f" % (1.3 * b["chest"] * c["size"] / ref["chest"], 2.0 * b["head"] * c["size"] / ref["head"]), "頂端 %.2f" % top, "動作", len(m.j["animations"]))
