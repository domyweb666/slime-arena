class_name KitCard
extends Control
## 新介面的牌框：上半是稀有度的顏色加放射線，放圖；下半米白，放名字與一兩行說明。左上、右上各一個小標籤。
## 用 Kit.card() 建。圖放進 art（一個空的 Control，加進去的東西設成鋪滿它）。
## selected = true 外面多一圈亮邊並放大一點；dimmed = true 變暗（沒選到的另外幾張）。大小固定，含底下的厚度。
## 只管長相，不收手指：要能點就外面自己疊按鈕或接 gui_input。

## 整張牌（不含底下的厚度）、上半多高。照樣張 500×650、上半 356。
const CARD_SIZE := Vector2(308.0, 400.0)
const HERO_HEIGHT := 219.0
const RADIUS := 24.6
const BORDER := 4.9
const DEPTH := 9.8
## 選到的：外面的亮邊、亮邊外的深色邊、放大幾倍；沒選到的暗多少。
const RING := 6.2
const RING_EDGE := 4.9
const SELECTED_SCALE := 1.08
const DIM := Color(0.8, 0.8, 0.8)
## 標籤：離上半的邊多遠、多高、字多大。
const TAG_INSET := 9.8
const TAG_HEIGHT := 30.8
const TAG_FONT_SIZE := 17
## 圖那一格離上半的上、左右、下多遠。
const ART_TOP := 39.4
const ART_SIDE := 21.0
const ART_BOTTOM := 8.6
## 名字、說明：字多大、上面空多少、說明的顏色與左右留多少。
const NAME_FONT_SIZE := 42
const NAME_GAP := 6.0
const LINE_FONT_SIZE := 22
const LINE_GAP := 2.0
const LINE_SIDE := 18.0
## 放射線：幾道、中心在上半的哪裡。
const RAYS := 18
const RAY_CENTER := Vector2(0.5, 0.62)

## 放圖的那一格。
var art: Control
## 圖要不要鋪滿整個上半塊（預設只占標籤下面中間那一格）。鋪滿時標籤疊在圖上面。要在放進場景樹之前設。
var art_fills_hero := false
var rarity := 0
var selected := false:
	set(value):
		selected = value
		_restyle()
var dimmed := false:
	set(value):
		dimmed = value
		modulate = DIM if value else Color.WHITE

var _box: KitBox
var _hero := StyleBoxFlat.new()
var _rays: Array[PackedVector2Array] = []
var _name: Label
var _line: Label
var _rarity_tag: Label
var _school_tag: Label


static func make(card_rarity: int, title: String, line: String, rarity_text: String, school_text: String) -> KitCard:
	var made := KitCard.new()
	made.rarity = clampi(card_rarity, 0, KitColors.RARITY.size() - 1)
	made._build(title, line, rarity_text, school_text)
	return made


## 換說明那幾行的字級（預設 LINE_FONT_SIZE）：一行剛好多出一兩個點、會被拆成兩行時用。
func set_line_font_size(font_size: int) -> void:
	_line.add_theme_font_size_override(&"font_size", font_size)


## 換名字與說明。
func set_text(title: String, line: String) -> void:
	_name.text = title
	_line.text = line


