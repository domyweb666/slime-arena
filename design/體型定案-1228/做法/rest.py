"""站姿加裝備（不含武器）的預覽，不開 Godot。python rest.py 出圖.png 角色 [head]：head 只看頭。"""
import sys, os, json; A = sys.argv; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from glb import *; from view import shot, load
b = Body(HERE+"/../素體_%s.glb" % A[2]); c = json.load(open(HERE+"/../角色表.json", encoding="utf8"))[A[2]]; g = load(HERE+"/../零件.glb")
parts = [dict(P=b.P, N=b.N, UV=b.UV, C=None, I=b.I, tex=b.tex[::2, ::2]/255.)]+[g[n.replace("@", "_")] for n in c["零件"]]; head = len(A) > 3
mid, hi, V = (np.array([0, b.at["Head"][1]+.12, b.at["Head"][2]]), .62, ((0, 5), (30, 20), (90, 5), (180, 20), (0, 42))) if head else (np.array([0, .56, 0]), 1.3, ((0, 5), (35, 42), (90, 5), (180, 20)))
Image.fromarray((np.hstack([shot(parts, a, e, mid, hi, 500, c["隊伍色"]) for a, e in V])*255).astype(np.uint8)).save(A[1])
