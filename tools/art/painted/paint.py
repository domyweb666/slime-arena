"""厚塗畫風（多米 2026-12-26 選 A）：把原本的貼圖抹成一筆一筆的色塊，雜點抹掉、輪廓留著，蓋到 assets/。
用法：python tools/art/painted/paint.py（重跑幾次都一樣，永遠從 source/ 的原圖開始）
原圖要改就改 source/，再重跑。之後要讓 Godot 重新匯入一次（--headless --import）。
場地的貼圖順便調淡、調冷一點，角色才會跳出來；角色的明暗在 shaders/style2/hero_light.gdshaderinc。"""
import os

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "..", "..", "assets")
# 原圖、輸出、筆刷半徑（像素）、能不能無縫接、是不是場地的立體物件
JOBS = [
    ("arena/atlas.png", "arena/style2/atlas.png", 9, False, True),
    ("arena/dirt.png", "arena/style2/dirt.png", 22, True, False),
    ("arena/grass.png", "arena/style2/grass.png", 13, True, False),
    ("arena/pave.png", "arena/style2/pave.png", 11, True, False),
    ("rome/atlas.png", "arena/rome/atlas.png", 9, False, True),
    ("rome/sand.png", "arena/rome/sand.png", 22, True, False),
    ("rome/marble.png", "arena/rome/marble.png", 6, True, False),
    ("rome/medal.png", "arena/rome/medal.png", 5, False, False),
    ("props/crate_side.png", "arena/style2/props/crate_side.png", 3, False, False),
    ("props/crate_top.png", "arena/style2/props/crate_top.png", 3, False, False),
    ("props/crate_broken.png", "arena/style2/props/crate_broken.png", 3, False, False),
    ("gladiator/gladiator_base.png", "gladiator/gladiator_base.png", 6, False, False),
    ("gladiator/gear_base.png", "gladiator/gear/gear_base.png", 6, False, False),
    ("gladiator/elite_base.png", "gladiator/elite/elite_base.png", 6, False, False),
]
# 場地退後：彩度留幾成、三個顏色各乘多少（線性，紅綠藍）。
BACK_SATURATION = 0.86
BACK_TINT = (0.86, 0.90, 0.98)


def strokes(image, radius, wrap):
    """八個扇形裡挑最平的那幾個取平均（Kuwahara），圓的筆刷不會留下方格。"""
    pad = radius * 2 + 2
    src = cv2.copyMakeBorder(image, pad, pad, pad, pad, cv2.BORDER_WRAP if wrap else cv2.BORDER_REPLICATE).astype(np.float32)
    guide = cv2.cvtColor(src[..., :3], cv2.COLOR_BGR2GRAY)
    y, x = np.mgrid[-radius:radius + 1, -radius:radius + 1].astype(np.float32)
    distance, angle = np.hypot(x, y), np.arctan2(y, x)
    total, out = 0.0, 0.0
    for i in range(8):
        turn = np.abs((angle - i * np.pi / 4 + np.pi) % (2 * np.pi) - np.pi)
        kernel = np.exp(-(turn / 0.42) ** 2) * np.exp(-(distance / (radius * 0.62)) ** 2) * (distance <= radius)
        kernel[radius, radius] = 1.0
        kernel = (kernel / kernel.sum()).astype(np.float32)
        mean = cv2.filter2D(guide, -1, kernel)
        spread = np.maximum(cv2.filter2D(guide * guide, -1, kernel) - mean * mean, 0.0)
        weight = 1.0 / (1.0 + spread) ** 4
        out = out + cv2.filter2D(src, -1, kernel) * weight[..., None]
        total = total + weight
    return (out / total[..., None])[pad:-pad, pad:-pad]


def push_back(image):
    linear = (np.clip(image[..., :3], 0, 255) / 255.0) ** 2.2
    luma = (linear * (0.114, 0.587, 0.299)).sum(-1, keepdims=True)
    linear = (luma + (linear - luma) * BACK_SATURATION) * BACK_TINT[::-1]
    image[..., :3] = np.clip(linear, 0, 1) ** (1 / 2.2) * 255.0
    return image


for source, target, radius, wrap, back in JOBS:
    path = os.path.join(HERE, "source", source)
    image = cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_UNCHANGED)
    assert image is not None, "讀不到 " + path
    done = strokes(strokes(image, radius, wrap), max(radius // 2, 2), wrap)
    if back:
        done = push_back(done)
    cv2.imencode(".png", np.clip(np.round(done), 0, 255).astype(np.uint8))[1].tofile(os.path.join(ASSETS, target))
    print(target, image.shape)
