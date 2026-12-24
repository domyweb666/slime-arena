class_name LookSkin
extends RefCounted
## 整體風格的資料（2026-12-24 多米要能切換著玩）：原本、水燈夜、木版畫、果凍玩具，每個風格的顏色、尺寸、字型都寫在這一個檔。
## 現在用哪一個問 Art.skin()（只有平塗舊場景能換；卡通、新場景一律是「原本」）。
## 別的檔案不要自己判斷是哪個風格再寫死顏色，缺什麼就在這裡加一個欄位。
## 數值照設計稿 .uiux/風格與結算-2026-12-24/ 的 battle.py（場景、角色）與 boards.py 的 SKIN（介面）。
## 「原本」的欄位預設值就是原本的顏色，一個像素都不能變。

const CLASSIC := &"classic"
const NIGHT := &"night"
const WOOD := &"wood"
const GUMMY := &"gummy"
## 開始畫面按一下換下一個的順序，也是命令列認得的值。
const ORDER: Array[StringName] = [NIGHT, WOOD, GUMMY, CLASSIC]
## 圓體與明體（tools/font/make_look_fonts.py 做的），字集與上下高度跟原本那一份一樣。
const ROUND_FONT := "res://assets/fonts/SlimeRoundTC-Bold.otf"
const SERIF_FONT := "res://assets/fonts/NotoSerifTC-Black-subset.ttf"
const LABELS: Dictionary[StringName, String] = {
	NIGHT: "水燈夜",
	WOOD: "木版畫",
	GUMMY: "果凍玩具",
	CLASSIC: "原本",
}

var id := CLASSIC
var label := "原本"

# ---- 介面（UiStyle 拿） ----
## 整套介面的字型；空的就是專案原本那一份。
var font_path := ""
## 整套字再加粗多少（FontVariation 的 embolden，0 = 照字型原本的）。
var font_embolden := 0.0
## 面板與牌子的底、厚度（陰影）、邊；邊寬、圓角、厚度往哪邊錯開多少。大面板另外一組。
var panel_fill := FlatPalette.WALL
var panel_shade := Color("a08662")
var panel_edge := FlatPalette.INK
var panel_border := 3
var panel_corner := 14
var panel_depth := Vector2(0.0, 5.0)
var big_border := 4
var big_corner := 22
var big_depth := Vector2(0.0, 8.0)
## 大面板的底（不給就跟牌子一樣）：夜的牌子是半透明的，後面壓暗過的大面板要實一點。
var big_fill := FlatPalette.WALL
## 面板上的字、次要的字、強調的字（標題、贏了）。
var text := FlatPalette.INK
var text_sub := FlatPalette.INK
var accent := FlatPalette.AMBER
var danger := FlatPalette.CRIMSON
var link := Color("285cc4")
## 小膠囊（時間下面那行、獎項）：底、字、警告字、強調字、圓角（999 是兩頭全圓）。
var chip_fill := FlatPalette.INK
var chip_text := FlatPalette.CREAM
var chip_danger := Color("e86a73")
var chip_accent := Color("ffd541")
var chip_corner := 999
## 膠囊左右、上下的內距。
var chip_pad := Vector2(14.0, 2.0)
## 直接壓在場地上的字：本色與描邊色、描邊幾像素。
var field_text := Color.WHITE
var field_halo := Color.BLACK
var field_outline := 6
## 頭上身上幾顆的數字；右上角「幾顆／目標」怎麼寫。
var count_text := FlatPalette.CREAM
var score_format := "%d／%d"
## 右上角的小圖跟數字隔多遠。
var score_icon_gap := 6
## 按鈕：底、厚度、邊、字。主要（琥珀）、次要、選到的（也是排名板自己那列）、道具。
var primary := FlatPalette.AMBER
var primary_shade := Color("fa6a0a")
var primary_edge := FlatPalette.INK
var primary_text := FlatPalette.INK
var secondary := FlatPalette.WALL
var secondary_shade := Color("a08662")
var secondary_edge := FlatPalette.INK
var secondary_text := FlatPalette.INK
var own := Color("59c135")
var own_shade := Color("14a02e")
var own_edge := FlatPalette.INK
var own_text := FlatPalette.INK
var item := FlatPalette.PURPLE
var item_shade := Color("403353")
var item_edge := FlatPalette.INK
var item_text := FlatPalette.CREAM
## 排名板自己那一列的底、字、圓角。
var row_fill := Color("59c135")
var row_text := FlatPalette.INK
var row_corner := 8
## 長方按鈕的邊寬、圓角、厚度。
var button_border := 3
var button_corner := 14
var button_depth := Vector2(0.0, 5.0)
## 圓形按鈕：邊寬、厚度往哪邊錯開多少、外面一圈光（夜）；光是透明的就不畫。
var round_border := 3.0
var round_depth := Vector2(0.0, 6.0)
var round_glow := Color(0.0, 0.0, 0.0, 0.0)
## 跳斬鈕、道具鈕面上靠邊的一彎（半徑 71 的按鈕有多厚）：往下的是暗的（厚度色），往上的是亮的（反光）；零就沒有。
var round_inset := Vector2.ZERO
## 搖桿頭的厚度往哪邊錯開多少。
var knob_depth := Vector2(0.0, 6.0)
## 平常（手指沒壓著）的透明度：搖桿頭、搖桿底盤（乘上去）、有道具時的道具鈕、沒道具時的道具鈕。
var knob_idle_alpha := 0.8
var stick_idle_scale := 0.75
var item_held_alpha := 0.9
var item_empty_alpha := 0.65
## 暫停鈕：圓的，還是跟牌子一樣的方塊。
var pause_round := true
## 跳斬鈕：平常放大成一顆大按鈕、上面畫跳躍箭頭加字，按住拉開時才縮回搖桿頭的大小。
var jump_big := false
## 頭上血條：底、自己的、敵人的；自己名字上方小箭頭的顏色。
var bar_back := Color(FlatPalette.INK, 0.9)
var bar_own := FlatPalette.FOOT_PLAYER_FILL
var bar_enemy := FlatPalette.FX_RED
## 血條的圓角（0 = 方的）。
var bar_corner := 0
var own_arrow := FlatPalette.CREAM
var own_arrow_halo := FlatPalette.INK
## 縮圈、必殺球那類提示的字（膠囊上）；「暈」與傷害數字；「隱身」。
var chip_zone := FlatPalette.PINK
var pop_text := FlatPalette.AMBER_LIGHT
var stealth_text := FlatPalette.FOOT_PLAYER_EDGE
## 搖桿底盤與搖桿頭。
var stick_fill := Color(FlatPalette.INK, 0.28)
var stick_edge := Color(FlatPalette.CREAM, 0.7)
var stick_edge_width := 4.0
var knob := FlatPalette.WALL_MID
var knob_shade := Color("a08662")
var knob_edge := FlatPalette.INK
## 選單後面壓暗的那層。
var dim := Color(FlatPalette.INK, 0.6)
var start_dim := Color(FlatPalette.INK, 0.55)
## 開始畫面大標題的字、描邊。
var title := FlatPalette.AMBER
var title_halo := FlatPalette.INK
## 標題後面的史萊姆比字的中心高多少。
var title_slime_lift := 92.0
## 輸入框的底。
var field_fill := FlatPalette.CREAM

