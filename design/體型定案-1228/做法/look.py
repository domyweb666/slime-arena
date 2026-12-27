"""不開 Godot 看身體在每個動作的變形。python look.py 出圖.png 角色 [原本|很誇張] [左右角,俯角;…] [只看哪些動作]"""
import sys, os, json; A = sys.argv; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from glb import *; import cv2; from view import shot
b = Body(HERE+"/../素體_%s.glb" % A[2]); K = {k: v for k, v in json.load(open(HERE+"/../../../.autotest/final/shot/poses_%s.json" % (A[3] if len(A) > 3 else "原本"), encoding="utf8")).items() if k.startswith(A[2])}
views = [tuple(map(float, v.split(","))) for v in (A[4] if len(A) > 4 else "25,30;150,20").split(";")]; pick = A[5].split(",") if len(A) > 5 else ["idle 0.30", "run 0.17", "run 0.50", "leap_air 0.30", "leap_slam 0.25", "hit 0.12", "death 1.15", "victory 0.40"]
rows = [[] for _ in views]
for k, v in K.items():
    if not any(p in k for p in pick): continue
    P, N = b.skin({n: np.vstack([np.array(r).reshape(3, 4), [0, 0, 0, 1]]) for n, r in v.items()}); part = dict(P=P, N=N, UV=b.UV, C=None, I=b.I, tex=b.tex[::2, ::2]/255.)
    for r, (az, el) in zip(rows, views): im = (shot([part], az, el, np.array([0, .5, 0])+[0, (P[:, 1].max()+P[:, 1].min())/2-.5, 0], 1.25, 420, (1, 1, 1))*255).astype(np.uint8).copy(); cv2.putText(im, k.split(" ", 1)[1], (6, 18), 0, .5, (200, 0, 0), 1); r.append(im)
Image.fromarray(np.vstack([np.hstack(r) for r in rows])).save(A[1])
