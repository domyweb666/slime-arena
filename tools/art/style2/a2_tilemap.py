"""風格二場地貼圖集的格子表。沿用 tools/art/arena/arena_common.py 的 TILE，舊的 mason2、cobble、earth 沒人用，改放新格子。
用法：import a2_tilemap（在 import mesh_kit 之前或之後都可以，改的是同一個 dict）"""
import os
import sys
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "arena")]
import arena_common as ac

for old in ("mason2", "cobble", "earth"):
    ac.TILE.pop(old, None)
ac.TILE.update(rope=(0, 1536, 256, 256), bone=(256, 1536, 256, 256), vine=(512, 1536, 256, 256), ember=(768, 1536, 256, 256),
               roof=(0, 1792, 512, 256), thatch=(512, 1792, 512, 256), relief=(1024, 1536, 512, 256), blocks=(1024, 1792, 512, 256),
               hide=(1792, 1536, 256, 256))
TILE = ac.TILE
