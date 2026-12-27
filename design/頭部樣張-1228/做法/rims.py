# 眼眶.json → 每個人的眼皮圈（Sculta 一行一隻眼），接在 hair.sculta 後面。
import json, os, sys
sys.stdout.reconfigure(encoding="utf8")
R = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "眼眶.json"), encoding="utf8"))
KEY = {"新兵": ("rookie", (.98, .60, .44)), "盾兵": ("shield", (.86, .44, .30)), "矛兵": ("spear", (.74, .42, .23)), "炸彈兵": ("bomber", (.80, .46, .28))}
for who, eyes in R.items():
    k, c = KEY[who]
    for s, (x, y, z, a, b, h, t) in zip("lr", eyes): print("face_%s__lid_%s = lid(%.4f, %.4f, %.4f, %.4f, %.4f, %.4f, %.1f, %d, 0.45, %.4f) | mat(\"skin\", color=(%.2f, %.2f, %.2f))" % (k, s, x, y, z, a, b, h, t, 1 if s == 'l' else -1, .0026 + a*.05, *c))
