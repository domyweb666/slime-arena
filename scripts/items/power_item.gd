class_name PowerItem
extends RefCounted
## 道具的種類表：每一種的名稱、顏色、一句話說明，以及「依擊殺排名抽道具」。
## 道具從問號箱抽，身上一次只能有一個，按道具鈕（或 Q）用掉，死亡清空。
## 實際效果寫在 ItemSlot（使用）、DamageSystem（護盾擋跳斬）、SlimeMine（地雷），這裡只是查表與抽籤。
## 抽籤權重在 GameConfig 的「道具」（item_weights_*），陣列順序跟 Type 一樣。

enum Type { SHIELD, SPRING, MINE, QUAKE, GROW }
## 抽道具時看的排名檔次。
enum Band { LEADING, MIDDLE, TRAILING }

const NAMES := {
	Type.SHIELD: "果凍護盾",
	Type.SPRING: "彈簧",
	Type.MINE: "黏液地雷",
	Type.QUAKE: "震地",
	Type.GROW: "變大",
}
## 道具鈕上的短名（兩個字，圓鈕裡排得下）。
const SHORT_NAMES := {
	Type.SHIELD: "護盾",
	Type.SPRING: "彈簧",
	Type.MINE: "地雷",
	Type.QUAKE: "震地",
	Type.GROW: "變大",
}
const COLORS := {
	Type.SHIELD: Color(0.45, 0.85, 1.0),
	Type.SPRING: Color(1.0, 0.95, 0.35),
	Type.MINE: Color(0.45, 1.0, 0.35),
	Type.QUAKE: Color(1.0, 0.6, 0.3),
	Type.GROW: Color(1.0, 0.4, 0.75),
}
## 平塗模式的顏色（道具鈕外圈、HUD 都用這組）。
const FLAT_COLORS := {
	Type.SHIELD: FlatPalette.TEAL,
	Type.SPRING: FlatPalette.AMBER,
	Type.MINE: FlatPalette.PURPLE,
	Type.QUAKE: FlatPalette.CRIMSON,
	Type.GROW: FlatPalette.PINK,
}
## 道具鈕上的圓形圖示（圓填滿整張圖）。用 Art.tex 拿，卡通圖不在會直接報錯。
const ICON_PATHS := {
	Type.SHIELD: "ui/item_shield.png",
	Type.SPRING: "ui/item_spring.png",
	Type.MINE: "ui/item_mine.png",
	Type.QUAKE: "ui/item_quake.png",
	Type.GROW: "ui/item_grow.png",
}
const DESCRIPTIONS := {
	Type.SHIELD: "擋下一次跳斬",
	Type.SPRING: "跳斬冷卻立刻好",
	Type.MINE: "踩到的人被黏住",
	Type.QUAKE: "把身邊的人震開",
	Type.GROW: "身體和攻擊圈變大",
}


static func all_types() -> Array[Type]:
	return [Type.SHIELD, Type.SPRING, Type.MINE, Type.QUAKE, Type.GROW]


static func display_name(type: Type) -> String:
	assert(NAMES.has(type), "沒有這種道具：%d" % type)
	return NAMES[type]


static func short_name(type: Type) -> String:
	assert(SHORT_NAMES.has(type), "沒有這種道具：%d" % type)
	return SHORT_NAMES[type]


static func color(type: Type) -> Color:
	assert(COLORS.has(type) and FLAT_COLORS.has(type), "沒有這種道具：%d" % type)
	var look := LookFx.current()
	if look != null:
		return look.item_colors[type]
	return FLAT_COLORS[type] if Art.is_flat() else COLORS[type]


static func icon(type: Type) -> Texture2D:
	assert(ICON_PATHS.has(type), "沒有這種道具：%d" % type)
	return Art.tex(ICON_PATHS[type])


static func description(type: Type) -> String:
	assert(DESCRIPTIONS.has(type), "沒有這種道具：%d" % type)
	return DESCRIPTIONS[type]


## 這個角色現在在哪一檔：分數（擊殺數，搶果凍是果凍數）最高＝領先、最低＝落後，其他（含大家同分）＝中段。
static func band_for(character: SlimeCharacter) -> Band:
	var most := -1
	var least := -1
	for node in character.get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		most = other.score() if most < 0 else maxi(most, other.score())
		least = other.score() if least < 0 else mini(least, other.score())
	if most == least:
		return Band.MIDDLE
	if character.score() == most:
		return Band.LEADING
	if character.score() == least:
		return Band.TRAILING
	return Band.MIDDLE


## 這一檔的權重陣列（順序跟 Type 一樣）。
static func weights_for(band: Band) -> Array[int]:
	var cfg := Cfg.data
	match band:
		Band.LEADING:
			return cfg.item_weights_leading
		Band.TRAILING:
			return cfg.item_weights_trailing
	return cfg.item_weights_middle


## 依這一檔的權重抽一個道具。權重表填錯（長度不對、有負數、全是 0）就大聲報錯，改抽中段那張表；
## 中段那張也壞掉就直接停（assert），不會默默給一個固定道具。
static func roll(band: Band) -> Type:
	var weights := weights_for(band)
	if not _weights_valid(weights):
		push_error("道具權重表填錯（第 %d 檔）：%s，要剛好 %d 個不是負數的整數、加起來大於 0" % [band, weights, all_types().size()])
		weights = Cfg.data.item_weights_middle
		assert(_weights_valid(weights), "道具權重表（中段）也填錯：%s" % [weights])
	var total := 0
	for weight in weights:
		total += weight
	var pick := randi_range(1, total)
	var types := all_types()
	for i in types.size():
		pick -= weights[i]
		if pick <= 0:
			return types[i]
	return types[types.size() - 1]


static func _weights_valid(weights: Array[int]) -> bool:
	if weights.size() != all_types().size():
		return false
	var total := 0
	for weight in weights:
		if weight < 0:
			return false
		total += weight
	return total > 0
