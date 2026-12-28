"""四隻的身材表。"""
# leg 腿長幾倍；wide 肩膀往外幾公尺；arm 手臂（連手）放大幾倍；bulk 照骨頭加粗；skull 頭骨改形；skin 膚色；skirt 皮裙的顏色；moves 專屬招式從哪個舊模型來
CAST = {
    "hunter": dict(src="bomber", moves="foes/spear", leg=1.22, wide=.02, arm=1.08, skin="d99466", skirt="5d6a4a", size=1.27,
        bulk=dict(chest=1.04, spine=.94, hips=.95, upperarm=1.06, lowerarm=1.10, upperleg=.98, lowerleg=1.0)),
    "champion": dict(src="body", moves="foes/champion", leg=1.10, wide=.075, arm=1.12, skin="f0a878", skirt="c81e2c", size=1.36,
        bulk=dict(chest=1.18, spine=1.10, hips=1.08, upperarm=1.22, lowerarm=1.20, upperleg=1.20, lowerleg=1.20, foot=1.08, toes=1.08)),
    "crack": dict(src="shield", moves="gladiator/elite/crack", leg=.80, wide=.13, arm=1.26, skin="b08a72", skirt="4a403c", size=1.16,
        bulk=dict(chest=1.42, spine=1.30, hips=1.06, upperarm=1.30, lowerarm=1.36, hand=1.15, wrist=1.15, upperleg=1.12, lowerleg=1.15, foot=1.12, toes=1.12)),
    "triple": dict(src="recruit", moves="gladiator/elite/triple", leg=1.30, wide=-.02, arm=1.0, skin="a5683f", skirt="2f4fb0", size=1.08,
        bulk=dict(chest=.92, spine=.86, hips=.88, upperarm=.86, lowerarm=.92, upperleg=.84, lowerleg=.84)),
}
