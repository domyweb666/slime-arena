class_name ResultSkin
extends RefCounted
## 結算「場上慶祝」與成就頁自己的顏色，四個整體風格各一組。其他（按鈕、膠囊、字型）照舊問 UiStyle。
## 水燈夜照設計稿 .uiux/風格與結算-2026-12-24/results.py；另外三個照各自風格的色票配，底都壓暗，所以字一律是淺色。

## 左右兩邊壓暗的顏色。
var shade := Color("0a1030")
## 贏的大字、一般的字、小標題、強調的字（成就名、「再 N 顆」）。
var win := Color("ffe9a8")
var text := Color("f3f5ff")
var head := Color("c3cdf6")
var gold := Color("ffde95")
## 自己那塊名牌的字。
var own := Color("e9ffb0")
## 進度條：滿的、底。
var bar := Color("ffb43d")
var bar_back := Color("96aaff", 0.26)
## 成就圖案亮著、還沒亮的顏色；沒亮的名字；亮著的底座後面一團光（透明就沒有）。
var icon_on := Color("5a1f12")
var icon_off := Color("8e9ad8")
var name_off := Color("a9b4e6")
var glow := Color("ffa03c", 0.5)

static var _skins: Dictionary[StringName, ResultSkin] = {}


static func current() -> ResultSkin:
	var id := UiStyle.skin().id
	if _skins.has(id):
		return _skins[id]
	var skin := ResultSkin.new()
	match id:
		&"rome":
			skin.shade = Color("1d1009")
			skin.win = Color("ffd98a")
			skin.text = Color("fbeccb")
			skin.head = Color("dcc096")
			skin.gold = Color("ffd98a")
			skin.own = Color("ffd98a")
			skin.bar = Color("d8912c")
			skin.bar_back = Color("fbeccb", 0.2)
			skin.icon_on = Color("4a2410")
			skin.icon_off = Color("b79a74")
			skin.name_off = Color("cbb38c")
			skin.glow = Color.TRANSPARENT
		LookSkin.WOOD:
			skin.shade = Color("1b2238")
			skin.win = Color("fbe59b")
			skin.text = Color("f9efd8")
			skin.head = Color("e6d3a8")
			skin.gold = Color("fbe59b")
			skin.own = Color("d3de8c")
			skin.bar = Color("db4b32")
			skin.bar_back = Color("f2e4c4", 0.3)
			skin.icon_on = Color("b23a28")
			skin.icon_off = Color("f2e4c4", 0.55)
			skin.name_off = Color("e6d3a8", 0.8)
			skin.glow = Color.TRANSPARENT
		LookSkin.GUMMY:
			skin.shade = Color("3a2a5c")
			skin.win = Color("ffe14a")
			skin.text = Color.WHITE
			skin.head = Color("eadcff")
			skin.gold = Color("ffe14a")
			skin.own = Color("e6ff9e")
			skin.bar = Color("ff5470")
			skin.bar_back = Color(1.0, 1.0, 1.0, 0.3)
			skin.icon_on = Color("5b2b10")
			skin.icon_off = Color(1.0, 1.0, 1.0, 0.72)
			skin.name_off = Color("e2f4ff")
			skin.glow = Color.TRANSPARENT
		LookSkin.CLASSIC:
			skin.shade = FlatPalette.INK
			skin.win = Color("ffd541")
			skin.text = FlatPalette.CREAM
			skin.head = Color("dae0ea")
			skin.gold = Color("ffd541")
			skin.own = Color("9cdb43")
			skin.bar = FlatPalette.AMBER
			skin.bar_back = Color(FlatPalette.CREAM, 0.25)
			skin.icon_on = FlatPalette.INK
			skin.icon_off = Color("b3b9d1")
			skin.name_off = Color("b3b9d1")
			skin.glow = Color.TRANSPARENT
	_skins[id] = skin
	return skin