static var _skins: Dictionary[StringName, LookSkin] = {}
static var _rome: LookSkin


static func of(which: StringName) -> LookSkin:
	if _skins.has(which):
		return _skins[which]
	assert(ORDER.has(which), "不認得的整體風格：%s" % which)
	var skin := LookSkin.new()
	skin.id = which
	skin.label = LABELS[which]
	match which:
		NIGHT:
			skin._setup_night()
		WOOD:
			skin._setup_wood()
		GUMMY:
			skin._setup_gummy()
	_skins[which] = skin
	return skin


## 整套介面現在一律用羅馬這一套（2026-12-24）：深色木頭底、青銅邊、紅布、奶油色的字。
## 不跟著整體風格換，也不在 ORDER 裡：場地與特效照舊問 Art.skin()，介面問 UiStyle.skin()。
static func rome() -> LookSkin:
	if _rome != null:
		return _rome
	_rome = LookSkin.new()
	_rome.id = &"rome"
	_rome.label = "羅馬"
	_rome._setup_rome()
	return _rome


func _setup_rome() -> void:
	var ink := Color("2a180e")
	var wood := Color("5a3a22")
	var bronze := Color("c48f48")
	var cream := Color("fbeccb")
	panel_fill = Color(wood, 0.94)
	panel_shade = ink
	panel_edge = bronze
	big_fill = Color("4a2f1c")
	text = cream
	text_sub = Color("dcc096")
	accent = Color("ffd98a")
	danger = Color("ff8a70")
	link = Color("9fd0f0")
	chip_fill = Color(ink, 0.88)
	chip_text = cream
	chip_danger = Color("ff8a70")
	chip_accent = Color("ffd98a")
	chip_zone = Color("ffc48a")
	field_text = cream
	field_halo = ink
	count_text = cream
	primary = Color("b0301f")
	primary_shade = Color("5c1710")
	primary_edge = Color("e2b05c")
	primary_text = cream
	secondary = Color("7b5230")
	secondary_shade = Color("38210f")
	secondary_edge = Color("a07840")
	secondary_text = cream
	own = Color("6c7f34")
	own_shade = Color("38441a")
	own_edge = Color("e2b05c")
	own_text = cream
	item = Color("6a4a7c")
	item_shade = Color("38264a")
	item_edge = bronze
	row_fill = Color("8a6a2c")
	row_text = Color("fff6dc")
	bar_back = Color(ink, 0.9)
	own_arrow_halo = ink
	stick_fill = Color(ink, 0.34)
	stick_edge = Color(bronze, 0.8)
	knob = Color("a9763a")
	knob_shade = Color("4e3014")
	knob_edge = ink
	dim = Color(ink, 0.66)
	start_dim = Color(ink, 0.5)
	title = Color("ffd98a")
	title_halo = ink
	field_fill = Color("f0dcb0")


