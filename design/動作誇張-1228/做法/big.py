"""放大檢查：big.py 出圖.png 動作:格 … [--v=模型,…]：一列一個版本，每格給 四個方向（俯角 42 度）。"""
import sys, numpy as np
from PIL import Image
import preview
from rig import Rig
HERE = preview.HERE; vs = next((a[4:].split(",") for a in sys.argv if a.startswith("--v=")), ["hero_v2_很誇張"]); az = next((list(map(float, a[5:].split(","))) for a in sys.argv if a.startswith("--az=")), [0, 40, -60, 200]); rows = []
for v in vs:
    r = Rig(HERE + "/../" + v + ".glb" if v != "現在" else preview.ROOT + "/assets/foes/hero_v2.glb"); C = r.clips()
    for a in sys.argv[2:]:
        if a.startswith("-"): continue
        c, k = a.split(":"); p = C[c][1][int(k)]; rows.append(np.hstack([preview.tile(r, p, z, 42, 400, 3.6, (0, 1.3, .2)) for z in az]))
Image.fromarray(np.vstack(rows)).save(sys.argv[1])
