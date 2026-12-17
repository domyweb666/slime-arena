# 第三版畫風（平塗）色票：多米 2026-12-17 選 C 陶土庭院並微調。規格在 docs/畫風規格-第三版.md。
# 每組都是 (本色, 暗面, 亮面)。所有 draw_flat_*.py 都從這裡拿顏色，不要自己另外調色。
INK = "2D1F25"      # 描邊、臉、所有深色線
CREAM = "FFF2DC"    # 字、反光點、書頁

FLOOR = ("B5785A", "8F5A44", "CC926F")
FLOOR_VAR = "A86E53"            # 地板變化色：四成石板用它
GRASS = ("23806F", "175C52", "3BA28B")
LEAF_BRIGHT = ("45C29E", "23806F", "9AE8CF")  # 亮葉：每叢一兩片
WALL = ("C2A781", "9E845F", "D8C19B")
OUT = ("1E3A4C", "142A38")      # 場外：本色、暗面（場外不搶戲，只有兩階）
AMBER = ("F5A13B", "C2672A", "FFCC80")
PURPLE = ("9C6BE0", "6D45AE", "C8A2F6")

# 技能書與道具的識別色（只用在書封、道具圖示，不用在地形）
TEAL = ("3E9BC2", "2B6E99", "8FD0EE")
CRIMSON = ("C23B52", "8A2840", "EE8F9C")
PINK = ("E36AAE", "A8457F", "F7B3D8")

# 角色色（固定，不能改）
SLIME_GREEN = ("5CDB75", "2E9E5B", "B4F2B0")
SLIME_RED = ("F56166", "B8384F", "FFB3AE")
SLIME_BLUE = ("5C9EFA", "3461C4", "B5D6FF")
SLIME_YELLOW = ("FACC47", "D68A22", "FFECA3")
HEART = SLIME_RED

SHADOW_ALPHA = 0.22  # 平的影子：描邊色、這個透明度、硬邊
