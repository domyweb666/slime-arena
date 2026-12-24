class_name ResultSkin
extends RefCounted
## 結算「場上慶祝」與成就頁自己的顏色。其他（按鈕、膠囊、字型）照舊問 UiStyle。底都壓暗，所以字一律是淺色。

## 左右兩邊壓暗的顏色。
var shade := Color("1d1009")
## 贏的大字、一般的字、小標題、強調的字（成就名）。
var win := Color("ffd98a")
var text := Color("fbeccb")
var head := Color("dcc096")
var gold := Color("ffd98a")
## 自己那塊名牌的字。
var own := Color("ffd98a")
## 進度條：滿的、底。
var bar := Color("d8912c")
var bar_back := Color("fbeccb", 0.2)
## 成就圖案亮著、還沒亮的顏色；沒亮的名字。
var icon_on := Color("4a2410")
var icon_off := Color("b79a74")
var name_off := Color("cbb38c")

static var _current: ResultSkin


static func current() -> ResultSkin:
	if _current == null:
		_current = ResultSkin.new()
	return _current
