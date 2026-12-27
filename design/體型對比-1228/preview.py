# 不開 Godot 先看：上排文字生的、中排照圖生的、下排我們捏的（身體，不含鬍子牛角等零件）。
import sys, os, glob
sys.path.insert(0, "../體型樣張-1228/做法"); sys.argv = ["x"]
import numpy as np
from PIL import Image
from view import load, shot
import json, struct
def faces(m): return sum(len(x["I"]) for x in m.values())
rows = []
for pre in ("tripo/", "tripo/img_"):
    row = []
    for n in ("big", "monkey", "bull"):
        m = load(pre+n+".glb"); print(pre+n, faces(m)); parts = []
        for k in m.values():
            t = lambda q: np.c_[-q[:, 2], q[:, 1], q[:, 0]]; k["P"], k["N"] = t(k["P"]), t(k["N"]); k["C"] = None; parts.append(k)
        P = np.vstack([k["P"] for k in parts]); lo, hi = P.min(0), P.max(0)
        for az in (0, 40, 180): row.append(shot(parts, az, 8, (lo+hi)/2, 1.12, 420, (1, 1, 1)))
    rows.append(np.hstack(row))
Image.fromarray((np.vstack(rows)*255).astype(np.uint8)).save("../../.autotest/tripreview.png")
