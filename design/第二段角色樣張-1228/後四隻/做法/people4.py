"""把角色擺好姿勢放進 Blender 場景：put(名字, 位置, 轉向, 動作, 秒)。四隻新的讀 ../模型/，前三隻讀樣張的 people.py（只讀），其他讀 assets/foes/。"""
import os, sys, math, importlib.util
import numpy as np, stage
from rig import Model, spin, m4
from cast4 import CAST
HERE = stage.HERE; FOES = HERE + "../../../../assets/foes/"; MODELS = HERE + "../模型/"; FIRST = HERE + "../../做法/"
SIZE = {"hero": 1, "recruit": 1, "shield": 1.05, "lancer": 1, "bomber": .95, "big": 1.18, "monkey": .78, "bull": 1.2, "wall": 1.34, "spin": 1.10, "net": 1.0, **{k: v["size"] for k, v in CAST.items()}}
TEAM = {"hero": "2ecc40", "recruit": "f7f4ee", "shield": "0a7ade", "lancer": "f7f4ee", "bomber": "b00d3a", "big": "7a2bd0", "monkey": "efe02a", "bull": "b00d3a"}
hexs = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)); GROUP = {}; _old = None; _keep = {}
def first():
    """前三隻樣張自己的 people.py、gear.py（模組名字跟這裡撞，另外載入）。"""
    global _old
    if _old is None:
        def load(name, file):
            s = importlib.util.spec_from_file_location(name, FIRST + file); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
        sys.modules["gear"] = load("gear", "gear.py"); _old = load("people3", "people.py"); _old.HERE = FIRST; _old.GROUP = GROUP
    return _old
def model(who):
    if who not in _keep: _keep[who] = Model(MODELS + who + "_v2.glb" if who in CAST else FOES + ("hero_v2" if who == "hero" else who + "_v2") + ".glb")
    return _keep[who]
def put(who, where=(0, 0, 0), yaw=0.0, clip="idle", t=.3, lean=0.0, twist=0.0):
    """lean：砸地時遊戲會讓整個人往前倒幾度；twist：上半身轉幾度（擺拍用）。"""
    if who in ("wall", "spin", "net"): return first().put(who, where, yaw)
    m = model(who); m.clip(clip, t); new = who in CAST; k = SIZE[who]
    if twist: m.turn("chest", spin([0, 1, 0], twist)); m.turn("head", spin([0, 1, 0], -twist * .6))
    mat = stage.material(MODELS + who + "_base.png", (1, 1, 1)) if new else stage.material(FOES + ("body" if who == "hero" else who) + "_base.png", hexs(TEAM[who])); L = spin([1, 0, 0], lean) if lean else np.eye(3)
    for n, g in m.meshes.items():
        if n == "Snort": continue
        P, N = m.skin(n); P = (P - [0, 1, 0]) @ L.T + [0, 1, 0] if lean else P; o = stage.mesh(who + "_" + n, dict(g, P=P, N=N @ L.T), mat, where, k, yaw, GROUP.get("now")); o["line"] = 0 if g["extras"].get("no_outline") else 1
    return m
