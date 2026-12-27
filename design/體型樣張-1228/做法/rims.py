# 骨架.json 裡的眼眶 → 每個人的眼皮圈（Sculta 一行一隻眼），接在 gear.sculta 後面。
import json, os, sys
sys.stdout.reconfigure(encoding="utf8")
R = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "骨架.json"), encoding="utf8")); KEY = {"大塊頭": "big", "瘦猴": "monkey", "瘋牛": "bull"}
for who, k in KEY.items():
    for s, (x, y, z, a, b, h, t) in zip("lr", R[who]["眼眶"]): print("face_%s_lid__%s = lid(%.4f, %.4f, %.4f, %.4f, %.4f, %.4f, %.1f, %d, 0.45, %.4f) | mat(\"skin\", color=(%.2f, %.2f, %.2f))" % (k, s, x, y, z, a, b, h, t, 1 if s == 'l' else -1, .0026 + a*.05, *R[who]["膚色"]))
