# 平塗舊場景的地板紋路：整個場地一張不重複的石板地（多米 2026-12-20：地板有點太素，想要有點紋路）。
#
# 長相參考多米給的截圖（碎石板地、中間一圈方石、靠邊一條方石帶）；圖是這裡自己算出來的，沒有用任何現成素材。
#   - 碎石板：亂數撒點切出來的不規則多邊形（Voronoi），石頭之間一條細縫。
#   - 中間一圈方石（圓環）、離牆一小段的一圈方石帶（方框）。
#   - 顏色：石縫是 AAP-64 的磚紅；石頭是地板本色加幾階很淡的深淺（多米點頭破例用色盤外的顏色，見 STONE_TONES）。
#     對比刻意壓低：地板是背景，不能搶走史萊姆、草叢、地上警告的可讀性。
#
# 遊戲裡怎麼用（arena.gd 的 _build_floor_tiles ＋ shaders/floor_tiles.gdshader）：
#   整張圖剛好蓋滿場地（ARENA_M 公尺見方），地板磚的頂面照自己在場地裡的位置去讀這張圖，
#   所以紋路跨過磚跟磚的邊界、平常看不出一格一格；磚掉下去時紋路跟著那塊磚走。
#
# 輸出 assets/flat/tiles/floor_cobble.png（只有平塗舊場景用，沒有卡通版）。
# 用法：python tools/art/draw_flat_floor_cobble.py
import math
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flat_palette as PAL  # noqa: E402
from flat_lib import rgb  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT_PATH = os.path.join(ROOT, "assets", "flat", "tiles", "floor_cobble.png")

# 場地邊長（公尺）＝ GameConfig.arena_half_size * 2。改了場地大小要重畫。
ARENA_M = 16.0
SIZE = 2048      # 輸出邊長（像素）：128 px/m，畫面上一公尺約 48～60 像素，夠細
SS = 2           # 超取樣倍數
SEED = 20261220

STONE = PAL.FLOOR[0]        # 石頭：地板本色 bb7547
SEAM = "8e5252"             # 石縫（AAP-64，比本色深一階的磚紅；地板暗面 71413b 太黑，整片會變成網子）
# 石頭的深淺（多米 2026-12-20 點頭破例：這幾階不在 AAP-64 裡，是地板本色往暗面 71413b（負）或亮面 dba463（正）靠幾成調出來的；
# 色盤裡最接近的 ba756a 偏粉，試過整片像長斑）。差距刻意很小，只是讓石頭一顆顆分得出來。後面是每一階抽到的機率。
STONE_TONES = (-0.03, -0.015, 0.0, 0.02, 0.04)
STONE_TONE_WEIGHTS = (0.16, 0.24, 0.3, 0.2, 0.1)
# 石縫往石頭本色靠幾成（多米 2026-12-20：地板紋路再淡一點；同日再說：想再淡，淡到快看不見）。0 = 原本的磚紅。
SEAM_FADE = 0.8
BAND_TONE = 0.04            # 圓環、方框的方石：比碎石亮一點點，整圈看得出來

STONE_SPACING = 0.44        # 碎石板大約多大（公尺）
STONE_JITTER = 0.36         # 撒點離格子中心最多偏幾成（越大越亂）
SEAM_WIDTH = 0.024          # 石縫多寬（公尺）
CORNER_ROUND = 0.03         # 石頭的角磨圓多少（公尺）

RING_RADIUS = 3.1           # 中間那圈方石的半徑（圈的中線，公尺）
BAND_WIDTH = 0.36           # 圓環、方框的方石多寬（公尺）
BAND_STONE_LENGTH = 0.42    # 方石沿著圈大約多長（公尺）
FRAME_INSET = 0.55          # 方框外緣離牆多遠（公尺）
BAND_SIDE_CLEAR = 0.3       # 亂撒的點離方石帶至少多遠（公尺）
BAND_SIDE_ROW = 0.2         # 沿著方石帶兩側補的那列點離帶子多遠（公尺）


def _tone(amount):
    """地板本色往亮面（正）或暗面（負）靠 amount 成。"""
    target = rgb(PAL.FLOOR[2]) if amount >= 0 else rgb(PAL.FLOOR[1])
    return rgb(STONE) * (1 - abs(amount)) + target * abs(amount)


