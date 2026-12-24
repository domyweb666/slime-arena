class_name AchievementBadge
extends Control
## 一個成就的圖：底座是琥珀圓牌，圖案是一張白色的再染色。
## 圖由 tools/art/looks/result_art.py 產生。當成 Control 擺，或在別人的 _draw 裡直接叫 AchievementBadge.paint()。

const DIR := "res://assets/achievements/"
## 底座的圖蓋住幾單位、圖案的圖蓋住幾單位；side 是底座本身的寬（108 單位）。
const BASE_UNITS := 120.0
const ICON_UNITS := 64.0
const SIDE_UNITS := 108.0
const DOT_RADIUS := 10.0
const DOT_COLOR := Color("ff6b70")

var entry: Dictionary
var lit := true

## 畫布只記圖的編號，圖沒人拿著會被收掉、畫出來變白塊，所以全部留著。
static var _pictures: Dictionary[String, Texture2D] = {}


static func make(which: Dictionary, is_lit: bool, side: float) -> AchievementBadge:
	var badge := AchievementBadge.new()
	badge.name = "Badge_%s" % which["id"]
	badge.entry = which
	badge.lit = is_lit
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2.ONE * side
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return badge


func _draw() -> void:
	paint(self, size * 0.5, minf(size.x, size.y), entry["icon"], lit)


static func paint(canvas: CanvasItem, center: Vector2, side: float, icon: String, is_lit: bool) -> void:
	var skin := ResultSkin.current()
	var unit := side / SIDE_UNITS
	var base := _picture("base_classic_on" if is_lit else "base_classic_off")
	canvas.draw_texture_rect(base, _square(center, BASE_UNITS * unit * 0.5), false)
	var picture := _picture("icon_" + icon)
	canvas.draw_texture_rect(picture, _square(center, ICON_UNITS * unit * 0.5), false, skin.icon_on if is_lit else skin.icon_off)


## 還沒看過的小紅點。
static func paint_dot(canvas: CanvasItem, center: Vector2) -> void:
	canvas.draw_circle(center, DOT_RADIUS + 1.5, Color.WHITE, true, -1.0, true)
	canvas.draw_circle(center, DOT_RADIUS - 1.5, DOT_COLOR, true, -1.0, true)


## 掛在按鈕右上角的小紅點（「成就」鈕：裡面有還沒看過的）。
static func add_dot(button: Control) -> Control:
	var dot := Control.new()
	dot.name = "Dot"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dot.draw.connect(func() -> void: paint_dot(dot, Vector2(-10.0, 8.0)))
	button.add_child(dot)
	return dot


static func _picture(picture_name: String) -> Texture2D:
	if not _pictures.has(picture_name):
		_pictures[picture_name] = load(DIR + picture_name + ".png") as Texture2D
		assert(_pictures[picture_name] != null, "成就的圖讀不到：%s" % picture_name)
	return _pictures[picture_name]


static func _square(center: Vector2, half: float) -> Rect2:
	return Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)

