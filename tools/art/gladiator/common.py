"""大劍客的共用尺寸：骨架關節、材質編號、輸出路徑。

座標是 Blender 的：Z 朝上、角色面向 -Y、角色的左手在 +X。單位公尺。
匯出 glb 之後在 Godot 裡是 Y 朝上、面向 +Z。
"""
import os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "assets", "gladiator")
SHOTS = os.path.join(REPO, ".uiux", "羅馬競技場-2026-12-24")
# 中間檔（體積資料、烘出來的圖、.blend）放版本庫外面
WORK = os.environ.get("GLAD_WORK", os.path.join(os.environ.get("TEMP", "/tmp"), "gladiator_work"))
ANIM_SRC = os.environ.get(
    "GLAD_ANIM",
    "E:/多米遊戲素材大全/3D動畫/KayKit_Character_Animations_1.1/"
    "KayKit_Character_Animations_1.1/Animations/gltf",
)
os.makedirs(WORK, exist_ok=True)

# ---- 關節（靜止姿勢是 A 字站姿，左半邊；右半邊鏡射） ----
HIPS = (0, 0.0, 0.97)
SPINE = (0, 0.0, 1.07)
CHEST = (0, 0.0, 1.27)
NECK = (0, 0.012, 1.645)
HEADTOP = (0, 0.0, 2.0)
SHOULDER_IN = (0.09, 0.02, 1.56)
UPPERARM = (0.315, 0.012, 1.535)
ELBOW = (0.541, 0.022, 1.309)
WRIST = (0.745, -0.02, 1.09)
UPPERLEG = (0.125, 0.0, 0.95)
KNEE = (0.17, -0.02, 0.53)
ANKLE = (0.195, 0.03, 0.115)
BALL = (0.212, -0.125, 0.035)
TOE = (0.222, -0.225, 0.03)


def v(a):
    return np.asarray(a, dtype=np.float64)


def unit(a):
    a = v(a)
    return a / np.linalg.norm(a)


# 手掌座標：D 前臂方向、H 握把方向（靜止時朝前 -Y）、P 掌心朝向（朝身體內側）
HAND_D = unit(v(WRIST) - v(ELBOW))
_h = v((0, -1, 0))
HAND_H = unit(_h - HAND_D * _h.dot(HAND_D))
HAND_P = unit(np.cross(HAND_H, HAND_D))
if HAND_P[0] > 0:
    HAND_P = -HAND_P
HAND_K = 1.42  # 手放大
GRIP = v(WRIST) + HAND_D * 0.098 * HAND_K + HAND_P * 0.026 * HAND_K  # 握把中心

# ---- 材質編號（寫進頂點屬性，畫貼圖時用） ----
MATS = dict(
    skin=0, wrap=1, sandal=2, scarf=3, hair=4,
    bronze=10, belt=11, buckle=12, strip=13, under=14, cloth=15,
    bracer=16, strap=17, helmet=18, crest=19,
    blade=20, guard=21, grip=22, pommel=23, stud=24,
)
