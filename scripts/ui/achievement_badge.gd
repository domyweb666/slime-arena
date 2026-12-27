class_name AchievementBadge
extends Control
## 一個成就的圖：底座是一顆有厚度的圓牌（拿到了是黃的、還沒拿到是灰的，Kit.draw_ball），圖案是一張白色的圖染成深色。
## 圖案由 tools/art/style2/8_icons.py 產生。當成 Control 擺，或在別人的 _draw 裡直接叫 AchievementBadge.paint()。

const DIR := "res://assets/achievements/"
## side 是整顆圓牌的寬。圖案占圓牌的幾成；底下的厚度、面下緣那條、描邊各是 side 的幾成。
const ICON_RATIO := 0.56
const DEPTH_RATIO := 0.07
const LIP_RATIO := 0.09
const BORDER_RATIO := 0.045
const MIN_BORDER := 3.0
const DOT_RADIUS := 10.0
const DOT_EDGE := 3.0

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


## center 是整顆（含底下的厚度）的中心。
static func paint(canvas: CanvasItem, center: Vector2, side: float, icon: String, is_lit: bool) -> void:
	var skin := ResultSkin.current()
	var depth := side * DEPTH_RATIO
	var radius := (side - depth) * 0.5
	var tone := KitColors.Tone.YELLOW if is_lit else KitColors.Tone.GRAY
	var face := Kit.draw_ball(
		canvas, center - Vector2(0.0, depth * 0.5), radius, tone, 0.0, depth, side * LIP_RATIO, maxf(side * BORDER_RATIO, MIN_BORDER),
	)
	canvas.draw_texture_rect(_picture("icon_" + icon), _square(face, side * ICON_RATIO * 0.5), false, skin.icon_on if is_lit else skin.icon_off)


## 還沒看過的小紅點。
static func paint_dot(canvas: CanvasItem, center: Vector2) -> void:
	canvas.draw_circle(center, DOT_RADIUS + DOT_EDGE * 0.5, KitColors.OUTLINE, true, -1.0, true)
	canvas.draw_circle(center, DOT_RADIUS - DOT_EDGE * 0.5, KitColors.face(KitColors.Tone.RED), true, -1.0, true)


## 掛在按鈕右上角的小紅點（「成就」鈕：裡面有還沒看過的）。
static func add_dot(button: Control) -> Control:
	var dot := Control.new()
	dot.name = "Dot"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dot.draw.connect(func() -> void: paint_dot(dot, Vector2(-8.0, 6.0)))
	button.add_child(dot)
	return dot


static func _picture(picture_name: String) -> Texture2D:
	if not _pictures.has(picture_name):
		_pictures[picture_name] = load(DIR + picture_name + ".png") as Texture2D
		assert(_pictures[picture_name] != null, "成就的圖讀不到：%s" % picture_name)
	return _pictures[picture_name]


static func _square(center: Vector2, half: float) -> Rect2:
	return Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)
