"""替 payload 裡的新圖寫 .import（只寫參數，路徑由 Godot 匯入時補）。用法：python imports.py
fx＝不壓縮、不補透明邊（預乘的發光圖）；ui＝不壓縮；其他＝手機壓縮格式加縮圖。"""
from s2 import *

for root, _, files in os.walk(OUT):
    for f in files:
        p = os.path.join(root, f)
        if not f.endswith(".png") or os.path.exists(p + ".import"):
            continue
        q = p.replace("\\", "/")
        fx, ui = "/fx/" in q or "/vfx/" in q, "/ui/" in q
        prm = {"compress/mode": 0 if fx or ui else 2, "compress/high_quality": "false", "mipmaps/generate": "false" if ui else "true",
               "process/fix_alpha_border": "false" if fx or "arena/style2" in q else "true", "detect_3d/compress_to": 0}
        open(p + ".import", "w", newline="\n").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n[params]\n\n' + "".join("%s=%s\n" % kv for kv in prm.items()))
