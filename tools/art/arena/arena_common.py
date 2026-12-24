"""四個圓形場地共用的尺寸、色票、貼圖集分格、輸出路徑。

座標是 Blender 的：Z 朝上、鏡頭在 -Y（畫面下緣）。匯出 glb 時換成 Godot 的 Y 朝上、鏡頭在 +Z。
角度 deg：0＝靠鏡頭這側（畫面下緣），90＝畫面右邊，180＝遠側。
"""
import os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "assets", "arena")
SHOTS = os.path.join(REPO, ".uiux", "羅馬競技場-2026-12-24", "場地")
GLAD = os.path.join(REPO, "assets", "gladiator")
WORK = os.environ.get("ARENA_WORK", os.path.join(os.environ.get("TEMP", "/tmp"), "arena_work"))
for d in (OUT, SHOTS, WORK):
    os.makedirs(d, exist_ok=True)

# 太陽從右前方打過來，跟樣張同一個方向（光往左、往遠處走）
SUN = np.array((-0.45, 0.35, -0.82))
SUN = SUN / np.linalg.norm(SUN)

# 沙色：深、偏紅褐，讓青銅盔甲跳出來。每個場地從暗到亮七段（sRGB）
ARENAS = {
    16: dict(name="鄉下沙坑", rout=34.0, tin=0.33,
             sand=[(66, 38, 32), (106, 64, 48), (134, 83, 60), (156, 99, 72), (174, 115, 84), (196, 137, 102), (222, 168, 130)]),
    20: dict(name="木造鬥場", rout=34.0, tin=0.37,
             sand=[(60, 38, 32), (98, 63, 48), (126, 84, 62), (147, 101, 74), (165, 117, 86), (188, 140, 105), (216, 172, 134)]),
    24: dict(name="石造競技場", rout=34.0, tin=0.42,
             sand=[(68, 38, 34), (110, 64, 50), (140, 85, 65), (163, 102, 77), (181, 118, 90), (202, 140, 108), (225, 170, 136)]),
    28: dict(name="羅馬大競技場", rout=36.0, tin=0.45,
             sand=[(66, 33, 28), (106, 56, 44), (136, 74, 56), (159, 90, 67), (177, 105, 79), (198, 126, 96), (222, 156, 122)]),
}

ATLAS = 2048
# 貼圖集分格：名字 -> (x, y, 寬, 高)，左上角起算的像素
TILE = {}
for i in range(4):
    TILE["stone%d" % i] = (i * 256, 0, 256, 256)
TILE["mason"] = (1024, 0, 512, 256)
TILE["marblewall"] = (1536, 0, 512, 256)
for i, n in enumerate(("marble", "column", "arch", "gallery", "hay", "canvas", "cloth", "leaf")):
    TILE[n] = (i * 256, 256, 256, 256)
for i in range(8):
    TILE["plank%d" % i] = (0, 512 + i * 64, 512, 64)
TILE["log"] = (512, 512, 256, 512)
for i in range(4):
    TILE["flag%d" % i] = (768 + i * 256, 512, 256, 512)
for i, n in enumerate(("iron", "gold", "skin", "paint", "logend", "clay")):
    TILE[n] = (1792 + (i % 2) * 128, 512 + (i // 2) * 128, 128, 128)
TILE["flame"] = (1792, 896, 128, 128)
TILE["white"] = (1920, 896, 128, 128)
for i in range(8):
    TILE["head%d" % i] = ((i % 4) * 128, 1024 + (i // 4) * 128, 128, 128)
for i, n in enumerate(("frieze", "coping", "seatwood", "seatstone")):
    TILE[n] = (512, 1024 + i * 64, 512, 64)
TILE["boards"] = (1024, 1024, 512, 256)
TILE["boards2"] = (1536, 1024, 512, 256)
TILE["bars"] = (0, 1280, 256, 256)
TILE["door"] = (256, 1280, 256, 256)
TILE["people"] = (512, 1280, 1024, 256)
TILE["mosaic"] = (1536, 1280, 256, 256)
TILE["carpet"] = (1792, 1280, 256, 256)
TILE["mason2"] = (0, 1536, 1024, 512)
TILE["cobble"] = (1024, 1536, 512, 512)
TILE["shield"] = (1536, 1536, 256, 256)
TILE["earth"] = (1792, 1536, 256, 256)
TILE["slab"] = (1536, 1792, 256, 256)
TILE["mslab"] = (1792, 1792, 256, 256)


def lin(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(np.asarray(c, dtype=np.float64), 0, None)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def polar(r, deg, z=0.0):
    a = np.radians(deg)
    return np.array((r * np.sin(a), -r * np.cos(a), z))
