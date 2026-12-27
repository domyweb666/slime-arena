class_name KitColors
extends RefCounted
## 新介面（B 粗描邊卡通，2026-12-27 多米選的）的顏色，全部寫在這一個檔。
## 數值照 .uiux/介面重做-2026-12-27/src/ 的 CSS 抄的；標「樣張沒有」的是照同一套自己配的。
## 別的檔要顏色就來這裡拿，缺什麼在這裡加，不要自己寫死。

## 色塊的顏色：每一種有「面」與「面下緣那條深色」。
enum Tone {
	## 這一頁最重要的那顆、可以拿走的東西。
	GREEN,
	## 標題、警告、還剩幾人。
	RED,
	## 跳斬。
	YELLOW,
	## 搖桿頭。
	BLUE,
	## 時間牌。
	NAVY,
	## 次要的按鈕、暫停鈕。上面放深色字。
	WHITE,
	## 牌的下半、面板。上面放深色字。
	CREAM,
	## 提示字的底、血條的槽。
	DARK,
	## 不能按。
	GRAY,
	## 道具鈕（樣張沒有）。
	PURPLE,
	## 招式鈕（樣張沒有）。
	TEAL,
}

## 所有東西共用的那一個深色描邊。
const OUTLINE := Color("1b1330")
const WHITE := Color("ffffff")

const FACE: Dictionary[Tone, Color] = {
	Tone.GREEN: Color("46d65a"),
	Tone.RED: Color("ff4a3d"),
	Tone.YELLOW: Color("ffc21a"),
	Tone.BLUE: Color("3aa0ff"),
	Tone.NAVY: Color("2f3fb5"),
	Tone.WHITE: Color("ffffff"),
	Tone.CREAM: Color("fff7e3"),
	Tone.DARK: Color("3a2f55"),
	Tone.GRAY: Color("8b97b4"),
	Tone.PURPLE: Color("a065ff"),
	Tone.TEAL: Color("27c4b8"),
}
const SHADE: Dictionary[Tone, Color] = {
	Tone.GREEN: Color("24a83f"),
	Tone.RED: Color("d42e2a"),
	Tone.YELLOW: Color("e88f00"),
	Tone.BLUE: Color("1f78d6"),
	Tone.NAVY: Color("2531a0"),
	Tone.WHITE: Color("d6d9ea"),
	Tone.CREAM: Color("e6d9b8"),
	Tone.DARK: Color("2a2140"),
	Tone.GRAY: Color("6c7896"),
	Tone.PURPLE: Color("7440d6"),
	Tone.TEAL: Color("16958f"),
}

## 牌子上的大數字（還剩 4 人的 4）、頭目的名字。
const NUMBER := Color("ffe24a")
## 跳斬還能跳幾次的格子：亮的那一面與下緣。
const PIP := Color("fff36b")
const PIP_SHADE := Color("ffc21a")
## 頭上的名字與血條：自己、對手、頭目。
const OWN_NAME := Color("a6ff9c")
const OWN_BAR := Color("46d65a")
const FOE_BAR := Color("ff4a3d")
const BOSS_BAR := Color("ff7a1a")
const BOSS_NAME := Color("ffe24a")
## 血條、格子的槽。
const SLOT := Color("3a2f55")
## 血條上緣那條亮邊、圓鈕左上的亮點。
const BAR_SHINE := Color(1.0, 1.0, 1.0, 0.35)
const BALL_SHINE := Color(1.0, 1.0, 1.0, 0.58)
## 深色底上次要的字（「手上的牌」）、警告的字（樣張沒有）、牌上的說明字。
const SUB_TEXT := Color("cfc8ff")
const DANGER_TEXT := Color("ff9a8c")
const CARD_TEXT := Color("51466f")
## 牌的上半：普通、稀有、傳說；放射線有多白。
const RARITY: Array[Color] = [Color("8b97b4"), Color("3a8dff"), Color("ffab12")]
const RARITY_RAYS: Array[float] = [0.13, 0.15, 0.28]
## 搖桿底盤：底、邊、裡面那圈白線；跳斬鈕外面那一圈的底與邊。
const STICK_FILL := Color(OUTLINE, 0.38)
const STICK_EDGE := Color(OUTLINE, 0.85)
const STICK_RING := Color(1.0, 1.0, 1.0, 0.28)
const AIM_FILL := Color(OUTLINE, 0.22)
const AIM_EDGE := Color(OUTLINE, 0.6)
## 冷卻中蓋在圓鈕上的那一塊。
const COOLDOWN := Color(OUTLINE, 0.62)
## 頁面底色：中間、四個角（蓋在場地上是半透明的）；沒有場地可以蓋時墊在最下面的顏色。
const PAGE_CENTER := Color(58.0 / 255.0, 44.0 / 255.0, 150.0 / 255.0, 0.72)
const PAGE_CORNER := Color(22.0 / 255.0, 14.0 / 255.0, 60.0 / 255.0, 0.9)
const PAGE_BASE := Color("28203c")
## 開始畫面蓋在場地上的那一層：比暫停、選牌淡很多，場地與站在上面的角色都還看得清楚（樣張沒有）。
const START_DIM := Color(22.0 / 255.0, 14.0 / 255.0, 60.0 / 255.0, 0.38)
## 開始畫面的遊戲名：面、下緣那條（樣張沒有，跟跳斬鈕同一個黃）。
const TITLE_FACE := Color("ffd21f")
const TITLE_SHADE := Color("f08a00")
## 輸入框選起來的字底下那一塊。
const FIELD_SELECTION := Color("9fd0ff")


static func face(tone: Tone) -> Color:
	return FACE[tone]


static func shade(tone: Tone) -> Color:
	return SHADE[tone]


## 這個顏色的色塊上，字用什麼顏色：白與米白上是深色字，其他是白字。
static func ink(tone: Tone) -> Color:
	return OUTLINE if is_light(tone) else WHITE


## 淺色的色塊（上面的字不描邊）。
static func is_light(tone: Tone) -> bool:
	return tone == Tone.WHITE or tone == Tone.CREAM