def main():
    n = SIZE * SS
    px_m = n / ARENA_M
    half = ARENA_M * 0.5
    axis = (np.arange(n, dtype=np.float32) + 0.5) / px_m - half
    x, y = np.meshgrid(axis, axis)
    rng = np.random.default_rng(SEED)

    # ── 碎石板：格子撒點（隔列錯開半格）再亂一點，每個像素找最近的兩個點，離兩點的中線夠近就是縫。
    count = int(math.ceil(ARENA_M / STONE_SPACING)) + 4
    frame_mid = half - FRAME_INSET - BAND_WIDTH * 0.5
    sites = []
    for row in range(count):
        for col in range(count):
            sx = -half - 2 * STONE_SPACING + (col + (0.5 if row % 2 else 0.0)) * STONE_SPACING
            sy = -half - 2 * STONE_SPACING + row * STONE_SPACING
            sx += rng.uniform(-1, 1) * STONE_JITTER * STONE_SPACING
            sy += rng.uniform(-1, 1) * STONE_JITTER * STONE_SPACING
            # 圓環、方框裡面與緊貼兩側的點不要：不然石頭被方石帶切過去，另一邊會剩一小片碎屑。
            to_ring = abs(math.hypot(sx, sy) - RING_RADIUS) - BAND_WIDTH * 0.5
            to_frame = abs(max(abs(sx), abs(sy)) - frame_mid) - BAND_WIDTH * 0.5
            if min(to_ring, to_frame) < BAND_SIDE_CLEAR:
                continue
            sites.append((sx, sy))
    # 改成沿著方石帶兩側各排一列點：貼著帶子的那排石頭大小整齊、沒有碎屑。
    for ring_radius in (RING_RADIUS - BAND_WIDTH * 0.5 - BAND_SIDE_ROW, RING_RADIUS + BAND_WIDTH * 0.5 + BAND_SIDE_ROW):
        around = int(round(2 * math.pi * ring_radius / STONE_SPACING))
        start = rng.uniform(0, 2 * math.pi)
        for i in range(around):
            a = start + (i + rng.uniform(-0.25, 0.25)) * 2 * math.pi / around
            r = ring_radius + rng.uniform(-0.04, 0.04)
            sites.append((math.cos(a) * r, math.sin(a) * r))
    for reach in (frame_mid - BAND_WIDTH * 0.5 - BAND_SIDE_ROW, half - FRAME_INSET * 0.5):
        per_side = int(round(2 * reach / STONE_SPACING))
        for side in range(4):
            for i in range(per_side):
                t = -reach + (i + 0.5 + rng.uniform(-0.25, 0.25)) * 2 * reach / per_side
                d = reach + rng.uniform(-0.04, 0.04)
                sites.append([(t, -d), (d, t), (-t, d), (-d, -t)][side])
    sites = np.array(sites, np.float32)
    tree = cKDTree(sites)
    points = np.stack([x.ravel(), y.ravel()], axis=1)
    dist, index = tree.query(points, k=2, workers=-1)
    gap = np.linalg.norm(sites[index[:, 0]] - sites[index[:, 1]], axis=1)
    to_edge = ((dist[:, 1] ** 2 - dist[:, 0] ** 2) / (2.0 * np.maximum(gap, 1e-6))).reshape(n, n)
    owner = index[:, 0].reshape(n, n)
    cobble = to_edge > SEAM_WIDTH * 0.5

    # ── 圓環與方框：一圈方石，沿著圈切成一顆顆；跟兩側的碎石之間也是一條縫。
    radius = np.hypot(x, y)
    angle = np.arctan2(y, x)
    ring_count = int(round(2 * math.pi * RING_RADIUS / BAND_STONE_LENGTH))
    ring_zone = np.abs(radius - RING_RADIUS) < BAND_WIDTH * 0.5 + SEAM_WIDTH
    ring_cut = np.abs(((angle / (2 * math.pi) * ring_count) % 1.0) - 0.5) * (2 * math.pi * RING_RADIUS / ring_count)
    ring_stone = (np.abs(radius - RING_RADIUS) < BAND_WIDTH * 0.5) & (ring_cut > SEAM_WIDTH * 0.5)

    cheb = np.maximum(np.abs(x), np.abs(y))
    frame_zone = np.abs(cheb - frame_mid) < BAND_WIDTH * 0.5 + SEAM_WIDTH
    # 沿著邊走的座標：上下兩邊看 x、左右兩邊看 y；一邊剛好切成整數顆，四個角各一顆方石。
    along = np.where(np.abs(y) >= np.abs(x), x, y)
    side_length = 2 * (frame_mid - BAND_WIDTH * 0.5)
    frame_count = int(round(side_length / BAND_STONE_LENGTH))
    step = side_length / frame_count
    frame_cut = np.abs((((along + side_length * 0.5) / step) % 1.0) - 0.5) * step
    in_corner = np.minimum(np.abs(x), np.abs(y)) > frame_mid - BAND_WIDTH * 0.5
    frame_stone = (np.abs(cheb - frame_mid) < BAND_WIDTH * 0.5) & ((frame_cut > SEAM_WIDTH * 0.5) | in_corner)
    # 角上那顆方石跟兩邊的方石之間補一條縫。
    corner_seam = (np.abs(np.minimum(np.abs(x), np.abs(y)) - (frame_mid - BAND_WIDTH * 0.5)) < SEAM_WIDTH * 0.5)
    frame_stone &= ~corner_seam

    band_zone = ring_zone | frame_zone
    cobble &= ~band_zone
    band_stone = ring_stone | frame_stone

    # ── 石頭的角磨圓：先縮再放（開運算），尖角就沒了。
    kernel_px = max(3, int(round(CORNER_ROUND * px_m)) * 2 + 1)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (kernel_px, kernel_px))
    cobble = cv2.morphologyEx(cobble.astype(np.uint8), cv2.MORPH_OPEN, kernel) > 0
    band_stone = cv2.morphologyEx(band_stone.astype(np.uint8), cv2.MORPH_OPEN, kernel) > 0

    # ── 上色。
    image = np.empty((n, n, 3), np.float32)
    image[:] = rgb(SEAM) * (1 - SEAM_FADE) + rgb(STONE) * SEAM_FADE
    # 每顆石頭從 STONE_TONES 抽一階深淺（往地板暗面或亮面靠幾成）。
    tones = np.array([_tone(t) for t in STONE_TONES], np.float32)
    pick = rng.choice(len(STONE_TONES), size=len(sites), p=STONE_TONE_WEIGHTS)
    image[cobble] = tones[pick[owner[cobble]]]
    image[band_stone] = _tone(BAND_TONE)

    small = cv2.resize(image, (SIZE, SIZE), interpolation=cv2.INTER_AREA)
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    Image.fromarray(np.clip(small + 0.5, 0, 255).astype(np.uint8), "RGB").save(OUT_PATH, optimize=True)
    print("wrote", OUT_PATH, os.path.getsize(OUT_PATH), "bytes")


if __name__ == "__main__":
    main()