func is_classic() -> bool:
	return id == CLASSIC


## 水燈夜：深藍半透明的牌子、淡藍細邊，按鈕像亮著的燈。
func _setup_night() -> void:
	font_path = ROUND_FONT
	font_embolden = 0.3
	var ink := Color("0b1330")
	chip_pad = Vector2(18.0, 2.0)
	count_text = Color.WHITE
	score_format = "%d / %d"
	score_icon_gap = 9
	knob_idle_alpha = 1.0
	stick_idle_scale = 1.0
	item_held_alpha = 1.0
	item_empty_alpha = 0.8
	title_slime_lift = 119.0
	round_inset = Vector2(0.0, 10.0)
	knob_depth = Vector2.ZERO
	bar_corner = 5
	pause_round = false
	jump_big = true
	bar_back = Color(ink, 0.9)
	bar_own = Color("7be05a")
	bar_enemy = Color("ff5a68")
	own_arrow = Color("e9ffb0")
	own_arrow_halo = ink
	chip_zone = Color("ff9ec4")
	pop_text = Color("ffe28a")
	stealth_text = Color("d8ff9a")
	panel_fill = Color("0d1434", 0.86)
	panel_shade = Color(ink, 0.0)
	panel_edge = Color("96afff", 0.34)
	panel_border = 2
	panel_corner = 18
	panel_depth = Vector2.ZERO
	big_fill = Color("0d1434", 0.94)
	big_border = 2
	big_corner = 28
	big_depth = Vector2.ZERO
	text = Color("f3f5ff")
	text_sub = Color("b9c4f2")
	accent = Color("ffc76b")
	danger = Color("ff8a95")
	link = Color("8fc4ff")
	chip_fill = Color("0d1434", 0.86)
	chip_text = Color("ffde95")
	chip_danger = Color("ff8a95")
	chip_accent = Color("ffde95")
	field_text = Color.WHITE
	field_halo = ink
	field_outline = 8
	primary = Color("ffb43d")
	primary_shade = Color("e98422")
	primary_edge = Color("ffe8ae")
	primary_text = Color("3a1a08")
	secondary = Color("26316c")
	secondary_shade = Color("151d47")
	secondary_edge = Color("becdff", 0.6)
	secondary_text = text
	own = Color("3f8a45")
	own_shade = Color("235a33")
	own_edge = Color("d8ff9a")
	own_text = Color("f4ffe0")
	item = Color("6c55d9")
	item_shade = Color("4a36ac")
	item_edge = Color("b9a8ff")
	item_text = Color.WHITE
	row_fill = Color("7be05a", 0.26)
	row_text = Color("e9ffb0")
	row_corner = 12
	button_border = 3
	button_corner = 22
	button_depth = Vector2(0.0, 4.0)
	round_border = 4.0
	round_depth = Vector2.ZERO
	round_glow = Color("ffa03c", 0.5)
	stick_fill = Color("141e4a", 0.5)
	stick_edge = Color("becdff", 0.55)
	knob = Color("c9d4ff")
	knob_shade = Color("8f9cd8")
	knob_edge = Color("f3f5ff")
	dim = Color("050a20", 0.66)
	start_dim = Color("050a20", 0.42)
	title = Color("ffc23d")
	title_halo = ink
	field_fill = Color("26316c")


