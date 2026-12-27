class_name AchievementBadge
extends Control
## 一個成就的圖：底座是一顆有厚度的圓牌（拿到了是黃的、還沒拿到是灰的，Kit.draw_ball），圖案是一張白色的圖染成深色。
## 圖案由 tools/art/style2/8_icons.py 產生。當成 Control 擺，或在別人的 _draw 裡直接叫 AchievementBadge.paint()。
## 「打進羅馬」的三個（DRAWN：到羅馬了、自由了、四個都打倒）沒有圖檔，圖案直接用程式畫，顏色跟別的圖案一樣。

const DIR := "res://assets/achievements/"
## side 是整顆圓牌的寬。圖案占圓牌的幾成；底下的厚度、面下緣那條、描邊各是 side 的幾成。
const ICON_RATIO := 0.56
const DEPTH_RATIO := 0.07
const LIP_RATIO := 0.09
const BORDER_RATIO := 0.045
const MIN_BORDER := 3.0
const DOT_RADIUS := 10.0
const DOT_EDGE := 3.0
## 用程式畫的圖案。座標都是「圖案半邊長」的幾倍，圖案中心是 (0, 0)。
const DRAWN: Array[String] = ["rome", "free", "four"]
## 到羅馬了：一座神殿。屋頂、橫樑、柱子（中心的 x、半寬、上下）、台階。
const TEMPLE_ROOF: Array[Vector2] = [Vector2(-0.98, -0.36), Vector2(0.0, -0.96), Vector2(0.98, -0.36)]
const TEMPLE_BEAM := Rect2(-0.86, -0.28, 1.72, 0.17)
const TEMPLE_COLUMNS: Array[float] = [-0.63, -0.21, 0.21, 0.63]
const TEMPLE_COLUMN := Rect2(-0.11, -0.04, 0.22, 0.62)
const TEMPLE_STEP := Rect2(-0.98, 0.66, 1.96, 0.24)
## 自由了：斷成兩半的鐵鍊。兩個環各在哪、斜幾度、長短半徑、多粗；斷掉的地方往兩邊迸開的線（從哪到哪）。
const LINK_CENTERS: Array[Vector2] = [Vector2(-0.5, 0.36), Vector2(0.5, -0.36)]
const LINK_TILT := -36.0
const LINK_RADII := Vector2(0.42, 0.27)
const LINK_WIDTH := 0.17
const SPARKS: Array[Array] = [
	[Vector2(-0.17, -0.23), Vector2(-0.46, -0.64)], [Vector2(-0.34, -0.1), Vector2(-0.66, -0.24)], [Vector2(-0.02, -0.36), Vector2(-0.06, -0.72)],
	[Vector2(0.17, 0.23), Vector2(0.46, 0.64)], [Vector2(0.34, 0.1), Vector2(0.66, 0.24)], [Vector2(0.02, 0.36), Vector2(0.06, 0.72)],
]
const SPARK_WIDTH := 0.13
## 四個都打倒：四顆圓各打一個勾。圓心離中心多遠、半徑；勾的三個點（圓半徑的幾倍）、多粗。
const FOUR_OFFSET := 0.5
const FOUR_RADIUS := 0.43
const CHECK: Array[Vector2] = [Vector2(-0.5, 0.02), Vector2(-0.14, 0.4), Vector2(0.52, -0.36)]
const CHECK_WIDTH := 0.26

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
	var ink := skin.icon_on if is_lit else skin.icon_off
	if icon in DRAWN:
		_paint_drawn(canvas, icon, face, side * ICON_RATIO * 0.5, ink, KitColors.face(tone))
		return
	canvas.draw_texture_rect(_picture("icon_" + icon), _square(face, side * ICON_RATIO * 0.5), false, ink)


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


## 用程式畫的圖案（DRAWN）。half 是圖案的半邊長；ink 是圖案的顏色，back 是圓牌面的顏色（勾是挖空的樣子，用它畫）。
static func _paint_drawn(canvas: CanvasItem, icon: String, center: Vector2, half: float, ink: Color, back: Color) -> void:
	match icon:
		"rome":
			_fill(canvas, center, half, TEMPLE_ROOF, ink)
			_fill_rect(canvas, center, half, TEMPLE_BEAM, ink)
			for x in TEMPLE_COLUMNS:
				_fill_rect(canvas, center, half, Rect2(TEMPLE_COLUMN.position + Vector2(x, 0.0), TEMPLE_COLUMN.size), ink)
			_fill_rect(canvas, center, half, TEMPLE_STEP, ink)
		"free":
			for at in LINK_CENTERS:
				canvas.draw_set_transform(center + at * half, deg_to_rad(LINK_TILT), LINK_RADII * half)
				# 畫一個半徑 1 的圓環再壓扁成橢圓；粗細照短的那一邊算，壓扁之後看起來才差不多一樣粗。
				canvas.draw_arc(Vector2.ZERO, 1.0, 0.0, TAU, 40, ink, LINK_WIDTH / LINK_RADII.y, true)
			canvas.draw_set_transform(Vector2.ZERO)
			for spark in SPARKS:
				canvas.draw_line(center + (spark[0] as Vector2) * half, center + (spark[1] as Vector2) * half, ink, SPARK_WIDTH * half, true)
		"four":
			for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
				var at := center + corner * FOUR_OFFSET * half
				var radius := FOUR_RADIUS * half
				canvas.draw_circle(at, radius, ink, true, -1.0, true)
				var points := PackedVector2Array()
				for point in CHECK:
					points.append(at + point * radius)
				canvas.draw_polyline(points, back, CHECK_WIDTH * radius, true)
		_:
			assert(false, "沒有這個用程式畫的成就圖案：%s" % icon)


## 一塊實心的多邊形，邊緣再描一圈細線讓它不要有鋸齒。
static func _fill(canvas: CanvasItem, center: Vector2, half: float, shape: Array[Vector2], ink: Color) -> void:
	var points := PackedVector2Array()
	for point in shape:
		points.append(center + point * half)
	canvas.draw_colored_polygon(points, ink)
	points.append(points[0])
	canvas.draw_polyline(points, ink, 1.0, true)


static func _fill_rect(canvas: CanvasItem, center: Vector2, half: float, rect: Rect2, ink: Color) -> void:
	canvas.draw_rect(Rect2(center + rect.position * half, rect.size * half), ink)
