class_name TeamPalette
extends RefCounted
## 十個人的隊伍色：羽冠、圍巾、布片、肩甲下緣、頭像與 HUD 都用同一個。
## 挑過的：在沙地（約 d9b77e）上跳得出來，兩兩也分得開。第 0 個是玩家自己。
## 頭像是照這份顏色烘好的圖，改了顏色要重跑 scenes/debug/GladiatorBake.tscn。

const COLORS: Array[Color] = [
	Color("2ecc40"),  # 綠（自己）
	Color("d7191c"),  # 紅
	Color("1f5fe0"),  # 藍
	Color("ff7a00"),  # 橘
	Color("8e2fd0"),  # 紫
	Color("f7f4ee"),  # 白
	Color("26262e"),  # 黑
	Color("12c4cf"),  # 青
	Color("ff4fa8"),  # 桃紅
	Color("1d5c3a"),  # 墨綠
]
const AVATAR_PATH := "res://assets/gladiator_baked/avatar_%d.png"


static func player_color() -> Color:
	return COLORS[0]


static func ai_colors() -> Array[Color]:
	return COLORS.slice(1)


## 這個顏色的頭像；不是隊伍色就回 null。
static func avatar(color: Color) -> Texture2D:
	var index := COLORS.find(color)
	return load(AVATAR_PATH % index) as Texture2D if index >= 0 else null
