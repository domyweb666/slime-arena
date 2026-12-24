"""量大劍客的腳有沒有陷進地面（直接讀 glb）。用法：blender --background --python hero_check.py -- <glb> [更多 glb]"""
import os
import sys
import numpy as np
D = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(D, "..", "elite", "5_check.py"), encoding="utf8").read()
src = "import json, math, os, struct, sys\nimport numpy as np\nG2 = None\n" + src[src.index("COMP = {"):src.index("def dense(")]
exec(src)
for path in sys.argv[sys.argv.index("--") + 1:]:
    g = Glb(path)
    P, F, J, W = g.meshes["Body"]
    bone = np.array([g.nodes[i]["name"] for i in J[np.arange(len(J)), W.argmax(1)]])
    feet = np.char.startswith(bone.astype(str), "foot") | np.char.startswith(bone.astype(str), "toes")
    print("==", path, "三角形", {n: len(m[1]) for n, m in g.meshes.items()}, sum(len(m[1]) for m in g.meshes.values()))
    for clip, an in g.anims.items():
        lows, tips = [], []
        for t in np.arange(0, an["len"] + 1e-6, 1 / 60):
            _, w = g.pose(clip, t)
            lows.append(g.skin("Body", w)[feet, 1].min())
            tips.append(g.skin("Sword", w)[:, 1].min()) if "Sword" in g.meshes else None
        print("FOOT %-11s 長 %.3f  腳最低 %+.3f（第 %.2f 秒） 劍最低 %+.3f" % (clip, an["len"], min(lows), np.argmin(lows) / 60, min(tips)))