func _build(title: String, line: String, rarity_text: String, school_text: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = CARD_SIZE + Vector2(0.0, DEPTH)
	size = custom_minimum_size
	pivot_offset = CARD_SIZE * 0.5
	_box = Kit.box(KitColors.Tone.CREAM, RADIUS, DEPTH, 0.0, BORDER)
	_hero.bg_color = KitColors.RARITY[rarity]
	_hero.corner_radius_top_left = roundi(RADIUS - BORDER)
	_hero.corner_radius_top_right = roundi(RADIUS - BORDER)
	_hero.corner_detail = 12
	_rays = _make_rays(_hero_rect())
	art = Control.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	# 左上：白底深色字；右上：深色底白字。
	_rarity_tag = _tag(rarity_text, KitColors.WHITE, KitColors.OUTLINE)
	_school_tag = _tag(school_text, KitColors.OUTLINE, KitColors.WHITE)
	_name = Kit.label(title, NAME_FONT_SIZE, KitColors.OUTLINE, 0)
	_name.name = "Name"
	_name.add_theme_font_override(&"font", Kit.spaced_font(1))
	add_child(_name)
	_line = Kit.label(line, LINE_FONT_SIZE, KitColors.CARD_TEXT, 0)
	_line.name = "Line"
	_line.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(_line)


## 進了場景樹才量得到字多寬多高，這時才擺位置。
func _ready() -> void:
	var inner := _hero_rect()
	art.position = inner.position + Vector2(ART_SIDE, ART_TOP)
	art.size = inner.size - Vector2(ART_SIDE * 2.0, ART_TOP + ART_BOTTOM)
	if art_fills_hero:
		art.position = inner.position
		art.size = inner.size
	for tag: Label in [_rarity_tag, _school_tag]:
		tag.size = Vector2(tag.get_minimum_size().x, TAG_HEIGHT)
	_rarity_tag.position = inner.position + Vector2.ONE * TAG_INSET
	_school_tag.position = Vector2(inner.end.x - TAG_INSET - _school_tag.size.x, inner.position.y + TAG_INSET)
	_name.position = Vector2(BORDER, inner.end.y + BORDER + NAME_GAP)
	_name.size = Vector2(CARD_SIZE.x - BORDER * 2.0, _name.get_minimum_size().y)
	_line.position = Vector2(BORDER + LINE_SIDE, _name.position.y + _name.size.y + LINE_GAP)
	# 設兩次：會自動換行的字還沒有寬度時以為自己要很高（一個字一行），第一次只有寬度進得去；
	# 叫它照新的寬度重量一次，第二次高度才設得下來。不然這一格會一路長到牌的外面。
	var line_size := Vector2(CARD_SIZE.x - (BORDER + LINE_SIDE) * 2.0, CARD_SIZE.y - BORDER - _line.position.y)
	_line.size = line_size
	_line.update_minimum_size()
	_line.size = line_size


## 上半那一塊（描邊以內）。
func _hero_rect() -> Rect2:
	return Rect2(Vector2.ONE * BORDER, Vector2(CARD_SIZE.x - BORDER * 2.0, HERO_HEIGHT))


func _tag(text: String, fill: Color, ink: Color) -> Label:
	var tag := Kit.label(text, TAG_FONT_SIZE, ink, 0)
	tag.add_theme_stylebox_override(&"normal", Kit.flat_box(fill))
	tag.visible = not text.is_empty()
	add_child(tag)
	return tag


func _restyle() -> void:
	_box.ring = RING if selected else 0.0
	_box.ring_edge = RING_EDGE if selected else 0.0
	scale = Vector2.ONE * (SELECTED_SCALE if selected else 1.0)
	z_index = 1 if selected else 0
	queue_redraw()


func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, CARD_SIZE + Vector2(0.0, DEPTH)))
	var inner := _hero_rect()
	draw_style_box(_hero, inner)
	var white := Color(1.0, 1.0, 1.0, KitColors.RARITY_RAYS[rarity])
	for ray in _rays:
		draw_colored_polygon(ray, white)
	draw_rect(Rect2(inner.position.x, inner.end.y, inner.size.x, BORDER), KitColors.OUTLINE)


## 從 RAY_CENTER 往外的放射線，剪在上半那一塊（上面兩個圓角）裡面。
func _make_rays(inner: Rect2) -> Array[PackedVector2Array]:
	var corner := RADIUS - BORDER
	var shape := PackedVector2Array([inner.end, Vector2(inner.position.x, inner.end.y)])
	for i in 9:
		shape.append(inner.position + Vector2(corner, corner) + Vector2.from_angle(PI + PI * 0.5 * i / 8.0) * corner)
	for i in 9:
		shape.append(Vector2(inner.end.x - corner, inner.position.y + corner) + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * i / 8.0) * corner)
	var center := inner.position + inner.size * RAY_CENTER
	var reach := inner.size.length()
	var step := TAU / (RAYS * 2.0)
	var made: Array[PackedVector2Array] = []
	for i in RAYS:
		var from := -PI * 0.5 + step * 2.0 * i
		var wedge := PackedVector2Array([center, center + Vector2.from_angle(from) * reach, center + Vector2.from_angle(from + step) * reach])
		for piece in Geometry2D.intersect_polygons(wedge, shape):
			if not Geometry2D.triangulate_polygon(piece).is_empty():
				made.append(piece)
	return made
