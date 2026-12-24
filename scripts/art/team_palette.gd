class_name TeamPalette
extends RefCounted
## 十個人的隊伍色：羽冠、圍巾、布片、肩甲下緣、頭像與 HUD 都用同一個。
## 挑過的：兩兩之間、跟四個場地的沙色（9e654a、96684c、a4674e、a35d46）、青銅盔甲（a8662c、c98a45）、皮膚都分得開。
## 算出來的色差（CIEDE2000）：兩兩最少 23，跟沙色、青銅最少 18。橘色跟青銅只差 12，所以不用。
## 第 0 個是玩家自己，綠色系只有他用（墨綠在場上會跟他搞混，2026-12-25 換成淡紫）；菁英跟其他電腦一起照順序分後面九個。
## 頭像是照這份顏色烘好的圖，改了顏色要重跑 scenes/debug/GladiatorBake.tscn。

const COLORS: Array[Color] = [
	Color("2ecc40"),  # 綠（自己）
	Color("b00d3a"),  # 深紅
	Color("0a7ade"),  # 藍
	Color("efe02a"),  # 檸檬黃
	Color("7a2bd0"),  # 紫
	Color("f7f4ee"),  # 白
	Color("26262e"),  # 黑
	Color("12c4cf"),  # 青
	Color("ff4fb4"),  # 桃紅
	Color("b496ff"),  # 淡紫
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
