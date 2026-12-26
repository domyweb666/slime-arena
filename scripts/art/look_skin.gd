class_name LookSkin
extends RefCounted
## 整套介面的顏色、尺寸、圓角都寫在這一個檔：羅馬競技場，深色石板、鐵框、亮銅線、紅布、奶油色的字（2026-12-25 起只有這一套）。
## 別的檔案問 UiStyle.skin()，不要自己寫死顏色，缺什麼就在這裡加一個欄位。

const INK := Color("2a180e")
const WOOD := Color("5a3a22")
const BRONZE := Color("c48f48")
const CREAM := Color("fbeccb")

## 面板與牌子的底、厚度（陰影）、邊；邊寬、圓角、厚度往哪邊錯開多少。大面板另外一組。
var panel_fill := Color(WOOD, 0.94)
var panel_shade := INK
var panel_edge := BRONZE
var panel_border := 3
var panel_corner := 14
var panel_depth := Vector2(0.0, 5.0)
var big_border := 4
var big_corner := 22
var big_depth := Vector2(0.0, 8.0)
## 大面板的底：牌子有一點透明，後面壓暗過的大面板要實一點。
var big_fill := Color("4a2f1c")
## 面板上的字、次要的字、強調的字（標題、贏了）。
var text := CREAM
var text_sub := Color("dcc096")
var accent := Color("ffd98a")
var danger := Color("ff8a70")
var link := Color("9fd0f0")
## 小膠囊（時間下面那行、獎項）：底、字、警告字、強調字、圓角（999 是兩頭全圓）。
var chip_fill := Color("171420", 0.90)
var chip_text := CREAM
var chip_danger := Color("ff8a70")
var chip_accent := Color("ffd98a")
var chip_corner := 999
## 膠囊左右、上下的內距。
var chip_pad := Vector2(14.0, 2.0)
## 直接壓在場地上的字：本色與描邊色、描邊幾像素。
var field_text := CREAM
var field_halo := Color("1a1018")
var field_outline := 6
## 頭上身上的數字；右上角「幾殺／目標」怎麼寫。
var count_text := CREAM
var score_format := "%d／%d"
## 右上角的小圖跟數字隔多遠。
var score_icon_gap := 6
## 按鈕：底、厚度、邊、字。主要（紅布）、次要、選到的（也是排名板自己那列）、道具。
var primary := Color("b0301f")
var primary_shade := Color("5c1710")
var primary_edge := Color("e2b05c")
var primary_text := CREAM
var secondary := Color("7b5230")
var secondary_shade := Color("38210f")
var secondary_edge := Color("a07840")
var secondary_text := CREAM
var own := Color("6c7f34")
var own_shade := Color("38441a")
var own_edge := Color("e2b05c")
var own_text := CREAM
var item := Color("6a4a7c")
var item_shade := Color("38264a")
var item_edge := BRONZE
var item_text := FlatPalette.CREAM
## 招式鈕。
var skill := Color("2f6b78")
var skill_shade := Color("153540")
var skill_edge := BRONZE
var skill_text := CREAM
## 排名板自己那一列的底、字、圓角。
var row_fill := Color("8a6a2c")
var row_text := Color("fff6dc")
var row_corner := 8
## 長方按鈕的邊寬、圓角、厚度。
var button_border := 3
var button_corner := 14
var button_depth := Vector2(0.0, 5.0)
## 圓形按鈕：邊寬、厚度往哪邊錯開多少。
var round_border := 3.0
var round_depth := Vector2(0.0, 6.0)
## 搖桿頭的厚度往哪邊錯開多少。
var knob_depth := Vector2(0.0, 6.0)
## 平常（手指沒壓著）的透明度：搖桿頭、搖桿底盤（乘上去）、有道具時的道具鈕、沒道具時的道具鈕。
var knob_idle_alpha := 0.8
var stick_idle_scale := 0.75
var item_held_alpha := 0.9
var item_empty_alpha := 0.65
## 頭上血條：底、自己的、敵人的；自己名字上方小箭頭的顏色。
var bar_back := Color(INK, 0.9)
var bar_own := FlatPalette.FOOT_PLAYER_FILL
var bar_enemy := FlatPalette.FX_RED
var own_arrow := FlatPalette.CREAM
var own_arrow_halo := INK
## 縮圈、必殺球那類提示的字（膠囊上）；「暈」與傷害數字。
var chip_zone := Color("d9c2ff")
var pop_text := FlatPalette.AMBER_LIGHT
## 搖桿底盤與搖桿頭。
var stick_fill := Color(INK, 0.34)
var stick_edge := Color(BRONZE, 0.8)
var stick_edge_width := 4.0
var knob := Color("a9763a")
var knob_shade := Color("4e3014")
var knob_edge := INK
## 選單後面壓暗的那層。
var dim := Color(INK, 0.66)
var start_dim := Color(INK, 0.5)
## 輸入框的底。
var field_fill := Color("f0dcb0")

static var _rome: LookSkin


static func rome() -> LookSkin:
	if _rome == null:
		_rome = LookSkin.new()
	return _rome
