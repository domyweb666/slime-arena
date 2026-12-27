class_name ResultSkin
extends RefCounted
## 結算「場上慶祝」與成就頁壓在深色底上的字與圖的顏色，照新介面（KitColors，2026-12-27 B 粗描邊卡通）。
## 結算右邊那塊米白面板上的字是深色的，直接用 KitColors.OUTLINE、KitColors.CARD_TEXT，不在這裡。

## 左右兩邊壓暗的顏色、壓在場地上的字的描邊。
var shade := Color(KitColors.PAGE_CORNER, 1.0)
## 贏的大字、一般的字、小標題、強調的字（成就名、沒贏時的那一句話）。
var win := KitColors.WHITE
var text := KitColors.WHITE
var head := KitColors.SUB_TEXT
var gold := KitColors.NUMBER
## 自己那塊名牌的字。
var own := KitColors.OWN_NAME
## 成就圖案亮著、還沒亮的顏色；沒亮的名字。
var icon_on := KitColors.OUTLINE
var icon_off := Color(KitColors.OUTLINE, 0.55)
var name_off := Color("a79fd6")

static var _current: ResultSkin


static func current() -> ResultSkin:
	if _current == null:
		_current = ResultSkin.new()
	return _current
