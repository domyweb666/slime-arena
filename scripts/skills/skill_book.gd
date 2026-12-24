class_name SkillBook
extends RefCounted
## 技能書的種類表：每一本的名稱、顏色、一句話說明。
## 技能書是被動效果：撿到就改變你的跳斬，死亡清空。
## 實際效果寫在 JumpSlash（瞬發、二段、連鎖）與 DamageSystem（震盪、致命），這裡只是查表。

enum Type { INSTANT, DOUBLE, SHOCK, LETHAL, CHAIN }

const NAMES := {
	Type.INSTANT: "瞬發跳斬",
	Type.DOUBLE: "二段跳斬",
	Type.SHOCK: "震盪跳斬",
	Type.LETHAL: "致命跳斬",
	Type.CHAIN: "連鎖跳斬",
}
const COLORS := {
	Type.INSTANT: Color(0.3, 0.9, 1.0),
	Type.DOUBLE: Color(1.0, 0.62, 0.2),
	Type.SHOCK: Color(0.72, 0.52, 1.0),
	Type.LETHAL: Color(1.0, 0.2, 0.28),
	Type.CHAIN: Color(1.0, 0.55, 0.85),
}
## 平塗模式的顏色（書皮、地上的圈、HUD 書名字色都用這組）。
const FLAT_COLORS := {
	Type.INSTANT: FlatPalette.TEAL,
	Type.DOUBLE: FlatPalette.AMBER,
	Type.SHOCK: FlatPalette.PURPLE,
	Type.LETHAL: FlatPalette.CRIMSON,
	Type.CHAIN: FlatPalette.PINK,
}
## HUD 書單每一行左邊的小書圖示。用 Art.tex 拿，卡通圖不在會直接報錯。
const ICON_PATHS := {
	Type.INSTANT: "ui/icon_book_instant.png",
	Type.DOUBLE: "ui/icon_book_double.png",
	Type.SHOCK: "ui/icon_book_shock.png",
	Type.LETHAL: "ui/icon_book_lethal.png",
	Type.CHAIN: "ui/icon_book_chain.png",
}
const DESCRIPTIONS := {
	Type.INSTANT: "跳斬幾乎瞬間落地",
	Type.DOUBLE: "一次冷卻可以跳兩下",
	Type.SHOCK: "打中的人落地後暈住",
	Type.LETHAL: "打中必殺",
	Type.CHAIN: "擊殺後馬上再跳一次",
}
const LETHAL_SINGLE_USE_NOTE := "，只能用一次"


static func all_types() -> Array[Type]:
	return [Type.INSTANT, Type.DOUBLE, Type.SHOCK, Type.LETHAL, Type.CHAIN]


static func display_name(type: Type) -> String:
	assert(NAMES.has(type), "沒有這種技能書：%d" % type)
	return NAMES[type]


static func color(type: Type) -> Color:
	assert(COLORS.has(type) and FLAT_COLORS.has(type), "沒有這種技能書：%d" % type)
	var look := LookFx.current()
	if look != null:
		return look.book_colors[type]
	return FLAT_COLORS[type] if Art.is_flat() else COLORS[type]


static func icon(type: Type) -> Texture2D:
	assert(ICON_PATHS.has(type), "沒有這種技能書：%d" % type)
	return Art.tex(ICON_PATHS[type])


## 一句話說明（HUD 撿到時顯示在橫幅上，太長會壓到兩邊的資訊，控制在十個字內）。
static func description(type: Type) -> String:
	assert(DESCRIPTIONS.has(type), "沒有這種技能書：%d" % type)
	var text: String = DESCRIPTIONS[type]
	if type == Type.LETHAL and Cfg.data.lethal_book_single_use:
		text += LETHAL_SINGLE_USE_NOTE
	return text