## 木版畫：米紙底、粗墨線、往右下錯開的墨塊，明體字。
func _setup_wood() -> void:
	font_path = SERIF_FONT
	var ink := Color("1b2238")
	chip_pad = Vector2(18.0, 2.0)
	count_text = Color("f9efd8")
	score_format = "%d / %d"
	score_icon_gap = 9
	knob_idle_alpha = 1.0
	stick_idle_scale = 1.0
	item_held_alpha = 1.0
	item_empty_alpha = 0.8
	title_slime_lift = 119.0
	knob_depth = Vector2.ZERO
	var paper := Color("f2e4c4")
	var red := Color("c6503a")
	pause_round = false
	jump_big = true
	bar_back = ink
	bar_own = Color("8db33a")
	bar_enemy = Color("db4b32")
	own_arrow = paper
	own_arrow_halo = ink
	chip_zone = Color("f4a583")
	pop_text = Color("fbe59b")
	stealth_text = Color("d3de8c")
	panel_fill = paper
	panel_shade = ink
	panel_edge = ink
	panel_border = 4
	panel_corner = 4
	panel_depth = Vector2(5.0, 6.0)
	big_fill = paper
	big_border = 5
	big_corner = 6
	big_depth = Vector2(7.0, 9.0)
	text = ink
	text_sub = Color("4a4a58")
	accent = red
	danger = Color("b3301f")
	link = Color("24508b")
	chip_fill = ink
	chip_text = paper
	chip_danger = Color("f4a583")
	chip_accent = Color("fbe59b")
	chip_corner = 3
	field_text = Color("f9efd8")
	field_halo = ink
	field_outline = 8
	primary = red
	primary_shade = ink
	primary_edge = ink
	primary_text = Color("f9efd8")
	secondary = Color("ebd9b1")
	secondary_shade = ink
	secondary_edge = ink
	secondary_text = ink
	own = Color("8db33a")
	own_shade = ink
	own_edge = ink
	own_text = ink
	item = Color("24508b")
	item_shade = ink
	item_edge = ink
	item_text = paper
	row_fill = red
	row_text = Color("f9efd8")
	row_corner = 8
	button_border = 4
	button_corner = 5
	button_depth = Vector2(5.0, 6.0)
	round_border = 5.0
	round_depth = Vector2(5.0, 7.0)
	stick_fill = Color(ink, 0.35)
	stick_edge = paper
	stick_edge_width = 5.0
	knob = paper
	knob_shade = ink
	knob_edge = ink
	dim = Color(ink, 0.6)
	start_dim = Color(ink, 0.34)
	title = Color("efb935")
	title_halo = ink
	field_fill = Color("f9efd8")


## 果凍玩具：白底、大圓角、淡紫的厚度，按鈕是白邊的糖果。
func _setup_gummy() -> void:
	font_path = ROUND_FONT
	font_embolden = 0.3
	var ink := Color("3a2a5c")
	chip_pad = Vector2(18.0, 2.0)
	count_text = Color.WHITE
	score_format = "%d / %d"
	score_icon_gap = 9
	knob_idle_alpha = 1.0
	stick_idle_scale = 1.0
	item_held_alpha = 1.0
	item_empty_alpha = 0.8
	title_slime_lift = 119.0
	round_inset = Vector2(0.0, -10.0)
	bar_corner = 5
	var lilac := Color("c9a7cf")
	pause_round = false
	jump_big = true
	bar_back = ink
	bar_own = Color("7ed321")
	bar_enemy = Color("ff5470")
	own_arrow = Color.WHITE
	own_arrow_halo = ink
	chip_zone = Color("ffb4d2")
	pop_text = Color("ffe14a")
	stealth_text = Color("e6ff9e")
	panel_fill = Color.WHITE
	panel_shade = lilac
	panel_edge = Color(1.0, 1.0, 1.0, 0.0)
	panel_border = 0
	panel_corner = 24
	panel_depth = Vector2(0.0, 6.0)
	big_fill = Color.WHITE
	big_border = 0
	big_corner = 34
	big_depth = Vector2(0.0, 10.0)
	text = ink
	text_sub = Color("6a5889")
	accent = Color("ff5470")
	danger = Color("d3134a")
	link = Color("1c5fcc")
	chip_fill = ink
	chip_text = Color.WHITE
	chip_danger = Color("ff9cab")
	chip_accent = Color("ffe14a")
	field_text = Color.WHITE
	field_halo = ink
	field_outline = 8
	primary = Color("ff5470")
	primary_shade = Color("b9274a")
	primary_edge = Color.WHITE
	primary_text = Color.WHITE
	secondary = Color("f3eaff")
	secondary_shade = lilac
	secondary_edge = Color.WHITE
	secondary_text = ink
	own = Color("5ab01a")
	own_shade = Color("3a7d0c")
	own_edge = Color.WHITE
	own_text = Color.WHITE
	item = Color("7d45e0")
	item_shade = Color("4f229f")
	item_edge = Color.WHITE
	item_text = Color.WHITE
	row_fill = Color("5ab01a")
	row_text = Color.WHITE
	row_corner = 12
	button_border = 4
	button_corner = 26
	button_depth = Vector2(0.0, 7.0)
	round_border = 6.0
	round_depth = Vector2(0.0, 7.0)
	stick_fill = Color(ink, 0.22)
	stick_edge = Color(1.0, 1.0, 1.0, 0.85)
	stick_edge_width = 6.0
	knob = Color.WHITE
	knob_shade = lilac
	knob_edge = Color.WHITE
	dim = Color(ink, 0.55)
	start_dim = Color(ink, 0.26)
	title = Color("ffc524")
	title_halo = ink
	field_fill = Color("f3eaff")
