"""大劍客第一步：把身體的細節（肌肉法線、凹凸、皮膚／綁帶／涼鞋／圍巾／鬍子的分區）從高模抄到貼圖座標上，給 hero_3_paint.py 用。

先跑 ../gladiator/1_body_sdf.py、2_build.py，再跑這支：GLAD_WORK=... python hero_1_src.py
輸出 GLAD_WORK/hero/body_src.npz、舊畫法的身體貼圖 old_base.png（只拿臉來用）
"""
import os
import sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
GDIR = os.path.join(HERE, "..", "gladiator")
W = os.environ["GLAD_WORK"] + "/hero"
os.makedirs(W, exist_ok=True)
os.environ["GLAD_OUT"] = W + "/old"
os.makedirs(W + "/old", exist_ok=True)
sys.path.insert(0, GDIR)
import paint_lib as pl
from scipy.ndimage import distance_transform_edt

old = pl.Canvas.save
pl.Canvas.save = lambda s, c, t, b, m, size=2048: old(s, c, t, b, m, 2048)
ns = {"__name__": "paint", "__file__": GDIR + "/3_paint.py"}
exec(compile(open(GDIR + "/3_paint.py", encoding="utf8").read(), "3_paint.py", "exec"), ns)
cv, sk = ns["cv"], ns["sk"]
n = len(cv.M)
nrm, cav, lab = cv.N.copy(), np.zeros((n, 2)), cv.M.astype(int).copy()
nrm[sk] = ns["nb"]
cav[sk] = np.stack([ns["cav"], ns["cav2"]], 1)
# 分區沿用 common.MATS 的編號：皮膚 0、綁帶 1、涼鞋 2、圍巾 3、毛髮 4
lab[sk] = ns["lab"]
S = cv.S
out = np.zeros((S, S, 6), np.float32)
out[cv.on] = np.c_[nrm, cav, lab]
_, (iy, ix) = distance_transform_edt(~cv.on, return_indices=True)
np.savez(W + "/body_src.npz", m=out[iy, ix].astype(np.float16))
print("SRC DONE")
